"""Builds the Kordell Bastion, a modified off-roader: body, wheels, axles, cockpit and livery.

Run: flatpak run org.blender.Blender -b --factory-startup -P "$PWD/blender/make_bastion.py"
Writes assets/models/bastion.glb and assets/textures/bastion_*.webp.
Add "-- model" or "-- pictures" to make only those, and "draft" for quick, rough shading.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from bastion_cockpit import LIFT, cockpit, controls  # noqa: E402
from carbody import SKIN, Layout, Surface, mirrored, prism, shadow, split_shell, wipers  # noqa: E402
from carkit import TAU, Part, bake_occlusion, bend, evaluated_mesh, export, letters, mark_edges, material  # noqa: E402
from carkit import finish  # noqa: E402
from crew import codriver, driver, hand, sleeve  # noqa: E402
from drawing import Sheet  # noqa: E402
from make_car_textures import LABELS, labels  # noqa: E402
from skarn_cockpit import DRIVER  # noqa: E402

ROOT = os.path.dirname(HERE)
TEXTURES = os.path.join(ROOT, "assets", "textures")
AXLE = 1.30
HUB = 0.42
ARCH = 0.505  # Reach of the wheel openings, which are squared off.
ARCH_Z = HUB + 0.045
FACE_Y = Matrix.Rotation(TAU / 4, 4, "Z")  # Turns a lathe's axis to +Y.

# --- Body shell ---------------------------------------------------------------
# Half cross-sections from nose to tail, from the centre of the floor round the
# side to the centre of the bonnet or roof: (x, z) or (x, z, shift in y).
SIDE = [(.838, 1.232), (.772, 1.790), (.722, 1.862), (.36, 1.890), (0, 1.897)]


def low(floor, wide=0.0):
    return [(0, floor), (.66, floor), (.812 + wide, floor + .022), (.846 + wide, floor + .11), (.872 + wide, .985), (.866 + wide, 1.168)]


STATIONS = [
    (1.900, [(0, .76), (.60, .76), (.735, .785), (.765, .86), (.782, .960), (.774, 1.040), (.735, 1.082), (.628, 1.096), (.600, 1.138), (.33, 1.158), (0, 1.163)]),
    (1.862, [(0, .70), (.64, .70), (.785, .725), (.815, .84), (.835, .965), (.828, 1.062), (.782, 1.112), (.648, 1.122), (.622, 1.172), (.34, 1.192), (0, 1.198)]),
    (1.30, [(0, .60), (.66, .60), (.812, .622), (.842, .72), (.868, .980), (.862, 1.112), (.812, 1.166), (.655, 1.176), (.628, 1.228), (.34, 1.247), (0, 1.253)]),
    (.86, [(0, .57), (.66, .57), (.812, .592), (.846, .69), (.872, .985), (.866, 1.140), (.818, 1.196), (.660, 1.205), (.634, 1.252), (.34, 1.268), (0, 1.274)]),
    (.755, low(.56) + [(.838, 1.232), (.790, 1.264), (.735, 1.276), (.37, 1.288, .026), (0, 1.293, .036)]),
    (.36, low(.56) + [(.838, 1.232), (.768, 1.785, .050), (.712, 1.832, .075), (.36, 1.858, .092), (0, 1.865, .098)]),
    (.30, low(.56) + SIDE),
    (-.47, low(.56) + SIDE),
    (-1.46, low(.56) + SIDE),
    (-1.865, low(.62, -.012) + [(.826, 1.230), (.760, 1.786), (.710, 1.854), (.355, 1.882), (0, 1.888)]),
    (-1.920, [(0, .67), (.62, .67), (.765, .695), (.800, .77), (.826, .985), (.820, 1.160), (.796, 1.222), (.734, 1.762), (.686, 1.818), (.345, 1.844), (0, 1.850)]),
]
LAST = len(STATIONS[0][1]) - 1
WINDOWS = [  # (stations, points, inset)
    ([(4, 5)], [8, 9], 0.026),  # Windscreen
    ([(4, 5), (5, 6), (6, 7)], [6], 0.034),  # Door window
    ([(7, 8)], [6], 0.040),  # Rear side window
]
# Point -> how sharp the line along it is.
CREASES = {2: .55, 4: .45, 6: .45, 7: .55, 8: .35}


def rounded(outline, radius, steps=5):
    """Rounds the corners of an outline."""
    path = []
    for i, p in enumerate(outline):
        p, a, b = Vector(p), Vector(outline[i - 1]), Vector(outline[(i + 1) % len(outline)])
        start, end = p + (a - p).normalized() * radius, p + (b - p).normalized() * radius
        for k in range(steps + 1):
            t = k / steps
            path.append(tuple(start * (1 - t) ** 2 + p * 2 * t * (1 - t) + end * t * t))
    return path


def slab(x0, z0, x1, z1):
    return [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]


GRILLE = rounded([(-.735, .838), (.735, .838), (.742, 1.046), (-.742, 1.046)], .045)
REAR_GLASS = rounded([(-.545, 1.315), (.545, 1.315), (.515, 1.700), (-.515, 1.700)], .055)
VENT = [(.20, 1.32), (.50, 1.32), (.50, 1.56), (.20, 1.56)]
LAMP_X, LAMP_Z, LAMP_R = .610, .942, .088


def arch(angle, grow=0.0):
    """A point on the edge of a wheel opening, from its centre: (forward, up)."""
    c, s = math.cos(angle), math.sin(angle)
    r = (ARCH + grow) * (abs(c) ** 2.8 + abs(s) ** 2.8) ** (-1 / 2.8)
    return c * r, s * r


def make_shell():
    bm = bmesh.new()
    crease = bm.edges.layers.float.new("crease_edge")
    corner = bm.verts.layers.float.new("crease_vert")
    grid = {}
    for s, (y, points) in enumerate(STATIONS):
        for i, p in enumerate(points):
            for side in (1, -1):
                if i in (0, LAST) and side < 0:
                    grid[s, i, side] = grid[s, i, 1]
                else:
                    grid[s, i, side] = bm.verts.new((p[0] * side, y + (p[2] if len(p) > 2 else 0), p[1]))
    panels = {}
    for s in range(len(STATIONS) - 1):
        for i in range(LAST):
            for side in (1, -1):
                panels[s, i, side] = bm.faces.new([grid[s, i, side], grid[s + 1, i, side], grid[s + 1, i + 1, side], grid[s, i + 1, side]])
    for s in (0, len(STATIONS) - 1):
        bm.faces.new([grid[s, 1, -1], grid[s, 0, 1], grid[s, 1, 1], grid[s, 2, 1], grid[s, 2, -1]])
        for i in range(2, LAST - 2):
            bm.faces.new([grid[s, i, -1], grid[s, i, 1], grid[s, i + 1, 1], grid[s, i + 1, -1]])
        i = LAST - 2
        bm.faces.new([grid[s, i, -1], grid[s, i, 1], grid[s, i + 1, 1], grid[s, LAST, 1], grid[s, i + 1, -1]])
        for i in range(1, LAST):  # A crisp edge round the flat nose and tail
            for side in (1, -1):
                edge = bm.edges.get((grid[s, i, side], grid[s, i + 1, side]))
                edge[crease] = .30
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    def add_crease(faces, value):
        chosen = set(faces)
        for face in faces:
            for edge in face.edges:
                if any(other not in chosen for other in edge.link_faces):
                    edge[crease] = max(edge[crease], value)
    for spans, rows, inset in WINDOWS:
        for sides in ([(1, -1)] if len(rows) == 2 else [(1,), (-1,)]):
            faces = [panels[a, i, side] for a, _ in spans for i in rows for side in sides]
            rim = bmesh.ops.inset_region(bm, faces=faces, thickness=inset, use_even_offset=True)["faces"]
            add_crease(faces + rim, .95)
            add_crease(faces, 1.0)
            for face in faces + rim:
                for v in face.verts:
                    v[corner] = max(v[corner], .93)
            for face in rim:
                face.material_index = 1
                for edge in face.edges:  # Or the corners get pulled across the glass.
                    edge[crease] = 1.0
            for face in faces:
                face.material_index = 2
    for s in range(len(STATIONS) - 1):
        for side in (1, -1):
            for i, value in CREASES.items():
                edge = bm.edges.get((grid[s, i, side], grid[s + 1, i, side]))
                if edge:
                    edge[crease] = max(edge[crease], value)
    mesh = bpy.data.meshes.new("shell")
    bm.to_mesh(mesh)
    bm.free()
    for name in SKIN:
        mesh.materials.append(material(name))
    shell = bpy.data.objects.new("shell", mesh)
    bpy.context.scene.collection.objects.link(shell)
    smooth = shell.modifiers.new("smooth", "SUBSURF")
    smooth.levels = smooth.render_levels = 3
    whole = evaluated_mesh(shell)
    bpy.data.objects.remove(shell)
    shell = bpy.data.objects.new("shell", whole)
    bpy.context.scene.collection.objects.link(shell)

    cutter = Part("cutter")
    for y in (AXLE, -AXLE):
        outline = [arch(math.radians(-60 + 300 * k / 60)) for k in range(61)]
        n = len(outline)
        for side in (1, -1):
            cutter.add([(x * side, y + a, ARCH_Z + b) for x in (.47, 1.2) for a, b in outline],
                       [list(range(n)), list(range(n, 2 * n))] + [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)], "dark")
    prism(cutter, GRILLE, 1.835, 2.5)
    prism(cutter, REAR_GLASS, -2.5, -1.80)
    for flip in (list, mirrored):
        prism(cutter, flip(VENT), 1.13, 1.6, up=True)
    cutter = cutter.build()
    cutter.data.materials.clear()
    for name in SKIN:
        cutter.data.materials.append(material(name))
    cutter.data.polygons.foreach_set("material_index", [3] * len(cutter.data.polygons))
    cut = shell.modifiers.new("openings", "BOOLEAN")
    cut.operation, cut.object, cut.solver = "DIFFERENCE", cutter, "EXACT"
    done = evaluated_mesh(shell)
    bpy.data.objects.remove(cutter)
    bpy.data.objects.remove(shell)
    return done, whole


def rear_pane(glass):
    """The tailgate window, a little below the skin."""
    rows = []
    for z in [1.310 + .395 * k / 8 for k in range(9)]:
        half = .550 - .030 * (z - 1.310) / .395
        rows.append([(-half + 2 * half * k / 10, -1.912 + .165 * max(0, z - 1.70), z) for k in range(11)])
    glass.grid(rows[::-1], "glass")


# --- Outside details ------------------------------------------------------------

def round_lamp(part, at, r, glow="headlight", cover="lens", ring=True):
    """A lamp facing local +X: bezel, bowl, light and clear cover."""
    part.lathe([(-.050, r * .80), (-.030, r * 1.06), (.004, r * 1.08), (.012, r * 1.04), (.012, r * .97), (.004, r * .95)], "trim", 36, at=at)
    part.lathe([(.004, r * .95), (-.012, r * .84), (-.034, r * .50), (-.036, .0005)], "chrome", 36, at=at)
    if ring:
        part.tube([(-.002, math.cos(TAU * k / 32) * r * .84, math.sin(TAU * k / 32) * r * .84) for k in range(32)], r * .055, "daylight", 8, closed=True, at=at)
    part.lathe([(-.034, r * .46), (-.016, r * .44), (-.006, r * .30), (-.003, .0005)], glow, 28, at=at)
    part.lathe([(.004, r * .95), (.012, r * .80), (.018, r * .45), (.020, .0005)], cover, 32, at=at)


def shackle(part, x, y, z, ahead):
    """A bow shackle hanging from its tab."""
    part.box((x, y, z), (.022, .070, .075), "trim", .006)
    loop = [(x + math.cos(a) * .032, y + ahead * (.030 + abs(math.sin(a)) * .062), z - .010 - .012 * math.sin(a)) for a in [math.pi * k / 14 for k in range(15)]]
    part.tube(loop, .0095, "red", 10)
    part.tube([(x - .046, y + ahead * .026, z - .010), (x + .050, y + ahead * .026, z - .010)], .0085, "metal", 10)


def beam(part, front, reach, sweep, top, bottom, half, ahead):
    """A bumper folded from plate, with ends swept back and cut up for ground clearance."""
    rows = []
    for k in range(25):
        x = -half + 2 * half * k / 24
        t = max(0, abs(x) - .46) / (half - .46)
        y, lift = front - ahead * sweep * t ** 1.3, .085 * t
        rows.append([(x, y - ahead * reach, top), (x, y - ahead * .012, top), (x, y, top - .012), (x, y, bottom + .055 + lift * .8),
                     (x, y - ahead * .050, bottom + lift), (x, y - ahead * reach, bottom + lift)])
    part.grid(rows, "trim")
    for row in (rows[0], rows[-1]):
        part.add(row, [list(range(6))], "trim")


def nose(part, surface):
    # Dark panel with mesh, slats, lamps and the maker's name.
    part.grid([[(x, 1.842, z) for x in (-.76, 0, .76)] for z in (.82, 1.06)], "mesh")
    surface.rim(part, "front", GRILLE, .006, "trim", 0, 2)
    for z in (.873, .912, .972, 1.011):
        part.box((0, 1.866, z), (.96, .020, .010), "gloss", .003)
    part.box((0, 1.872, .942), (.94, .022, .052), "gloss", .005)
    letters(part, "KORDELL", .056, "chrome", Matrix.Translation((0, 1.884, .942)) @ Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Rotation(TAU / 4, 4, "X"), stretch=1.55)
    for side in (1, -1):
        part.box((LAMP_X * side, 1.862, LAMP_Z), (.215, .030, .196), "gloss", .012, steps=3)
        round_lamp(part, Matrix.Translation((LAMP_X * side, 1.905, LAMP_Z)) @ FACE_Y, LAMP_R)
        for dz in (-.080, .080):
            for dx in (-.090, .090):
                part.bolt((LAMP_X * side + dx, 1.878, LAMP_Z + dz), (0, 1, 0), .0045)
        # Indicator on the wing.
        at = Matrix.Translation(surface.hit((.800 * side, 5, 1.02), (0, -1, 0))[0]) @ FACE_Y
        part.lathe([(-.004, .024), (.010, .023), (.013, .019)], "trim", 20, at=at)
        part.lathe([(.008, .020), (.016, .016), (.019, .0005)], "yellow", 20, at=at)
    # Steel bumper with a winch, a hoop and two spot lamps.
    beam(part, 2.045, .150, .150, .800, .640, .86, 1)
    part.box((0, 1.985, .826), (.60, .165, .050), "trim", .010)
    part.box((0, 2.052, .722), (.290, .014, .098), "anodised", .010, steps=3)
    part.box((0, 2.061, .722), (.210, .006, .034), "dark", .010, steps=3)
    part.tube(bend([(.02, 2.05, .722), (.02, 2.085, .720), (.05, 2.092, .700)], .03), .0065, "strap", 10)
    part.tube([(.05 + math.sin(a) * .020, 2.092, .682 + math.cos(a) * .024) for a in [TAU * k / 18 for k in range(15)]], .0075, "red", 10)
    for side in (1, -1):
        shackle(part, .315 * side, 2.055, .705, 1)
        pod = Matrix.Translation((.600 * side, 2.022, .735)) @ Matrix.Rotation(math.radians(-14 * side), 4, "Z")
        part.box((0, 0, 0), (.125, .050, .078), "gloss", .008, at=pod, steps=3)
        for dx in (-.029, .029):
            part.lathe([(.022, .024), (.018, .016), (.012, .0005)], "chrome", 18, at=pod @ Matrix.Translation((dx, 0, 0)) @ FACE_Y)
            part.lathe([(.014, .011), (.020, .007), (.021, .0005)], "headlight", 14, at=pod @ Matrix.Translation((dx, 0, 0)) @ FACE_Y)
        part.box((0, .0265, 0), (.112, .002, .066), "lens", at=pod)
        part.tube(bend([(.330 * side, 2.000, .80), (.330 * side, 2.055, .93), (.310 * side, 2.030, 1.090), (0, 2.030, 1.090)], .07, 7), .0215, "trim", 16)
        part.tube([(.330 * side, 2.040, .895), (0, 2.040, .895)], .015, "trim", 14)
        round_lamp(part, Matrix.Translation((.165 * side, 2.072, .998)) @ FACE_Y, .076, ring=False)
        part.box((.165 * side, 2.040, .915), (.030, .030, .05), "trim", .004)
        part.box((.330 * side, 1.990, .812), (.075, .085, .010), "trim", .002)
        for dy in (-.025, .025):
            part.bolt((.352 * side, 1.990 + dy, .818), (0, 0, 1), .006)
    # Skid plate under the nose.
    rows = [[(x, y, z) for x in (-.44, -.40, 0, .40, .44)] for y, z in ((2.000, .650), (1.94, .600), (1.62, .455), (1.50, .440))]
    part.grid(rows, "metal")
    part.grid([[(p[0], p[1] - .006, p[2] - .008) for p in row] for row in rows], "metal")
    for x in (-.27, -.09, .09, .27):
        for t in (.25, .55, .85):
            place = Vector((x, 1.94 - .32 * t, .600 - .145 * t - .0095))
            part.lathe([(0, .024), (.0012, .021), (.0013, .0003)], "dark", 18, at=Matrix.Translation(place) @ Matrix.Rotation(math.radians(66), 4, "X") @ FACE_Y.inverted())


def bonnet(part, surface):
    for side in (1, -1):
        vent = [(x * side, y) for x, y in VENT]
        surface.patch(part, "top", vent, "mesh", -.040, 8, 6)
        surface.rim(part, "top", vent, .0055, "trim")
        for k in range(5):
            y = 1.352 + k * .044
            blade = []
            for x in [(.205 + .29 * i / 6) * side for i in range(7)]:
                z = surface.hit((x, y, 5), (0, 0, -1))[0].z
                blade.append([(x, y + .022, z - .020), (x, y + .004, z + .001), (x, y - .016, z + .005)])
            part.grid(blade, "trim")
        for y in (1.72, 1.02):  # Rubber catches at the edge of the bonnet
            z = surface.hit((.638 * side, y, 5), (0, 0, -1))[0].z
            part.box((.640 * side, y, z + .006), (.050, .040, .022), "rubber", .006)
            part.box((.655 * side, y, z + .018), (.034, .022, .012), "metal", .003)
        for x in (.30, .52):  # Hinges
            z = surface.hit((x * side, .865, 5), (0, 0, -1))[0].z
            part.box((x * side, .865, z + .005), (.070, .075, .012), "trim", .004)
        # Washer jets, and a tread plate on the wing.
        surface.patch(part, "top", [(.690 * side, 1.02), (.795 * side, 1.02), (.785 * side, 1.62), (.680 * side, 1.62)], "anodised", .003, 4, 14)
        for y in (1.05, 1.32, 1.59):
            for x in (.702, .778):
                hit = surface.hit((x * side, y, 5), (0, 0, -1))
                part.bolt(hit[0] + hit[1] * .003, hit[1], .0045)


def flares(part, surface):
    """Wide plastic arches bolted on around each wheel."""
    profile = ((.098, -.006), (.096, .010), (.086, .062), (.066, .108), (.038, .134), (.010, .143), (-.004, .138), (-.010, .122), (-.004, .02), (.001, -.10))
    for y in (AXLE, -AXLE):
        for side in (1, -1):
            angles = [math.radians(5 + 170 * k / 60) for k in range(61)]
            skin = []
            for a in angles:
                u, v = arch(a, .10)
                hit = surface.hit((5 * side, max(min(y + u, 1.84), -1.86), max(ARCH_Z + v, .66)), (-side, 0, 0))[0]
                skin.append(abs(hit.x) if hit else .85)
            skin = [sum(skin[max(0, i - 3):i + 4]) / len(skin[max(0, i - 3):i + 4]) for i in range(len(skin))]
            rows = []
            for grow, out in profile:
                rows.append([((x + out) * side, y + arch(a, grow)[0], ARCH_Z + arch(a, grow)[1]) for a, x in zip(angles, skin)])
            part.grid(rows, "trim")
            for end in (0, -1):
                part.add([row[end] for row in rows], [list(range(len(rows)))], "trim")
            for k in range(11):
                i = 4 + round(52 * k / 10)
                u, v = arch(angles[i], .076)
                n = Vector((side * .75, math.cos(angles[i]) * .6, math.sin(angles[i]) * .6)).normalized()
                part.bolt(Vector(((skin[i] + .088) * side, y + u, ARCH_Z + v)), n, .0075)
    for side in (1, -1):  # Mud flaps
        for y, z in ((.735, .44), (-1.868, .44)):
            part.box((.850 * side, y, z + .035), (.250, .007, .200), "rubber", .002)
            part.box((.850 * side, y - .008, z + .125), (.250, .010, .026), "trim", .002)
            for dx in (-.09, 0, .09):
                part.bolt((.850 * side + dx, y - .013, z + .125), (0, -1, 0), .0055)


def flank(part, surface, side):
    view = "right" if side > 0 else "left"
    # Door hinges, handle, gutter, vent behind the wheel.
    for z in (.800, 1.090):
        x = surface.hit((5 * side, .655, z), (-side, 0, 0))[0].x
        part.tube([(x + .012 * side, .672, z - .038), (x + .012 * side, .672, z + .038)], .0105, "trim", 12)
        part.box((x + .004 * side, .640, z), (.012, .070, .052), "trim", .004)
        part.bolt((x + .010 * side, .622, z), (side, 0, 0), .0055)
    recess = [(-.385, 1.045), (-.215, 1.045), (-.215, 1.120), (-.385, 1.120)]
    surface.patch(part, view, recess, "dark", .0015, 8, 4)
    surface.rim(part, view, recess, .004, "trim", 0, 6)
    x = surface.hit((5 * side, -.30, 1.083), (-side, 0, 0))[0].x
    part.tube(bend([(x - .004 * side, -.365, 1.088), (x + .026 * side, -.355, 1.088), (x + .026 * side, -.250, 1.088), (x - .004 * side, -.240, 1.088)], .02), .0095, "gloss", 12)
    part.tube([(.783 * side, .405, 1.788)] + [(.784 * side, .30 - 2.13 * k / 12, 1.802) for k in range(13)], .0095, "trim", 10)
    gill = [(.300, 1.010), (.560, 1.010), (.560, 1.060), (.300, 1.060)]
    if side < 0:
        cap = Matrix.Translation(surface.hit((-5, -1.60, 1.115), (1, 0, 0))[0]) @ Matrix.Rotation(math.pi, 4, "Z")
        part.lathe([(-.004, .062), (.006, .061), (.008, .055), (.005, .053), (.005, .040), (.016, .038), (.018, .030), (.018, .0005)], "trim", 32, at=cap)
    for k in range(5):  # Louvres in the wing
        y0 = .700 + k * .022
        spots = [surface.hit((5 * side, y0, z), (-side, 0, 0)) for z in (1.030, 1.055, 1.080, 1.105)] if y0 < .79 else []
        if spots:
            part.grid([[s[0] + Vector((.001 * side, 0, 0)) for s in spots], [s[0] + Vector((.010 * side, -.010, 0)) for s in spots], [s[0] + Vector((.001 * side, -.012, 0)) for s in spots]], "gloss")
    # Rock slider: a pipe along the sill on three legs, kicked out at the back.
    part.tube(bend([(.70 * side, .79, .520), (.905 * side, .72, .520), (.905 * side, -.55, .520), (.945 * side, -.73, .520), (.72 * side, -.79, .520)], .07, 6), .0290, "trim", 18)
    part.tube(bend([(.78 * side, .60, .545), (.840 * side, .56, .545), (.840 * side, -.60, .545), (.78 * side, -.64, .545)], .04, 5), .0170, "trim", 12)
    for y in (.45, .03, -.40):
        part.box((.66 * side, y, .515), (.46, .055, .050), "trim", .006)
    for k in range(8):
        part.box((.872 * side, .40 - k * .115, .543), (.060, .060, .006), "anodised", .002)


def door_mirror(part, side):
    """Square mirror on two tubes."""
    head = Vector((1.020 * side, .645, 1.360))
    for z in (1.300, 1.420):
        part.tube(bend([(.812 * side, .665, z - .045), (.92 * side, .680, z), (head.x, .668, z)], .05), .0095, "trim", 10)
    part.box(head, (.150, .066, .225), "trim", .026, steps=4)
    part.box(head + Vector((0, -.0335, 0)), (.126, .004, .200), "chrome", .0015)


def snorkel(part):
    """Air intake up the right windscreen pillar, for deep fords and thick dust."""
    path = bend([(.860, 1.130, 1.075), (.905, 1.050, 1.105), (.905, .820, 1.225), (.866, .690, 1.440), (.822, .455, 1.800), (.820, .425, 1.930)], .10, 7)
    radii = [.030 + .012 * min(1, i / 6) for i in range(len(path))]
    part.tube(path, radii, "trim", 20)
    part.box((.872, 1.130, 1.070), (.030, .230, .100), "trim", .014, steps=3)
    for y in (1.050, 1.210):
        for z in (1.040, 1.100):
            part.bolt((.888, y, z), (1, 0, 0), .0055)
    top = Matrix.Translation((.820, .425, 1.985))
    part.lathe([(-.055, .042), (-.045, .052), (-.035, .053)], "trim", 24, at=top @ Matrix.Rotation(-TAU / 4, 4, "Y"))
    part.box((0, .010, .010), (.106, .150, .100), "trim", .026, at=top, steps=4)
    part.box((0, .083, .010), (.078, .008, .066), "mesh", .002, at=top)
    for a, b in (((.846, .610, 1.560), (.782, .590, 1.555)), ((.830, .500, 1.735), (.772, .475, 1.725))):
        part.tube([a, b], .010, "trim", 8)


def roof(part):
    """Flat rack with a light bar, sand boards, a fuel can and a tool case."""
    rail = bend([(.625, .150, 1.990), (.625, -1.620, 1.990), (-.625, -1.620, 1.990), (-.625, .150, 1.990), (.625, .150, 1.990)], .09, 6)
    part.tube(rail, .0150, "trim", 12)
    low_rail = [p - Vector((0, 0, .044)) for p in rail]
    part.tube(low_rail, .0110, "trim", 10)
    for k in range(9):
        part.box((0, .07 - k * .200, 1.948), (1.235, .046, .012), "trim", .003)
    for side in (1, -1):
        for y in (.05, -.50, -1.05, -1.56):
            part.box((.630 * side, y, 1.968), (.012, .030, .050), "trim", .002)
            part.tube(bend([(.625 * side, y, 1.946), (.700 * side, y, 1.930), (.770 * side, y, 1.815)], .03), .0090, "trim", 10)
            part.box((.776 * side, y, 1.808), (.020, .050, .026), "metal", .004)
    # Light bar.
    bar = Matrix.Translation((0, .205, 2.000)) @ Matrix.Rotation(math.radians(-4), 4, "X")
    part.box((0, 0, 0), (1.120, .078, .086), "gloss", .012, at=bar, steps=3)
    for k in range(27):  # Cooling fins
        part.box((-.52 + k * .040, -.044, 0), (.004, .020, .076), "trim", at=bar)
    for row in (-.019, .019):
        for k in range(26):
            cell = bar @ Matrix.Translation((-.525 + k * .042, .034, row)) @ FACE_Y
            part.lathe([(.007, .0172), (.002, .0130), (-.004, .0060)], "chrome", 10, at=cell)
            part.lathe([(-.004, .0062), (.001, .0040), (.002, .0004)], "headlight", 8, at=cell)
    part.box((0, .0405, 0), (1.095, .002, .074), "lens", at=bar)
    for side in (1, -1):
        part.box((.578 * side, 0, -.012), (.012, .060, .080), "trim", .003, at=bar)
        part.bolt(bar @ Vector((.585 * side, 0, .006)), (side, 0, 0), .009)
    # Sand boards.
    for layer in range(2):
        z = 1.975 + layer * .030
        for x in (.335,):
            outline = rounded(slab(x - .165, -1.36, x + .165, -.16), .05)
            prism_mat(part, outline, z, z + .012, "board")
            for i in range(11):
                for j in range(3):
                    part.box((x - .098 + j * .098, -.26 - i * .100, z + .017), (.070, .034, .014), "board", .004, taper=(.8, .6))
    for y in (-.45, -1.08):
        part.grid([[(x, y + d, z) for d in (-.014, .014)] for x, z in ((.158, 1.965), (.160, 2.032), (.170, 2.036), (.50, 2.036), (.510, 2.032), (.512, 1.965))], "strap")
    # Fuel can on its side, and a metal tool case, both strapped down.
    part.box((-.330, -.400, 2.030), (.345, .470, .150), "red", .030, steps=4)
    for a in (-1, 1):
        part.box((-.330, -.400, 2.107), (.020, .390, .004), "red", .0015, turn=(0, 0, 38 * a))
    part.lathe([(0, .026), (.022, .026), (.024, .020), (.024, .0005)], "trim", 20, at=Matrix.Translation((-.230, -.160, 2.045)) @ FACE_Y)
    for x in (-.41, -.36, -.31):
        part.box((x, -.160, 2.045), (.012, .034, .024), "red", .005)
    case = Matrix.Translation((-.320, -1.080, 2.045))
    part.box((0, 0, 0), (.430, .560, .180), "anodised", .012, at=case, steps=3)
    part.box((0, 0, .040), (.436, .566, .006), "metal", .002, at=case)
    for y in (-.17, .17):
        part.box((-.217, y, .030), (.010, .040, .055), "metal", .003, at=case)
        part.grid([[(x, -1.080 + y * .62 + d, z) for d in (-.014, .014)] for x, z in ((-.548, 1.960), (-.542, 2.134), (-.530, 2.140), (-.110, 2.140), (-.098, 2.134), (-.092, 1.960))], "strap")
    part.grid([[(x, -.40 + d, z) for d in (-.014, .014)] for x, z in ((-.516, 1.960), (-.508, 2.104), (-.495, 2.110), (-.165, 2.110), (-.152, 2.104), (-.144, 1.960))], "strap")
    # Whip aerial with a sand flag.
    part.lathe([(0, .020), (.030, .017), (.050, .008)], "trim", 14, at=Matrix.Translation((-.690, -1.700, 1.868)) @ Matrix.Rotation(-TAU / 4, 4, "Y"))
    whip = [Vector((-.690, -1.700 - .11 * t * t, 1.90 + .95 * t)) for t in [k / 14 for k in range(15)]]
    part.tube(whip, [.0052 - .0030 * k / 14 for k in range(15)], "trim", 6)
    flag = []
    for i in range(9):
        t = i / 8
        top = whip[-1] + Vector((.018 * math.sin(t * 5.5), -.25 * t, -.006 - .050 * t))
        flag.append([top - Vector((0, 0, h * (.150 - .125 * t))) for h in (0, .33, .66, 1)])
    part.grid(flag, "strap")


def prism_mat(part, outline, low_z, high_z, mat):
    n = len(outline)
    part.add([(x, y, z) for z in (low_z, high_z) for x, y in outline],
             [list(range(n))[::-1], list(range(n, 2 * n))] + [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)], mat)


def tail(part, surface):
    surface.rim(part, "rear", REAR_GLASS, .0070, "trim", .001, 2)
    for side in (1, -1):
        # Stacked round lamps in a plate on each corner.
        x = .722 * side
        part.box((x, -1.925, 1.010), (.112, .022, .345), "gloss", .012, steps=3)
        for z, glow in ((1.120, "taillight"), (1.010, "brakelight"), (.900, "yellow")):
            at = Matrix.Translation((x, -1.940, z)) @ FACE_Y.inverted()
            part.lathe([(-.006, .050), (.010, .049), (.014, .044), (.008, .042)], "trim", 28, at=at)
            part.lathe([(.002, .042), (-.006, .030), (-.008, .0005)], "chrome", 28, at=at)
            if glow == "taillight":
                part.tube([(.004, math.cos(TAU * k / 24) * .031, math.sin(TAU * k / 24) * .031) for k in range(24)], .0050, glow, 8, closed=True, at=at)
            for k in range(7):
                a, r = TAU * k / 6, .0 if k == 6 else .017
                part.lathe([(-.004, .0068), (.003, .0050), (.004, .0003)], glow, 10, at=at @ Matrix.Translation((0, math.cos(a) * r, math.sin(a) * r)))
            part.lathe([(.008, .042), (.016, .032), (.020, .014), (.021, .0005)], "lens_red" if glow != "yellow" else "lens", 28, at=at)
        for z in (.86, 1.55):  # Tailgate hinges
            if side > 0:
                part.box((.592, -1.928, z), (.130, .016, .046), "trim", .005)
                part.tube([(.640, -1.940, z - .032), (.640, -1.940, z + .032)], .011, "trim", 12)
        shackle(part, .43 * side, -2.030, .640, -1)
    beam(part, -2.020, .130, .080, .735, .600, .84, -1)
    part.box((-.02, -1.985, .738), (.92, .100, .006), "anodised", .002)
    for k in range(13):
        part.box((-.44 + k * .070, -1.985, .7425), (.040, .008, .004), "metal", .001, turn=(0, 0, 40 if k % 2 else -40))
    part.box((-.500, -1.938, 1.075), (.030, .034, .120), "gloss", .008, steps=3)  # Handle
    # Number plate with its lamp.
    at = Matrix.Translation((-.500, -1.930, .925)) @ Matrix.Rotation(TAU / 4, 4, "X")
    part.box((0, 0, -.004), (.255, .125, .012), "trim", .004, at=at)
    part.decal(at @ Matrix.Translation((0, 0, .0030)), .242, .112, LABELS["plate_tall"])
    part.box((-.500, -1.940, 1.000), (.070, .022, .018), "trim", .004)
    # Spare wheel on a carrier.
    spare = Matrix.Translation((.115, -2.095, 1.060)) @ FACE_Y.inverted()
    tyre(part, spare, 22)
    rim(part, spare)
    part.lathe([(-.160, .055), (-.030, .055)], "trim", 20, at=spare)
    for a, b in (((.56, -1.950, 1.20), (.115, -1.965, 1.060)), ((.56, -1.950, .87), (.115, -1.965, 1.060)), ((-.30, -1.950, .87), (.115, -1.965, 1.060)), ((.56, -1.950, 1.20), (.56, -1.950, .87)), ((.56, -1.950, .87), (-.30, -1.950, .87))):
        part.tube([a, b], .0180, "trim", 12)
    letters(part, "BASTION", .062, "gloss", Matrix.Translation((-.395, -1.926, 1.200)) @ Matrix.Rotation(TAU / 4, 4, "X"), stretch=1.05, depth=.010)


def chassis(part):
    """Frame, shafts and pipes that show below the raised body."""
    for side in (1, -1):
        part.tube([(.40 * side, 1.93, .690), (.40 * side, 1.55, .640), (.40 * side, .80, .530), (.40 * side, -.75, .530), (.40 * side, -1.30, .650), (.40 * side, -1.95, .660)], .048, "dark", 8)
        part.tube([(.40 * side, AXLE, .66), (.56 * side, AXLE, .93)], .030, "dark", 10)
        part.tube([(.40 * side, -AXLE, .66), (.56 * side, -AXLE, .93)], .030, "dark", 10)
    for y in (.70, .10, -.65, -1.82):
        part.box((0, y, .530 if y > -1 else .655), (.80, .07, .07), "dark", .01)
    part.box((.05, .05, .475), (.46, .66, .012), "metal", .004)
    part.box((.05, .10, .530), (.30, .52, .12), "dark", .03)
    part.tube([(.10, .36, .520), (.15, 1.16, .430)], .026, "metal", 14)
    part.tube([(.10, -.16, .520), (.15, -1.16, .430)], .028, "metal", 14)
    part.box((-.05, -1.62, .640), (.66, .40, .17), "dark", .03)
    # Exhaust with a big silencer, leaving ahead of the right rear wheel.
    part.tube(bend([(.30, .60, .52), (.32, -.10, .49), (.34, -.40, .49), (.60, -.56, .490), (.985, -.60, .490)], .09, 6), .034, "metal", 16)
    part.lathe([(-.19, .034), (-.18, .070), (.18, .070), (.19, .034)], "metal", 28, at=Matrix.Translation((.325, -.22, .49)) @ FACE_Y)
    tip = Matrix.Translation((.985, -.60, .490))
    part.lathe([(-.05, .036), (.02, .041), (.03, .040), (.03, .035), (-.02, .033), (-.03, .0005)], "metal", 28, at=tip)
    part.lathe([(-.018, .034), (-.020, .0005)], "dark", 20, at=tip)


# --- Wheels and axles -------------------------------------------------------------

def tyre(part, at, pitches=26):
    """Mud tyre, 0.42 m to the top of its blocks, outer face towards +X."""
    part.lathe([(-.108, .216), (-.132, .240), (-.141, .300), (-.136, .355), (-.120, .388), (-.09, .399), (0, .402), (.09, .399), (.120, .388),
                (.136, .355), (.141, .318), (.1435, .314), (.1435, .308), (.1410, .302), (.1395, .258), (.1420, .254), (.1410, .248), (.132, .240), (.108, .216)], "rubber", 72, at=at)
    for k in range(pitches):
        for x, w, l, skew, shift in ((-.052, .074, .046, 24, 0), (.052, .074, .046, -24, .5), (.0, .046, .030, 0, .25), (.0, .046, .030, 0, .75)):
            a = TAU * (k + shift) / pitches
            block = at @ Matrix.Rotation(a, 4, "X") @ Matrix.Translation((x, 0, .408)) @ Matrix.Rotation(math.radians(skew), 4, "Z")
            part.box((0, 0, 0), (w, l * 26 / pitches, .026), "rubber", at=block, taper=(.88, .84))
        for side in (1, -1):
            a = TAU * (k + (.25 if side > 0 else .75)) / pitches
            wide = (.050 if k % 2 else .040) * 26 / pitches
            block = at @ Matrix.Rotation(a, 4, "X")
            # Shoulder blocks fold over onto the sidewall.
            part.box((.112 * side, 0, .398), (.050, wide, .036), "rubber", at=block @ Matrix.Rotation(0, 4, "Y"), taper=(.86, .84))
            lug = block @ Matrix.Translation((.136 * side, 0, .368 if k % 2 else .374)) @ Matrix.Rotation(math.radians(14 * side), 4, "Y")
            part.box((0, 0, 0), (.018, wide * .86, .056 if k % 2 else .040), "rubber", at=lug, taper=(.7, .9))
    left, low_v, right, high_v = LABELS["tyre"]
    for turn in (0, math.pi):
        steps = 18
        for k in range(steps):
            quad, uv = [], []
            for i, r, x, v in ((0, .262, .1412, low_v), (1, .262, .1412, low_v), (1, .300, .1424, high_v), (0, .300, .1424, high_v)):
                t = (k + i) / steps
                a = turn + math.radians(70) * (t - .5)
                quad.append(at @ Vector((x, -math.sin(a) * r, math.cos(a) * r)))
                uv.append((right + (left - right) * t, v))
            part.add(quad, [(0, 3, 2, 1)], "labels", [(uv[0], uv[3], uv[2], uv[1])])


def rim(part, at):
    """Beadlock wheel: bolted ring, deep dish and six wide spokes."""
    part.lathe([(-.118, .196), (-.120, .220), (-.104, .222), (-.090, .204), (.060, .200), (.090, .206), (.106, .212)], "bronze", 64, at=at)
    part.lathe([(-.118, .196), (-.100, .188), (.060, .186), (.104, .192)], "bronze", 64, at=at)
    part.lathe([(.104, .182), (.108, .190), (.120, .192), (.124, .197), (.124, .219), (.120, .224), (.108, .225)], "metal", 72, at=at)
    part.lathe([(.104, .182), (.106, .194)], "metal", 72, at=at)
    for k in range(18):
        a = TAU * k / 18
        spot = at @ Vector((.124, math.cos(a) * .208, math.sin(a) * .208))
        part.bolt(spot, at.to_3x3() @ Vector((1, 0, 0)), .0068, "anodised")
    for k in range(6):
        turn = at @ Matrix.Rotation(TAU * k / 6, 4, "X")
        rows = []
        for r, x, w, d in ((.040, .052, .036, .036), (.070, .054, .035, .034), (.105, .050, .032, .030), (.140, .046, .034, .028), (.168, .050, .044, .026), (.189, .058, .062, .026)):
            rows.append([turn @ Vector(p) for p in ((x - d, -w, r), (x - .008, -w, r), (x, -w * .80, r), (x, -w * .45, r), (x - .009, -w * .28, r), (x - .009, w * .28, r),
                                                    (x, w * .45, r), (x, w * .80, r), (x - .008, w, r), (x - d, w, r))])
        part.grid(rows, "bronze")
    part.lathe([(.0, .078), (.050, .078), (.056, .072), (.056, .046), (.084, .042), (.090, .036), (.090, .0005)], "bronze", 36, at=at)
    part.lathe([(.088, .030), (.092, .029), (.093, .0005)], "red", 24, at=at)
    for k in range(6):
        nut = at @ Matrix.Rotation(TAU * (k + .5) / 6, 4, "X") @ Matrix.Translation((.054, 0, .060))
        part.lathe([(-.01, .0125), (.004, .0125), (.005, .0095)], "metal", 14, at=nut)
        part.lathe([(.003, .0100), (.022, .0094), (.025, .0065), (.025, .0003)], "anodised", 6, at=nut)
    part.tube([at @ Vector(p) for p in ((.100, .044, .180), (.118, .042, .170))], .004, "trim", 8)


def wheel():
    part = Part("Wheel")
    tyre(part, Matrix())
    rim(part, Matrix())
    return part.build(sharp=30)


def brake():
    part = Part("Brake")
    part.lathe([(-.030, .07), (-.030, .168), (-.002, .168), (-.002, .07)], "metal", 44)
    part.lathe([(-.002, .080), (.026, .080), (.026, .001)], "dark", 24)
    rows = []
    for x, r in ((-.062, .110), (-.062, .182), (.024, .182), (.024, .110)):
        rows.append([(x, math.cos(math.radians(a)) * r, math.sin(math.radians(a)) * r) for a in range(140, 221, 10)])
    part.grid(rows, "red")
    for x in (-.062, .024):
        part.grid([[(x, math.cos(math.radians(a)) * r, math.sin(math.radians(a)) * r) for a in range(140, 221, 10)] for r in (.110, .182)], "red")
    part.lathe([(-.150, .052), (-.110, .075), (-.030, .080)], "dark", 24)
    return part.build()


def axles():
    """Live axles. The game lays each one between its two wheels."""
    made = []
    for name, ahead in (("AxleFront", 1), ("AxleRear", -1)):
        part = Part(name)
        part.lathe([(-.72, .050), (-.60, .050), (-.58, .040), (.58, .040), (.60, .050), (.72, .050)], "dark", 20)
        hump = [(-.150, .042), (-.125, .085), (-.080, .122), (0, .138), (.080, .122), (.125, .085), (.150, .042)]
        part.lathe(hump, "dark", 28, at=Matrix.Translation((.15, 0, 0)))
        cover = Matrix.Translation((.15, .095 * ahead, 0)) @ (FACE_Y if ahead > 0 else FACE_Y.inverted())
        part.lathe([(0, .118), (.012, .116), (.030, .090), (.040, .050), (.042, .0005)], "red", 28, at=cover)
        for k in range(10):
            a = TAU * k / 10
            part.bolt(cover @ Vector((.010, math.cos(a) * .106, math.sin(a) * .106)), (0, ahead, 0), .006)
        for side in (1, -1):
            part.box((.565 * side, 0, .045), (.13, .13, .022), "dark", .006)
            # Trailing arm back to the frame.
            part.tube([(.46 * side, -.03 * ahead, -.02), (.42 * side, -.74 * ahead, .085)], .024, "trim", 12)
        if ahead > 0:
            part.tube([(-.66, .165, -.01), (.66, .165, -.01)], .015, "metal", 12)  # Tie rod
            part.tube([(-.30, .165, .015), (.30, .165, .015)], .024, "yellow", 14)
        made.append(part.build((0, AXLE * ahead, HUB)))
    # Spring and damper of one corner, hanging from its top. Squashed by the game.
    part = Part("Coil")
    tall, turns = .52, 6.5
    part.tube([(math.cos(TAU * turns * k / 150) * .062, math.sin(TAU * turns * k / 150) * .062, -.035 - (tall - .11) * k / 150) for k in range(151)], .0080, "strap", 8)
    part.lathe([(0, .040), (.030, .070), (.040, .070)], "dark", 24, at=Matrix.Rotation(TAU / 4, 4, "Y"))
    part.lathe([(tall - .075, .074), (tall - .062, .074), (tall - .040, .030)], "dark", 24, at=Matrix.Rotation(TAU / 4, 4, "Y"))
    part.tube([(0, 0, -.02), (0, 0, -.26)], .030, "anodised", 18)
    part.tube([(0, 0, -.26), (0, 0, -tall + .02)], .013, "metal", 14)
    part.tube([(-.085, .05, -.06), (-.085, .05, -.27)], .025, "anodised", 16)
    made.append(part.build((.585, AXLE, HUB + tall)))
    return made


# --- Livery -------------------------------------------------------------------
LAYOUT = Layout(.45)
SCALE = LAYOUT.SCALE
side_uv, top_uv, end_uv = LAYOUT.side, LAYOUT.top, LAYOUT.end
DOOR = [
    [(.668, .57), (.668, 1.215), (.655, 1.25)],
    [(-.470, 1.24), (-.470, .985), (-.500, .80), (-.500, .57)],
    [(.850, .60), (.850, 1.19)],
    [(-1.875, .66), (-1.875, 1.80)],
]
BONNET = [(-.642, 1.875), (-.648, .885), (.648, .885), (.642, 1.875)]
TAILGATE = [(-.640, 1.765), (-.655, .760), (.655, .760), (.640, 1.765), (-.640, 1.765)]


def draw_gaps(sheet, ink, grow=1.0):
    for right in (True, False):
        for path in DOOR:
            sheet.line([side_uv(y, z, right) for y, z in path], ink, .0011 * grow)
    sheet.line([top_uv(x, y) for x, y in BONNET], ink, .0011 * grow)
    sheet.line([end_uv(x, z, False) for x, z in TAILGATE], ink, .0007 * grow)


def make_livery():
    gaps = Sheet("gaps", {"black": (0, 0, 0), "soft": (.22, .22, .22), "white": (1, 1, 1)})
    gaps.rect(0, 0, 1, 1, "black")
    draw_gaps(gaps, "soft", 2.2)
    draw_gaps(gaps, "white", .9)
    gaps.render(os.path.join(TEXTURES, "bastion_panels.webp"), 3072, 80, 4)

    sheet = Sheet("livery", {"cream": (.70, .64, .48), "green": (.012, .055, .048), "red": (.50, .030, .012), "orange": (.80, .17, .008),
                             "yellow": (.83, .46, .025), "black": (.012, .012, .013), "white": (.80, .79, .74)})
    shape, text = sheet.shape, sheet.text
    sheet.rect(0, 0, 1, 1, "cream")
    bands = (("red", 0.0), ("orange", .085), ("yellow", .170))
    for right in (True, False):
        def at(y, z):
            return side_uv(y, z, right)

        def q(points):
            return [side_uv(y, z, right) for y, z in points]
        # Dark green below the waist line, and roof pillars in black.
        shape(q([(-2.2, .40), (2.2, .40), (2.2, .770), (-2.2, .770)]), "green")
        shape(q([(-2.2, .770), (2.2, .770), (2.2, .784), (-2.2, .784)]), "white")
        # Three warm stripes run back along the door, then climb over the rear wheel.
        def edge(step):
            """The line this far above the lowest one, all the same distance apart round the bend."""
            bend_y = -.36 + .30 * step
            return [(2.2, .815 + step), (bend_y, .815 + step), (bend_y - 1.45 * (.485 - step), 1.300)]
        for ink, step in bands:
            shape(q(edge(step) + edge(step + .070)[::-1]), ink)
        shape(q([(-1.52, 1.236), (-1.52, 1.90), (1.2, 1.90), (1.2, 1.272), (.70, 1.236)]), "black")
        # Start number on a plain board.
        shape(q([(-.135, .800), (-.135, 1.190), (.405, 1.190), (.405, .800)]), "black")
        shape(q([(-.125, .810), (-.125, 1.120), (.395, 1.120), (.395, .810)]), "white")
        text("27", at(.135, .965), .335 * SCALE, "black", 0)
        text("OPEN COUNTRY TROPHY", at(.135, 1.153), .036 * SCALE, "yellow", 0)
        text("M. ODEL  /  R. FANE", at(.10, 1.205), .034 * SCALE, "green", 0)
        text("KORDELL", at(.10, .685), .092 * SCALE, "cream")
        text("BASTION", at(-1.690, 1.245), .066 * SCALE, "green")
        text("KVISTA", at(.758, .700), .045 * SCALE, "cream", 0)
        if right:  # The other side has the fuel cap there.
            text("BRANN BRAKES", at(-1.690, 1.165), .026 * SCALE, "green", 0)

    def t(points):
        return [top_uv(x, y) for x, y in points]
    # Matt black middle on the bonnet, against glare, edged with the stripes. White roof.
    shape(t([(-.50, .80), (-.44, 2.2), (.44, 2.2), (.50, .80)]), "black")
    for side in (1, -1):
        for k, ink in enumerate(("red", "orange", "yellow")):
            a = .030 * k
            shape(t([((.508 + a) * side, .80), ((.448 + a) * side, 2.2), ((.472 + a) * side, 2.2), ((.532 + a) * side, .80)]), ink)
    text("27", top_uv(0, 1.10), .22 * SCALE, "white", 0, turn=math.pi / 2)
    shape(t([(-1, -2.2), (1, -2.2), (1, .46), (-1, .46)]), "white")
    for front in (True, False):
        def e(points):
            return [end_uv(x, z, front) for x, z in points]
        shape(e([(-1, .40), (1, .40), (1, 2.0), (-1, 2.0)]), "cream")
        shape(e([(-1, .40), (1, .40), (1, .770), (-1, .770)]), "green")
        shape(e([(-1, .770), (1, .770), (1, .784), (-1, .784)]), "white")
        if front:
            shape(e([(-.46, 1.05), (.46, 1.05), (.46, 2.0), (-.46, 2.0)]), "black")
        else:
            shape(e([(-1, 1.25), (1, 1.25), (1, 2.0), (-1, 2.0)]), "black")
    draw_gaps(sheet, "black", .8)
    sheet.render(os.path.join(TEXTURES, "bastion_livery.webp"), 3072)
    labels("bastion_labels.webp", wheel="KORDELL", badge="KORDELL  BASTION  V8", club="OPEN COUNTRY TROPHY", tyre=("KVISTA", "MUD CLAW M7", "33x11.0 R17  LT"),
           plate="KBN 027", plate_tall=("KBN", "027"), gauges=True)


def make_model(draft):
    done, whole = make_shell()
    surface = Surface(whole)
    thick, glass = split_shell(done, front=.98, rear=-9, panes=rear_pane)
    pane = Surface(glass.data)
    body = finish("Body", thick, sharp=35)
    details = Part("Details")
    nose(details, surface)
    bonnet(details, surface)
    flares(details, surface)
    for side in (1, -1):
        flank(details, surface, side)
    # Small things that lie on the skin are left out of the shadow, where they only flicker.
    bulky = Part("Bulky")
    flares(bulky, surface)
    nose(bulky, surface)
    for part in (details, bulky):
        for side in (1, -1):
            door_mirror(part, side)
        snorkel(part)
        roof(part)
        tail(part, surface)
        chassis(part)
    details, bulky = details.build(), bulky.build()
    moving = controls() + wipers(pane, (("WiperLeft", -.60, .52), ("WiperRight", .02, .50)), .735, .60)
    inside = cockpit()
    fixed = [body, details, inside]
    for obj in (body, details):
        LAYOUT.map(obj)
    crew = driver(DRIVER) + [codriver(-DRIVER, lambda part, at, w, h: part.decal(at, w, h, LABELS["notes"]))]
    for obj in crew:
        obj.data.transform(Matrix.Translation((0, 0, LIFT)))
    limbs = [hand("HandLeft", False), hand("HandRight", True), sleeve("ArmLeft", .31, .275, .0), sleeve("ArmRight", .31, .275, 2.0)]
    corner = [wheel(), brake()]
    under = axles()
    rays = 5 if draft else 36
    bake_occlusion(fixed + moving, fixed, rays=rays)
    bake_occlusion(crew, fixed + crew, rays=5 if draft else 20)
    for limb in limbs:
        bake_occlusion([limb], [limb], rays=5 if draft else 20, reach=.05, ground=False)
    bake_occlusion(corner, corner, rays=rays, reach=.12)
    bake_occlusion(under, under + [body], rays=rays, reach=.5)
    mark_edges(glass, cuts=1, step=.025)
    export(os.path.join(ROOT, "assets", "models", "bastion.glb"),
           fixed + [glass, shadow([body, bulky], 16000, .015)] + moving + crew + limbs + corner + under)


def main():
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if "model" not in wanted:
        make_livery()
    if "pictures" not in wanted:
        make_model("draft" in wanted)
    print("DONE")


if __name__ == "__main__":
    main()
