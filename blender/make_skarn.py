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
    (2.03, [(0, .25), (.48, .25), (.62, .30), (.66, .41), (.67, .55), (.64, .645), (.52, .685), (.28, .70), (0, .705)]),
    (1.93, [(0, .20), (.62, .20), (.78, .26), (.815, .42), (.82, .57), (.79, .69), (.64, .752), (.34, .778), (0, .785)]),
    (1.64, [(0, .17), (.68, .17), (.83, .24), (.865, .44), (.87, .66), (.825, .795), (.68, .85), (.36, .88), (0, .888)]),
    (1.28, [(0, .17), (.70, .17), (.84, .24), (.875, .45), (.88, .71), (.835, .855), (.70, .905), (.37, .935), (0, .943)]),
    (0.90, [(0, .17), (.70, .17), (.84, .24), (.87, .45), (.88, .72), (.84, .89, -.05), (.71, .955, -.10), (.38, .985, -.03), (0, .995)]),
    (0.06, [(0, .17), (.70, .17), (.84, .24), (.865, .45), (.875, .73), (.84, .925), (.60, 1.325, -.06), (.33, 1.372, -.01), (0, 1.384)]),
    (-0.42, [(0, .17), (.70, .17), (.84, .24), (.865, .45), (.875, .73), (.84, .94), (.605, 1.345), (.33, 1.395), (0, 1.407)]),
    (-1.08, [(0, .17), (.70, .17), (.84, .24), (.875, .45), (.885, .74), (.84, .965), (.59, 1.33), (.32, 1.378), (0, 1.39)]),
    (-1.60, [(0, .18), (.70, .18), (.84, .25), (.875, .46), (.885, .75), (.815, .985), (.55, 1.285), (.30, 1.328), (0, 1.338)]),
    (-1.90, [(0, .21), (.68, .21), (.81, .28), (.85, .48), (.86, .74), (.79, .94), (.63, 1.0), (.33, 1.02), (0, 1.025)]),
    (-2.02, [(0, .27), (.60, .27), (.74, .32), (.79, .48), (.80, .70), (.745, .875), (.59, .925), (.31, .94), (0, .945)]),
]
WINDOWS = [  # (stations, points, inset)
    ([(4, 5)], [6, 7], 0.035),  # Windscreen
    ([(4, 5), (5, 6)], [5], 0.036),  # Front side window
    ([(6, 7), (7, 8)], [5], 0.036),  # Rear side window
    ([(8, 9)], [6, 7], 0.035),  # Rear screen
]


def make_shell():
    bm = bmesh.new()
    crease = bm.edges.layers.float.new("crease_edge")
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
            add_crease(faces + rim, 0.75)
            add_crease(faces, 0.9)
            for face in rim:
                face.material_index = 1
            for face in faces:
                face.material_index = 2
    # Crisp shoulder and sill lines.
    for s in range(len(STATIONS) - 1):
        for side in (1, -1):
            for i, value in ((5, 0.35), (2, 0.4)):
                edge = bm.edges.get((grid[s, i, side], grid[s + 1, i, side]))
                if edge:
                    edge[crease] = max(edge[crease], value)

    mesh = bpy.data.meshes.new("shell")
    bm.to_mesh(mesh)
    bm.free()
    for name in ("paint", "trim", "glass", "dark", "interior"):
        mesh.materials.append(material(name))
    shell = bpy.data.objects.new("shell", mesh)
    bpy.context.scene.collection.objects.link(shell)
    smooth = shell.modifiers.new("smooth", "SUBSURF")
    smooth.levels = smooth.render_levels = 2

    cutter = Part("cutter")
    for y in (AXLE, -AXLE):
        for side in (1, -1):
            cutter.lathe([(.50 * side, 0.001), (.50 * side, .405), (1.1 * side, .405), (1.1 * side, 0.001)], "dark",
                         sides=56, at=Matrix.Translation((0, y, HUB + .035)))
    cutter = cutter.build()
    # Give the cutter the shell's slots, so cut faces come out as "dark".
    cutter.data.materials.clear()
    for name in ("paint", "trim", "glass", "dark", "interior"):
        cutter.data.materials.append(material(name))
    cutter.data.polygons.foreach_set("material_index", [3] * len(cutter.data.polygons))
    cut = shell.modifiers.new("arches", "BOOLEAN")
    cut.operation, cut.object, cut.solver = "DIFFERENCE", cutter, "EXACT"
    done = evaluated_mesh(shell)
    bpy.data.objects.remove(cutter)
    bpy.data.objects.remove(shell)
    return done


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
    for name in ("paint", "trim", "glass", "dark", "interior"):
        mesh.materials.append(material(name))
    body = bpy.data.objects.new("body", mesh)
    bpy.context.scene.collection.objects.link(body)
    count = len(mesh.polygons)
    skin = body.modifiers.new("skin", "SOLIDIFY")
    skin.thickness, skin.offset = 0.03, -1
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


def exterior(part, surface):
    # Nose: slim upper grille, big lower intake, side ducts.
    surface.patch(part, "front", [(-.33, .585), (.33, .585), (.36, .665), (-.36, .665)], "dark", .004, 20, 4)
    surface.patch(part, "front", [(-.47, .29), (.47, .29), (.52, .50), (-.52, .50)], "dark", .004, 24, 8)
    for z in (.34, .39, .44):
        surface.patch(part, "front", [(-.48, z), (.48, z), (.48, z + .012), (-.48, z + .012)], "trim", .014, 24, 1)
    for z in (.612, .638):
        surface.patch(part, "front", [(-.33, z), (.33, z), (.33, z + .008), (-.33, z + .008)], "metal", .012, 20, 1)
    lamp = [(.40, .575), (.70, .60), (.735, .705), (.37, .675)]
    for side in (1, -1):
        flip = (lambda c: c) if side > 0 else mirrored
        surface.patch(part, "front", flip(lamp), "lamp", .006, 14, 6)
        for a, b in ((.43, .505), (.525, .60), (.62, .69)):
            surface.patch(part, "front", flip([(a, .618 + (a - .4) * .05), (b, .618 + (b - .4) * .05),
                                                 (b, .662 + (b - .4) * .06), (a, .655 + (a - .4) * .06)]),
                          "headlight", .013, 5, 3)
        surface.patch(part, "front", flip([(.42, .592), (.70, .609), (.705, .618), (.42, .601)]), "daylight", .012, 12, 1)
        surface.patch(part, "front", flip([(.58, .30), (.72, .33), (.74, .47), (.58, .47)]), "dark", .005, 6, 6)
        surface.patch(part, "rear", flip([(.42, .70), (.74, .70), (.735, .845), (.45, .815)]), "lamp", .006, 12, 5)
        surface.patch(part, "rear", flip([(.45, .79), (.72, .80), (.715, .825), (.46, .81)]), "taillight", .013, 10, 1)
        surface.patch(part, "rear", flip([(.50, .725), (.70, .725), (.70, .765), (.50, .765)]), "brakelight", .013, 8, 2)
        # Bonnet and arch vents.
        surface.patch(part, "top", flip([(.18, 1.30), (.46, 1.22), (.44, 1.38), (.18, 1.48)]), "dark", .004, 8, 6)
        for k in range(3):
            y = 1.29 + k * .055
            surface.patch(part, "top", flip([(.19, y + .02), (.45, y - .05), (.45, y - .03), (.19, y + .04)]), "trim", .016, 8, 1)
        x = .935 * side
        part.box((x, .56, .985), (.17, .10, .125), "paint", .035, steps=4)
        part.box((x, .512, .985), (.14, .008, .095), "chrome", .003)
        part.tube([(.80 * side, .60, .93), (.90 * side, .57, .96)], .018, "trim")
        view = "right" if side > 0 else "left"
        surface.patch(part, view, [(-.30, .80), (-.18, .80), (-.18, .825), (-.30, .825)], "trim", .016, 6, 2)
        for k in range(2):  # Bonnet pins
            y = 1.62 if k == 0 else 1.0
            spot, normal, _, _ = surface.hit((.60 * side, y, 5), (0, 0, -1))
            part.tube([spot, spot + normal * .016], .016, "metal")
    # Wide arches.
    for y in (AXLE, -AXLE):
        for side in (1, -1):
            rows = []
            for r, x in ((.505, .845), (.495, .895), (.47, .928), (.425, .935), (.408, .925), (.405, .78)):
                row = []
                for k in range(41):
                    a = math.radians(-14 + 208 * k / 40)
                    row.append((x * side, y + math.cos(a) * r, HUB + .035 + math.sin(a) * r * (1.0 if math.sin(a) < 0 else .985)))
                rows.append(row)
            part.grid(rows, ["paint"] * 120 + ["trim"] * 80)
    # Splitter, skirts, diffuser.
    outline = [(-.80, 1.72), (-.82, 1.90), (-.66, 2.06), (-.30, 2.115), (.30, 2.115), (.66, 2.06), (.82, 1.90), (.80, 1.72)]
    n = len(outline)
    part.add([(x, y, z) for z in (.165, .19) for x, y in outline],
             [list(range(n))[::-1], list(range(n, 2 * n))] + [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)], "carbon")
    for side in (1, -1):
        part.box((.86 * side, 0, .20), (.09, 1.62, .07), "trim", .015)
        part.box((.80 * side, -1.75, .34), (.008, .30, .30), "rubber")  # Mud flaps
        part.box((.80 * side, .77, .22), (.10, .012, .24), "rubber")
    part.box((0, -1.93, .27), (1.16, .20, .035), "carbon", .008, turn=(-14, 0, 0))
    for x in (-.42, -.21, .21, .42):
        part.box((x, -1.95, .235), (.012, .20, .10), "carbon")
    for r, mat in ((.045, "metal"), (.036, "dark")):
        part.lathe([(-.09, r), (.09, r)], mat, 20, at=Matrix.Translation((.30, -2.02, .335)) @ Matrix.Rotation(TAU / 4, 4, "Z"))
    surface.patch(part, "rear", [(-.26, .52), (.26, .52), (.26, .64), (-.26, .64)], "dark", .003, 10, 4)
    for y, x in ((2.09, .33), (-2.04, -.42)):  # Tow eyes
        part.tube([(x + math.cos(TAU * k / 14) * .032, y, .30 + math.sin(TAU * k / 14) * .032) for k in range(14)],
                  .008, "red", 8, closed=True)
    # Roof scoop and aerial.
    part.box((0, -.10, 1.435), (.34, .42, .085), "paint", .03, taper=(.82, .72), steps=4)
    part.box((0, .108, 1.432), (.27, .012, .045), "dark", .004, turn=(18, 0, 0))
    part.tube([(.18, -.95, 1.38), (.19, -1.12, 1.68)], [.006, .002], "trim", 6)
    # Rear wing: main plane, flap, end plates and struts.
    for y0, z0, chord, thick, pitch in ((-1.84, 1.385, .30, .032, 9), (-2.02, 1.44, .12, .018, 26)):
        rows = []
        for x in [-.72 + 1.44 * k / 16 for k in range(17)]:
            row = []
            for k in range(17):
                a = TAU * k / 16
                c, t = math.cos(a) * .5, math.sin(a) * .5 * (1 + .55 * math.cos(a))
                q = Matrix.Rotation(math.radians(-pitch), 3, "X") @ Vector((0, c * chord, t * thick))
                row.append((x, y0 + q.y, z0 + q.z))
            rows.append(row)
        part.grid(rows, "paint" if chord > .2 else "carbon")
    for side in (1, -1):
        part.box((.725 * side, -1.89, 1.395), (.014, .42, .17), "paint", .005)
        part.box((.36 * side, -1.70, 1.31), (.016, .24, .17), "carbon", .004, turn=(-24, 0, 0))


def wheel():
    """Origin at the hub, outer face towards +X."""
    part = Part("Wheel")
    part.lathe([(-.085, .192), (-.101, .215), (-.106, .262), (-.098, .298), (-.082, .312), (-.03, .315), (.03, .315),
                (.082, .312), (.098, .298), (.106, .262), (.101, .215), (.085, .192)], "rubber", 56)
    for k in range(34):
        a = TAU * k / 34
        for x, width, skew, shift in ((-.077, .040, 0, 0), (-.026, .042, 16, .5), (.026, .042, -16, 0), (.077, .040, 0, .5)):
            b = a + shift * TAU / 34
            at = Matrix.Rotation(b, 4, "X") @ Matrix.Translation((x, 0, .318)) @ Matrix.Rotation(math.radians(skew), 4, "Z")
            part.box((0, 0, 0), (width, .036, .018), "rubber", at=at, taper=(.9, .86))
    part.lathe([(-.09, .175), (-.092, .196), (-.075, .199), (-.06, .184), (.055, .180), (.072, .199), (.090, .197),
                (.088, .180), (.062, .170), (-.08, .168), (-.09, .175)], "rim", 56)
    for k in range(8):
        at = Matrix.Rotation(TAU * k / 8, 4, "X")
        rows = []
        for r, x, w, d in ((.035, .040, .034, .03), (.075, .046, .026, .028), (.125, .058, .019, .024), (.176, .070, .026, .022)):
            rows.append([at @ Vector(p) for p in ((x - d, -w, r), (x - .004, -w, r), (x, -w * .6, r), (x, w * .6, r),
                                                  (x - .004, w, r), (x - d, w, r))])
        part.grid(rows, "rim")
    part.lathe([(.0, .052), (.044, .052), (.048, .046), (.048, .024), (.056, .020), (.058, 0.001)], "rim", 24)
    for k in range(5):
        at = Matrix.Rotation(TAU * k / 5, 4, "X") @ Matrix.Translation((.05, 0, .036))
        part.lathe([(-.01, .008), (.008, .008), (.009, .001)], "metal", 8, at=at)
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


def make_livery():
    """Draws the paint scheme as flat shapes and photographs it."""
    scene = bpy.data.scenes.new("livery")
    colors = {"white": (.80, .81, .80), "navy": (.012, .03, .075), "orange": (.86, .17, .012), "teal": (.0, .23, .25),
              "black": (.012, .012, .014), "line": (.06, .065, .07)}
    inks = {}
    for name, rgb in colors.items():
        ink = bpy.data.materials.new("ink_" + name)
        if hasattr(ink, "use_nodes"):
            ink.use_nodes = True
        tree = ink.node_tree
        tree.nodes.clear()
        emit, out = tree.nodes.new("ShaderNodeEmission"), tree.nodes.new("ShaderNodeOutputMaterial")
        emit.inputs[0].default_value = (*rgb, 1)
        tree.links.new(emit.outputs[0], out.inputs[0])
        inks[name] = ink
    height = [0.0]

    def shape(points, ink):
        height[0] += .0005
        mesh = bpy.data.meshes.new("shape")
        mesh.from_pydata([(u, v, height[0]) for u, v in points], [], [list(range(len(points)))])
        mesh.materials.append(inks[ink])
        scene.collection.objects.link(bpy.data.objects.new("shape", mesh))

    def line(points, ink="line", width=.0011):
        for a, b in zip(points, points[1:]):
            a, b = Vector(a), Vector(b)
            side = (b - a).orthogonal().normalized() * width / 2
            grow = (b - a).normalized() * width / 2
            shape([a - side - grow, b - side + grow, b + side + grow, a + side - grow], ink)

    def text(words, at, size, ink, shear=.18, align="CENTER", turn=0.0, stretch=1.0):
        height[0] += .0005
        curve = bpy.data.curves.new("text", "FONT")
        curve.body, curve.size, curve.align_x, curve.align_y, curve.shear = words, size, align, "CENTER", shear
        curve.offset = size * .018
        curve.materials.append(inks[ink])
        obj = bpy.data.objects.new("text", curve)
        obj.location = (*at, height[0])
        obj.rotation_euler.z = turn
        obj.scale.x = stretch
        scene.collection.objects.link(obj)

    shape([(0, 0), (1, 0), (1, 1), (0, 1)], "white")
    for right in (True, False):
        def q(points):
            return [side_uv(y, z, right) for y, z in points]
        shape(q([(-2.2, 0), (-2.2, 1.5), (-1.02, 1.5), (-.62, .93), (-.98, .60), (-.55, 0)]), "navy")
        shape(q([(-.55, 0), (-.98, .60), (-.62, .93), (-1.02, 1.5), (-.86, 1.5), (-.47, .93), (-.83, .60), (-.40, 0)]), "orange")
        shape(q([(-.33, 0), (-.76, .60), (-.40, .93), (-.79, 1.5), (-.73, 1.5), (-.34, .93), (-.70, .60), (-.27, 0)]), "teal")
        shape(q([(-.27, 0), (-.40, .20), (2.2, .20), (2.2, 0)]), "navy")
        shape(q([(-.40, .20), (-.425, .235), (2.2, .235), (2.2, .20)]), "orange")
        # Door plate with the start number.
        shape(q([(-.16, .40), (-.16, .80), (.40, .80), (.40, .40)]), "black")
        shape(q([(-.15, .41), (-.15, .74), (.39, .74), (.39, .41)]), "white")
        text("40", side_uv(.12, .565, right), .30 * SCALE, "black", 0)
        text("NORTHERN GRAVEL CUP", side_uv(.12, .77, right), .037 * SCALE, "white", 0)
        text("NORRVIK", side_uv(.70, .80, right), .085 * SCALE, "navy")
        text("SKARN", side_uv(-1.62, .885, right), .105 * SCALE, "white")
        text("KVISTA TYRES", side_uv(.12, .315, right), .062 * SCALE, "navy")
        # Panel gaps.
        line(q([(.66, .24), (.68, .50), (.70, .88)]))
        line(q([(.66, .24), (-.40, .24), (-.44, .50), (-.44, .93)]))
        line(q([(.74, .885), (1.95, .72)]))
        line(q([(-1.80, .62), (-1.84, .96)]))
        circle = [(-1.40 + math.cos(TAU * k / 24) * .065, .80 + math.sin(TAU * k / 24) * .065) for k in range(25)]
        line(q(circle))
    def t(points):
        return [top_uv(x, y) for x, y in points]
    shape(t([(-1, -2.2), (1, -2.2), (1, -1.02), (.0, -.62), (-1, -1.02)]), "navy")
    shape(t([(-1, -1.02), (0, -.62), (1, -1.02), (1, -.88), (0, -.47), (-1, -.88)]), "orange")
    shape(t([(-.62, .90), (-.30, 2.2), (.30, 2.2), (.62, .90)]), "navy")
    shape(t([(-.62, .90), (-.30, 2.2), (-.36, 2.2), (-.70, .90)]), "orange")
    shape(t([(.62, .90), (.30, 2.2), (.36, 2.2), (.70, .90)]), "orange")
    text("NORRVIK", top_uv(0, 1.66), .15 * SCALE, "white", turn=math.pi / 2)
    text("40", top_uv(0, -.42), .30 * SCALE, "black", 0, turn=math.pi / 2 * 3)
    line(t([(-.70, .92), (-.68, 1.60), (-.60, 1.93), (.60, 1.93), (.68, 1.60), (.70, .92)]))
    for front in (True, False):
        def e(points):
            return [end_uv(x, z, front) for x, z in points]
        shape(e([(-1, 0), (1, 0), (1, 1.6), (-1, 1.6)]), "white" if front else "navy")
        if front:
            shape(e([(-.30, 0), (.30, 0), (.30, 1.6), (-.30, 1.6)]), "navy")
            shape(e([(-1, 0), (1, 0), (1, .27), (-1, .27)]), "navy")
        else:
            text("SKARN", end_uv(0, .83, False), .12 * SCALE * .5, "white")
            text("FJELLUM OIL", end_uv(0, .435, False), .075 * SCALE * .5, "white")
            line(e([(-.62, .95), (-.60, .50), (.60, .50), (.62, .95)]), width=.0007)

    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.type, camera.data.ortho_scale = "ORTHO", 1.0
    camera.location = (.5, .5, 5)
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.render.engine = "CYCLES"
    scene.cycles.samples, scene.cycles.use_denoising, scene.cycles.max_bounces = 6, False, 0
    scene.render.threads_mode, scene.render.threads = "FIXED", 6
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x = scene.render.resolution_y = 3072
    scene.render.image_settings.file_format = "WEBP"
    scene.render.image_settings.quality = 90
    scene.render.image_settings.color_mode = "RGB"
    scene.render.filepath = os.path.join(ROOT, "assets", "textures", "skarn_livery.webp")
    bpy.ops.render.render(write_still=True, scene=scene.name)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if "--no-livery" not in sys.argv:
        make_livery()
    done = make_shell()
    surface = Surface(done)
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
    limbs = [hand("HandLeft", False), hand("HandRight", True), sleeve("UpperArm", .31, .058, .046, .0), sleeve("ForeArm", .275, .045, .031, 2.0)]
    for limb in limbs:
        bake_occlusion([limb], [limb], rays=20, reach=.05, ground=False)
    corner = [wheel(), brake()]
    bake_occlusion(corner, corner, reach=.12)
    mark_edges(glass)
    export(os.path.join(ROOT, "assets", "models", "skarn.glb"), fixed + [glass] + moving + crew + limbs + corner)
    print("DONE")


main()
