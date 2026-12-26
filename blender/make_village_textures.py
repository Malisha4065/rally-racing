"""Generates the wall textures of the mountain village and the snow gallery.

Run: flatpak run org.blender.Blender -b --factory-startup -P blender/make_village_textures.py
"""
import os
import sys

import numpy as np

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from tiling import SIZE, U, V, blur, mix, noise, save, step


def planks():
    """Eight weathered boards, one above another, nailed at the joints."""
    rows = 8
    row = np.floor(V * rows).astype(int)
    across = V * rows - row
    rng = np.random.default_rng(51)
    tone = rng.uniform(-1, 1, rows)[row]
    shift = rng.random(rows)[row]
    joint = np.abs((U + shift) % 1.0 - 0.5)
    grain = np.zeros((SIZE, SIZE))
    lines = noise(52, 0.7, 4, 420, (22.0, 1.0))
    for k in range(rows):
        grain = np.where(row == k, np.roll(lines, int(shift[k * SIZE // rows, 0] * SIZE), 1), grain)
    knots = np.clip(noise(53, 0.6, 10, 40, (1.6, 1.0)) - 0.72, 0, 1) * 3
    gap = np.minimum(across, 1 - across)
    seam = 1 - step(0.02, 0.075, gap)
    end = 1 - step(0.0008, 0.0028, joint)
    height = 0.75 + grain * 0.10 - seam * 0.7 - end * 0.6 + (across - 0.5) * 0.16 - knots * 0.1
    rgb = mix((0.20, 0.125, 0.075), (0.42, 0.29, 0.19), np.clip(0.5 + grain * 0.34 + tone * 0.26, 0, 1))
    grey = step(-0.2, 0.9, noise(54, 1.5, 1, 12, (0.5, 1.2)))  # Silvered by the weather.
    rgb = mix(rgb, (0.36, 0.34, 0.32), grey * 0.42)
    rgb *= (1 - 0.72 * np.maximum(seam, end))[..., None] * (1 - 0.35 * np.clip(knots, 0, 1))[..., None]
    save("planks", rgb, height, 0.80 + grain * 0.06, 14)


def masonry():
    """A wall of rough stones of different widths, laid in rows."""
    rows = 9
    rng = np.random.default_rng(61)
    wave = noise(62, 1.8, 2, 14) * 0.012
    v = (V + wave) % 1.0
    row = np.floor(v * rows).astype(int) % rows
    edge_v = np.minimum(v * rows % 1.0, 1 - v * rows % 1.0) / rows
    edge_u = np.ones((SIZE, SIZE))
    tone = np.zeros((SIZE, SIZE))
    bulge = np.zeros((SIZE, SIZE))
    u = (U + noise(63, 1.6, 3, 24) * 0.010) % 1.0
    for k in range(rows):
        cuts = np.sort((np.arange(6) + rng.uniform(-0.28, 0.28, 6)) / 6 + rng.random()) % 1.0
        cuts.sort()
        inside = row == k
        for i in range(6):
            left, right = cuts[i], cuts[(i + 1) % 6] + (1 if i == 5 else 0)
            shade, lift = rng.random(), rng.uniform(0.6, 1.0)
            for turn in (0, 1):
                here = inside & (u + turn >= left) & (u + turn < right)
                near = np.minimum(u + turn - left, right - u - turn)
                edge_u = np.where(here, near, edge_u)
                tone = np.where(here, shade, tone)
                bulge = np.where(here, lift, bulge)
    # Rounded corners: the two edges count together.
    edge = np.minimum(np.minimum(edge_u, edge_v), np.hypot(np.minimum(edge_u, 0.03), np.minimum(edge_v, 0.03)) * 0.8)
    rough = noise(64, 1.1, 6, 300)
    stone = step(0.003, 0.021, edge + rough * 0.0035)
    height = stone * (0.55 + 0.35 * bulge) + rough * 0.12 * stone
    rgb = mix((0.20, 0.205, 0.215), (0.43, 0.415, 0.39), np.clip(tone * 0.8 + 0.1 + rough * 0.28, 0, 1))
    rgb = mix(np.broadcast_to((0.13, 0.125, 0.12), rgb.shape), rgb, stone)
    save("masonry", rgb, height, 0.88 - stone * 0.06, 26)


def concrete():
    """Cast in wide boards, streaked by melt water and stained with rust."""
    boards = 7
    row = np.floor(V * boards).astype(int)
    seam = 1 - step(0.004, 0.028, np.minimum(V * boards % 1.0, 1 - V * boards % 1.0))
    tone = np.random.default_rng(71).uniform(-1, 1, boards)[row]
    soft = noise(72, 1.6, 1, 40)
    grit = noise(73, 0.3, 60, 480)
    pits = np.clip(noise(74, 0.5, 40, 200) - 0.62, 0, 1) * 2.4
    streak = step(0.05, 0.75, noise(75, 1.3, 3, 90, (1.0, 7.0)))
    rust = step(0.55, 0.9, noise(76, 1.4, 2, 50, (1.0, 4.5)))
    height = 0.7 + soft * 0.10 + grit * 0.05 - seam * 0.25 - pits * 0.3
    rgb = mix((0.27, 0.275, 0.28), (0.46, 0.455, 0.44), np.clip(0.5 + soft * 0.3 + tone * 0.13 + grit * 0.10, 0, 1))
    rgb *= (1 - 0.42 * streak)[..., None]
    rgb = mix(rgb, (0.27, 0.15, 0.085), rust * 0.35)
    rgb *= (1 - 0.3 * seam - 0.35 * np.clip(pits, 0, 1))[..., None]
    save("concrete", rgb, height, 0.84 - streak * 0.18, 9)


planks()
masonry()
concrete()
