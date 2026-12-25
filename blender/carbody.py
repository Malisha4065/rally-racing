"""Tools for car bodies: skins, openings, details that follow the skin, and paint layout."""
import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

from carkit import TAU, Part, evaluated_mesh, finish, material

SKIN = ("paint", "gloss", "glass", "dark", "interior")  # Material slots of a body skin.


def prism(part, outline, near, far, up=False):
    """Pushes an outline (x, z) along Y, or (x, y) along Z."""
    n = len(outline)
    place = (lambda a, b, d: (a, b, d)) if up else (lambda a, b, d: (a, d, b))
    part.add([place(a, b, d) for d in (near, far) for a, b in outline],
             [list(range(n)), list(range(n, 2 * n))] + [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)], "dark")


def blend(start, end, value):
    t = max(0, min(1, (value - start) / (end - start)))
    return t * t * (3 - 2 * t)


def split_shell(done, front=1.0, rear=-1.95, panes=None):
    """Separates the glass and gives the rest an inner skin for the cabin, which reaches from rear to front.

    panes(part) can add more glass.
    """
    glass = Part("Glass")
    opaque = bmesh.new()
    opaque.from_mesh(done)
    opaque.faces.ensure_lookup_table()
    windows = [f for f in opaque.faces if f.material_index == 2]
    ids, verts, faces = {}, [], []
    for f in windows:
        for v in f.verts:
            if v not in ids:
                ids[v] = len(verts)
                verts.append(v.co - v.normal * 0.006)
        faces.append([ids[v] for v in f.verts])
    glass.add(verts, faces, "glass")
    if panes:
        panes(glass)
    glass = glass.build(sharp=60, fix_normals=False)
    bmesh.ops.delete(opaque, geom=windows, context="FACES")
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
            if y > front or y < rear:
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


def wipers(surface_glass, blades, foot, middle):
    """blades = (name, x, length). foot and middle: how far forward the pivot and the blade's middle touch the screen."""
    made = []
    for name, x, length in blades:
        base, normal, _, _ = surface_glass.hit((x, foot, 5), (0, 0, -1))
        _, normal, _, _ = surface_glass.hit((x + length * .5, middle, 5), (0, 0, -1))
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


def mirrored(corners):
    return [(-x, y) for x, y in corners]


def shadow(objects, triangles=9000, inset=.008):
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
        v.co -= v.normal * inset
    return finish("Shadow", done)


class Layout:
    """Where each side of the body lies on the livery, one square picture.

    SCALE is picture widths per metre. low = the height where the paint starts.
    """
    SCALE = 0.19

    def __init__(self, low=0.0):
        self.low = low

    def side(self, y, z, right):
        return (.42 + (y if right else -y) * self.SCALE, (.44 if right else .72) + (z - self.low) * self.SCALE)

    def top(self, x, y):
        return (.42 + y * self.SCALE, .23 - x * self.SCALE)

    def end(self, x, z, front):
        return (.905 + (-x if front else x) * self.SCALE * .5, (.84 if front else .64) + (z - self.low) * self.SCALE * .5)

    def map(self, obj):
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
                    uv = self.top(p.x, p.y)
                elif abs(n.y) > .72:
                    uv = self.end(p.x, p.z, n.y > 0)
                else:
                    uv = self.side(p.y, p.z, p.x > 0)
                layer.data[loop].uv = uv
