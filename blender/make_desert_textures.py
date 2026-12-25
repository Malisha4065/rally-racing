"""Generates the sand and sandstone ground textures for desert stages.

Run: flatpak run org.blender.Blender -b --factory-startup -P blender/make_desert_textures.py
Same layout as the scanned ones: *_albedo is colour + height in alpha,
*_surface is normal X, normal Y, roughness and ambient occlusion. They tile.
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


def sand():
    # Wind ripples: long gentle backs, short steep fronts, splitting and joining.
    warp = noise(1, 2.2, 1, 9) * 1.5 + noise(2, 1.8, 4, 30) * 0.35
    phase = (V * 22 + U * 3 + warp) % 1.0
    ripple = np.where(phase < 0.7, step(0, 0.7, phase), 1 - step(0.7, 1.0, phase))
    ripple = blur(ripple, 1.6) * (0.55 + 0.45 * noise(3, 1.8, 1, 8))
    grain = noise(4, 0.15, 90)
    soft = noise(5, 1.6, 1, 40)
    height = ripple * 0.75 + soft * 0.22 + grain * 0.05
    rgb = mix((0.50, 0.265, 0.125), (0.70, 0.43, 0.235), np.clip(0.45 + soft * 0.3 + ripple * 0.35, 0, 1))
    rgb *= (1 + grain * 0.13)[..., None]
    dark = noise(6, 0.0, 150) > 0.93  # A few dark grains and tiny stones.
    rgb[dark] *= 0.6
    save("sand", rgb, height, 0.93 - ripple * 0.05, 15)


def sandstone():
    # Layers laid down one on another; soft ones wear back, hard ones stand out.
    sag = noise(11, 2.4, 1, 6) * 0.018 + noise(12, 1.7, 5, 60) * 0.004
    rows = ((V + sag) % 1.0 * SIZE).astype(int) % SIZE
    rng = np.random.default_rng(13)
    waves = np.fft.fftfreq(SIZE, 1 / SIZE)
    strength = np.where((np.abs(waves) >= 2) & (np.abs(waves) < 90), np.maximum(np.abs(waves), 1) ** -0.75, 0)
    line = np.fft.ifft(np.fft.fft(rng.standard_normal(SIZE)) * strength).real
    layers = np.clip(line / (line.std() * 2.2), -1, 1)[rows]
    ledge = step(-0.25, 0.3, layers)
    rough = noise(14, 1.25, 3, 300)
    pits = np.clip(noise(15, 0.9, 25, 160, (1.0, 2.2)) - 0.25, 0, 1)
    # Upright cracks with jagged edges that end at a layer.
    crack = np.zeros((SIZE, SIZE))
    jag = noise(16, 1.3, 8, 120) * 0.004
    for k in range(14):
        path = np.fft.ifft(np.fft.fft(rng.standard_normal(SIZE)) * np.where(np.abs(waves) >= 1, np.maximum(np.abs(waves), 1) ** -1.6, 0)).real
        path = path / np.ptp(path) * 0.05
        gap = np.abs((U + path[:, None] + jag - rng.random() + 0.5) % 1.0 - 0.5)
        span = step(0.45, 0.6, 0.5 + 0.5 * np.sin(2 * np.pi * (V + rng.random())))
        crack = np.maximum(crack, (1 - step(0.0, 0.002 + 0.005 * rng.random(), gap)) * span)
    height = ledge * 0.42 + rough * 0.34 - pits * 0.3 - crack * 0.55
    tone = np.clip(0.5 + layers * 0.42 + rough * 0.22, 0, 1)
    rgb = mix((0.33, 0.125, 0.062), (0.64, 0.34, 0.18), tone)
    pale = step(0.55, 0.85, layers)
    rgb = mix(rgb, (0.70, 0.49, 0.32), pale * 0.6)
    varnish = step(0.1, 0.7, noise(17, 1.5, 2, 40, (2.6, 0.5)))  # Dark streaks run down.
    rgb *= (1 - 0.35 * varnish)[..., None] * (1 - 0.6 * crack)[..., None] * (1 + rough * 0.16)[..., None]
    save("sandstone", rgb, height, 0.84 + rough * 0.06, 34)


sand()
sandstone()
