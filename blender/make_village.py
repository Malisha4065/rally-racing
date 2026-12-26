"""Builds the houses, chapel, fences and straw bales of the mountain village.

Run: flatpak run org.blender.Blender -b --factory-startup -P blender/make_village.py
Writes assets/models/village.glb. Fronts face -Y here, which is +Z in the game.
UVs are in metres. Colour: R = occlusion, G = paint tint, B = random.
"""
import math
import os
import random
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_forest import MODELS, Builder, tube  # noqa: E402

UP = np.array((0, 0, 1.0))
FOOT = -3.6  # Cellars reach this deep, for houses on a slope.


def quad(b, points, mat, ao=(1, 1, 1, 1), tint=0.0, chance=0.5, turned=False):
    points = [np.asarray(p, float) for p in points]
    normal = np.cross(points[1] - points[0], points[-1] - points[0])
    normal /= np.linalg.norm(normal)
    if abs(normal[2]) > 0.95:
        uv = [(p[0], p[1]) for p in points]
    else:
        side = np.cross(UP, normal)
        side /= np.linalg.norm(side)
        rise = np.cross(normal, side)
        uv = [(p @ side, p @ rise) for p in points]
    if turned:
        uv = [(v, u) for u, v in uv]
    b.face(points, uv, [normal] * len(points), [(a, tint, chance) for a in ao[:len(points)]], mat)


def box(b, low, high, mat, ao=(1, 1), tint=0.0, chance=0.5, skip="", turned=False):
    """ao: occlusion at the bottom and at the top."""
    x0, y0, z0 = low
    x1, y1, z1 = high
    d, u = ao
    sides = {
        "front": [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)],
        "right": [(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)],
        "back": [(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)],
        "left": [(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)],
    }
    for name, points in sides.items():
        if name not in skip:
            quad(b, points, mat, (d, d, u, u), tint, chance, turned)
    if "top" not in skip:
        quad(b, [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], mat, (u,) * 4, tint, chance, turned)
    if "bottom" not in skip:
        quad(b, [(x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0)], mat, (d,) * 4, tint, chance, turned)


def slab(b, a, c, y0, y1, thick, mat, ao=1.0):
    """A sloping board from a to c, both (x, z), running from y0 to y1."""
    (xa, za), (xc, zc) = a, c
    n = np.array([-(zc - za), xc - xa])
    n = n / np.linalg.norm(n) * thick
    if n[1] < 0:
        n = -n
    p = lambda x, z, y: (x, y, z)  # noqa: E731
    top = [(xa + n[0], za + n[1]), (xc + n[0], zc + n[1])]
    low = [(xa, za), (xc, zc)]
    if xa > xc:
        top.reverse()
        low.reverse()
    quad(b, [p(*top[0], y0), p(*top[1], y0), p(*top[1], y1), p(*top[0], y1)], mat, (ao,) * 4)
    quad(b, [p(*low[0], y1), p(*low[1], y1), p(*low[1], y0), p(*low[0], y0)], mat, (0.45,) * 4)
    quad(b, [p(*low[0], y0), p(*low[1], y0), p(*top[1], y0), p(*top[0], y0)], mat, (0.8, 0.8, 1, 1))
    quad(b, [p(*low[1], y1), p(*low[0], y1), p(*top[0], y1), p(*top[1], y1)], mat, (0.8, 0.8, 1, 1))
    quad(b, [p(*low[0], y1), p(*low[0], y0), p(*top[0], y0), p(*top[0], y1)], mat, (0.8, 0.8, 1, 1))
    quad(b, [p(*low[1], y0), p(*low[1], y1), p(*top[1], y1), p(*top[1], y0)], mat, (0.8, 0.8, 1, 1))


def snow_sheet(b, half, eave, ridge, y0, y1, thick, rng):
    """Deep snow on a roof whose ridge runs along Y, thicker than it looks:
    rounded at the edges and hanging a little over the eaves."""
    steps = 7
    rows = 9
    edge = [0.25, 0.72, 0.94, 1.0, 1.0, 1.0, 0.92]
    wobble = [[rng.uniform(-0.05, 0.05) for _ in range(rows + 1)] for _ in range(steps * 2 + 1)]
    out = half + 0.10

    def spot(i, k):
        s = abs(i) / steps  # 0 at the ridge, 1 at the eave.
        x = out * i / steps
        z = ridge - (ridge - eave) * abs(x) / half
        deep = thick * (edge[steps - abs(i)] if abs(i) else 0.90) if s < 1 else 0.0
        t = k / rows
        ends = 0.35 if k in (0, rows) else 1.0
        return np.array((x, y0 - 0.08 + (y1 - y0 + 0.16) * t, z + deep * ends + (wobble[i + steps][k] if deep and ends == 1 else 0) + 0.02))
    grid = {(i, k): spot(i, k) for i in range(-steps, steps + 1) for k in range(rows + 1)}

    def normal(i, k):
        a = grid[min(i + 1, steps), k] - grid[max(i - 1, -steps), k]
        c = grid[i, min(k + 1, rows)] - grid[i, max(k - 1, 0)]
        return np.cross(a, c)
    for i in range(-steps, steps):
        for k in range(rows):
            ids = [(i, k), (i + 1, k), (i + 1, k + 1), (i, k + 1)]
            b.face([grid[q] for q in ids], [(grid[q][0], grid[q][1]) for q in ids], [normal(*q) for q in ids],
                   [(1, 0, 0.5)] * 4, "snow")
    # The cut face at both ends and along the eaves.
    for k, way in ((0, 1), (rows, -1)):
        for i in range(-steps, steps):
            low = [np.array((grid[q, k][0], grid[q, k][1], ridge - (ridge - eave) * abs(grid[q, k][0]) / half)) for q in (i, i + 1)]
            points = [low[0], low[1], grid[i + 1, k], grid[i, k]]
            quad(b, points if way > 0 else points[::-1], "snow", (0.8,) * 4)


def icicles(b, x, z, y0, y1, rng):
    y = y0 + rng.uniform(0.1, 0.5)
    while y < y1 - 0.1:
        for _ in range(rng.randint(2, 6)):
            size = rng.uniform(0.12, 0.6) ** 1.2
            tube(b, [(x, y, z + 0.03), (x, y, z - size)], [0.012 + size * 0.03, 0.002], 4, "ice")
            y += rng.uniform(0.07, 0.2)
        y += rng.uniform(0.3, 1.5)


def window(b, centre, width, height, facing, tint, lit, shutters=True):
    """facing: 'front', 'back', 'left' or 'right'."""
    turn = {"front": 0, "right": 1, "back": 2, "left": 3}[facing]
    c, s = [(1, 0), (0, 1), (-1, 0), (0, -1)][turn]
    first = len(b.verts), len(b.normals)
    w, h = width / 2, height / 2
    box(b, (-w - 0.09, -0.07, -h - 0.09), (w + 0.09, 0.02, -h), "paint", tint=0.0, skip="back")
    box(b, (-w - 0.09, -0.07, h), (w + 0.09, 0.02, h + 0.09), "paint", tint=0.0, skip="back")
    for side in (-1, 1):
        x = side * (w + 0.045)
        box(b, (x - 0.045, -0.07, -h), (x + 0.045, 0.02, h), "paint", tint=0.0, skip="back")
    box(b, (-0.025, -0.05, -h), (0.025, 0.0, h), "paint", skip="back")
    box(b, (-w, -0.05, 0.12 * height), (w, 0.0, 0.12 * height + 0.05), "paint", skip="back")
    quad(b, [(-w, -0.012, -h), (w, -0.012, -h), (w, -0.012, h), (-w, -0.012, h)], "window", (lit,) * 4)
    # Snow on the sill.
    box(b, (-w - 0.12, -0.16, -h - 0.09), (w + 0.12, 0.0, -h - 0.01), "snow", skip="back")
    if shutters:
        for side in (-1, 1):
            x = side * (w + 0.09 + width * 0.25)
            box(b, (x - width * 0.25, -0.06, -h - 0.04), (x + width * 0.25, 0.0, h + 0.04), "paint", (0.9, 0.75), tint, skip="back")
    cx, cy, cz = centre
    b.verts[first[0]:] = [(cx + x * c - y * s, cy + x * s + y * c, cz + z) for x, y, z in b.verts[first[0]:]]
    b.normals[first[1]:] = [(x * c - y * s, x * s + y * c, z) for x, y, z in b.normals[first[1]:]]


def door(b, x, y, z, width, height, tint):
    box(b, (x - width / 2 - 0.12, y - 0.08, z), (x + width / 2 + 0.12, y + 0.02, z + height + 0.12), "wood", skip="back bottom")
    box(b, (x - width / 2, y - 0.11, z + 0.02), (x + width / 2, y, z + height), "paint", (0.9, 0.7), tint, skip="back bottom")
    box(b, (x - width * 0.32, y - 0.125, z + height * 0.55), (x + width * 0.32, y - 0.1, z + height * 0.85), "window", (0.6, 0.6), skip="back")


def gable(b, half, y0, y1, low, eave, ridge, mat, ao=0.62):
    """Walls of a house whose ridge runs along Y. They darken under the eaves."""
    for z0, z1, d, u in ((low, eave - 0.9, 1.0, 1.0), (eave - 0.9, eave, 1.0, ao)):
        box(b, (-half, y0, z0), (half, y1, z1), mat, (d, u), skip="top bottom")
    for y, way in ((y0, 1), (y1, -1)):
        points = [(-half, y, eave), (half, y, eave), (0, y, ridge)]
        quad(b, points if way > 0 else [points[1], points[0], points[2]], mat, (ao + 0.2, ao + 0.2, 0.55))


def roof(b, half, y0, y1, eave, ridge, over, ends, rng, snow=0.42, thick=0.16):
    slope = (ridge - eave) / half
    reach = half + over
    low = eave - slope * over
    for side in (-1, 1):
        slab(b, (0, ridge), (side * reach, low), y0 - ends, y1 + ends, thick, "wood")
        icicles(b, side * (reach + 0.02), low + 0.05, y0 - ends, y1 + ends, rng)
    # Rafters that show under the overhang.
    count = int((y1 - y0 + ends * 2) / 1.1)
    for i in range(count + 1):
        y = y0 - ends + 0.12 + (y1 - y0 + ends * 2 - 0.24) * i / count
        for side in (-1, 1):
            slab(b, (side * (half - 0.05), eave + slope * 0.05 - 0.17), (side * (reach - 0.06), low + slope * 0.06 - 0.17), y - 0.06, y + 0.06, 0.15, "wood")
    snow_sheet(b, reach, low + thick * 1.1, ridge + thick * 1.1, y0 - ends, y1 + ends, snow, rng)


def chimney(b, x, y, z0, z1, rng):
    box(b, (x - 0.38, y - 0.38, z0), (x + 0.38, y + 0.38, z1), "stone", (0.8, 1), skip="bottom")
    box(b, (x - 0.46, y - 0.46, z1), (x + 0.46, y + 0.46, z1 + 0.12), "stone")
    box(b, (x - 0.42, y - 0.42, z1 + 0.12), (x + 0.42, y + 0.42, z1 + 0.32), "snow", skip="bottom")


def drift(b, half, y0, y1, rng):
    """Snow swept up against the foot of the walls."""
    ring = []
    corners = [(-half, y0), (half, y0), (half, y1), (-half, y1)]
    for i in range(4):
        (xa, ya), (xb, yb) = corners[i], corners[(i + 1) % 4]
        length = math.hypot(xb - xa, yb - ya)
        steps = int(length / 1.1)
        for k in range(steps):
            t = k / steps
            nx, ny = (yb - ya) / length, -(xb - xa) / length
            ring.append((xa + (xb - xa) * t, ya + (yb - ya) * t, nx, ny, rng.uniform(0.10, 0.42), rng.uniform(0.7, 1.5), k == 0))
    for i in range(len(ring)):
        a, c = ring[i], ring[(i + 1) % len(ring)]
        points, normals = [], []
        for x, y, nx, ny, tall, wide, corner in (a, c):
            points += [(x + nx * wide, y + ny * wide, -0.25), (x + nx * 0.01, y + ny * 0.01, tall)]
            normals += [np.array((nx * 0.4, ny * 0.4, 1.0)), np.array((nx * 0.8, ny * 0.8, 1.0))]
        order = [0, 2, 3, 1]
        b.face([points[k] for k in order], [(points[k][0], points[k][1]) for k in order], [normals[k] for k in order],
               [(1, 0, 0.5)] * 4, "snow")


def corner_posts(b, half, y0, y1, low, high):
    for x in (-half, half):
        for y in (y0, y1):
            box(b, (x - 0.11, y - 0.11, low), (x + 0.11, y + 0.11, high), "wood", (1, 0.65), skip="top bottom")


def chalet(rng):
    """Two floors: stone below, boards above, with a balcony over the road."""
    b = Builder()
    half, y0, y1, eave, ridge = 4.4, -4.0, 4.6, 5.0, 7.3
    box(b, (-half, y0, FOOT), (half, y1, 2.5), "stone", (1, 1), skip="top bottom")
    box(b, (-half - 0.12, y0 - 0.12, 2.42), (half + 0.12, y1 + 0.12, 2.62), "wood", (0.7, 0.9))
    gable(b, half, y0, y1, 2.6, eave, ridge, "planks")
    corner_posts(b, half, y0, y1, 2.6, eave)
    roof(b, half, y0, y1, eave, ridge, 1.15, 1.3, rng)
    # Balcony.
    box(b, (-half + 0.3, y0 - 1.15, 2.55), (half - 0.3, y0, 2.70), "wood", (0.6, 0.85))
    for i in range(29):
        x = -half + 0.38 + (half * 2 - 0.76) * i / 28
        box(b, (x - 0.055, y0 - 1.12, 2.70), (x + 0.055, y0 - 1.06, 3.58), "paint", (0.85, 1), 1.0, skip="top bottom")
    box(b, (-half + 0.3, y0 - 1.17, 3.56), (half - 0.3, y0 - 1.01, 3.66), "wood")
    box(b, (-half + 0.32, y0 - 1.17, 3.66), (half - 0.32, y0 - 1.02, 3.76), "snow", skip="bottom")
    box(b, (-half + 0.3, y0 - 0.95, 2.70), (half - 0.3, y0 - 0.2, 2.80), "snow", (0.75, 0.75), skip="bottom")
    for x in (-half + 0.4, half - 0.4):
        box(b, (x - 0.07, y0 - 1.1, 0), (x + 0.07, y0 - 0.96, 2.55), "wood", (0.9, 0.6), skip="top bottom")
    for x in (-2.6, 0, 2.6):
        window(b, (x, y0, 4.0), 1.0, 1.2, "front", 1.0, 0.95 if x == 0 else 0.55)
    window(b, (0, y0, 5.95), 0.8, 0.8, "front", 1.0, 0.3, False)
    door(b, -1.6, y0, 0, 1.05, 2.05, 1.0)
    window(b, (1.6, y0, 1.3), 1.2, 1.05, "front", 1.0, 0.9)
    for facing, x in (("left", -half), ("right", half)):
        for y in (-1.8, 1.8):
            window(b, (x, y, 3.85), 1.0, 1.2, facing, 1.0, 0.6 if y > 0 else 0.35)
        window(b, (x, 0.0, 1.3), 0.9, 0.9, facing, 1.0, 0.3, False)
    chimney(b, 1.7, 1.6, 5.6, 8.2, rng)
    drift(b, half, y0, y1, rng)
    return b


def cabin(rng):
    """One floor of boards on a low stone base."""
    b = Builder()
    half, y0, y1, eave, ridge = 3.3, -3.0, 3.6, 2.75, 5.2
    box(b, (-half - 0.08, y0 - 0.08, FOOT), (half + 0.08, y1 + 0.08, 0.55), "stone", skip="bottom")
    gable(b, half, y0, y1, 0.55, eave, ridge, "planks")
    corner_posts(b, half, y0, y1, 0.55, eave)
    roof(b, half, y0, y1, eave, ridge, 0.85, 0.95, rng, 0.48)
    door(b, -1.35, y0, 0.55, 0.95, 1.95, 1.0)
    box(b, (-2.2, y0 - 0.9, FOOT), (-0.5, y0, 0.42), "stone", skip="bottom back")
    window(b, (1.25, y0, 1.75), 1.15, 1.0, "front", 1.0, 0.95)
    window(b, (0, y0, 3.75), 0.75, 0.7, "front", 1.0, 0.5, False)
    window(b, (half, 0.4, 1.75), 1.0, 1.0, "right", 1.0, 0.8)
    window(b, (-half, 0.4, 1.75), 1.0, 1.0, "left", 1.0, 0.3)
    chimney(b, -1.2, 0.8, 3.6, 6.0, rng)
    # Firewood stacked along the wall.
    for i in range(11):
        for k in range(6):
            y, z = -1.9 + i * 0.21 - 1.0, 0.0 + k * 0.17
            r = rng.uniform(0.07, 0.095)
            x = half + 0.10
            tube(b, [(x, y + 0.9, z), (x + 0.42 + rng.uniform(-0.05, 0.05), y + 0.9, z)], [r, r], 5, "wood", ao=(0.5, 0.8))
            end = x + 0.42
            ring = [(end, y + 0.9 + math.cos(math.tau * s / 5) * r, z + math.sin(math.tau * s / 5) * r) for s in range(5)]
            b.face(ring, [(0, 0)] * 5, [(1, 0, 0)] * 5, [(0.95, 0.3, rng.random())] * 5, "cut")
    drift(b, half + 0.08, y0 - 0.08, y1 + 0.08, rng)
    return b


def barn(rng):
    """A long hay barn standing side on to the road."""
    b = Builder()
    first = Builder()
    half, y0, y1, eave, ridge = 3.4, -5.6, 5.6, 3.6, 6.1
    box(first, (-half - 0.06, y0 - 0.06, FOOT), (half + 0.06, y1 + 0.06, 0.9), "stone", skip="bottom")
    gable(first, half, y0, y1, 0.9, eave, ridge, "planks")
    corner_posts(first, half, y0, y1, 0.9, eave)
    roof(first, half, y0, y1, eave, ridge, 0.9, 0.8, rng, 0.52)
    # Turned a quarter, so the long side with the gate faces the road.
    first.verts = [(-y, x, z) for x, y, z in first.verts]
    first.normals = [(-y, x, z) for x, y, z in first.normals]
    b.__dict__.update(first.__dict__)
    box(b, (-1.7, -half - 0.12, -0.1), (1.7, -half, 3.0), "wood", (0.9, 0.7), skip="back bottom")
    for x0, x1 in ((-1.6, -0.03), (0.03, 1.6)):
        box(b, (x0, -half - 0.18, 0.0), (x1, -half - 0.1, 2.9), "paint", (0.95, 0.65), 1.0, skip="back bottom")
        for z in (0.35, 2.4):
            box(b, (x0 + 0.05, -half - 0.22, z), (x1 - 0.05, -half - 0.17, z + 0.16), "wood", skip="back")
    window(b, (-3.8, -half, 2.2), 0.8, 0.7, "front", 1.0, 0.15, False)
    window(b, (3.8, -half, 2.2), 0.8, 0.7, "front", 1.0, 0.15, False)
    drift(b, 5.66, -half - 0.06, half + 0.06, rng)
    return b


def chapel(rng):
    """White walls, a steep roof and a tower with a pointed top."""
    b = Builder()
    half, y0, y1, eave, ridge = 3.1, -4.2, 5.2, 4.2, 8.2
    box(b, (-half - 0.1, y0 - 0.1, FOOT), (half + 0.1, y1 + 0.1, 0.7), "stone", skip="bottom")
    gable(b, half, y0, y1, 0.7, eave, ridge, "plaster")
    roof(b, half, y0, y1, eave, ridge, 0.45, 0.35, rng, 0.26)
    t = 1.35
    front = y0 - 2.1
    box(b, (-t - 0.1, front - 0.1, FOOT), (t + 0.1, y0 + 0.5, 0.7), "stone", skip="bottom")
    box(b, (-t, front, 0.7), (t, front + t * 2, 10.2), "plaster", (1, 0.85), skip="top bottom")
    box(b, (-t - 0.14, front - 0.14, 10.1), (t + 0.14, front + t * 2 + 0.14, 10.35), "wood", (0.7, 0.9))
    top = (0, front + t, 16.2)
    wide = t + 0.32
    c = [(-wide, front + t - wide, 10.35), (wide, front + t - wide, 10.35), (wide, front + t + wide, 10.35), (-wide, front + t + wide, 10.35)]
    for i in range(4):
        quad(b, [c[i], c[(i + 1) % 4], top], "shingle", (0.85, 0.85, 1))
    # Snow clings to the lower part of the spire, more on one side.
    for i, share in ((0, 0.30), (1, 0.55), (2, 0.75), (3, 0.42)):
        a, d, p = np.array(c[i]), np.array(c[(i + 1) % 4]), np.array(top)
        out = np.cross(d - a, p - a)
        out = out / np.linalg.norm(out) * 0.07
        quad(b, [a + out, d + out, d + (p - d) * share + out, a + (p - a) * share * 0.8 + out], "snow")
    tube(b, [(0, front + t, 16.1), (0, front + t, 17.5)], [0.05, 0.05], 6, "metal")
    box(b, (-0.38, front + t - 0.04, 16.95), (0.38, front + t + 0.04, 17.05), "metal")
    for facing, x, y in (("front", 0, front), ("left", -t, front + t), ("right", t, front + t)):
        window(b, (x, y, 8.6), 0.8, 1.7, facing, 0.0, 0.12, False)
    door(b, 0, front, 0.7, 1.3, 2.4, 1.0)
    for y in (-2.2, 0.6, 3.4):
        window(b, (-half, y, 2.7), 0.75, 1.9, "left", 0.0, 0.8, False)
        window(b, (half, y, 2.7), 0.75, 1.9, "right", 0.0, 0.8, False)
    box(b, (-1.1, front - 1.0, FOOT), (1.1, front, 0.55), "stone", skip="bottom back")
    drift(b, half + 0.1, y0 - 0.1, y1 + 0.1, rng)
    return b


def hut(rng):
    """A fishing hut that is dragged out on to the ice."""
    b = Builder()
    half, y0, y1, eave, ridge = 1.05, -1.3, 1.3, 1.85, 2.45
    for x in (-0.8, 0.8):
        box(b, (x - 0.07, y0 - 0.35, 0.0), (x + 0.07, y1 + 0.35, 0.16), "wood")
    for z0, z1 in ((0.16, eave),):
        box(b, (-half, y0, z0), (half, y1, z1), "paint", (0.95, 0.75), 1.0, skip="top bottom")
    for y, way in ((y0, 1), (y1, -1)):
        points = [(-half, y, eave), (half, y, eave), (0, y, ridge)]
        quad(b, points if way > 0 else [points[1], points[0], points[2]], "paint", (0.8, 0.8, 0.7), 1.0)
    for side in (-1, 1):
        slab(b, (0, ridge), (side * 1.25, 1.74), y0 - 0.15, y1 + 0.15, 0.06, "wood")
    snow_sheet(b, 1.25, 1.80, ridge + 0.07, y0 - 0.15, y1 + 0.15, 0.20, rng)
    door(b, -0.25, y0, 0.18, 0.7, 1.5, 0.0)
    window(b, (half, 0, 1.25), 0.5, 0.45, "right", 0.0, 0.7, False)
    tube(b, [(0.5, 0.6, 2.0), (0.5, 0.6, 2.95)], [0.06, 0.06], 7, "metal")
    return b


def fence(rng):
    """Four metres of split rails, half snowed in."""
    b = Builder()
    for x in (-1.98, 0.0):
        lean = rng.uniform(-0.05, 0.05)
        tube(b, [(x, 0, -0.7), (x + lean, lean, 1.25)], [0.075, 0.062], 7, "wood", ao=(0.8, 1))
        box(b, (x + lean - 0.07, lean - 0.07, 1.24), (x + lean + 0.07, lean + 0.07, 1.36), "snow", skip="bottom")
    for z in (0.42, 0.75, 1.07):
        a, c = z + rng.uniform(-0.04, 0.04), z + rng.uniform(-0.04, 0.04)
        points = [(-2.1, -0.09, a), (2.1, -0.09, c)]
        tube(b, points, [0.052, 0.045], 6, "wood")
        tube(b, [(x, y, h + 0.052) for x, y, h in points], [0.045, 0.045], 6, "snow")
    return b


def bales(rng):
    """Straw bales wrapped in the colours of the rally, two high."""
    b = Builder()
    for z, x, wide in ((0.0, 0, 1.3), (0.62, rng.uniform(-0.06, 0.06), 1.3)):
        box(b, (x - wide / 2, -0.42, z), (x + wide / 2, 0.42, z + 0.60), "paint", (0.75, 1.0), 1.0 if z == 0 else 0.0)
        for s in (-0.3, 0.3):
            box(b, (x + s - 0.02, -0.435, z - 0.005), (x + s + 0.02, 0.435, z + 0.61), "metal", (0.5, 0.6), skip="bottom")
    box(b, (-0.62, -0.38, 1.22), (0.62, 0.38, 1.33), "snow", skip="bottom")
    return b


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    names = ("planks", "stone", "wood", "snow", "window", "paint", "plaster", "shingle", "metal", "ice", "cut")
    materials = {name: bpy.data.materials.new(name) for name in names}
    for name, make, seed in (("chalet", chalet, 1), ("cabin", cabin, 2), ("barn", barn, 3), ("chapel", chapel, 4),
                             ("hut", hut, 5), ("fence", fence, 6), ("bales", bales, 7)):
        obj = make(random.Random(seed)).build(name, materials)
        size = np.array(obj.dimensions)
        print("MESH %-8s %5d triangles, %s m" % (name, sum(len(p.vertices) - 2 for p in obj.data.polygons), size.round(1)))
    bpy.ops.export_scene.gltf(filepath=os.path.join(MODELS, "village.glb"), export_format="GLB",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_image_format="NONE", export_animations=False)
    print("DONE")


main()
