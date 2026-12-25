"""Builds the cacti, bushes, boulders and driftwood of the desert.

Run: flatpak run org.blender.Blender -b --factory-startup -P blender/make_desert.py
Writes assets/models/desert.glb, assets/textures/desert_foliage.png and
assets/textures/desert_impostors.png. Uses the tools of make_forest.py.
"""
import math
import os
import random
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_forest import (  # noqa: E402
    CELL, MODELS, TAU, TEXTURES, Builder, Canvas, atlas_uv, grass, preview_material,
    render_impostors, rock, save_image, shade, tube, turned)

SPIKES, SAGE, TWIGS, SCRUB = (0, 0), (1, 0), (0, 1), (1, 1)  # Atlas cells.
UP = np.array((0, 0, 1.0))


# --- Foliage atlas ------------------------------------------------------------

def draw_spikes(rng):
    """Stiff blades that point away from the middle."""
    canvas = Canvas((0.10, 0.13, 0.06))
    for i in range(210):
        angle = rng.uniform(0, TAU)
        old = i < 60  # Dry ones lie underneath.
        color = (0.25, 0.17, 0.09) if old else (0.13, 0.18, 0.075)
        reach = rng.uniform(0.34, 0.485) * (0.9 if old else 1.0)
        middle = np.array([0.5, 0.5])
        light = 0.55 + 0.6 * i / 210
        canvas.stroke(middle + turned(angle, 0.03), middle + turned(angle, reach * 0.55), 9, 11,
                      shade(rng, [c * light * 0.8 for c in color], 0.12))
        canvas.stroke(middle + turned(angle, reach * 0.5), middle + turned(angle, reach), 11, 1.0,
                      shade(rng, [c * light for c in color], 0.12))
    return canvas


def bush(rng, base, wood, leaf, stems, bits, leaf_size, blossom=None):
    """A bush seen from the side, growing from the bottom edge."""
    canvas = Canvas(base)
    leaves = []
    for _ in range(stems):
        p = np.array([rng.uniform(0.42, 0.58), 0.0])
        angle = math.radians(90) - (p[0] - 0.5) * 9 + rng.uniform(-0.5, 0.5)
        width = rng.uniform(3.0, 5.0)
        for j in range(bits):
            q = p + turned(angle, rng.uniform(0.045, 0.075))
            if not (0.04 < q[0] < 0.96 and q[1] < 0.95):
                break
            canvas.stroke(p, q, width, width * 0.8, shade(rng, wood))
            width *= 0.8
            if j > 1:
                for side in (-1, 1):
                    end = q + turned(angle + side * rng.uniform(0.4, 1.0), rng.uniform(0.03, 0.07))
                    canvas.stroke(q, end, 1.8, 1.0, shade(rng, wood))
                    leaves += [(q + (end - q) * rng.uniform(0.2, 1.1), angle + rng.uniform(-1.4, 1.4)) for _ in range(5)]
            p, angle = q, angle + rng.uniform(-0.34, 0.34)
    rng.shuffle(leaves)
    for i, (p, angle) in enumerate(leaves):
        if leaf is None:
            continue
        color = [c * (0.6 + 0.6 * i / len(leaves)) for c in leaf]
        if blossom and rng.random() < 0.05:
            color = blossom
        canvas.stroke(p, p + turned(angle, leaf_size), 4.5, 2.0, shade(rng, color))
    return canvas


def make_atlas():
    atlas = np.zeros((CELL * 2, CELL * 2, 4), np.float32)
    drawings = (
        (SPIKES, draw_spikes),
        (SAGE, lambda r: bush(r, (0.19, 0.20, 0.13), (0.20, 0.15, 0.10), (0.27, 0.29, 0.20), 44, 12, 0.026)),
        (TWIGS, lambda r: bush(r, (0.26, 0.19, 0.12), (0.30, 0.22, 0.14), None, 40, 14, 0.02)),
        (SCRUB, lambda r: bush(r, (0.13, 0.15, 0.05), (0.15, 0.10, 0.06), (0.17, 0.20, 0.065), 34, 13, 0.02,
                               (0.55, 0.40, 0.05))))
    for seed, ((cx, cy), draw) in enumerate(drawings):
        canvas = draw(random.Random(seed + 31))
        block = atlas[cy * CELL:(cy + 1) * CELL, cx * CELL:(cx + 1) * CELL]
        block[..., :3] = np.clip(canvas.rgb, 0, 1) ** (1 / 2.2)
        block[..., 3] = canvas.alpha
    return save_image("desert_foliage", atlas)


# --- Cacti --------------------------------------------------------------------

def ribbed(b, path, radii, ribs, detail, ao=(1, 1)):
    """A fluted stem. UV.x counts the ribs, so the shader can draw them too."""
    path = [np.asarray(p, float) for p in path]
    sides = ribs * 2 if detail else 7
    material = "shade" if b.solid else "skin"
    rings = []
    helper = np.array([0.0, 1.0, 0.0])
    for i in range(len(path)):
        along = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
        along /= np.linalg.norm(along)
        u = np.cross(along, helper)
        u /= np.linalg.norm(u)
        v = np.cross(along, u)
        slope = (radii[max(i - 1, 0)] - radii[min(i + 1, len(path) - 1)]) / max(
            np.linalg.norm(path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]), 1e-4)
        ring = []
        for s in range(sides + 1):
            a = TAU * s / sides
            out = u * math.cos(a) + v * math.sin(a)
            deep = 0.84 if detail and s % 2 else 1.0
            ring.append((path[i] + out * radii[i] * deep, out + along * slope))
        rings.append(ring)
    travelled = 0.0
    for i in range(len(path) - 1):
        length = np.linalg.norm(path[i + 1] - path[i])
        low, high = travelled, travelled + length
        travelled = high
        for s in range(sides):
            corners = [(i, s, low), (i, s + 1, low), (i + 1, s + 1, high), (i + 1, s, high)]
            b.face([rings[r][k][0] for r, k, _ in corners],
                   [(k * ribs / sides, t) for _, k, t in corners],
                   [rings[r][k][1] for r, k, _ in corners],
                   [((ao[0] + (ao[1] - ao[0]) * r / (len(path) - 1)) * (0.62 if detail and k % 2 else 1.0), 0, 0.5)
                    for r, k, _ in corners], material)


def domed(heights, radius, foot=0.85):
    """Radii of a stem that is a little slimmer at its foot and round on top."""
    top = heights[-1]
    result = []
    for h in heights:
        body = foot + (1 - foot) * min(h / (top * 0.4), 1)
        left = max(top - h, 0)
        cap = math.sqrt(max(1 - (1 - min(left / (radius * 1.5), 1)) ** 2, 0))
        result.append(max(radius * body * cap, 0.004))
    return result


def column(rng, height, radius, arms, detail, solid=False):
    b = Builder(solid)
    steps = [0, .12, .3, .5, .7, .86, .93, .965, .985, 1] if detail else [0, .5, .9, .97, 1]
    heights = [height * s for s in steps]
    lean = rng.uniform(-0.12, 0.12)
    path = [(lean * (h / height) ** 2, 0, h - (0.35 if h == 0 else 0)) for h in heights]
    ribbed(b, path, domed(heights, radius), 13, detail, (0.75, 1))
    for i in range(arms):
        level = rng.uniform(0.36, 0.56) * height
        a = i * TAU / arms + rng.uniform(-0.5, 0.5)
        out = np.array([math.cos(a), math.sin(a), 0])
        size = radius * rng.uniform(0.62, 0.76)
        reach = radius + size + rng.uniform(0.18, 0.4)
        rise = rng.uniform(0.18, 0.4) * height
        foot = np.array([lean * (level / height) ** 2, 0, level])
        count = 5 if detail else 2
        bend = [foot + out * (reach * math.sin(math.pi / 2 * k / count)) + UP * (reach * 0.8 * (1 - math.cos(math.pi / 2 * k / count)))
                for k in range(count + 1)]
        tops = [.4, .75, .9, .96, 1] if detail else [.85, 1]
        path = bend + [bend[-1] + UP * rise * t for t in tops]
        lengths = np.concatenate([[0], np.cumsum([np.linalg.norm(path[k + 1] - path[k]) for k in range(len(path) - 1)])])
        ribbed(b, path, domed(list(lengths), size, 0.8), 10, detail, (0.7, 1))
    return b


def barrel(rng):
    b = Builder()
    for x, y, size in ((0, 0, 0.24), (0.36, 0.1, 0.16), (-0.08, 0.33, 0.12)):
        steps = [0, .3, .6, .82, .95, 1]
        tall = size * rng.uniform(1.7, 2.3)
        radii = [size * math.sqrt(max(1 - abs(2 * s * 0.9 - 0.75) ** 2.4 * 0.75, 0.0)) if s < 1 else 0.01 for s in steps]
        ribbed(b, [(x, y, tall * s - 0.03) for s in steps], radii, 12, True, (0.6, 1))
    return b


def paddles(rng):
    """Prickly pear: flat pads growing out of each other."""
    b = Builder()

    def pad(base, heading, pitch, size, depth):
        out = np.array([math.cos(heading) * math.cos(pitch), math.sin(heading) * math.cos(pitch), math.sin(pitch)])
        side = np.array([-math.sin(heading), math.cos(heading), 0])
        thick = np.cross(out, side) * size * 0.11
        centre = base + out * size * 0.5
        ring = []
        for k in range(10):
            a = TAU * k / 10
            wide = 0.40 + 0.06 * math.cos(a)
            ring.append(centre + out * size * 0.5 * math.cos(a) + side * size * wide * math.sin(a))
        for face in (-1, 1):
            for k in range(10):
                p, q = ring[k], ring[(k + 1) % 10]
                order = [centre + thick * face, p, q] if face > 0 else [centre + thick * face, q, p]
                b.face(order, [(0.5, 0.05), (0.35, 0.10), (0.35, 0.0)],
                       [thick * face / size * 9, *[(v - centre) / size + thick * face / size * 3 for v in order[1:]]],
                       [(1, 0, 0.5), (0.72, 0, 0.5), (0.72, 0, 0.5)], "skin")
        if depth > 0:
            for _ in range(rng.choice((1, 2, 2))):
                a = rng.uniform(-0.9, 0.9)
                tip = centre + out * size * 0.47 * math.cos(a) + side * size * 0.44 * math.sin(a)
                pad(tip, heading + rng.uniform(-0.9, 0.9), min(pitch + rng.uniform(-0.4, 0.5), 1.5), size * rng.uniform(0.7, 0.95), depth - 1)
    for i in range(5):
        a = i * TAU / 5 + rng.uniform(-0.4, 0.4)
        pad(np.array([math.cos(a) * 0.12, math.sin(a) * 0.12, -0.04]), a, rng.uniform(0.7, 1.35), rng.uniform(0.24, 0.32), 2)
    return b


# --- Yucca trees and bushes ---------------------------------------------------

def rosette(b, centre, size, cards, rng):
    """A ball of blades: pictures of a star at many angles through one point."""
    for i in range(cards):
        z = 1 - 2 * (i + 0.5) / cards * 0.5
        a = i * 2.4 + rng.uniform(-0.4, 0.4)
        flat = math.sqrt(max(1 - z * z, 0))
        normal = np.array([math.cos(a) * flat, math.sin(a) * flat, z])
        u = np.cross(normal, UP if abs(z) < 0.9 else np.array([1.0, 0, 0]))
        u /= np.linalg.norm(u)
        v = np.cross(normal, u)
        half = size * (0.58 if b.solid else 1.0) / 2
        corners = [centre - u * half - v * half, centre + u * half - v * half,
                   centre + u * half + v * half, centre - u * half + v * half]
        tint = rng.random()
        shades = [(0.55 + 0.45 * min(max((p[2] - centre[2]) / size + 0.6, 0), 1), 0.25, tint) for p in corners]
        b.face(corners, [atlas_uv(SPIKES, *q) for q in ((0, 0), (1, 0), (1, 1), (0, 1))],
               [(p - centre) + UP * size * 0.35 for p in corners], shades, "shade" if b.solid else "foliage")


def yucca(rng, height, forks, detail, solid=False):
    b = Builder(solid)
    bark = "shade" if solid else "bark"
    tips = []

    def grow(p, way, length, radius, left):
        bend = np.array([rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), 0.3])
        middle = p + way * length * 0.5
        end = middle + (way + bend) / np.linalg.norm(way + bend) * length * 0.5
        tube(b, [p, middle, end] if detail else [p, end], [radius, radius * 0.9, radius * 0.82] if detail else [radius, radius * 0.82],
             7 if detail else 4, bark, 0.6, (0.75, 0.6))
        if left == 0:
            tips.append((end, way))
            return
        first = rng.uniform(0, TAU)
        count = 3 if left == forks and rng.random() < 0.6 else 2
        for i in range(count):
            a = first + i * TAU / count + rng.uniform(-0.4, 0.4)
            out = np.array([math.cos(a), math.sin(a), rng.uniform(0.55, 1.3)])
            grow(end, out / np.linalg.norm(out), length * rng.uniform(0.55, 0.8), radius * 0.78, left - 1)
    grow(np.array([0, 0, -0.25]), np.array([rng.uniform(-0.08, 0.08), rng.uniform(-0.08, 0.08), 1.0]), height * 0.42, height * 0.034, forks)
    # The same random numbers as the detailed tree up to here, so both match.
    leaves = random.Random(5)
    for end, way in tips:
        size = height * leaves.uniform(0.21, 0.27)
        rosette(b, end + way * 0.12, size, 9 if detail else 3, leaves)
        if detail:
            rosette(b, end - way * size * 0.32, size * 0.72, 4, leaves)
    return b


def cards(rng, cell, width, height, count=5):
    b = Builder()
    for i in range(count):
        angle = i * math.pi / count + rng.uniform(-0.2, 0.2)
        side = np.array([math.cos(angle), math.sin(angle), 0]) * width * 0.5
        shift = np.array([rng.uniform(-0.12, 0.12) * width, rng.uniform(-0.12, 0.12) * width, -0.03])
        tall = height * rng.uniform(0.85, 1.12)
        points = [shift - side, shift + side, shift + side + UP * tall, shift - side + UP * tall]
        b.face(points, [atlas_uv(cell, *q) for q in ((0, 0), (1, 0), (1, 1), (0, 1))],
               [p * (1.5, 1.5, 0.6) + UP * 0.7 for p in points],
               [(0.45, 0, 0.5), (0.45, 0, 0.5), (1, 0.5, 0.5), (1, 0.5, 0.5)], "foliage")
    return b


# --- Stone and wood -----------------------------------------------------------

def boulder(seed, detail, wide, tall):
    b = rock(seed, detail)
    b.verts = [(x * wide, y, z * tall) for x, y, z in b.verts]
    b.normals = [(x / wide, y, z / tall) for x, y, z in b.normals]
    return b


def driftwood(rng):
    b = Builder()

    def limb(p, way, length, radius, left):
        points, radii = [p], [radius]
        for i in range(4):
            way = way + np.array([rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), rng.uniform(-0.12, 0.12)])
            way /= np.linalg.norm(way)
            points.append(points[-1] + way * length / 4)
            radii.append(radius * (1 - 0.23 * (i + 1)))
            if left and i in (1, 2):
                off = way + np.array([rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(0.3, 1.0)])
                limb(points[-1], off / np.linalg.norm(off), length * 0.45, radius * 0.5, left - 1)
        tube(b, points, radii, 7, "wood", 0.5, (0.8, 1))
    limb(np.array([-1.1, 0, 0.12]), np.array([1.0, 0, 0.05]), 2.5, 0.13, 2)
    return b


def frame_height(tree):
    """Picture height that fits the whole tree in a picture half as wide.
    ForestKit uses the same rule."""
    points = np.array([v.co for v in tree.data.vertices])
    return max(points[:, 2].max(), 4 * np.hypot(points[:, 0], points[:, 1]).max()) * 1.01


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    foliage = make_atlas()
    bark = bpy.data.images.load(os.path.join(TEXTURES, "bark_albedo.webp"))
    bark.alpha_mode = "CHANNEL_PACKED"
    skin = bpy.data.images.new("skin", 4, 4)
    skin.generated_color = (0.40, 0.46, 0.32, 1)  # Same tone as cactus.gdshader.
    materials = {name: bpy.data.materials.new(name) for name in ("grass", "rock", "wood", "shade")}
    materials["bark"] = preview_material("bark", bark, False)
    materials["skin"] = preview_material("skin", skin, False)
    materials["foliage"] = preview_material("foliage", foliage, True)

    trees = []
    for name, make, seed, args in (
            ("column_a", column, 1, (6.4, 0.27, 4)), ("column_b", column, 2, (4.3, 0.22, 2)),
            ("yucca_a", yucca, 3, (5.6, 3)), ("yucca_b", yucca, 4, (3.8, 2))):
        near = make(random.Random(seed), *args, True).build(name + "_near", materials)
        make(random.Random(seed), *args, False).build(name + "_mid", materials)
        make(random.Random(seed), *args, False, True).build(name + "_shade", materials)
        trees.append((near, frame_height(near)))
    render_impostors(trees, "desert_impostors")

    barrel(random.Random(5)).build("barrel", materials)
    paddles(random.Random(6)).build("paddles", materials)
    cards(random.Random(7), SAGE, 1.1, 0.78).build("sage", materials)
    cards(random.Random(8), TWIGS, 0.9, 0.62, 4).build("twigs", materials)
    cards(random.Random(9), SCRUB, 1.7, 1.45).build("scrub", materials)
    grass(random.Random(10), 17, 0.13, 0.46).build("tuft_a", materials)
    grass(random.Random(11), 13, 0.10, 0.62).build("tuft_b", materials)
    boulder(11, True, 1.25, 0.95).build("boulder_a", materials)
    boulder(14, True, 0.95, 1.3).build("boulder_b", materials)
    boulder(17, False, 1.2, 0.9).build("stone_a", materials)
    boulder(19, False, 0.9, 0.8).build("stone_b", materials)
    driftwood(random.Random(12)).build("driftwood", materials)
    for obj in bpy.context.scene.objects:
        print("MESH %-14s %5d triangles" % (obj.name, sum(len(p.vertices) - 2 for p in obj.data.polygons)))

    # Godot supplies the real materials; only their names matter here.
    for name in ("bark", "foliage", "skin"):
        materials[name].node_tree.nodes.clear()
    bpy.ops.export_scene.gltf(filepath=os.path.join(MODELS, "desert.glb"), export_format="GLB",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_image_format="NONE", export_animations=False)
    print("DONE")


main()
