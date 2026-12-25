"""Makes the small tiling detail texture and the label sheet that car cabins share.

Run: flatpak run org.blender.Blender -b --factory-startup -P "$PWD/blender/make_car_textures.py"
car_detail.png: R leather grain, G woven cloth, B grime, A scratches (all heights or masks, 0.5 = flat).
car_labels.webp: switch labels, pace notes and stickers. The regions are listed in LABELS.
"""
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from drawing import Sheet  # noqa: E402

OUT = os.path.join(os.path.dirname(HERE), "assets", "textures")
N = 512
# Name -> (left, bottom, right, top) on the label sheet.
LABELS = {
    "switches": (0, 0, .5, .431), "wheel": (.5, 0, .9, .283), "notes": (0, .45, .4, .98), "badge": (.5, .3, .9, .38),
    "warning": (.42, .45, .58, .61), "power": (.60, .45, .76, .61), "pad": (.80, .45, .98, .61),
    "strip": (.42, .88, .98, .96), "patch_a": (.42, .624, .62, .708), "patch_b": (.64, .624, .84, .708), "patch_c": (.86, .650, .98, .688),
    "tyre": (.42, .72, .98, .80), "plate": (.42, .81, .72, .878),
    "plate_tall": (.74, .81, .98, .874), "gauge_a": (.9, 0, 1, .1), "gauge_b": (.9, .1, 1, .2), "gauge_c": (.9, .2, 1, .3),
}


def noise(rng, low, high, power=0.0):
    """Tiling noise made of waves between low and high cycles per tile."""
    f = np.fft.fftfreq(N) * N
    radius = np.hypot(*np.meshgrid(f, f))
    keep = (radius >= low) & (radius <= high)
    spectrum = np.fft.fft2(rng.standard_normal((N, N))) * keep * np.where(radius > 0, radius, 1.0) ** -power
    picture = np.fft.ifft2(spectrum).real
    return picture / picture.std()


def detail():
    rng = np.random.default_rng(7)
    grain = np.clip(np.abs(noise(rng, 22, 44)) * .55, 0, 1) ** .6
    grain = np.clip(grain * .85 + noise(rng, 60, 160) * .03, 0, 1)
    y, x = np.mgrid[0:N, 0:N] / N
    threads = 32
    u, v = x * threads, y * threads
    over = (np.floor(u) + np.floor(v)) % 2
    across, along = np.abs(np.sin(math.pi * u)), np.abs(np.sin(math.pi * v))
    weave = np.where(over > 0, across ** .6 * (.45 + .55 * along), along ** .6 * (.45 + .55 * across))
    weave = np.clip(weave * .9 + noise(rng, 40, 200) * .05, 0, 1)
    grime = np.clip(.5 + noise(rng, 1, 90, 1.25) * .2, 0, 1)
    scratches = np.zeros((N, N))
    for _ in range(230):
        px, py = rng.random(2) * N
        angle = rng.normal(.4, .9)
        length, strength = rng.gamma(2.0, 22), rng.uniform(.15, 1) ** 2
        for t in np.arange(0, length, .5):
            i, j = int(py + math.sin(angle) * t) % N, int(px + math.cos(angle) * t) % N
            scratches[i, j] = max(scratches[i, j], strength * math.sin(math.pi * t / length))
    pixels = np.stack([grain, weave, grime, scratches], -1).astype(np.float32)
    image = bpy.data.images.new("detail", N, N, alpha=True)
    image.colorspace_settings.name = "Non-Color"
    image.alpha_mode = "CHANNEL_PACKED"
    image.pixels.foreach_set(pixels.ravel())
    image.filepath_raw = os.path.join(OUT, "car_detail.png")
    image.file_format = "PNG"
    image.save()


def labels(name="car_labels.webp", wheel="NORRVIK", badge="NORRVIK SKARN  R40", club="NORTHERN GRAVEL CUP",
           tyre=("KVISTA", "GRAVEL K4", "205/65 R15  94T"), plate="NRV 040", plate_tall=None, gauges=False):
    """The defaults are the Norrvik Skarn's. Other cars get a sheet of their own."""
    s = Sheet("labels", {"black": (.010, .010, .011), "white": (.62, .62, .60), "grey": (.09, .09, .095), "orange": (.80, .20, .02),
                         "red": (.55, .02, .015), "yellow": (.85, .55, .02), "blue": (.02, .10, .45), "paper": (.70, .67, .58),
                         "ink": (.03, .04, .12), "rule": (.42, .50, .60), "rubber": (.0234, .0226, .0216), "worn": (.30, .30, .28)})
    s.rect(0, 0, 1, 1, "black")
    # Switch panel. Positions match switch_panel() in skarn_cockpit.py.
    k = .5 / .29

    def at(x, y):
        return (.25 + x * k, .2155 + y * k)
    names = [["MASTER", "IGN", "START", "FUEL 1", "FUEL 2"], ["LIGHTS", "PODS", "WIPER", "WASH", "DEMIST"],
             ["FAN", "ALS", "STAGE", "ROAD", "HORN"]]
    for row, words in enumerate(names):
        for i, word in enumerate(words):
            x, y = -.105 + i * .052, .082 - row * .060
            s.text(word, at(x, y + .0235), .0085 * k, "orange" if row == 0 and i < 3 else "white", 0)
            if i < 4:
                s.line([at(x + .026, y - .018), at(x + .026, y + .026)], "grey", .0012)
    s.line([at(-.135, .051), at(.135, .051)], "orange", .0016)
    for x, word in ((-.075, "BRAKE BIAS"), (.0, "DIFF MAP"), (.075, "BOOST")):
        s.text(word, at(x, -.068), .0085 * k, "white", 0)
        for a in range(-140, 141, 28):
            r = math.radians(90 - a)
            s.line([at(x + math.cos(r) * .0215, -.096 + math.sin(r) * .0215), at(x + math.cos(r) * .0255, -.096 + math.sin(r) * .0255)],
                   "white", .0014)
    # Steering wheel plate.
    k = .4 / .13

    def on_wheel(x, y):
        return (.7 + x * k, .1415 + y * k)
    for x, y, word in ((-.045, .024, "PIT"), (.045, .024, "FLASH"), (-.045, -.022, "STAGE"), (.045, -.022, "WIPE"),
                       (-.016, -.026, "MAP"), (.016, -.026, "TRIP")):
        s.text(word, on_wheel(x, y - .0135), .0062 * k, "white", 0)
    s.text(wheel, on_wheel(0, .013), .0125 * k, "white")
    s.line([on_wheel(-.026, .003), on_wheel(.026, .003)], "orange", .003)
    # A page of pace notes in the codriver's hand.
    s.rect(0, .45, .4, .98, "paper")
    for i in range(13):
        s.line([(.02, .49 + i * .036), (.38, .49 + i * .036)], "rule", .0009)
    rng = np.random.default_rng(3)
    for i, words in enumerate(["R4 > L3 long", "80  crest", "L5 opens", "! R2 tightens", "into L HP", "120  jump 1/2", "R6 / L6", "60  L3 cut",
                               "don't cut R4", "long L5 > cr", "R3 short", "150 FINISH"]):
        s.text(words, (.045 + rng.uniform(0, .02), .934 - i * .036), .030, "red" if "!" in words else "ink", .32, "LEFT",
               rng.uniform(-.02, .02))
    s.text(badge, (.7, .34), .036, "white")
    # Stickers: fire extinguisher and electrics cut-off.
    s.rect(.42, .45, .58, .61, "white")
    s.shape([(.5 + math.cos(a) * .070, .53 + math.sin(a) * .070) for a in np.linspace(0, math.tau, 40, False)], "red")
    s.shape([(.5 + math.cos(a) * .058, .53 + math.sin(a) * .058) for a in np.linspace(0, math.tau, 40, False)], "white")
    s.text("E", (.5, .53), .11, "red", 0)
    s.rect(.60, .45, .76, .61, "blue")
    s.shape([(.68, .60), (.61, .47), (.75, .47)], "white")
    s.shape([(.69, .575), (.66, .525), (.678, .525), (.668, .485), (.70, .535), (.682, .535)], "red")
    s.rect(.80, .45, .98, .61, "orange")
    s.text("KVISTA", (.89, .53), .042, "white")
    s.text(club, (.70, .92), .046, "white")
    s.rect(.42, .624, .62, .708, "white")
    s.text("KVISTA", (.52, .666), .052, "blue")
    s.rect(.64, .624, .84, .708, "orange")
    s.text("FJELLUM", (.74, .666), .044, "white")
    s.rect(.86, .650, .98, .688, "white")
    s.text("TORSVIK", (.92, .669), .024, "black", 0)
    s.rect(.42, .72, .98, .80, "rubber")
    s.text(tyre[0], (.56, .76), .072, "worn")
    s.text(tyre[1], (.82, .765), .044, "worn")
    s.text(tyre[2], (.82, .732), .018, "worn", 0)
    s.rect(.42, .81, .72, .878, "white")
    s.rect(.42, .81, .45, .878, "blue")
    s.text(plate, (.585, .844), .062, "black", 0)
    if plate_tall:
        # Two lines on a squarer plate, squashed to fit the sheet.
        s.rect(.74, .81, .98, .874, "white")
        for words, y in zip(plate_tall, (.859, .827)):
            s.text(words, (.86, y), .030, "black", 0, stretch=1.9)
    if gauges:
        for i, (words, marks, angle) in enumerate((("OIL bar", ("0", "4", "8"), 20), ("WATER C", ("40", "80", "120"), -8), ("VOLTS", ("8", "12", "16"), 28))):
            middle = (.95, .05 + .1 * i)

            def around(a, r):
                a = math.radians(90 - a)
                return (middle[0] + math.cos(a) * r, middle[1] + math.sin(a) * r)
            for a in range(-120, 121, 15):
                s.line([around(a, .041 if a % 60 else .037), around(a, .046)], "white", .0016)
            s.line([around(a, .0475) for a in range(80, 121, 8)], "red", .0022)
            for word, a in zip(marks, (-120, 0, 120)):
                s.text(word, around(a, .027), .0135, "white", 0)
            s.text(words, (middle[0], middle[1] - .032), .0105, "grey", 0)
            s.line([around(angle + 180, .010), around(angle, .040)], "orange", .0032)
            s.shape([around(a, .0065) for a in range(0, 360, 20)], "worn")
    s.render(os.path.join(OUT, name), 1536, 88, 8)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    detail()
    labels()
    print("DONE")
