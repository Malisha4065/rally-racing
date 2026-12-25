"""Small modelling toolkit shared by the car scripts.

Cars are modelled in metres with +Y forward, +X right, +Z up and the ground at
Z = 0, which the glTF export turns into Godot's axes.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

TAU = math.tau
MATERIALS = {}


def material(name):
    if name not in MATERIALS:
        MATERIALS[name] = bpy.data.materials.new(name)
    return MATERIALS[name]


class Part:
    """Collects shapes, then becomes one object."""

    def __init__(self, name):
        self.name = name
        self.verts, self.faces, self.mats, self.uvs = [], [], [], []

    def add(self, verts, faces, mat, uvs=None, at=None):
        first = len(self.verts)
        matrix = at or Matrix()
        self.verts += [tuple(matrix @ Vector(v)) for v in verts]
        for i, face in enumerate(faces):
            self.faces.append([first + v for v in face])
            self.mats.append(mat if isinstance(mat, str) else mat[i])
            self.uvs.append(uvs[i] if uvs else None)

    def add_bmesh(self, bm, mat, at=None):
        bm.verts.index_update()
        self.add([v.co[:] for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces], mat, at=at)
        bm.free()

    def box(self, centre, size, mat, bevel=0.0, turn=(0, 0, 0), taper=None, at=None, steps=2):
        """taper = (scale x, scale y) of the top face."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1)
        for v in bm.verts:
            if taper and v.co.z > 0:
                v.co.x *= taper[0]
                v.co.y *= taper[1]
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        if bevel:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=steps, affect="EDGES", profile=0.6)
        rotation = Matrix.Translation(centre)
        for axis, angle in zip("XYZ", turn):
            rotation = rotation @ Matrix.Rotation(math.radians(angle), 4, axis)
        self.add_bmesh(bm, mat, (at or Matrix()) @ rotation)

    def tube(self, points, radius, mat, sides=10, closed=False, at=None, caps=True):
        points = [Vector(p) for p in points]
        count = len(points)
        verts, faces = [], []
        frame = None
        for i, p in enumerate(points):
            if closed:
                along = points[(i + 1) % count] - points[i - 1]
            else:
                along = points[min(i + 1, count - 1)] - points[max(i - 1, 0)]
            along.normalize()
            if frame is None:
                frame = along.orthogonal().normalized()
            frame = (frame - along * frame.dot(along)).normalized()
            other = along.cross(frame)
            r = radius[i] if isinstance(radius, (list, tuple)) else radius
            verts += [p + (frame * math.cos(TAU * s / sides) + other * math.sin(TAU * s / sides)) * r
                      for s in range(sides)]
        for i in range(count if closed else count - 1):
            j = (i + 1) % count
            for s in range(sides):
                t = (s + 1) % sides
                faces.append([i * sides + s, i * sides + t, j * sides + t, j * sides + s])
        if caps and not closed:
            faces += [list(range(sides))[::-1], list(range((count - 1) * sides, count * sides))]
        self.add(verts, faces, mat, at=at)

    def lathe(self, profile, mat, sides=48, at=None):
        """Spins (x, radius) points around the X axis."""
        verts, faces = [], []
        for x, r in profile:
            verts += [(x, math.cos(TAU * s / sides) * r, math.sin(TAU * s / sides) * r) for s in range(sides)]
        for i in range(len(profile) - 1):
            for s in range(sides):
                t = (s + 1) % sides
                faces.append([i * sides + s, (i + 1) * sides + s, (i + 1) * sides + t, i * sides + t])
        self.add(verts, faces, mat, at=at)

    def grid(self, rows, mat, uv=False):
        """Skins a list of equally long rows of points."""
        n, m = len(rows), len(rows[0])
        faces, uvs = [], []
        for i in range(n - 1):
            for j in range(m - 1):
                faces.append([i * m + j, i * m + j + 1, (i + 1) * m + j + 1, (i + 1) * m + j])
                uvs.append([(b / (m - 1), a / (n - 1)) for a, b in ((i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j))])
        self.add([p for row in rows for p in row], faces, mat, uvs if uv else None)

    def decal(self, at, width, height, region, mat="labels"):
        """A flat picture facing local +Z. region = (left, bottom, right, top)."""
        w, h, (a, b, c, d) = width / 2, height / 2, region
        self.add([(-w, -h, 0), (w, -h, 0), (w, h, 0), (-w, h, 0)], [(0, 1, 2, 3)], mat, [((a, b), (c, b), (c, d), (a, d))], at)

    def bolt(self, place, normal, radius=.005, mat="metal"):
        """A button-head bolt with a dark socket."""
        turn = Vector((1, 0, 0)).rotation_difference(Vector(normal)).to_matrix().to_4x4()
        at = Matrix.Translation(place) @ turn
        self.lathe([(-.001, radius * 1.45), (.0008, radius * 1.4), (.001, radius)], mat, 12, at=at)
        self.lathe([(.0008, radius), (radius * .55, radius * .8), (radius * .7, radius * .45)], mat, 12, at=at)
        self.lathe([(radius * .7, radius * .45), (radius * .3, radius * .4), (radius * .3, .0001)], "dark", 6, at=at)

    def build(self, location=(0, 0, 0), axes=None, sharp=32, fix_normals=True):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        names = sorted(set(self.mats))
        for name in names:
            mesh.materials.append(material(name))
        mesh.polygons.foreach_set("material_index", [names.index(m) for m in self.mats])
        layer = mesh.uv_layers.new(name="UVMap")
        for polygon, uvs in zip(mesh.polygons, self.uvs):
            if uvs:
                for loop, uv in zip(polygon.loop_indices, uvs):
                    layer.data[loop].uv = uv
        if fix_normals:
            bm = bmesh.new()
            bm.from_mesh(mesh)
            # Labels are loose sheets that already face the right way.
            loose = [i for i, name in enumerate(names) if name in ("labels", "trip")]
            bmesh.ops.recalc_face_normals(bm, faces=[f for f in bm.faces if f.material_index not in loose])
            bm.to_mesh(mesh)
            bm.free()
        return finish(self.name, mesh, location, axes, sharp)


def letters(part, words, size, mat, at, stretch=1.0, depth=.014):
    """Raised lettering, centred, facing local +Z."""
    curve = bpy.data.curves.new("letters", "FONT")
    curve.body, curve.size, curve.align_x, curve.align_y = words, size, "CENTER", "CENTER"
    curve.extrude, curve.offset, curve.resolution_u = depth / 2, size * .022, 4
    curve.bevel_depth, curve.bevel_resolution = size * .012, 1
    obj = bpy.data.objects.new("letters", curve)
    bpy.context.scene.collection.objects.link(obj)
    mesh = evaluated_mesh(obj)
    part.add([(v.co.x * stretch, v.co.y, v.co.z) for v in mesh.vertices], [p.vertices[:] for p in mesh.polygons], mat, at=at)
    bpy.data.objects.remove(obj)


def bend(points, radius=.06, steps=5):
    """Rounds the corners of a path, like bent tube."""
    points = [Vector(p) for p in points]
    path = [points[0]]
    for a, b, c in zip(points, points[1:], points[2:]):
        r = min(radius, (a - b).length * .48, (c - b).length * .48)
        start, end = b + (a - b).normalized() * r, b + (c - b).normalized() * r
        for k in range(steps + 1):
            t = k / steps
            path.append(start * (1 - t) ** 2 + b * 2 * t * (1 - t) + end * t * t)
    return path + [points[-1]]


def finish(name, mesh, location=(0, 0, 0), axes=None, sharp=32):
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.set_sharp_from_angle(angle=math.radians(sharp))
    obj = bpy.data.objects.new(name, mesh)
    matrix = Matrix.Translation(location)
    if axes:
        matrix = matrix @ Matrix([[axes[c][r] for c in range(3)] for r in range(3)]).to_4x4()
    obj.matrix_world = matrix
    bpy.context.scene.collection.objects.link(obj)
    return obj


def evaluated_mesh(obj):
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    return bpy.data.meshes.new_from_object(obj.evaluated_get(graph), preserve_all_data_layers=True, depsgraph=graph)


def bake_occlusion(objects, occluders, rays=36, reach=1.3, ground=True):
    """Stores how open each vertex is to its surroundings in the red vertex colour.

    Green and blue carry the point attributes "tint1" and "tint2": where a
    material shows its second and third colour.
    """
    verts, faces = ([(-9, -9, 0), (9, -9, 0), (9, 9, 0), (-9, 9, 0)], [(0, 1, 2, 3)]) if ground else ([], [])
    for obj in occluders:
        first = len(verts)
        verts += [obj.matrix_world @ v.co for v in obj.data.vertices]
        faces += [[first + v for v in p.vertices] for p in obj.data.polygons]
    tree = BVHTree.FromPolygons(verts, faces)
    golden = math.pi * (3 - math.sqrt(5))
    directions = []
    for i in range(rays):  # Cosine-weighted, so an average is enough.
        r = math.sqrt((i + 0.5) / rays)
        directions.append((r * math.cos(i * golden), r * math.sin(i * golden), math.sqrt(1 - r * r)))
    for obj in objects:
        mesh = obj.data
        rotation = obj.matrix_world.to_3x3()
        values = np.ones((len(mesh.vertices), 4), np.float32)
        for v in mesh.vertices:
            normal = (rotation @ v.normal).normalized()
            side = normal.orthogonal().normalized()
            other = normal.cross(side)
            start = obj.matrix_world @ v.co + normal * 0.004
            open_ = 0.0
            for x, y, z in directions:
                hit = tree.ray_cast(start, side * x + other * y + normal * z, reach)
                open_ += 1.0 if hit[0] is None else 0.35 * (hit[3] / reach)
            values[v.index, 0] = open_ / rays
        for channel, name in ((1, "tint1"), (2, "tint2")):
            tint = np.zeros(len(mesh.vertices), np.float32)
            if name in mesh.attributes:
                mesh.attributes[name].data.foreach_get("value", tint)
            values[:, channel] = tint
        layer = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        layer.data.foreach_set("color", values.ravel())
        mesh.color_attributes.active_color = layer


def mark_edges(obj, reach=.12, cuts=2, step=None):
    """Stores each vertex's distance to the rim of its pane, for the black border.

    Rims with points further apart than step get more, which keeps their corners tighter.
    """
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    # Follow each rim as a loop and round off its corners.
    ahead = {}
    for edge in bm.edges:
        if edge.is_boundary:
            for v in edge.verts:
                ahead.setdefault(v, []).append(edge.other_vert(v))
    rim, left = [], set(ahead)
    while left:
        start = left.pop()
        loop, last, here = [start.co.copy()], start, ahead[start][0]
        while here is not start:
            loop.append(here.co.copy())
            left.discard(here)
            last, here = here, next(v for v in ahead[here] if v is not last)
        if step:
            loop = [p.lerp(q, k / n) for p, q in zip(loop, loop[1:] + loop[:1]) for n in [max(1, round((q - p).length / step))] for k in range(n)]
        for _ in range(4):
            loop = [p * (1 - t) + q * t for p, q in zip(loop, loop[1:] + loop[:1]) for t in (.25, .75)]
        loop = loop[::4]
        rim += zip(loop, loop[1:] + loop[:1])
    bmesh.ops.subdivide_edges(bm, edges=bm.edges, cuts=cuts, use_grid_fill=True)
    bm.to_mesh(mesh)
    bm.free()
    starts = np.array([a[:] for a, _ in rim])
    along = np.array([(b - a)[:] for a, b in rim])
    lengths = (along ** 2).sum(1)
    values = np.ones((len(mesh.vertices), 4), np.float32)
    for v in mesh.vertices:
        p = np.array(v.co[:]) - starts
        t = np.clip((p * along).sum(1) / lengths, 0, 1)[:, None]
        values[v.index, :3] = min(1.0, np.sqrt(((p - along * t) ** 2).sum(1).min()) / reach)
    layer = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    layer.data.foreach_set("color", values.ravel())
    mesh.color_attributes.active_color = layer


def export(path, objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
        print("PART %-14s %6d triangles" % (obj.name, sum(len(p.vertices) - 2 for p in obj.data.polygons)))
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_vertex_color="ACTIVE",
                              export_all_vertex_colors=False, export_image_format="NONE", export_animations=False)
