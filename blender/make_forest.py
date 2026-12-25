"""Builds every plant, rock and log for the forest, plus their textures.

Run: flatpak run org.blender.Blender -b --factory-startup -P blender/make_forest.py
Writes assets/models/forest.glb, assets/textures/foliage.png and
assets/textures/impostors.png. Same seeds, same output.
"""
import math
import os
import random

import bpy
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEXTURES = os.path.join(ROOT, "assets", "textures")
MODELS = os.path.join(ROOT, "assets", "models")
CELL = 1024  # Size of one picture in the 2 x 2 foliage atlas.
SPRUCE, PINE, FERN, SHRUB = (0, 0), (1, 0), (0, 1), (1, 1)  # Atlas cells.


# --- Foliage atlas ------------------------------------------------------------

class Canvas:
    """Draws soft tapered strokes; later strokes cover earlier ones."""

    def __init__(self, base):
        self.rgb = np.empty((CELL, CELL, 3), np.float32)
        self.rgb[:] = base
        self.alpha = np.zeros((CELL, CELL), np.float32)

    def stroke(self, a, b, wa, wb, color):
        a, b = np.asarray(a, float) * CELL, np.asarray(b, float) * CELL
        pad = max(wa, wb) + 2
        x0, y0 = np.maximum(np.floor(np.minimum(a, b) - pad), 0).astype(int)
        x1, y1 = np.minimum(np.ceil(np.maximum(a, b) + pad), CELL).astype(int)
        if x1 <= x0 or y1 <= y0:
            return
        y, x = np.mgrid[y0:y1, x0:x1]
        d = b - a
        t = np.clip(((x - a[0]) * d[0] + (y - a[1]) * d[1]) / max(d @ d, 1e-6), 0, 1)
        dx, dy = x - a[0] - t * d[0], y - a[1] - t * d[1]
        width = wa + (wb - wa) * t
        cover = np.clip(width - np.hypot(dx, dy) + 0.5, 0, 1)
        # A lit upper side gives each needle some shape.
        side = np.clip(0.88 + 0.28 * dy / np.maximum(width, 0.5), 0.6, 1.2)
        c = cover[..., None]
        block = self.rgb[y0:y1, x0:x1]
        block += c * (np.asarray(color)[None, None] * side[..., None] - block)
        area = self.alpha[y0:y1, x0:x1]
        np.maximum(area, cover, out=area)


def shade(rng, color, spread=0.22):
    k = 1 + rng.uniform(-spread, spread)
    return [c * k * (1 + rng.uniform(-0.06, 0.06)) for c in color]


def turned(angle, length):
    return np.array([math.cos(angle), math.sin(angle)]) * length


def draw_spruce(rng):
    canvas = Canvas((0.055, 0.085, 0.035))
    wood, needle = (0.16, 0.10, 0.06), (0.085, 0.145, 0.05)
    twigs = [((0.0, 0.5), (0.97, 0.5), 1.0)]
    for i in range(12):
        t = 0.05 + 0.88 * i / 12
        reach = 0.44 * math.sin(math.pi * min(t * 0.8 + 0.24, 1.0)) * rng.uniform(0.8, 1.05)
        for side in (-1, 1):
            start = np.array([t + rng.uniform(-0.01, 0.01), 0.5])
            angle = side * math.radians(rng.uniform(44, 60))
            end = start + turned(angle, reach)
            twigs.append((start, end, 0.8))
            for j in range(2):
                s = start + (end - start) * (0.36 + 0.3 * j)
                for k in (-1, 1):
                    twigs.append((s, s + turned(angle + k * 0.75, reach * 0.27 * (1 - 0.25 * j)), 0.6))
    rng.shuffle(twigs)
    for layer, dark in ((0, 0.62), (1, 1.0)):
        for a, b, size in twigs:
            a, b = np.asarray(a), np.asarray(b)
            length = np.linalg.norm(b - a)
            angle = math.atan2(*(b - a)[::-1])
            canvas.stroke(a, b, 2.6 * size, 1.0, shade(rng, wood))
            for i in range(int(length * 230)):
                p = a + (b - a) * rng.random()
                lean = rng.uniform(0.45, 1.0) * rng.choice((-1, 1))
                tip = p + turned(angle + lean, rng.uniform(0.016, 0.027))
                # Fresh growth is paler towards the branch tips.
                young = 0.35 * p[0] + 0.25 * rng.random()
                color = [c * dark * (1 + young * k) for c, k in zip(needle, (1.2, 0.9, 0.5))]
                canvas.stroke(p, tip, 1.7, 0.7, shade(rng, color))
    return canvas


def draw_pine(rng):
    canvas = Canvas((0.075, 0.105, 0.05))
    wood, needle = (0.22, 0.13, 0.07), (0.12, 0.175, 0.075)
    canvas.stroke((0, 0.5), (0.8, 0.5), 7, 3, wood)
    tufts = [(np.array([0.84, 0.5]), 0.0)]
    for i in range(13):
        t = 0.16 + 0.64 * i / 13
        side = 1 if i % 2 else -1
        angle = side * math.radians(rng.uniform(32, 62))
        start = np.array([t, 0.5])
        end = start + turned(angle, rng.uniform(0.16, 0.36) * (1.15 - 0.5 * abs(t - 0.45)))
        canvas.stroke(start, end, 3.4, 2, shade(rng, wood))
        tufts += [(end, angle)]
    rng.shuffle(tufts)
    for centre, angle in tufts:
        for i in range(120):
            lean = rng.gauss(0, 0.8)
            root = centre - turned(angle, rng.uniform(0, 0.075))
            tip = root + turned(angle + lean, rng.uniform(0.055, 0.105))
            canvas.stroke(root, tip, 1.7, 0.7, shade(rng, [c * (0.6 + i / 240) for c in needle], 0.25))
    return canvas


def draw_fern(rng):
    canvas = Canvas((0.10, 0.16, 0.04))
    green = (0.16, 0.25, 0.055)
    canvas.stroke((0, 0.5), (0.98, 0.5), 5, 1.5, (0.17, 0.17, 0.06))
    for i in range(27):
        t = 0.08 + 0.89 * i / 27
        reach = 0.42 * math.sin(math.pi * min(0.18 + t * 0.84, 1.0)) ** 0.8 + 0.015
        for side in (-1, 1):
            start = np.array([t, 0.5])
            angle = side * math.radians(66 - 16 * t)
            canvas.stroke(start, start + turned(angle, reach), 2, 0.8, green)
            count = max(int(reach * 46), 2)
            for j in range(count):
                s = j / count
                p = start + turned(angle, reach * s)
                size = 0.030 * (1 - 0.6 * s) * (0.5 + 0.5 * min(reach / 0.2, 1))
                for k in (-1, 1):
                    canvas.stroke(p, p + turned(angle + k * 1.05, size), 9.5 * (1 - 0.55 * s), 2.0,
                                  shade(rng, green, 0.18))
    return canvas


def draw_shrub(rng):
    canvas = Canvas((0.10, 0.14, 0.04))
    green = (0.135, 0.20, 0.05)
    leaves = []
    for _ in range(34):
        p = np.array([rng.uniform(0.38, 0.62), 0.0])
        angle = math.radians(90) - (p[0] - 0.5) * 6.5 + rng.uniform(-0.3, 0.3)
        for _ in range(rng.randint(8, 13)):
            q = p + turned(angle, 0.058)
            canvas.stroke(p, q, 2.4, 1.8, (0.17, 0.10, 0.05))
            for side in (-1, 1):
                leaves.append((q, angle + side * rng.uniform(0.6, 1.2)))
            p, angle = q, angle + rng.uniform(-0.28, 0.28)
    rng.shuffle(leaves)
    for i, (p, angle) in enumerate(leaves):
        color = [c * (0.6 + 0.65 * i / len(leaves)) for c in green]
        if rng.random() < 0.06:
            color = (0.30, 0.13, 0.04)
        middle = p + turned(angle, 0.032)
        canvas.stroke(p, middle, 2, 15, shade(rng, color))
        canvas.stroke(middle, middle + turned(angle, 0.032), 15, 1.5, shade(rng, color, 0.1))
    return canvas


def save_image(name, pixels):
    height, width = pixels.shape[:2]
    image = bpy.data.images.new(name, width, height, alpha=True)
    image.alpha_mode = "CHANNEL_PACKED"
    image.pixels.foreach_set(np.clip(pixels, 0, 1).astype(np.float32).ravel())
    image.filepath_raw = os.path.join(TEXTURES, name + ".png")
    image.file_format = "PNG"
    image.save()
    return image


def make_atlas():
    atlas = np.zeros((CELL * 2, CELL * 2, 4), np.float32)
    drawings = ((SPRUCE, draw_spruce), (PINE, draw_pine), (FERN, draw_fern), (SHRUB, draw_shrub))
    for seed, ((cx, cy), draw) in enumerate(drawings):
        canvas = draw(random.Random(seed + 11))
        block = atlas[cy * CELL:(cy + 1) * CELL, cx * CELL:(cx + 1) * CELL]
        block[..., :3] = np.clip(canvas.rgb, 0, 1) ** (1 / 2.2)
        block[..., 3] = canvas.alpha
    return save_image("foliage", atlas)


# --- Mesh building ------------------------------------------------------------

class Builder:
    """Collects faces with per-corner UV, normal and colour.

    Colour: R = ambient occlusion, G = how much the wind moves it, B = random.
    """

    def __init__(self, solid=False):
        self.solid = solid  # For shadows only: plain shapes, no leaf pictures.
        self.verts, self.faces, self.mats = [], [], []
        self.uvs, self.normals, self.colors = [], [], []

    def face(self, points, uvs, normals, colors, material):
        first = len(self.verts)
        self.verts += [tuple(p) for p in points]
        self.faces.append(tuple(range(first, first + len(points))))
        self.uvs += uvs
        self.normals += [tuple(n) for n in normals]
        self.colors += colors
        self.mats.append(material)

    def build(self, name, materials):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        used = sorted(set(self.mats))
        for material in used:
            mesh.materials.append(materials[material])
        mesh.polygons.foreach_set("material_index", [used.index(m) for m in self.mats])
        mesh.uv_layers.new(name="UVMap").data.foreach_set("uv", np.array(self.uvs, np.float32).ravel())
        colors = mesh.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
        colors.data.foreach_set("color", np.array([(*c, 1) for c in self.colors], np.float32).ravel())
        mesh.color_attributes.active_color = colors
        mesh.polygons.foreach_set("use_smooth", [True] * len(self.faces))
        lengths = np.linalg.norm(self.normals, axis=1, keepdims=True)
        mesh.normals_split_custom_set(np.array(self.normals) / np.maximum(lengths, 1e-6))
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def tube(b, path, radii, sides, material="bark", uv_scale=1.0, ao=(1, 1), wind=0.0):
    """Skins rings around a list of points."""
    path = [np.asarray(p, float) for p in path]
    rings = []
    for i, p in enumerate(path):
        along = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
        along /= np.linalg.norm(along)
        helper = np.array([1.0, 0, 0]) if abs(along[0]) < 0.8 else np.array([0, 1.0, 0])
        u = np.cross(along, helper)
        u /= np.linalg.norm(u)
        v = np.cross(along, u)
        rings.append([(p, u * math.cos(TAU * s / sides) + v * math.sin(TAU * s / sides))
                      for s in range(sides + 1)])
    travelled = 0.0
    turns = max(round(TAU * radii[0] / (1.0 * uv_scale)), 1)
    for i in range(len(path) - 1):
        length = np.linalg.norm(path[i + 1] - path[i])
        va, vb = travelled / (2 * uv_scale), (travelled + length) / (2 * uv_scale)
        travelled += length
        shades = [ao[0] + (ao[1] - ao[0]) * k / (len(path) - 1) for k in (i, i + 1)]
        for s in range(sides):
            corners = [(i, s, va), (i, s + 1, va), (i + 1, s + 1, vb), (i + 1, s, vb)]
            b.face([rings[r][k][0] + rings[r][k][1] * radii[r] for r, k, _ in corners],
                   [(k / sides * turns, tv) for _, k, tv in corners],
                   [rings[r][k][1] for r, k, _ in corners],
                   [(shades[r - i], wind * r / len(path), 0.5) for r, _, _ in corners], material)


def atlas_uv(cell, u, v):
    margin = 0.004
    return ((cell[0] + margin + u * (1 - 2 * margin)) / 2, (cell[1] + margin + v * (1 - 2 * margin)) / 2)


def frond(b, base, heading, pitch, length, width, cell, segments, fold, droop, ao, wind, tint, centre):
    """A leafy card that bends along its length and folds along its spine."""
    if b.solid:
        leaf(b, base, heading, pitch - droop / 2, length, width, cell)
        return
    out = np.array([math.cos(heading), math.sin(heading), 0.0])
    side = np.array([-math.sin(heading), math.cos(heading), 0.0])
    up = np.array([0.0, 0.0, 1.0])
    rows = []
    p = np.asarray(base, float)
    for i in range(segments + 1):
        t = i / segments
        spine = p.copy()
        half = side * width * 0.5 * math.cos(fold)
        drop = up * width * 0.5 * math.sin(fold)
        rows.append((t, [spine - half - drop, spine, spine + half - drop]))
        angle = pitch - droop * (t + 0.5 / segments)
        p = p + (out * math.cos(angle) + up * math.sin(angle)) * length / segments
    for i in range(segments):
        (ta, a), (tb, c) = rows[i], rows[i + 1]
        for k in range(2):
            points = [a[k], c[k], c[k + 1], a[k + 1]]
            uv = [(ta, k / 2), (tb, k / 2), (tb, (k + 1) / 2), (ta, (k + 1) / 2)]
            normals = [(q - centre) * (1, 1, 0.55) + up * 0.55 * length for q in points]
            shades = [(ao[0] + (ao[1] - ao[0]) * u, wind * u, tint) for u, _ in uv]
            b.face(points, [atlas_uv(cell, *q) for q in uv], normals, shades, "foliage")


def leaf(b, base, heading, pitch, length, width, cell):
    """The solid outline of a frond: about as much shade, without a texture."""
    base = np.asarray(base, float)
    out = np.array([math.cos(heading) * math.cos(pitch), math.sin(heading) * math.cos(pitch), math.sin(pitch)])
    side = np.array([-math.sin(heading), math.cos(heading), 0.0])
    # Needles cover a fifth of a spruce picture and a sixth of a pine one.
    # Spruce twigs are widest near the middle, pine tufts sit at the end.
    side *= width * (0.21 if cell == SPRUCE else 0.16)
    widest = 0.45 if cell == SPRUCE else 0.65
    points = [base, base + out * length * widest + side, base + out * length, base + out * length * widest - side]
    b.face(points, [(0, 0)] * 4, [(0, 0, 1)] * 4, [(1, 0, 0)] * 4, "shade")


# --- Plants -------------------------------------------------------------------

def spruce(rng, height, radius, detail, solid=False):
    b = Builder(solid)
    lean = rng.uniform(-0.15, 0.15)
    rings = 7 if detail else 2
    trunk = [(lean * (i / rings) ** 2, 0, height * i / rings - (0.3 if i == 0 else 0)) for i in range(rings + 1)]
    tube(b, trunk, [0.0135 * height * (1 - i / rings) ** 0.85 + 0.015 for i in range(rings + 1)],
         8 if detail else 4, "shade" if solid else "bark", ao=(0.7, 0.22), wind=0.15)
    count = 150 if detail else 38
    golden = math.pi * (3 - math.sqrt(5))
    for i in range(count):
        t = (i + 0.5) / count
        level = 0.09 + 0.89 * t ** 0.86
        z = height * level
        taper = (1 - level) ** 0.78
        length = max(radius * taper * rng.uniform(0.82, 1.12), 0.35)
        if level < 0.17:
            length *= 0.72
        if i % 3 == 2:  # Short inner growth hides the trunk.
            length *= 0.62
        x = lean * level ** 2
        frond(b, (x, 0, z), i * golden + rng.uniform(-0.3, 0.3),
              math.radians(-16 + 46 * level ** 1.5 + rng.uniform(-6, 6)), length,
              length * (0.95 if detail else 1.55) + 0.25, SPRUCE,
              2 if detail else 1, math.radians(50 if detail else 42), math.radians(20),
              (0.30, 0.72 + 0.28 * level), 0.5 + 0.5 * level, rng.random(), np.array((x, 0, z - 0.4)))
    # The leader at the very top.
    for k in range(2):
        frond(b, (lean, 0, height * 0.945), k * 1.57, math.radians(88), height * 0.07, 0.5, SPRUCE,
              1, 0.2, 0, (0.8, 1), 1, rng.random(), np.array((lean, 0, height * 0.9)))
    return b


def pine(rng, height, radius, detail, solid=False):
    b = Builder(solid)
    bend = rng.uniform(-0.5, 0.5)
    rings = 8 if detail else 3

    def stem(t):
        return np.array([bend * math.sin(t * 2.4), bend * 0.5 * t * t, height * t])
    trunk = [stem(i / rings) - (0, 0, 0.3 if i == 0 else 0) for i in range(rings + 1)]
    tube(b, trunk, [0.0115 * height * (1 - 0.88 * i / rings) for i in range(rings + 1)],
         9 if detail else 5, "shade" if solid else "bark", ao=(0.85, 0.6), wind=0.15)
    limbs = 26 if detail else 13
    golden = math.pi * (3 - math.sqrt(5))
    for i in range(limbs):
        t = (i + 0.5) / limbs
        level = 0.5 + 0.46 * t
        start = stem(level)
        heading = i * golden + rng.uniform(-0.4, 0.4)
        reach = radius * (0.25 + 0.6 * math.sin(math.pi * min(0.28 + 0.6 * t, 1))) * rng.uniform(0.75, 1.15)
        rise = math.radians(6 + 44 * t)
        out = np.array([math.cos(heading) * math.cos(rise), math.sin(heading) * math.cos(rise), math.sin(rise)])
        if detail:
            tube(b, [start, start + out * reach * 0.6], [0.055 * (1.2 - t), 0.02], 3, ao=(0.5, 0.6), wind=0.4)
        cards = 6 if detail else 3
        for j in range(cards):
            s = 0.3 + 0.55 * j / (cards - 1)
            turn = heading + rng.uniform(-1.0, 1.0) * (1.1 - 0.6 * s)
            size = radius * rng.uniform(0.5, 0.72) * (1.0 if detail else 1.5)
            frond(b, start + out * reach * s, turn, rise * 0.6 + rng.uniform(-0.15, 0.4), size, size * 1.05, PINE,
                  2 if detail else 1, math.radians(rng.uniform(20, 62)), 0.35,
                  (0.42, 0.75 + 0.25 * t), 0.9, rng.random(), stem(level * 0.96))
    return b


def fern(rng):
    b = Builder()
    for i in range(8):
        frond(b, (0, 0, 0.02), i * TAU / 8 + rng.uniform(-0.3, 0.3), math.radians(rng.uniform(52, 72)),
              rng.uniform(0.65, 0.95), 0.34, FERN, 3, 0.25, math.radians(75), (0.35, 1), 1, rng.random(),
              np.array((0, 0, -0.3)))
    return b


def shrub(rng):
    b = Builder()
    up = np.array((0, 0, 1.0))
    for i in range(5):
        angle = i * math.pi / 5 + rng.uniform(-0.2, 0.2)
        side = np.array([math.cos(angle), math.sin(angle), 0]) * 0.42
        shift = np.array([rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), -0.03])
        height = rng.uniform(0.48, 0.66)
        points = [shift - side, shift + side, shift + side + up * height, shift - side + up * height]
        b.face(points, [atlas_uv(SHRUB, *q) for q in ((0, 0), (1, 0), (1, 1), (0, 1))],
               [p * (1.5, 1.5, 0.6) + up * 0.7 for p in points],
               [(0.4, 0, 0.5), (0.4, 0, 0.5), (1, 0.8, 0.5), (1, 0.8, 0.5)], "foliage")
    return b


def grass(rng, blades, spread, tall):
    b = Builder()
    for _ in range(blades):
        angle, r = rng.uniform(0, TAU), spread * math.sqrt(rng.random())
        base = np.array([math.cos(angle) * r, math.sin(angle) * r, -0.03])
        lean = np.array([math.cos(angle), math.sin(angle), 0]) * rng.uniform(0.05, 0.5)
        turn = rng.uniform(0, TAU)
        side = np.array([math.cos(turn), math.sin(turn), 0]) * rng.uniform(0.006, 0.0105)
        height = tall * rng.uniform(0.5, 1.0)
        middle = base + (0, 0, height * 0.6) + lean * height * 0.35
        tip = base + (0, 0, height * (1 - 0.25 * np.linalg.norm(lean))) + lean * height
        normal = np.array((0, 0, 1.0)) + lean * 0.8
        tint = rng.random()
        low, mid, top = (0.35, 0, tint), (0.8, 0.45, tint), (1, 1, tint)
        b.face([base - side, base + side, middle + side * 0.8, middle - side * 0.8],
               [(0, 0), (1, 0), (1, 0.6), (0, 0.6)], [normal] * 4, [low, low, mid, mid], "grass")
        b.face([middle - side * 0.8, middle + side * 0.8, tip],
               [(0, 0.6), (1, 0.6), (0.5, 1)], [normal] * 3, [mid, mid, top], "grass")
    return b


def rock(seed, detail):
    from mathutils import Vector, noise
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3 if detail else 2, radius=1)
    obj = bpy.context.object
    b = Builder()
    offset = Vector((seed * 7.3, seed * 3.1, seed * 5.7))
    rng = random.Random(seed)
    cuts = [(Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 0.7))).normalized(), rng.uniform(0.55, 0.85))
            for _ in range(9)]
    moved = []
    for v in obj.data.vertices:
        p = v.co.copy()
        for normal, limit in cuts:  # Flat faces, like broken stone.
            over = p.dot(normal) - limit
            if over > 0:
                p -= normal * over * 0.9
        p *= 1 + 0.16 * noise.noise(p * 1.7 + offset) + 0.06 * noise.noise(p * 5 + offset)
        p.z *= 0.72
        moved.append(p)
    obj.data.vertices.foreach_set("co", [c for p in moved for c in p])
    obj.data.update()
    vertex_normals = [v.normal.copy() for v in obj.data.vertices]
    for polygon in obj.data.polygons:
        ids = polygon.vertices
        points = [moved[i] for i in ids]
        b.face(points, [(p.x * 0.5 + p.z * 0.3, p.y * 0.5 + p.z * 0.4) for p in points],
               [vertex_normals[i] * 0.6 + polygon.normal * 0.4 for i in ids],
               [(min(max(0.55 + 0.6 * p.z, 0.35), 1), 0, 0.5) for p in points], "rock")
    bpy.data.objects.remove(obj)
    return b


def log(b, start, end, radius, sides=10):
    start, end = np.asarray(start, float), np.asarray(end, float)
    tube(b, [start, (start + end) / 2, end], [radius, radius * 0.97, radius * 0.92], sides, ao=(0.85, 0.85))
    along = (end - start) / np.linalg.norm(end - start)
    for centre, r, facing in ((start, radius, -along), (end, radius * 0.92, along)):
        helper = np.array([0, 0, 1.0]) if abs(along[2]) < 0.8 else np.array([1.0, 0, 0])
        u = np.cross(facing, helper)
        u /= np.linalg.norm(u)
        v = np.cross(facing, u)
        ring = [(math.cos(TAU * s / sides), math.sin(TAU * s / sides)) for s in range(sides)]
        b.face([centre + u * x * r + v * y * r for x, y in ring], [(0.5 + x / 2, 0.5 + y / 2) for x, y in ring],
               [facing] * sides, [(0.95, 0, 0.5)] * sides, "wood")


def stump(rng):
    b = Builder()
    log(b, (0, 0, -0.2), (0.02, 0.01, 0.42), 0.27)
    for i in range(5):
        a = i * TAU / 5 + rng.uniform(-0.3, 0.3)
        d = np.array([math.cos(a), math.sin(a), 0])
        tube(b, [d * 0.16 + (0, 0, 0.2), d * 0.34 + (0, 0, 0.04), d * 0.6 - (0, 0, 0.1)], [0.11, 0.09, 0.03], 6, ao=(0.7, 0.5))
    return b


def log_pile(rng):
    b = Builder()
    for row, count in enumerate((6, 5, 4, 3)):
        for i in range(count):
            y = (i - (count - 1) / 2) * 0.43
            shift = rng.uniform(-0.18, 0.18)
            log(b, (-2.4 + shift, y, 0.2 + row * 0.365), (2.4 + shift, y, 0.2 + row * 0.365), rng.uniform(0.185, 0.215))
    return b


# --- Impostors ----------------------------------------------------------------

def preview_material(name, image, alpha):
    """Unlit material: colour x occlusion, for rendering impostors."""
    material = bpy.data.materials.new(name)
    if hasattr(material, "use_nodes"):
        material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    color = nodes.new("ShaderNodeVertexColor")
    color.layer_name = "Color"
    split = nodes.new("ShaderNodeSeparateColor")
    links.new(color.outputs[0], split.inputs[0])
    emit = nodes.new("ShaderNodeEmission")
    links.new(texture.outputs[0], emit.inputs[0])
    links.new(split.outputs[0], emit.inputs[1])
    result = emit.outputs[0]
    if alpha:
        mix, clear = nodes.new("ShaderNodeMixShader"), nodes.new("ShaderNodeBsdfTransparent")
        links.new(texture.outputs[1], mix.inputs[0])
        links.new(clear.outputs[0], mix.inputs[1])
        links.new(result, mix.inputs[2])
        result = mix.outputs[0]
    links.new(result, nodes.new("ShaderNodeOutputMaterial").inputs[0])
    return material


def frame_height(tree):
    """Picture height that fits the whole tree. Forest.gd uses the same rule."""
    points = np.array([v.co for v in tree.data.vertices])
    return max(points[:, 2].max(), 2 * np.hypot(points[:, 0], points[:, 1]).max()) * 1.01


def render_impostors(trees, name="impostors"):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 12
    scene.cycles.use_denoising = False
    scene.cycles.transparent_max_bounces = 48
    scene.cycles.max_bounces = 0
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 6
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.resolution_x, scene.render.resolution_y = 512, 1024
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    camera.data.type = "ORTHO"
    camera.data.clip_end = 200
    scene.collection.objects.link(camera)
    scene.camera = camera
    sheet = np.zeros((1024, 512 * len(trees), 4), np.float32)
    temporary = os.path.join(TEXTURES, "_impostor.png")
    for i, (tree, height) in enumerate(trees):
        for obj in scene.objects:
            obj.hide_render = obj is not tree
        camera.data.ortho_scale = height
        camera.location = (0, -60, height / 2)
        camera.rotation_euler = (math.radians(90), 0, 0)
        scene.render.filepath = temporary
        bpy.ops.render.render(write_still=True)
        image = bpy.data.images.load(temporary, check_existing=False)
        pixels = np.empty(512 * 1024 * 4, np.float32)
        image.pixels.foreach_get(pixels)
        pixels = pixels.reshape(1024, 512, 4)
        solid = pixels[..., 3] > 0.5
        pixels[pixels[..., 3] < 0.08, :3] = pixels[solid][:, :3].mean(axis=0)
        sheet[:, i * 512:(i + 1) * 512] = pixels
        bpy.data.images.remove(image)
    os.remove(temporary)
    save_image(name, sheet)
    for obj in scene.objects:
        obj.hide_render = False
    bpy.data.objects.remove(camera)


TAU = math.tau


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    foliage = make_atlas()
    bark = bpy.data.images.load(os.path.join(TEXTURES, "bark_albedo.webp"))
    bark.alpha_mode = "CHANNEL_PACKED"
    materials = {name: bpy.data.materials.new(name) for name in ("grass", "rock", "wood", "shade")}
    materials["bark"] = preview_material("bark", bark, False)
    materials["foliage"] = preview_material("foliage", foliage, True)

    trees = []
    for name, make, seed, height, radius in (
            ("spruce_a", spruce, 1, 17.0, 3.3), ("spruce_b", spruce, 2, 13.0, 2.9),
            ("pine_a", pine, 3, 19.0, 3.3), ("pine_b", pine, 4, 16.0, 3.4)):
        near = make(random.Random(seed), height, radius, True).build(name + "_near", materials)
        make(random.Random(seed), height, radius, False).build(name + "_mid", materials)
        make(random.Random(seed), height, radius, False, True).build(name + "_shade", materials)
        trees.append((near, frame_height(near)))
    render_impostors(trees)

    fern(random.Random(5)).build("fern", materials)
    shrub(random.Random(6)).build("shrub", materials)
    grass(random.Random(7), 15, 0.24, 0.42).build("grass_a", materials)
    grass(random.Random(8), 12, 0.18, 0.7).build("grass_b", materials)
    for i in range(3):
        rock(i + 1, True).build("rock_%s" % "abc"[i], materials)
    stump(random.Random(9)).build("stump", materials)
    log_pile(random.Random(10)).build("log_pile", materials)
    for obj in bpy.context.scene.objects:
        print("MESH %-14s %5d triangles" % (obj.name, sum(len(p.vertices) - 2 for p in obj.data.polygons)))

    # Godot supplies the real materials; only their names matter here.
    for name in ("bark", "foliage"):
        materials[name].node_tree.nodes.clear()
    bpy.ops.export_scene.gltf(filepath=os.path.join(MODELS, "forest.glb"), export_format="GLB",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_image_format="NONE", export_animations=False)
    print("DONE")


if __name__ == "__main__":
    main()
