"""Tools for drawing ground textures that tile, shared by the make_*_textures scripts.

*_albedo is colour + height in alpha, *_surface is normal X, normal Y,
roughness and ambient occlusion, the same layout as the scanned ones.
"""
import os

import bpy
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SIZE = 1024
V, U = np.mgrid[0:SIZE, 0:SIZE] / SIZE


def noise(seed, power, low=1, high=SIZE, stretch=(1.0, 1.0)):
    """Tileable noise from -1 to 1. Higher power means softer; low and high
    limit the number of waves across the picture."""
    rng = np.random.default_rng(seed)
    fx = np.fft.fftfreq(SIZE, 1 / SIZE)[None, :] * stretch[0]
    fy = np.fft.fftfreq(SIZE, 1 / SIZE)[:, None] * stretch[1]
    waves = np.hypot(fx, fy)
    waves[0, 0] = 1
    strength = np.where((waves >= low) & (waves <= high), waves ** -power, 0)
    picture = np.fft.ifft2(np.fft.fft2(rng.standard_normal((SIZE, SIZE))) * strength).real
    return np.clip(picture / (picture.std() * 2.5), -1, 1)


def blur(picture, reach):
    fx = np.fft.fftfreq(SIZE)[None, :]
    fy = np.fft.fftfreq(SIZE)[:, None]
    soft = np.exp(-2 * (np.pi * reach) ** 2 * (fx ** 2 + fy ** 2))
    return np.fft.ifft2(np.fft.fft2(picture) * soft).real


def step(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return np.asarray(a) + (np.asarray(b) - np.asarray(a)) * t[..., None]


def save(name, rgb, height, roughness, bump):
    """bump: how many pixels high the tallest part is."""
    height = (height - height.min()) / np.ptp(height)
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5 * bump
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5 * bump
    length = np.sqrt(dx ** 2 + dy ** 2 + 1)
    shade = np.clip(1 + (height - blur(height, 10)) * 2.2, 0.35, 1)
    albedo = np.dstack([np.clip(rgb, 0, 1) ** (1 / 2.2), 0.1 + 0.9 * height])
    surface = np.dstack([0.5 - dx / length / 2, 0.5 - dy / length / 2, np.clip(roughness, 0, 1), shade])
    for kind, pixels in (("albedo", albedo), ("surface", surface)):
        image = bpy.data.images.new(f"{name}_{kind}", SIZE, SIZE, alpha=True)
        image.alpha_mode = "CHANNEL_PACKED"
        image.pixels.foreach_set(pixels.astype(np.float32).ravel())
        image.filepath_raw = os.path.join(ROOT, "assets", "textures", f"{name}_{kind}.webp")
        image.file_format = "WEBP"
        image.save(quality=92)
        print("SAVED", image.filepath_raw)
