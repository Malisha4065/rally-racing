"""Builds the Norrvik Skarn: body, wheels, cockpit and livery.

Run: flatpak run org.blender.Blender -b --factory-startup -P blender/make_skarn.py
Writes assets/models/skarn.glb and assets/textures/skarn_livery.webp.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from carkit import TAU, Part, bake_occlusion, evaluated_mesh, export, finish, mark_edges, material  # noqa: E402
from drawing import Sheet  # noqa: E402
from crew import codriver, driver, hand, sleeve  # noqa: E402
from make_car_textures import LABELS  # noqa: E402
from skarn_cockpit import DRIVER, cockpit, display, levers, steering_wheel  # noqa: E402

ROOT = os.path.dirname(HERE)
AXLE = 1.28
HUB = 0.325

# --- Body shell ---------------------------------------------------------------
# Half cross-sections from nose to tail. Points run from the centre of the
# floor, round the side, to the centre of the bonnet or roof: (x, z) or
# (x, z, shift in y).
STATIONS = [
    (2.055, [(0, .25), (.50, .25), (.655, .30), (.695, .42), (.705, .56), (.69, .695), (.60, .752), (.31, .776), (0, .783)]),
    (1.965, [(0, .20), (.64, .20), (.80, .26), (.825, .42), (.845, .59), (.825, .74), (.70, .812), (.36, .840), (0, .848)]),
    (1.66, [(0, .17), (.69, .17), (.845, .24), (.855, .44), (.880, .69), (.855, .845), (.72, .888), (.37, .900), (0, .905)]),
    (1.28, [(0, .17), (.70, .17), (.850, .24), (.855, .45), (.885, .735), (.86, .895), (.725, .930), (.38, .944), (0, .949)]),
    (0.90, [(0, .17), (.70, .17), (.850, .24), (.845, .45), (.885, .755), (.85, .915, -.05), (.71, .965, -.08), (.38, .990, -.02), (0, 1.0)]),
    (0.20, [(0, .17), (.70, .17), (.850, .24), (.838, .45), (.885, .770), (.84, .945), (.605, 1.318, -.07), (.33, 1.372, -.01), (0, 1.385)]),
    (-0.42, [(0, .17), (.70, .17), (.850, .24), (.838, .45), (.885, .780), (.84, .960), (.605, 1.345), (.33, 1.392), (0, 1.403)]),
    (-1.08, [(0, .17), (.70, .17), (.850, .24), (.855, .45), (.890, .790), (.84, .985), (.59, 1.322), (.32, 1.368), (0, 1.380)]),
    (-1.62, [(0, .18), (.70, .18), (.845, .25), (.865, .46), (.890, .800), (.82, 1.005), (.565, 1.268), (.31, 1.312), (0, 1.322)]),
    (-1.93, [(0, .21), (.68, .21), (.82, .28), (.845, .48), (.870, .790), (.80, .965), (.65, 1.022), (.34, 1.040), (0, 1.045)]),
    (-2.03, [(0, .27), (.62, .27), (.76, .32), (.79, .48), (.815, .750), (.765, .900), (.61, .948), (.32, .962), (0, .966)]),
]
WINDOWS = [  # (stations, points, inset)
    ([(4, 5)], [6, 7], 0.035),  # Windscreen
    ([(4, 5), (5, 6)], [5], 0.036),  # Front side window
    ([(6, 7), (7, 8)], [5], 0.036),  # Rear side window
    ([(8, 9)], [6, 7], 0.035),  # Rear screen
]


SKIN = ("paint", "gloss", "glass", "dark", "interior")
LAMP = [(.375, .646), (.715, .672), (.770, .748), (.352, .716)]
TAIL = [(.40, .742), (.785, .752), (.772, .860), (.43, .838)]
UPPER_GRILLE = [(-.330, .652), (.330, .652), (.338, .708), (-.338, .708)]
INTAKE = [(-.555, .285), (.555, .285), (.455, .590), (-.455, .590)]
DUCT = [(.655, .325), (.765, .375), (.760, .585), (.690, .565)]
EXIT = [(-.50, .262), (.50, .262), (.45, .385), (-.45, .385)]
ARCH = .388  # Radius of the wheel openings.
VENT = [(.17, 1.29), (.46, 1.205), (.44, 1.385), (.17, 1.485)]


def prism(part, outline, near, far, up=False):
    """Pushes an outline (x, z) along Y, or (x, y) along Z."""
    n = len(outline)
    place = (lambda a, b, d: (a, b, d)) if up else (lambda a, b, d: (a, d, b))
    part.add([place(a, b, d) for d in (near, far) for a, b in outline],
             [list(range(n)), list(range(n, 2 * n))] + [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)], "dark")


def blend(start, end, value):
    t = max(0, min(1, (value - start) / (end - start)))
    return t * t * (3 - 2 * t)


def make_shell():
    bm = bmesh.new()
    crease = bm.edges.layers.float.new("crease_edge")
    corner = bm.verts.layers.float.new("crease_vert")
    grid = {}
    for s, (y, points) in enumerate(STATIONS):
        for i, p in enumerate(points):
            shift = p[2] if len(p) > 2 else 0
            for side in (1, -1):
                if i in (0, 8) and side < 0:
                    grid[s, i, side] = grid[s, i, 1]
                else:
                    grid[s, i, side] = bm.verts.new((p[0] * side, y + shift, p[1]))
    panels = {}
    for s in range(len(STATIONS) - 1):
        for i in range(8):
            for side in (1, -1):
                panels[s, i, side] = bm.faces.new([grid[s, i, side], grid[s + 1, i, side],
                                                   grid[s + 1, i + 1, side], grid[s, i + 1, side]])
    for s in (0, len(STATIONS) - 1):
        bm.faces.new([grid[s, 1, -1], grid[s, 0, 1], grid[s, 1, 1], grid[s, 2, 1], grid[s, 2, -1]])
        for i in range(2, 6):
            bm.faces.new([grid[s, i, -1], grid[s, i, 1], grid[s, i + 1, 1], grid[s, i + 1, -1]])
        bm.faces.new([grid[s, 6, -1], grid[s, 6, 1], grid[s, 7, 1], grid[s, 8, 1], grid[s, 7, -1]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for face in bm.faces:
        face.material_index = 0

    def add_crease(faces, value):
        chosen = set(faces)
        for face in faces:
            for edge in face.edges:
                if any(other not in chosen for other in edge.link_faces):
                    edge[crease] = max(edge[crease], value)

    for spans, rows, inset in WINDOWS:
        both = len(rows) == 2
        for sides in ([(1, -1)] if both else [(1,), (-1,)]):
            faces = [panels[a, i, side] for a, _ in spans for i in rows for side in sides]
            rim = bmesh.ops.inset_region(bm, faces=faces, thickness=inset, use_even_offset=True)["faces"]
            add_crease(faces + rim, 0.95)
            add_crease(faces, 1.0)
            # Pin the corners too, or smoothing turns each window into an oval.
            for face in faces + rim:
                for v in face.verts:
                    v[corner] = max(v[corner], .55)
            for face in rim:
                face.material_index = 1
            for face in faces:
                face.material_index = 2
    # Crisp shoulder and sill lines.
    for s in range(len(STATIONS) - 1):
        for side in (1, -1):
            for i, value in ((5, 0.60), (4, 0.62), (2, 0.60), (6, 0.25)):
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

    # Swell the sides over the wheels, so that the arches grow out of the body.
    swollen = evaluated_mesh(shell)
    bpy.data.objects.remove(shell)
    for v in swollen.vertices:
        x = abs(v.co.x)
        for y in (AXLE, -AXLE):
            r = math.hypot(v.co.y - y, v.co.z - HUB - .035)
            pull = blend(.70, .47, r) * blend(.58, .80, x)
            if pull > 0 and x < .945:
                v.co.x += math.copysign((.945 - x) * pull, v.co.x)
    shell = bpy.data.objects.new("shell", swollen)
    bpy.context.scene.collection.objects.link(shell)

    cutter = Part("cutter")
    for y in (AXLE, -AXLE):
        for side in (1, -1):
            cutter.lathe([(.50 * side, 0.001), (.50 * side, ARCH), (1.1 * side, ARCH), (1.1 * side, 0.001)], "dark",
                         sides=56, at=Matrix.Translation((0, y, HUB + .035)))
    # Real openings for lamps, grilles and vents.
    for outline, near, far in ((UPPER_GRILLE, 1.93, 2.5), (INTAKE, 1.88, 2.5), (EXIT, -2.5, -1.88)):
        prism(cutter, outline, near, far)
    for flip in (list, mirrored):
        prism(cutter, flip(LAMP), 1.840, 2.5)
        prism(cutter, flip(DUCT), 1.78, 2.5)
        prism(cutter, flip(TAIL), -2.5, -1.915)
        prism(cutter, flip(VENT), .885, 1.4, up=True)
    whole = evaluated_mesh(shell)
    cutter = cutter.build()
    # Give the cutter the shell's slots, so cut faces come out as "dark".
    cutter.data.materials.clear()
    for name in SKIN:
        cutter.data.materials.append(material(name))
    cutter.data.polygons.foreach_set("material_index", [3] * len(cutter.data.polygons))
    cut = shell.modifiers.new("arches", "BOOLEAN")
    cut.operation, cut.object, cut.solver = "DIFFERENCE", cutter, "EXACT"
    done = evaluated_mesh(shell)
    bpy.data.objects.remove(cutter)
    bpy.data.objects.remove(shell)
    return done, whole


def split_shell(done):
    """Separates the glass and gives the rest an inner skin for the cabin."""
    glass = Part("Glass")
    opaque = bmesh.new()
    opaque.from_mesh(done)
    opaque.faces.ensure_lookup_table()
    panes = [f for f in opaque.faces if f.material_index == 2]
    ids, verts, faces = {}, [], []
    for f in panes:
        for v in f.verts:
            if v not in ids:
                ids[v] = len(verts)
                verts.append(v.co - v.normal * 0.006)
        faces.append([ids[v] for v in f.verts])
    glass.add(verts, faces, "glass")
    glass = glass.build(sharp=60, fix_normals=False)
    bmesh.ops.delete(opaque, geom=panes, context="FACES")
    mesh = bpy.data.meshes.new("Body")
    opaque.to_mesh(mesh)
    opaque.free()
    for name in SKIN:
        mesh.materials.append(material(name))
    body = bpy.data.objects.new("body", mesh)
    bpy.context.scene.collection.objects.link(body)
    count = len(mesh.polygons)
    skin = body.modifiers.new("skin", "SOLIDIFY")
    skin.thickness, skin.offset, skin.thickness_clamp = 0.014, -1, 1.0
    thick = evaluated_mesh(body)
    bpy.data.objects.remove(body)
    bm = bmesh.new()
    bm.from_mesh(thick)
    bm.faces.ensure_lookup_table()
    hidden = []
    for i, face in enumerate(bm.faces):
        if count <= i < count * 2:
            face.material_index = 4
            y = face.calc_center_median().y
            if y > 1.0 or y < -1.95:
                hidden.append(face)
        elif i >= count * 2:
            face.material_index = 1
    bmesh.ops.delete(bm, geom=hidden, context="FACES")
    bm.to_mesh(thick)
    bm.free()
    thick.name = "Body"
    return thick, glass


class Surface:
    """Lets details follow the body by casting rays onto it."""

    def __init__(self, mesh):
        self.tree = BVHTree.FromPolygons([v.co for v in mesh.vertices], [p.vertices[:] for p in mesh.polygons])

    def hit(self, start, direction):
        return self.tree.ray_cast(Vector(start), Vector(direction).normalized(), 8)

    def rim(self, part, view, corners, radius, mat, lift=0.0, n=10):
        """A bead that follows the outline of an opening."""
        path = []
        for (a, b), (c, d) in zip(corners, corners[1:] + corners[:1]):
            for k in range(n):
                t = k / n
                u, v = a + (c - a) * t, b + (d - b) * t
                start, direction = {"front": ((u, 5, v), (0, -1, 0)), "rear": ((u, -5, v), (0, 1, 0)), "top": ((u, v, 5), (0, 0, -1)),
                                    "right": ((5, u, v), (-1, 0, 0)), "left": ((-5, u, v), (1, 0, 0))}[view]
                where, normal, _, _ = self.hit(start, direction)
                if where is not None:
                    path.append(where + normal * lift)
        part.tube(path, radius, mat, 8, closed=True)

    def patch(self, part, view, corners, mat, lift=0.006, n=12, m=6, uv=False):
        """Lays a four-cornered panel on the body, seen from front, rear, top or side."""
        place = {
            "front": (lambda a, b: (a, 5, b), (0, -1, 0)), "rear": (lambda a, b: (a, -5, b), (0, 1, 0)),
            "top": (lambda a, b: (a, b, 5), (0, 0, -1)),
            "right": (lambda a, b: (5, a, b), (-1, 0, 0)), "left": (lambda a, b: (-5, a, b), (1, 0, 0))}[view]
        p = [Vector(c) for c in corners]
        rows, back = [], Vector(place[1])
        for j in range(m + 1):
            row = []
            for i in range(n + 1):
                u, v = i / n, j / m
                q = (p[0] * (1 - u) + p[1] * u) * (1 - v) + (p[3] * (1 - u) + p[2] * u) * v
                where, normal, _, _ = self.hit(place[0](q.x, q.y), place[1])
                if where is None:
                    where, normal, _, _ = self.tree.find_nearest(Vector(place[0](q.x, q.y)) + back * 3)
                row.append(where + normal * lift)
            rows.append(row)
        part.grid(rows, mat, uv)
        edge = rows[0] + [r[-1] for r in rows[1:]] + rows[-1][-2::-1] + [r[0] for r in rows[-2:0:-1]]
        edge.append(edge[0])
        part.grid([edge, [q + back * (lift + 0.012) for q in edge]], mat)


def mirrored(corners):
    return [(-x, y) for x, y in corners]


def lamps(part, surface, side):
    flip = list if side > 0 else mirrored
    lamp, tail = flip(LAMP), flip(TAIL)
    # Two projectors in a black housing, a light bar under them, and a clear cover.
    for x, z, r in ((.435, .683, .026), (.530, .691, .026), (.620, .699, .025), (.700, .709, .021)):
        y = surface.hit((x * side, 5, z), (0, -1, 0))[0].y - .050
        at = Matrix.Translation((x * side, y, z)) @ Matrix.Rotation(TAU / 4, 4, "Z")
        part.lathe([(-.03, r * 1.22), (.018, r * 1.20), (.022, r * 1.12), (.010, r * 1.02)], "chrome", 28, at=at)
        part.lathe([(-.02, r), (.002, r), (.004, r * .90), (-.004, r * .78)], "gloss", 28, at=at)
        part.lathe([(-.010, r * .80), (.004, r * .74), (.014, r * .52), (.018, .0005)], "headlight", 24, at=at)
    bar = []
    for k in range(17):
        t = k / 16
        x = .388 + .335 * t
        where, normal, _, _ = surface.hit((x * side, 5, .659 + .026 * t), (0, -1, 0))
        bar.append(where - Vector((0, .016, 0)))
    bar += [p + Vector((.004 * side, -.004, .024 * (k + 1))) for k, p in enumerate([bar[-1]] * 3)]
    part.tube(bar, .0058, "daylight", 8)
    surface.patch(part, "front", lamp, "lens", -.002, 18, 8)
    surface.rim(part, "front", lamp, .0042, "trim", -.001)
    # Tail lamps: a glowing outline round a block of brake diodes.
    inset = [(.428, .760), (.765, .769), (.755, .844), (.448, .823)]
    path = []
    for (a, b), (c, d) in zip(inset, inset[1:] + inset[:1]):
        for k in range(6):
            t = k / 6
            path.append(Vector(((a + (c - a) * t) * side, 0, b + (d - b) * t)))
    for p in path:
        where = surface.hit((p.x, -5, p.z), (0, 1, 0))[0]
        p.y = where.y + .022
    part.tube(path, .0062, "taillight", 8, closed=True)
    for row in range(3):
        for k in range(10):
            x, z = (.468 + k * .0285) * side, .778 + row * .0185 + k * .001
            y = surface.hit((x, -5, z), (0, 1, 0))[0].y + .030
            part.lathe([(-.006, .0098), (.002, .0094), (.006, .0060), (.007, .0003)], "brakelight", 10,
                       at=Matrix.Translation((x, y, z)) @ Matrix.Rotation(-TAU / 4, 4, "Z"))
    surface.patch(part, "rear", tail, "lens_red", -.002, 14, 7)
    surface.rim(part, "rear", tail, .0042, "trim", -.001)


def mirror(part, side):
    """Door mirror: a rounded shell on a carbon arm, glass towards the driver."""
    rows, count = [], 28
    for y, scale in ((1.062, .10), (1.058, .42), (1.044, .72), (1.018, .92), (.985, 1.0), (.945, 1.0), (.925, .975), (.918, .93)):
        row = []
        for k in range(count + 1):
            a = TAU * k / count
            u, v = math.cos(a), math.sin(a)
            u, v = math.copysign(abs(u) ** .45, u), math.copysign(abs(v) ** .45, v)
            row.append(((.938 + u * .094 * scale - (y - .92) * .12) * side, y, .578 + .012 * u + v * .056 * scale))
        rows.append(row)
    rows = [[Vector((p[0], p[1] - .0, p[2] + .395)) for p in row] for row in rows]
    part.grid(rows, "carbon")
    glass = [[Vector(((.938 + u * .086) * side, .9195, .973 + .012 * u + v * .048)) for u in (-1, -.5, 0, .5, 1)] for v in (-1, 0, 1)]
    part.grid(glass, "chrome")
    part.tube([p + Vector((0, -.0005, 0)) for p in rows[-1][:-1]], .004, "trim", 8, closed=True)
    part.grid([[(.80 * side, y, z) for y, z in ((1.03, .925), (.985, .938), (.945, .925), (.985, .915))] * 1,
               [(.875 * side, y, z) for y, z in ((1.015, .940), (.98, .952), (.95, .940), (.98, .930))]], "carbon")


def exterior(part, surface):
    # Nose: meshes deep inside the openings, with a badge bar across the top one.
    surface.patch(part, "front", UPPER_GRILLE, "mesh", -.028, 20, 3)
    surface.rim(part, "front", UPPER_GRILLE, .0055, "trim")
    surface.patch(part, "front", [(-.332, .674), (.332, .674), (.335, .686), (-.335, .686)], "gloss", -.006, 20, 2)
    surface.patch(part, "front", INTAKE, "mesh", -.045, 24, 8)
    surface.rim(part, "front", INTAKE, .0075, "trim")
    for z, w in ((.385, .515), (.485, .482)):
        surface.patch(part, "front", [(-w, z), (w, z), (w - .003, z + .015), (-w + .003, z + .015)], "gloss", -.010, 24, 2)
    for x in (-.18, .18):
        part.box((x, 1.965, .435), (.012, .08, .29), "trim", .003)
    where = surface.hit((0, 5, .748), (0, -1, 0))[0]
    badge = Matrix.Translation(where + Vector((0, .003, 0))) @ Matrix.Rotation(-TAU / 4 * .55, 4, "X") @ Matrix.Rotation(math.pi, 4, "Z")
    part.lathe([(-.004, .034), (.004, .034), (.007, .029), (.006, .026)], "chrome", 28, at=badge @ Matrix.Rotation(-TAU / 4, 4, "Y"))
    part.lathe([(.002, .027), (.0055, .024), (.006, .0005)], "gloss", 28, at=badge @ Matrix.Rotation(-TAU / 4, 4, "Y"))
    part.box((0, 0, .0065), (.008, .038, .003), "chrome", .001, turn=(0, 0, 32), at=badge)
    for side in (1, -1):
        flip = list if side > 0 else mirrored
        view = "right" if side > 0 else "left"
        lamps(part, surface, side)
        mirror(part, side)
        surface.patch(part, "front", flip(DUCT), "mesh", -.040, 6, 6)
        surface.rim(part, "front", flip(DUCT), .006, "trim")
        # Dive planes on the bumper corners.
        for z, length in ((.43, .20), (.56, .15)):
            rows = []
            for k in range(9):
                t = k / 8
                y = 1.80 + length * t
                hit = surface.hit((5 * side, y, z + .05 * (1 - t)), (-side, 0, 0))[0]
                x = hit.x if hit else .7 * side
                reach = .055 * math.sin(math.pi * min(1, .15 + t * .85)) ** .6
                rows.append([(x - .01 * side, y, z + .05 * (1 - t)), (x + reach * side, y, z + .05 * (1 - t) + .006)])
            part.grid(rows, "carbon")
        # Bonnet vents with louvres.
        vent = flip(VENT)
        surface.patch(part, "top", vent, "mesh", -.036, 8, 6)
        surface.rim(part, "top", vent, .0045, "trim")
        for k in range(4):
            y = 1.262 + k * .050
            a, b = Vector((.172 * side, y + .030, 0)), Vector((.452 * side, y - .045, 0))
            blade = []
            for t in [i / 8 for i in range(9)]:
                p = a.lerp(b, t)
                z = surface.hit((p.x, p.y, 5), (0, 0, -1))[0].z
                blade.append([(p.x, p.y + .018, z - .020), (p.x, p.y + .002, z - .002), (p.x, p.y - .012, z + .002)])
            part.grid(blade, "gloss")
        for y in (1.62, 1.0):  # Bonnet pins with their plates
            spot, normal, _, _ = surface.hit((.60 * side, y, 5), (0, 0, -1))
            turn = Vector((1, 0, 0)).rotation_difference(normal).to_matrix().to_4x4()
            part.lathe([(0, .026), (.002, .025), (.0025, .012)], "anodised", 24, at=Matrix.Translation(spot) @ turn)
            part.lathe([(.002, .009), (.017, .009), (.020, .006), (.020, .0005)], "metal", 14, at=Matrix.Translation(spot) @ turn)
            part.tube([spot + normal * .010 + Vector((dx, dy, 0)) for dx, dy in ((-.024, .004), (.024, -.004))], .0022, "metal", 6)
        # Door handle in its scoop.
        surface.patch(part, view, [(-.32, .825), (-.17, .825), (-.17, .872), (-.32, .872)], "dark", .0015, 8, 4)
        surface.rim(part, view, [(-.32, .825), (-.17, .825), (-.17, .872), (-.32, .872)], .003, "trim", 0, 6)
        surface.patch(part, view, [(-.31, .843), (-.18, .843), (-.18, .865), (-.31, .865)], "gloss", .015, 8, 2)
    # Rolled lip and liner inside each arch, and rivets along the edge.
    for y in (AXLE, -AXLE):
        for side in (1, -1):
            def rim_x(a, r):
                hit = surface.hit((5 * side, y + math.cos(a) * r, HUB + .035 + math.sin(a) * r), (-side, 0, 0))[0]
                return abs(hit.x) if hit and abs(hit.x) > .6 else .90
            rows = []
            angles = [math.radians(-16 + 212 * k / 56) for k in range(57)]
            for r, out in ((ARCH + .008, .001), (ARCH + .006, .007), (ARCH, .009), (ARCH - .006, .006), (ARCH - .008, -.02), (ARCH - .007, -.13)):
                rows.append([((rim_x(a, ARCH + .010) + out) * side, y + math.cos(a) * r, HUB + .035 + math.sin(a) * r) for a in angles])
            part.grid(rows, "trim")
            for k in range(9):
                a = math.radians(6 + 168 * k / 8)
                where, normal, _, _ = surface.hit((5 * side, y + math.cos(a) * (ARCH + .034), HUB + .035 + math.sin(a) * (ARCH + .034)), (-side, 0, 0))
                if where:
                    part.bolt(where, normal, .0050, "anodised")
    # Splitter, skirts, diffuser.
    outline = [(-.80, 1.72), (-.835, 1.86), (-.80, 1.95), (-.70, 2.045), (-.52, 2.098), (-.27, 2.125), (0, 2.132), (.27, 2.125), (.52, 2.098), (.70, 2.045),
               (.80, 1.95), (.835, 1.86), (.80, 1.72)]
    n = len(outline)
    part.add([(x, y, z) for z in (.165, .183) for x, y in outline],
             [list(range(n))[::-1], list(range(n, 2 * n))] + [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)], "carbon")
    part.tube([(x, y, .174) for x, y in outline[1:-1]], .0105, "trim", 8)
    for side in (1, -1):
        part.tube([(.50 * side, 2.075, .185), (.47 * side, 2.0, .30)], .005, "metal", 8)
        part.add([(x * side, y, z) for x in (.826, .836) for y, z in ((1.74, .18), (1.93, .18), (1.86, .275), (1.74, .295))],
                 [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "carbon")
        part.box((.862 * side, 0, .205), (.075, 1.60, .080), "trim", .020, steps=3)
        part.box((.885 * side, 0, .172), (.055, 1.56, .012), "carbon", .003)
        for y in (-.60, -.20, .20, .60):
            part.bolt((.9005 * side, y, .212), (side, 0, 0), .006)
        # Mud flaps hang from a clamp bar.
        for x, y, w, h in ((.79, -1.755, .29, .30), (.80, .755, .25, .22)):
            part.box((x * side, y, .40 - h / 2), (w * .82, .006, h), "rubber", .002)
            part.box((x * side, y - .006, .392), (w * .82, .008, .020), "metal", .002)
    surface.patch(part, "rear", EXIT, "mesh", -.030, 20, 4)
    surface.rim(part, "rear", EXIT, .007, "trim")
    part.box((0, -1.945, .232), (1.20, .22, .016), "carbon", .004, turn=(-14, 0, 0))
    for x in (-.50, -.30, -.10, .10, .50):
        part.box((x, -1.965, .225), (.008, .22, .095), "carbon", .002)
    for r, mat in ((.050, "metal"), (.043, "dark")):
        part.lathe([(-.11, r), (.09, r), (.095, r - .003)], mat, 28, at=Matrix.Translation((.30, -2.005, .325)) @ Matrix.Rotation(-TAU / 4, 4, "Z"))
    # Number plate with its lamp, boot catches, tow straps.
    plate = surface.hit((0, -5, .62), (0, 1, 0))
    at = Matrix.Translation(plate[0] + plate[1] * .010) @ Matrix.Rotation(TAU / 4 - .06, 4, "X")
    part.box((0, 0, -.004), (.36, .092, .010), "trim", .003, at=at)
    part.decal(at @ Matrix.Translation((0, 0, .0022)), .345, .078, LABELS["plate"])
    for x in (-.45, .45):
        where, normal, _, _ = surface.hit((x, -5, .915), (0, 1, 0))
        part.box(where + normal * .004, (.030, .012, .050), "anodised", .003)
    for y, x, s in ((2.045, .33, 1), (-2.035, -.42, -1)):
        loop = [(x + dx, y + dy * s, .30 + dz) for dx, dy, dz in ((-.018, -.06, 0), (-.018, .03, .004), (-.010, .052, .006), (.010, .052, .006), (.018, .03, .004), (.018, -.06, 0))]
        part.grid([[Vector(p) + Vector((0, 0, h)) for h in (-.012, 0, .012)] for p in loop], "strap")
    # Roof scoop, its dark mouth, and the aerials.
    rows = []
    for y, w, h in ((.135, .150, .060), (.10, .168, .074), (.03, .176, .080), (-.10, .172, .074), (-.24, .150, .050), (-.34, .110, .016)):
        row = []
        for k in range(17):
            a = math.pi * k / 16
            u, v = math.cos(a), math.sin(a)
            u = math.copysign(abs(u) ** .45, u)
            row.append((u * w, y, 1.382 + (v ** .45) * h))
        rows.append(row)
    part.grid(rows, "paint")
    part.grid([rows[0], [(p[0] * .90, .125, 1.382 + (p[2] - 1.382) * .84) for p in rows[0]], [(p[0] * .86, .04, 1.382 + (p[2] - 1.382) * .80) for p in rows[0]]], "gloss")
    part.box((0, .050, 1.412), (.27, .004, .062), "mesh", at=None)
    part.box((0, .085, 1.412), (.008, .07, .055), "gloss", .002)
    part.lathe([(0, .018), (.010, .016), (.016, .006)], "trim", 16, at=Matrix.Translation((.18, -.95, 1.375)) @ Matrix.Rotation(-TAU / 4, 4, "Y"))
    part.tube([(.18, -.95, 1.38), (.19, -1.12, 1.70)], [.0045, .0015], "trim", 6)
    part.lathe([(0, .030), (.010, .029), (.017, .020), (.018, .0005)], "gloss", 24, at=Matrix.Translation((-.16, -.62, 1.392)) @ Matrix.Rotation(-TAU / 4, 4, "Y"))
    # Rear wing: main plane, flap, shaped end plates and swan-neck struts.
    for y0, z0, chord, thick, pitch in ((-1.84, 1.400, .32, .034, 8), (-2.035, 1.462, .13, .018, 28)):
        rows = []
        for x in [-.735 + 1.47 * k / 16 for k in range(17)]:
            row = []
            for k in range(25):
                a = TAU * k / 24
                c, t = math.cos(a) * .5, math.sin(a) * .5 * (1 + .55 * math.cos(a))
                q = Matrix.Rotation(math.radians(-pitch), 3, "X") @ Vector((0, c * chord, t * thick))
                row.append((x, y0 + q.y, z0 + q.z - .012 * (x / .735) ** 2))
            rows.append(row)
        part.grid(rows, "paint" if chord > .2 else "carbon")
    plate = [(-1.655, 1.375), (-1.70, 1.325), (-1.90, 1.268), (-2.085, 1.262), (-2.115, 1.30), (-2.115, 1.500), (-2.085, 1.525), (-1.96, 1.520), (-1.72, 1.445)]
    for side in (1, -1):
        n = len(plate)
        part.add([(x * side, y, z) for x in (.735, .748) for y, z in plate],
                 [list(range(n)), list(range(n, 2 * n))[::-1]] + [[i, n + i, n + (i + 1) % n, (i + 1) % n] for i in range(n)], "paint")
        for y, z in ((-1.78, 1.392), (-1.90, 1.410), (-2.035, 1.455)):
            part.bolt((.7485 * side, y, z), (side, 0, 0), .006)
        rows = []
        for y, z, w in ((-1.52, 1.300, .10), (-1.62, 1.335, .075), (-1.72, 1.365, .065), (-1.80, 1.392, .070)):
            rows.append([(.34 * side - .006, y - w / 2, z), (.34 * side - .006, y + w / 2, z), (.34 * side + .006, y + w / 2, z), (.34 * side + .006, y - w / 2, z), (.34 * side - .006, y - w / 2, z)])
        part.grid(rows, "carbon")


def wheel():
    """Origin at the hub, outer face towards +X."""
    part = Part("Wheel")
    part.lathe([(-.085, .192), (-.101, .215), (-.106, .262), (-.098, .298), (-.082, .312), (-.03, .315), (.03, .315),
                (.082, .312), (.098, .298), (.1045, .275), (.1065, .274), (.1065, .270), (.106, .262), (.1035, .235), (.1050, .232), (.1045, .228),
                (.101, .215), (.094, .205), (.085, .192)], "rubber", 64)
    for k in range(34):
        a = TAU * k / 34
        for x, width, skew, shift in ((-.077, .040, 0, 0), (-.026, .042, 16, .5), (.026, .042, -16, 0), (.077, .040, 0, .5)):
            b = a + shift * TAU / 34
            at = Matrix.Rotation(b, 4, "X") @ Matrix.Translation((x, 0, .318)) @ Matrix.Rotation(math.radians(skew), 4, "Z")
            part.box((0, 0, 0), (width, .036, .018), "rubber", at=at, taper=(.9, .86))
        # Shoulder lugs.
        at = Matrix.Rotation(a, 4, "X") @ Matrix.Translation((.0965, 0, .300))
        part.box((0, 0, 0), (.012, .022, .026), "rubber", at=at @ Matrix.Rotation(math.radians(-24), 4, "Y"), taper=(.8, .8))
    # Maker's name twice round the sidewall.
    left, low, right, high = LABELS["tyre"]
    for turn in (0, math.pi):
        steps = 18
        for k in range(steps):
            quad, uv = [], []
            for i, r, x, v in ((0, .237, .1062, low), (1, .237, .1062, low), (1, .270, .1078, high), (0, .270, .1078, high)):
                t = (k + i) / steps
                a = turn + math.radians(62) * (t - .5)
                quad.append((x, -math.sin(a) * r, math.cos(a) * r))
                uv.append((right + (left - right) * t, v))
            part.add(quad, [(0, 3, 2, 1)], "labels", [(uv[0], uv[3], uv[2], uv[1])])
    # Rim: rolled lip, stepped barrel, eight ribbed spokes, hub with nuts.
    part.lathe([(-.09, .175), (-.092, .196), (-.075, .199), (-.06, .184), (.050, .180), (.068, .194), (.084, .199), (.093, .198), (.096, .194),
                (.093, .189), (.082, .186), (.070, .178), (.050, .170), (-.08, .168), (-.09, .175)], "rim", 64)
    for k in range(8):
        at = Matrix.Rotation(TAU * k / 8, 4, "X")
        rows = []
        for r, x, w, d in ((.030, .034, .024, .034), (.055, .036, .024, .032), (.085, .042, .0215, .030), (.120, .052, .0195, .027), (.150, .062, .0205, .025),
                           (.168, .070, .027, .024), (.180, .074, .036, .022)):
            rows.append([at @ Vector(p) for p in ((x - d, -w, r), (x - .007, -w, r), (x, -w * .78, r), (x, -w * .42, r), (x - .007, -w * .24, r), (x - .007, w * .24, r),
                                                  (x, w * .42, r), (x, w * .78, r), (x - .007, w, r), (x - d, w, r))])
        part.grid(rows, "rim")
    part.lathe([(.0, .058), (.034, .058), (.038, .054), (.038, .030), (.050, .027), (.054, .022), (.054, .012), (.048, .010), (.048, .0005)], "rim", 32)
    for k in range(5):
        at = Matrix.Rotation(TAU * k / 5, 4, "X") @ Matrix.Translation((.036, 0, .043))
        part.lathe([(-.01, .0125), (.003, .0125), (.004, .0095)], "metal", 16, at=at)
        part.lathe([(.002, .0092), (.016, .0088), (.018, .0065), (.012, .0055), (.012, .0003)], "anodised", 6, at=at)
    part.tube([(.066, .030, .172), (.086, .029, .168)], .0035, "trim", 8)
    return part.build(sharp=30)


def brake():
    part = Part("Brake")
    part.lathe([(-.03, .06), (-.03, .150), (-.008, .150), (-.008, .06)], "metal", 40)
    part.lathe([(-.008, .07), (.02, .07), (.02, .001)], "dark", 24)
    rows = []
    for x, inner, outer in ((-.055, .10, .150), (-.055, .095, .164), (.016, .095, .164), (.016, .10, .150)):
        rows.append([(x, math.cos(math.radians(a)) * r, math.sin(math.radians(a)) * r)
                     for a in range(145, 216, 10) for r in (outer,)])
    part.grid(rows, "red")
    for x in (-.055, .016):
        part.grid([[(x, math.cos(math.radians(a)) * r, math.sin(math.radians(a)) * r) for a in range(145, 216, 10)]
                   for r in (.10, .164)], "red")
    part.box((-.08, 0, 0), (.09, .10, .20), "dark", .02)
    return part.build()


def wipers(surface_glass):
    made = []
    for name, x, length in (("WiperLeft", -.50, .50), ("WiperRight", .02, .46)):
        base, normal, _, _ = surface_glass.hit((x, .74, 5), (0, 0, -1))
        _, normal, _, _ = surface_glass.hit((x + length * .5, .70, 5), (0, 0, -1))
        up = Vector((0, -1, 0))
        up = (up - normal * up.dot(normal)).normalized()
        along = up.cross(normal).normalized()
        part = Part(name)
        # Local X points left across the screen, Y up it, Z away from it.
        part.lathe([(-.03, .001), (-.03, .016), (.004, .016), (.01, .001)], "trim", 14,
                   at=Matrix.Translation((0, 0, .02)) @ Matrix.Rotation(-TAU / 4, 4, "Y"))
        part.tube([(0, 0, .024), (-length * .5, 0, .034), (-length * .62, 0, .022)], [.009, .006, .005], "trim", 8)
        part.box((-length * .62, 0, .016), (length * .95, .012, .010), "trim", .003)
        part.box((-length * .62, 0, .008), (length * .95, .004, .012), "rubber")
        made.append(part.build(base, (along, up, normal)))
    return made


# --- Livery -------------------------------------------------------------------
# One square picture. SCALE is picture widths per metre.
SCALE = 0.19


def side_uv(y, z, right):
    return (.42 + (y if right else -y) * SCALE, (.44 if right else .72) + z * SCALE)


def top_uv(x, y):
    return (.42 + y * SCALE, .23 - x * SCALE)


def end_uv(x, z, front):
    return (.905 + (-x if front else x) * SCALE * .5, (.84 if front else .64) + z * SCALE * .5)


def map_paint(obj):
    mesh = obj.data
    layer = mesh.uv_layers.get("UVMap") or mesh.uv_layers.new(name="UVMap")
    paint = [i for i, m in enumerate(mesh.materials) if m.name == "paint"]
    for polygon in mesh.polygons:
        if polygon.material_index not in paint:
            continue
        n = polygon.normal
        for loop in polygon.loop_indices:
            p = mesh.vertices[mesh.loops[loop].vertex_index].co
            if n.z > .62:
                uv = top_uv(p.x, p.y)
            elif abs(n.y) > .72:
                uv = end_uv(p.x, p.z, n.y > 0)
            else:
                uv = side_uv(p.y, p.z, p.x > 0)
            layer.data[loop].uv = uv


DOOR_AND_WING = [
    [(.66, .24), (.68, .50), (.70, .88)],
    [(.66, .24), (-.40, .24), (-.44, .50), (-.44, .93)],
    [(-1.80, .62), (-1.84, .96)],
    [(-1.80, .62), (-1.72, .26)],
    [(-1.40 + math.cos(TAU * k / 24) * .065, .80 + math.sin(TAU * k / 24) * .065) for k in range(25)],
]
BONNET = [(-.70, .92), (-.68, 1.60), (-.60, 1.93), (.60, 1.93), (.68, 1.60), (.70, .92)]
HATCH = [(-.62, .97), (-.60, .53), (.60, .53), (.62, .97)]


def draw_gaps(sheet, ink, grow=1.0):
    for right in (True, False):
        for path in DOOR_AND_WING:
            sheet.line([side_uv(y, z, right) for y, z in path], ink, .0011 * grow)
    sheet.line([top_uv(x, y) for x, y in BONNET], ink, .0011 * grow)
    sheet.line([end_uv(x, z, False) for x, z in HATCH], ink, .0007 * grow)


def make_livery():
    """Draws the paint scheme, and a second picture with the gaps between panels."""
    textures = os.path.join(ROOT, "assets", "textures")
    gaps = Sheet("gaps", {"black": (0, 0, 0), "soft": (.22, .22, .22), "white": (1, 1, 1)})
    gaps.rect(0, 0, 1, 1, "black")
    draw_gaps(gaps, "soft", 2.2)
    draw_gaps(gaps, "white", .9)
    gaps.render(os.path.join(textures, "skarn_panels.webp"), 3072, 80, 4)

    sheet = Sheet("livery", {"white": (.74, .75, .74), "blue": (.008, .030, .105), "orange": (.86, .15, .008), "black": (.010, .010, .012),
                             "red": (.55, .02, .015), "yellow": (.80, .50, .02)})
    shape, text = sheet.shape, sheet.text
    shape([(0, 0), (1, 0), (1, 1), (0, 1)], "blue")
    for right in (True, False):
        def at(y, z):
            return side_uv(y, z, right)

        def q(points):
            return [side_uv(y, z, right) for y, z in points]

        def slash(front, width, ink):
            """A band that leans back as it climbs from the sill to the belt line."""
            shape(q([(front, 0), (front - .74, 1.02), (front - .74 - width, 1.02), (front - width, 0)]), ink)
        # Three slashes over the rear wheel, wide to narrow.
        slash(-.42, .30, "white")
        slash(-.77, .11, "orange")
        slash(-.93, .035, "white")
        # A blade along the sill that thins out towards the nose.
        shape(q([(-.52, .235), (-.62, .345), (2.2, .250), (2.2, .235)]), "orange")
        shape(q([(-2.2, 0), (2.2, 0), (2.2, .235), (-2.2, .235)]), "black")
        # Roof pillars in black, so that the windows read as one shape.
        shape(q([(-1.56, 1.06), (-1.42, 1.5), (1.2, 1.5), (1.2, .99), (.86, .955), (-.42, .975), (-1.2, 1.01)]), "black")
        # Start number in a plain white panel.
        shape(q([(-.10, .43), (-.10, .80), (.40, .80), (.40, .43)]), "white")
        shape(q([(-.10, .80), (-.10, .855), (.40, .855), (.40, .80)]), "orange")
        text("40", at(.15, .605), .30 * SCALE, "black", 0)
        text("NORTHERN GRAVEL CUP", at(.15, .826), .033 * SCALE, "white", 0)
        text("NORRVIK", at(.535, .845), .046 * SCALE, "white")
        text("SKARN", at(-1.815, .905), .058 * SCALE, "white")
        text("A. TORSVIK  /  J. HALLAM", at(.15, .895), .032 * SCALE, "white", 0)
        text("KVISTA", at(.15, .365), .050 * SCALE, "white")
        for y, z, ink in ((.545, .44, "red"), (.545, .51, "yellow")):
            shape(q([(y - .022, z - .022), (y + .022, z - .022), (y + .022, z + .022), (y - .022, z + .022)]), ink)
            text("E" if ink == "red" else "!", at(y, z), .034 * SCALE, "white" if ink == "red" else "black", 0)
        for z, words in ((.73, "TORVA TOOLS"), (.685, "VINTERLYS"), (.64, "BRANN BRAKES")):
            text(words, at(.545, z), .022 * SCALE, "white", 0)

    def t(points):
        return [top_uv(x, y) for x, y in points]
    # Bonnet: a white blade beside an orange one, off centre. The roof is black.
    shape(t([(-.50, .85), (-.24, 2.2), (-.02, 2.2), (-.14, .85)]), "white")
    shape(t([(-.10, .85), (.01, 2.2), (.055, 2.2), (-.02, .85)]), "orange")
    shape(t([(-1, -1.66), (1, -1.66), (1, .42), (-1, .42)]), "black")
    text("NORRVIK", top_uv(.31, 1.50), .105 * SCALE, "white", turn=math.pi / 2)
    text("40", top_uv(0, -.62), .34 * SCALE, "white", 0, turn=math.pi / 2 * 3)
    for front in (True, False):
        def e(points):
            return [end_uv(x, z, front) for x, z in points]
        shape(e([(-1, 0), (1, 0), (1, 1.6), (-1, 1.6)]), "blue")
        half = SCALE * .5
        shape(e([(-1, 0), (1, 0), (1, .235), (-1, .235)]), "black")
        shape(e([(-1, .235), (1, .235), (1, .250), (-1, .250)]), "orange")
        if front:
            shape(e([(-.24, .712), (-.02, .712), (-.02, 1.6), (-.24, 1.6)]), "white")
            shape(e([(.01, .712), (.055, .712), (.055, 1.6), (.01, 1.6)]), "orange")
        else:
            text("SKARN", end_uv(0, .845, False), .105 * half, "white")
            text("NORRVIK MOTORSPORT", end_uv(0, .475, False), .042 * half, "white", 0)
    draw_gaps(sheet, "black", .8)
    sheet.render(os.path.join(textures, "skarn_livery.webp"), 3072)


def shadow(objects, triangles=9000):
    """A light stand-in that only casts the car's shadow. Sits just under the real skin."""
    bm = bmesh.new()
    for obj in objects:
        bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0005)
    mesh = bpy.data.meshes.new("Shadow")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.clear()
    mesh.materials.append(material("dark"))
    mesh.polygons.foreach_set("material_index", [0] * len(mesh.polygons))
    obj = bpy.data.objects.new("Shadow", mesh)
    bpy.context.scene.collection.objects.link(obj)
    fewer = obj.modifiers.new("fewer", "DECIMATE")
    fewer.ratio = triangles / sum(len(p.vertices) - 2 for p in mesh.polygons)
    done = evaluated_mesh(obj)
    bpy.data.objects.remove(obj)
    for v in done.vertices:
        v.co -= v.normal * .008
    return finish("Shadow", done)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if "--no-livery" not in sys.argv:
        make_livery()
    done, whole = make_shell()
    surface = Surface(whole)
    thick, glass = split_shell(done)
    pane = Surface(glass.data)
    body = finish("Body", thick, sharp=35)
    details = Part("Details")
    exterior(details, surface)
    details = details.build()
    moving = steering_wheel() + [display()] + levers() + wipers(pane)
    inside = cockpit(surface)
    fixed = [body, details, inside]
    for obj in (body, details):
        map_paint(obj)
    crew = driver(DRIVER) + [codriver(-DRIVER, lambda part, at, w, h: part.decal(at, w, h, LABELS["notes"]))]
    bake_occlusion(fixed + moving, fixed)
    bake_occlusion(crew, fixed + crew, rays=20)
    limbs = [hand("HandLeft", False), hand("HandRight", True), sleeve("ArmLeft", .31, .275, .0), sleeve("ArmRight", .31, .275, 2.0)]
    for limb in limbs:
        bake_occlusion([limb], [limb], rays=20, reach=.05, ground=False)
    corner = [wheel(), brake()]
    bake_occlusion(corner, corner, reach=.12)
    mark_edges(glass, cuts=1)
    export(os.path.join(ROOT, "assets", "models", "skarn.glb"), fixed + [glass, shadow([body, details])] + moving + crew + limbs + corner)
    print("DONE")


main()
