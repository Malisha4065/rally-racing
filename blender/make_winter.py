"""Builds the frosted trees, bushes, boulders and marker poles of the mountain pass.

Run: flatpak run org.blender.Blender -b --factory-startup -P blender/make_winter.py
Writes assets/models/winter.glb, assets/textures/winter_foliage.png and
assets/textures/winter_impostors.png. Uses the tools of make_forest.py.
"""
import math
import os
import random
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_forest import (  # noqa: E402
    CELL, FERN as TWIGS, MODELS, PINE, SHRUB as BUSH, SPRUCE, TAU, TEXTURES, Builder, Canvas, atlas_uv,
    draw_pine, draw_spruce, frame_height, grass, log_pile, pine, preview_material, render_impostors, rock,
    save_image, shade, spruce, stump, tube, turned)


# --- Pictures -----------------------------------------------------------------

def soften(picture, reach):
    fx = np.fft.fftfreq(CELL)[None, :]
    fy = np.fft.fftfreq(CELL)[:, None]
    soft = np.exp(-2 * (np.pi * reach) ** 2 * (fx ** 2 + fy ** 2))
    return np.fft.ifft2(np.fft.fft2(picture) * soft).real


def lumps(seed, size):
    picture = soften(np.random.default_rng(seed).standard_normal((CELL, CELL)), size)
    return picture / picture.std()


def step(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def lay_snow(canvas, seed, share):
    """Snow settles in lumps where the twigs are close together, and leaves
    their dark tips sticking out. share: how much of the needles it covers."""
    canvas.rgb *= np.array((0.62, 0.74, 0.86), np.float32)  # Needles look darker and bluer in the cold.
    thick = soften(canvas.alpha, 9.0)
    pile = thick + lumps(seed, 11.0) * 0.13 + lumps(seed + 1, 3.0) * 0.10
    least = np.quantile(pile[canvas.alpha > 0.5], 1 - share)
    snow = step(least - 0.03, least + 0.08, pile)
    height = soften(snow * (0.6 + 0.4 * np.clip(pile - least, 0, 1)), 3.5)
    lit = np.clip((np.roll(height, 3, 0) - np.roll(height, -3, 0)) * 1.5 + (np.roll(height, 3, 1) - np.roll(height, -3, 1)) * 0.6, -1, 1)
    bright = np.clip(0.80 + 0.16 * lit + 0.05 * lumps(seed + 2, 2.0) * snow, 0.45, 0.97)
    white = bright[..., None] * np.array((0.93, 0.965, 1.0))
    # Hoar frost whitens every needle a little.
    frost = 0.16 * step(-0.6, 1.2, lumps(seed + 3, 30.0))[..., None]
    canvas.rgb = canvas.rgb * (1 - frost) + np.array((0.62, 0.70, 0.80)) * frost
    canvas.rgb = canvas.rgb * (1 - snow[..., None]) + white * snow[..., None]
    canvas.alpha = np.maximum(canvas.alpha, snow)
    return canvas


def draw_twigs(rng):
    """Thin bare stems, furred with frost."""
    canvas = Canvas((0.50, 0.55, 0.62))

    def grow(p, angle, length, width, left):
        steps = 7
        for i in range(steps):
            q = p + turned(angle, length / steps)
            canvas.stroke(p, q, width, width * 0.9, shade(rng, (0.13, 0.095, 0.075)))
            canvas.stroke(p + (0, 0.0016), q + (0, 0.0016), width * 0.75, width * 0.6, shade(rng, (0.72, 0.78, 0.86), 0.12))
            if left and i > 1 and rng.random() < 0.72:
                grow(q, angle + rng.choice((-1, 1)) * rng.uniform(0.35, 0.8), length * rng.uniform(0.32, 0.55), width * 0.6, left - 1)
            p, angle, width = q, angle + rng.uniform(-0.16, 0.16), width * 0.88
    for _ in range(17):
        x = rng.uniform(0.42, 0.58)
        grow(np.array([x, 0.0]), math.radians(90) - (x - 0.5) * 7.5 + rng.uniform(-0.2, 0.2), rng.uniform(0.6, 0.92), 4.2, 2)
    return canvas


def draw_bush(rng):
    """A low conifer bush, bent under its snow."""
    canvas = Canvas((0.05, 0.075, 0.05))
    for _ in range(46):
        p = np.array([rng.uniform(0.3, 0.7), 0.0])
        angle = math.radians(90) - (p[0] - 0.5) * 4.4 + rng.uniform(-0.25, 0.25)
        for _ in range(rng.randint(7, 13)):
            q = p + turned(angle, 0.055)
            canvas.stroke(p, q, 2.4, 2, (0.12, 0.08, 0.05))
            for _ in range(15):
                s = p + (q - p) * rng.random()
                canvas.stroke(s, s + turned(angle + rng.choice((-1, 1)) * rng.uniform(0.4, 1.0), rng.uniform(0.02, 0.034)),
                              2.0, 0.8, shade(rng, (0.075, 0.125, 0.055)))
            p, angle = q, angle + rng.uniform(-0.2, 0.2)
    return canvas


def make_atlas():
    atlas = np.zeros((CELL * 2, CELL * 2, 4), np.float32)
    drawings = (
        (SPRUCE, lambda: lay_snow(draw_spruce(random.Random(11)), 51, 0.40)),
        (PINE, lambda: lay_snow(draw_pine(random.Random(12)), 61, 0.46)),
        (TWIGS, lambda: draw_twigs(random.Random(23))),
        (BUSH, lambda: lay_snow(draw_bush(random.Random(24)), 71, 0.42)),
    )
    for (cx, cy), draw in drawings:
        canvas = draw()
        block = atlas[cy * CELL:(cy + 1) * CELL, cx * CELL:(cx + 1) * CELL]
        block[..., :3] = np.clip(canvas.rgb, 0, 1) ** (1 / 2.2)
        block[..., 3] = canvas.alpha
    return save_image("winter_foliage", atlas)


# --- Models -------------------------------------------------------------------

def cards(rng, cell, width, height, count):
    """Upright pictures crossed through one another."""
    b = Builder()
    up = np.array((0, 0, 1.0))
    for i in range(count):
        angle = i * math.pi / count + rng.uniform(-0.2, 0.2)
        side = np.array([math.cos(angle), math.sin(angle), 0]) * width / 2
        shift = np.array([rng.uniform(-0.1, 0.1) * width, rng.uniform(-0.1, 0.1) * width, -0.05])
        tall = height * rng.uniform(0.85, 1.12)
        points = [shift - side, shift + side, shift + side + up * tall, shift - side + up * tall]
        b.face(points, [atlas_uv(cell, *q) for q in ((0, 0), (1, 0), (1, 1), (0, 1))],
               [p * (1.5, 1.5, 0.6) + up * 0.9 for p in points],
               [(0.6, 0, 0.5), (0.6, 0, 0.5), (1, 0.6, 0.5), (1, 0.6, 0.5)], "foliage")
    return b


def boulder(seed, wide, tall):
    b = rock(seed, True)
    b.verts = [(x * wide, y, z * tall) for x, y, z in b.verts]
    b.normals = [(x / wide, y, z / tall) for x, y, z in b.normals]
    return b


def pole():
    """Shows where the road is when snow hides it. Its parts are told apart by
    colour: red is black paint, green is a reflector, neither is orange."""
    b = Builder()

    def part(low, high, radius, color):
        first = len(b.colors)
        tube(b, [(0, 0, low), (0, 0, high)], [radius, radius], 8, "pole")
        b.colors[first:] = [color] * (len(b.colors) - first)
        b.face([(math.cos(TAU * s / 8) * radius, math.sin(TAU * s / 8) * radius, high) for s in range(8)],
               [(0, 0)] * 8, [(0, 0, 1)] * 8, [color] * 8, "pole")
    part(-0.6, 1.62, 0.030, (0, 0, 0))
    part(1.62, 1.80, 0.031, (0, 1, 0))
    part(1.80, 2.02, 0.030, (0, 0, 0))
    part(2.02, 2.30, 0.031, (1, 0, 0))
    return b


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    foliage = make_atlas()
    bark = bpy.data.images.load(os.path.join(TEXTURES, "bark_albedo.webp"))
    bark.alpha_mode = "CHANNEL_PACKED"
    materials = {name: bpy.data.materials.new(name) for name in ("grass", "rock", "wood", "shade", "pole")}
    materials["bark"] = preview_material("bark", bark, False)
    materials["foliage"] = preview_material("foliage", foliage, True)

    trees = []
    for name, make, seed, height, radius in (
            ("spruce_a", spruce, 21, 18.0, 2.9), ("spruce_b", spruce, 22, 12.5, 2.4),
            ("pine_a", pine, 23, 16.5, 3.2), ("pine_b", pine, 24, 13.0, 3.1)):
        near = make(random.Random(seed), height, radius, True).build(name + "_near", materials)
        make(random.Random(seed), height, radius, False).build(name + "_mid", materials)
        make(random.Random(seed), height, radius, False, True).build(name + "_shade", materials)
        trees.append((near, frame_height(near)))
    render_impostors(trees, "winter_impostors")

    cards(random.Random(5), TWIGS, 1.5, 1.5, 4).build("twigs", materials)
    cards(random.Random(6), BUSH, 1.5, 0.95, 5).build("bush", materials)
    grass(random.Random(7), 11, 0.12, 0.55).build("straw", materials)
    for i, (seed, wide, tall) in enumerate(((31, 1.25, 0.95), (34, 0.95, 1.25), (37, 1.1, 0.8))):
        boulder(seed, wide, tall).build("boulder_" + "abc"[i], materials)
    stump(random.Random(9)).build("stump", materials)
    log_pile(random.Random(10)).build("log_pile", materials)
    pole().build("pole", materials)
    for obj in bpy.context.scene.objects:
        print("MESH %-14s %5d triangles" % (obj.name, sum(len(p.vertices) - 2 for p in obj.data.polygons)))

    # Godot supplies the real materials; only their names matter here.
    for name in ("bark", "foliage"):
        materials[name].node_tree.nodes.clear()
    bpy.ops.export_scene.gltf(filepath=os.path.join(MODELS, "winter.glb"), export_format="GLB",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_image_format="NONE", export_animations=False)
    print("DONE")


main()
