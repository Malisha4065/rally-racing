"""Driver and codriver: gloved hands, sleeves, suits and helmets, shared by all cars.

Shapes are built from fused capsules, then smoothed and creased like cloth.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

from make_car_textures import LABELS
from carkit import TAU, Part, evaluated_mesh, finish, material


def capsule(part, a, b, ra, rb, sides=16):
    """A tapered rod with round ends."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized() if (b - a).length > 1e-6 else Vector((0, 0, 1))
    points, radii = [], []
    for k in range(5):
        t = math.pi / 2 * k / 5
        points.append(a - d * ra * math.cos(t))
        radii.append(max(ra * math.sin(t), ra * .05))
    points += [a, b]
    radii += [ra, rb]
    for k in range(4, -1, -1):
        t = math.pi / 2 * k / 5
        points.append(b + d * rb * math.cos(t))
        radii.append(max(rb * math.sin(t), rb * .05))
    part.tube(points, radii, "suit", sides)


def chain(part, points, radii, sides=16):
    for i in range(len(points) - 1):
        capsule(part, points[i], points[i + 1], radii[i], radii[i + 1], sides)


def fuse(part, voxel, smooth, triangles):
    """Melts the shapes of a part into one skin."""
    obj = part.build()
    m = obj.modifiers.new("fuse", "REMESH")
    m.mode, m.voxel_size = "VOXEL", voxel
    m = obj.modifiers.new("soften", "SMOOTH")
    m.factor, m.iterations = .5, smooth
    count = sum(len(p.vertices) - 2 for p in evaluated_mesh(obj).polygons)
    m = obj.modifiers.new("lighten", "DECIMATE")
    m.ratio = min(1.0, triangles / count)
    mesh = evaluated_mesh(obj)
    bpy.data.objects.remove(obj)
    return mesh


def wrinkle(mesh, depth, along, size=.03, where=lambda p: 1.0, seed=0.0):
    """Cloth folds that run across a direction."""
    along = Vector(along).normalized()
    moved = []
    for v in mesh.vertices:
        p = v.co
        q = p + along * p.dot(along) * 1.6
        n = noise.noise(q / size + Vector((seed, seed * 2, 0)))
        fold = 1 - abs(n) * 2.6
        moved.append(p + v.normal * depth * fold * where(p))
    for v, p in zip(mesh.vertices, moved):
        v.co = p


def dress(mesh, name, *tints):
    """One material whose second and third colour show where a tint passes a half."""
    mesh.materials.clear()
    mesh.materials.append(material(name))
    mesh.polygons.foreach_set("material_index", [0] * len(mesh.polygons))
    for k, tint in enumerate(tints):
        layer = mesh.attributes.new("tint%d" % (k + 1), "FLOAT", "POINT")
        layer.data.foreach_set("value", [max(0.0, min(1.0, tint(v.co, v.normal))) for v in mesh.vertices])


def merge(name, meshes, extra=None):
    """Joins meshes, and the shapes of a part, into one object."""
    objects = [finish("piece", m, sharp=60) for m in meshes]
    if extra:
        objects.append(extra.build(sharp=40))
    bm = bmesh.new()
    slots, tints = [], {"tint1": [], "tint2": []}
    for obj in objects:
        start = len(bm.faces)
        for tint, values in tints.items():
            layer = obj.data.attributes.get(tint)
            values += [d.value for d in layer.data] if layer else [0.0] * len(obj.data.vertices)
        bm.from_mesh(obj.data)
        bm.faces.ensure_lookup_table()
        for m in obj.data.materials:
            if m.name not in slots:
                slots.append(m.name)
        for face in bm.faces[start:]:
            face.material_index = slots.index(obj.data.materials[face.material_index].name)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for slot in slots:
        mesh.materials.append(material(slot))
    for tint, values in tints.items():
        layer = mesh.attributes.get(tint) or mesh.attributes.new(tint, "FLOAT", "POINT")
        layer.data.foreach_set("value", values)
    for obj in objects:
        bpy.data.objects.remove(obj)
    return finish(name, mesh, sharp=60)


# --- Hands ----------------------------------------------------------------------
# A hand closed round a bar at the origin. X = away from the centre of the
# steering wheel, Y = away from the driver, Z = towards the thumb.

def ring_point(angle, radius, z):
    a = math.radians(angle)
    return Vector((math.cos(a) * radius, -math.sin(a) * radius, z))


def hand_shapes(bar):
    part = Part("hand")
    wrist = Vector((.024, -.100, -.004))
    for k, (z, r, size) in enumerate(((.031, .0097, 1.0), (.0105, .0102, 1.05), (-.0100, .0098, 1.0), (-.0290, .0086, .9))):
        gap = bar + r * .92
        knuckle = ring_point(24, gap + .013, z)
        path = [knuckle, ring_point(-38, gap + .0065 * size, z * .97), ring_point(-98, gap + .001, z * .95),
                ring_point(-150, gap, z * .94), ring_point(-172, gap, z * .94)]
        chain(part, path, [r * 1.14, r * 1.06, r, r * .93, r * .86], 14)
        root = wrist + Vector((.004, .012, z * .62))
        chain(part, [root, (root + knuckle) / 2 + Vector((.006, 0, z * .1)), knuckle], [.0135, .0135, r * 1.18], 14)
    # Palm, ball of the thumb and the thumb itself lying along the bar.
    capsule(part, (.020, -.082, .012), (.024, -.036, .022), .016, .014)
    capsule(part, (.018, -.080, -.016), (.025, -.034, -.022), .016, .012)
    chain(part, [(.012, -.078, .020), (.002, -.053, .034), (-.011, -.034, .043), (-.0285, -.0160, .052), (-.0345, .004, .054)],
          [.0165, .0158, .0118, .0106, .0090], 14)
    chain(part, [(.006, -.058, .028), (.018, -.040, .036), (.022, -.026, .034)], [.0125, .0120, .0100], 14)
    chain(part, [wrist + Vector((0, .012, 0)), wrist + Vector((0, -.018, 0))], [.0265, .0265], 18)
    return part


def hand(name, right, bar=.0165):
    mesh = fuse(hand_shapes(bar), .0016, 7, 5200)
    wrinkle(mesh, .0007, (0, 1, 0), .011, lambda p: 1.0 if p.y > -.09 else .4)

    def leather(c, n):
        """Dark grip leather towards the bar, light cloth on the back of the hand."""
        outside = Vector((c.x, c.y, 0)).normalized().dot(n)
        return max(.5 + (.12 - outside) * 1.3, .5 + (-.098 - c.y) * 60)

    def accent(c, n):
        """A stripe over the knuckles and one down the back of the hand."""
        if leather(c, n) > .45:
            return 0
        angle = math.degrees(math.atan2(-c.y, c.x))
        down = min(.0045 - abs(c.z - .003), (-.034 - c.y) * .5)
        return max(.5 + (6 - abs(angle + 40)) / 14, .5 + down * 90 if c.x > .02 else 0)
    dress(mesh, "glove", leather, accent)
    extra = Part("extra")
    # Cuff with a strap, and knuckle guards.
    cuff = Matrix.Translation((.024, -.112, -.004)) @ Matrix.Rotation(-TAU / 4, 4, "Z")
    extra.lathe([(-.022, .0270), (-.020, .0292), (.000, .0300), (.034, .0345), (.050, .0362), (.053, .0350), (.050, .0325)], "glove", 28, at=cuff)
    extra.lathe([(-.006, .0300), (-.005, .0322), (.012, .0335), (.013, .0318)], "glove_dark", 28, at=cuff)
    extra.box((.0545, -.115, -.004), (.004, .018, .024), "glove_accent", .002, turn=(0, 0, 8))
    obj = merge(name, [mesh], extra)
    if not right:
        obj.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
        obj.data.flip_normals()
    return obj


# --- Sleeves ----------------------------------------------------------------------

def sleeve(name, upper, fore, seed):
    """A whole arm laid straight along +Y from the shoulder. The game bends it at the elbow."""
    part = Part("sleeve")
    length, count = upper + fore, 16
    points, radii = [], []
    for k in range(count + 1):
        t = k / count
        y = length * t
        # Shoulder cap, biceps, slack at the elbow, forearm, wrist.
        r = np.interp(t, [0, .10, .28, .45, .53, .62, .75, .92, 1], [.066, .062, .056, .049, .051, .050, .046, .036, .031])
        points.append((.003 * math.sin(k * 1.9 + seed), y, .003 * math.cos(k * 1.3 + seed)))
        radii.append(float(r))
    chain(part, points, radii, 24)
    mesh = fuse(part, .0040, 3, 6500)

    def slack(p):
        elbow = math.exp(-((p.y - upper) / .075) ** 2)
        wrist = math.exp(-((p.y - length + .055) / .045) ** 2)
        shoulder = math.exp(-((p.y - .06) / .06) ** 2)
        return .35 + 1.1 * elbow + .8 * wrist + .6 * shoulder
    wrinkle(mesh, .0040, (0, 1, 0), .040, slack, seed)
    wrinkle(mesh, .0015, (.3, 1, .2), .016, slack, seed + 5)

    def seam(c, n):
        """One narrow line of piping down the outside."""
        return .5 + (3.5 - abs(math.degrees(math.atan2(c.x, -c.z)) - (8 if seed < 1 else -8))) / 14

    def band(c, n):
        return .5 + (.009 - abs(c.y - .135)) * 90
    dress(mesh, "suit", seam, band)
    return merge(name, [mesh])


# --- Bodies -----------------------------------------------------------------------

def helmet(part, centre, colors):
    """Full-face helmet looking towards +Y. Returns the shell; the rest joins the part."""
    c = Vector(centre)
    rows = []
    rings, sides = 34, 64

    def shape(t, a, grow=1.0):
        x, y, z = math.sin(t) * math.sin(a) * .128, math.sin(t) * math.cos(a) * .152, math.cos(t) * .148
        front = max(0, math.cos(a))
        if y > 0 and z < .01:  # Chin bar juts forward and squares off
            y += .030 * min(1, (.01 - z) / .07) * front ** 1.5
        if y < 0:  # Rolled tail at the neck
            y -= .010 * math.exp(-((z + .085) / .025) ** 2)
        if z < -.06:
            x *= 1 - (-.06 - z) * 1.6
        return c + Vector((x * grow, y * grow, z * grow))
    for i in range(rings + 1):
        t = math.pi * (i / rings) * .84 + .02
        rows.append([shape(t, TAU * k / sides) for k in range(sides + 1)])
    shell = Part("shell")
    shell.grid(rows, colors)
    shell = shell.build(sharp=80)
    mesh = shell.data
    for layer, field in (("tint1", lambda p: max(.5 + (.026 - abs(p.x - .004)) * 40, .5 + (-.082 - p.z) * 40)),
                         ("tint2", lambda p: .5 + (.0035 - abs(abs(p.x - .004) - .037)) * 60 if p.z > -.082 else 0)):
        values = mesh.attributes.new(layer, "FLOAT", "POINT")
        values.data.foreach_set("value", [max(0, min(1, field(v.co - c))) for v in mesh.vertices])
    # Dark visor standing just proud of the shell.
    visor = []
    for i in range(9):
        z = -.032 + .080 * i / 8
        t = math.acos(z / .148)
        visor.append([shape(t, math.radians(-66 + 132 * k / 32), 1.018) for k in range(33)])
    part.grid(visor, "visor")
    part.box(c + Vector((0, .176, -.075)), (.055, .012, .012), "trim", .004)
    for s in (1, -1):
        part.box(c + Vector((.052 * s, .160, -.085)), (.022, .012, .009), "trim", .003, turn=(0, 0, -24 * s))
        part.box(c + Vector((.035 * s, .062, .139)), (.018, .030, .008), "trim", .003, turn=(-22, 0, 0))
    rim = [rows[-1][k] for k in range(sides)]
    part.tube(rim, .007, "trim", 8, closed=True)
    # Frame round the opening, peak, and the intercom microphone.
    frame = []
    for k in range(40):
        a = TAU * k / 40
        u, v = math.cos(a), math.sin(a)
        u, v = math.copysign(abs(u) ** .55, u), math.copysign(abs(v) ** .55, v)
        side, z = math.radians(67 * u), .008 + .042 * v
        r = math.sqrt(max(0, 1 - (z / .148) ** 2))
        chin = .022 * min(1, max(0, -z - .01) / .05) * math.cos(side) ** 2
        frame.append(c + Vector((math.sin(side) * .1295 * r, math.cos(side) * .1535 * r + chin, z)))
    part.tube(frame, .0045, "trim", 8, closed=True)
    peak_mat = "trim"
    peak = []
    for reach, z in ((0, .066), (.035, .070), (.062, .064)):
        peak.append([c + Vector((math.sin(math.radians(a)) * (.118 + reach * .4), math.cos(math.radians(a)) * (.138 + reach), z))
                     for a in range(-52, 53, 8)])
    part.grid(peak, peak_mat)
    part.tube([c + Vector((.128, .02, -.05)), c + Vector((.122, .10, -.075)), c + Vector((.05, .165, -.07))], .004, "trim", 6)
    for s in (1, -1):
        part.lathe([(0, .016), (.008, .014), (.009, .001)], "metal", 14,
                   at=Matrix.Translation(c + Vector((.124 * s, .012, .004))) @ Matrix.Rotation(0 if s > 0 else math.pi, 4, "Z"))
    bpy.data.objects.remove(shell)
    return mesh


def body_mesh(x0, arms=None, seed=0.0):
    """Seated body without head. arms: extra chains of points for posed arms."""
    part = Part("body")
    v = lambda x, y, z: (x0 + x, y, z)
    chain(part, [v(0, -.25, .485), v(0, -.33, .58), v(0, -.395, .72), v(0, -.425, .84)], [.135, .130, .138, .120], 22)
    for s in (1, -1):
        chain(part, [v(.05 * s, -.31, .56), v(.075 * s, -.375, .72), v(.10 * s, -.415, .84)], [.105, .112, .092], 18)
        capsule(part, v(.05 * s, -.43, .885), v(.175 * s, -.41, .875), .062, .064)
        chain(part, [v(.085 * s, -.22, .465), v(.115 * s, .02, .545), v(.135 * s, .20, .585)], [.095, .082, .066], 18)
        chain(part, [v(.135 * s, .20, .585), v(.125 * s, .38, .465), v(.11 * s, .55, .335)], [.066, .060, .044], 18)
    chain(part, [v(0, -.43, .90), v(0, -.425, 1.0)], [.066, .060], 16)
    for points in arms or []:
        chain(part, points, [.062, .056, .050, .046, .038][:len(points)], 16)
    mesh = fuse(part, .0085, 4, 7000)
    def slack(p):
        """Loose cloth gathers at the hips, knees and under the arms."""
        hip = math.exp(-((p.y + .20) / .09) ** 2) * (p.z < .66)
        knee = math.exp(-((p.y - .20) / .08) ** 2)
        ankle = math.exp(-((p.y - .50) / .06) ** 2)
        waist = math.exp(-((p.z - .62) / .07) ** 2) * (p.y < -.2)
        return .45 + .9 * hip + .8 * knee + .9 * ankle + .7 * waist
    wrinkle(mesh, .0062, (0, .5, 1), .060, slack, seed)
    wrinkle(mesh, .0020, (.2, 1, .4), .022, slack, seed + 7)

    dress(mesh, "suit")
    return mesh


def boots(part, x0):
    for s in (1, -1):
        part.tube([(x0 + .11 * s, .535, .36), (x0 + .108 * s, .555, .315), (x0 + .105 * s, .585, .285)], [.050, .047, .045], "glove_dark", 14)
        part.tube([(x0 + .105 * s, .545, .262), (x0 + .10 * s, .60, .292), (x0 + .095 * s, .645, .345), (x0 + .095 * s, .660, .375)],
                  [.040, .041, .034, .020], "glove_dark", 14)


def belts(part, body, x0):
    """Harness lying on the chest, found by casting rays onto the body."""
    tree = BVHTree.FromPolygons([v.co for v in body.vertices], [p.vertices[:] for p in body.polygons])

    def on_body(x, z):
        hit, normal, _, _ = tree.ray_cast(Vector((x, .6, z)), Vector((0, -1, 0)), 2)
        return (hit + normal * .009, normal) if hit else (Vector((x, -.35, z)), Vector((0, 1, 0)))
    buckle = on_body(x0, .60)[0]
    for s in (1, -1):
        rows, width = [], .026
        path = [(.030, .60), (.045, .66), (.064, .74), (.078, .82), (.086, .88), (.088, .915)]
        for dx, z in path:
            row = []
            for e in (-1, -.5, 0, .5, 1):
                p, n = on_body(x0 + dx * s + e * width, z)
                row.append(p)
            rows.append(row)
        rows.append([p + Vector((0, -.06, .028)) for p in rows[-1]])
        rows.append([p + Vector((0, -.12, -.02)) for p in rows[-1]])
        part.grid(rows, "belt")
        a, n = on_body(x0 + .055 * s, .70)
        part.box(a + n * .004, (.060, .008, .032), "metal", .003, turn=(-18, 0, 0))
        lap = [Vector((x0 + dx * s, y, z)) for dx, y, z in ((.02, -.145, .585), (.09, -.13, .565), (.155, -.17, .53), (.185, -.24, .47))]
        part.grid([[p + Vector((0, 0, -.022)), p, p + Vector((0, 0, .022))] for p in lap], "belt")
    part.lathe([(0, .034), (.012, .033), (.016, .024), (.017, .001)], "metal", 24,
               at=Matrix.Translation(buckle) @ Matrix.Rotation(TAU / 4, 4, "Z") @ Matrix.Rotation(math.radians(-15), 4, "Y"))


def suit_details(part, body, x0):
    """Zip, collar band and chest patches."""
    tree = BVHTree.FromPolygons([v.co for v in body.vertices], [p.vertices[:] for p in body.polygons])

    def on_chest(x, z, lift=.0025):
        hit, normal, _, _ = tree.ray_cast(Vector((x, .6, z)), Vector((0, -1, 0)), 2)
        return hit + normal * lift
    part.grid([[on_chest(x0 + e * .006, .64 + .26 * k / 14) for e in (-1, 0, 1)] for k in range(15)], "trim")
    part.tube([(x0 + math.sin(TAU * k / 20) * .068, -.425 + math.cos(TAU * k / 20) * .066, .955) for k in range(20)], .011, "suit", 8, closed=True)
    for name, x, z, w, h in (("patch_a", .112, .800, .062, .026), ("patch_b", -.112, .800, .062, .026), ("patch_c", .035, .860, .050, .016)):
        a, b, c, d = LABELS[name]
        for i in range(4):
            for j in range(2):
                quad, uv = [], []
                for di, dj in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    u, v = (i + di) / 4, (j + dj) / 2
                    quad.append(on_chest(x0 - x + (.5 - u) * w, z + (v - .5) * h, .004))
                    uv.append((a + (c - a) * u, b + (d - b) * v))
                part.add(quad, [(0, 1, 2, 3)], "labels", [uv])


def collar(part, x0):
    """Neck restraint that rests on the shoulders."""
    part.tube([(x0 + math.sin(math.radians(a)) * .105, -.455 - math.cos(math.radians(a)) * .06, .955 - .012 * abs(math.sin(math.radians(a))))
               for a in range(-100, 101, 20)], .022, "carbon", 10)


def driver(x0):
    """Body and helmet are separate, as the helmet hides in the cockpit view."""
    mesh = body_mesh(x0, seed=1.0)
    extra = Part("extra")
    boots(extra, x0)
    belts(extra, mesh, x0)
    collar(extra, x0)
    head = Part("DriverHead")
    shell = helmet(head, (x0, -.425, 1.125), "helmet")
    suit_details(extra, mesh, x0)
    return [merge("Driver", [mesh], extra), merge("DriverHead", [shell], head)]


def codriver(x0, page):
    """Sits with a book of pace notes. page(part, matrix, w, h) draws one page."""
    book = Matrix.Translation((x0 - .01, .02, .735)) @ Matrix.Rotation(math.radians(38), 4, "X")
    arms = []
    for s in (1, -1):
        arms.append([(x0 + .185 * s, -.41, .870), (x0 + .225 * s, -.30, .72), (x0 + .235 * s, -.19, .640), (x0 + .175 * s, -.08, .675),
                     (x0 + .125 * s, -.035, .700)])
    mesh = body_mesh(x0, arms, 4.0)
    extra = Part("extra")
    boots(extra, x0)
    belts(extra, mesh, x0)
    collar(extra, x0)
    shell = helmet(extra, (x0, -.405, 1.115), "helmet_dark")
    suit_details(extra, mesh, x0)
    extra.box((0, 0, -.008), (.235, .165, .010), "glove_dark", .003, at=book)
    page(extra, book @ Matrix.Translation((-.058, 0, .0005)), .112, .150)
    page(extra, book @ Matrix.Translation((.058, 0, .0005)), .112, .150)
    extra.tube([book @ Vector((0, -.08 + .16 * k / 24, .003 + .004 * (k % 2))) for k in range(25)], .0016, "metal", 5)
    meshes = [mesh, shell]
    for right in (True, False):
        glove = hand("glove", right, .008)
        s = 1 if right else -1
        # Fingers under the book, thumb on the page.
        place = book @ Matrix.Translation((.122 * s, -.012, -.006)) @ Matrix.Rotation(math.radians(24 * s), 4, "Z")
        glove.data.transform(place)
        meshes.append(glove.data.copy())
        bpy.data.objects.remove(glove)
    return merge("Codriver", meshes, extra)
