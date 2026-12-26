"""Generates the ground textures of the mountain pass: fresh snow, snow packed
by traffic, and old tarmac.

Run: flatpak run org.blender.Blender -b --factory-startup -P blender/make_winter_textures.py
The two road textures lie along the road: up in the picture is forward.
"""
import os
import sys

import numpy as np

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from tiling import SIZE, U, V, blur, mix, noise, save, step


def snow():
    # The wind carves low, sharp-nosed ridges into soft waves.
    soft = noise(21, 2.0, 1, 14)
    warp = noise(22, 1.8, 2, 20) * 0.10
    carved = noise(23, 1.35, 5, 120, (0.45, 1.5))
    ridge = 1 - np.abs(np.clip(carved + warp, -1, 1)) ** 0.8
    grain = noise(24, 0.1, 140)
    clods = np.clip(noise(25, 0.9, 25, 120) - 0.55, 0, 1)
    height = soft * 0.55 + blur(ridge, 2.0) * 0.30 + grain * 0.018 + clods * 0.16
    level = np.clip(0.5 + height * 0.5, 0, 1)
    rgb = mix((0.74, 0.80, 0.90), (0.90, 0.92, 0.95), level)
    rgb *= (1 + grain * 0.025)[..., None]
    save("snow", rgb, height, 0.80 - ridge * 0.10 + grain * 0.05, 11)


def packed_snow():
    # Long scrapes from tyres and the plough, over a hard, lumpy crust.
    scrape = noise(31, 0.75, 3, 260, (1.0, 14.0))
    fine = noise(32, 0.35, 30, 500, (1.0, 9.0))
    lumps = noise(33, 1.3, 4, 90)
    grain = noise(34, 0.1, 120)
    # Rows of tread blocks pressed in and half worn away again.
    rows = 34
    slant = (V * rows + np.abs((U * 8) % 1.0 - 0.5) * 1.3) % 1.0
    block = step(0.12, 0.26, slant) * (1 - step(0.62, 0.76, slant)) * step(0.06, 0.14, np.abs((U * 8) % 1.0 - 0.5))
    worn = step(0.0, 0.55, noise(35, 1.6, 2, 24, (1.0, 0.35)))
    height = scrape * 0.30 + fine * 0.10 + lumps * 0.32 + blur(block, 1.8) * worn * 0.34 + grain * 0.03
    polish = step(-0.1, 0.5, noise(36, 1.4, 2, 40, (1.0, 5.0)))
    rgb = mix((0.60, 0.655, 0.73), (0.80, 0.83, 0.87), np.clip(0.5 + height * 0.65, 0, 1))
    rgb = mix(rgb, (0.55, 0.62, 0.70), polish * 0.45)
    grit = noise(37, 0.0, 170) > 0.965  # Sand spread by the road crew.
    rgb[grit] *= 0.55
    save("packed_snow", rgb, height, 0.66 - polish * 0.24 + grain * 0.06, 15)


def tarmac():
    stones = blur(noise(41, 0.0, 90, 330), 0.7)
    stones = np.clip(stones / stones.std() / 2.5, -1, 1)
    patch = noise(42, 1.8, 1, 16)
    height = stones * 0.5 + noise(43, 1.4, 3, 60) * 0.25
    rgb = mix((0.040, 0.042, 0.046), (0.115, 0.113, 0.110), np.clip(0.42 + stones * 0.42 + patch * 0.2, 0, 1))
    crack = np.zeros((SIZE, SIZE))
    rng = np.random.default_rng(44)
    waves = np.fft.fftfreq(SIZE, 1 / SIZE)
    for k in range(5):
        line = np.fft.ifft(np.fft.fft(rng.standard_normal(SIZE)) * np.where(np.abs(waves) >= 1, np.maximum(np.abs(waves), 1) ** -1.35, 0)).real
        line = line / np.ptp(line) * 0.22
        across, along = (V, U) if k % 2 else (U, V)
        row = (along * SIZE).astype(int)
        gap = np.abs((across + line[row] - rng.random() + 0.5) % 1.0 - 0.5)
        crack = np.maximum(crack, (1 - step(0.0, 0.0035, gap)) * step(-0.2, 0.2, noise(45 + k, 1.5, 1, 9)))
    height = height - crack * 0.9
    rgb *= (1 - 0.65 * crack)[..., None]
    save("tarmac", rgb, height, 0.82 - stones * 0.06, 9)


snow()
packed_snow()
tarmac()
