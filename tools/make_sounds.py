"""Makes every car sound from scratch. Nothing here is a recording.

Run with Blender, because its Python includes numpy:
flatpak run org.blender.Blender -b --factory-startup -P "$PWD/tools/make_sounds.py"
Add "-- v8" to make only that part again.
"""
import os
import struct
import sys

import numpy as np

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "sound")
RATE = 32000
rng = np.random.default_rng(4065)

# --- Tools ------------------------------------------------------------------


def save(name, data, loop=False, rate=RATE):
    data = np.atleast_2d(data)
    channels, count = data.shape
    pcm = (np.clip(data, -1, 1) * 32767).astype("<i2").T.tobytes()
    chunks = b"fmt " + struct.pack("<IHHIIHH", 16, 1, channels, rate, rate * channels * 2, channels * 2, 16)
    chunks += b"data" + struct.pack("<I", len(pcm)) + pcm
    if loop:
        chunks += b"smpl" + struct.pack("<I9I", 60, 0, 0, 10 ** 9 // rate, 60, 0, 0, 0, 1, 0)
        chunks += struct.pack("<6I", 0, 0, 0, count - 1, 0, 0)
    with open(f"{OUT}/{name}.wav", "wb") as file:
        file.write(b"RIFF" + struct.pack("<I", 4 + len(chunks)) + b"WAVE" + chunks)


def shape(x, response, rate=RATE):
    """Filters in a circle, so loops stay seamless."""
    f = np.fft.rfftfreq(x.shape[-1], 1 / rate)
    return np.fft.irfft(np.fft.rfft(x) * response(f), x.shape[-1])


def low(cut, order=2):
    return lambda f: 1 / np.sqrt(1 + (f / cut) ** (2 * order))


def high(cut, order=2):
    return lambda f: 1 - 1 / np.sqrt(1 + (f / cut) ** (2 * order))


def band(a, b, order=2):
    return lambda f: high(a, order)(f) * low(b, order)(f)


def peak(f, centre, width, gain):
    return 1 + gain * np.exp(-0.5 * (np.log2(np.maximum(f, 1) / centre) / width) ** 2)


def rms(x):
    return np.sqrt(np.mean(x * x))


def level(x, target, ceiling=0.92):
    x = x * target / rms(x)
    return np.tanh(x / ceiling) * ceiling


def noise(count, response=None, channels=1):
    x = rng.standard_normal((channels, count)) if channels > 1 else rng.standard_normal(count)
    return x if response is None else shape(x, response)


def decay(count, seconds, attack=0.0005, rate=RATE):
    t = np.arange(count) / rate
    return np.minimum(t / attack, 1) * np.exp(-t / seconds)


def ring(count, tones, rate=RATE):
    """Struck metal: (frequency, decay in seconds, loudness) for each tone."""
    t = np.arange(count) / rate
    return sum(a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t / d) for f, d, a in tones)


def finish(x, loudest):
    fade = min(len(x) // 4, 400)
    x[-fade:] *= np.linspace(1, 0, fade)
    return x / np.max(np.abs(x)) * loudest


# --- Engine -----------------------------------------------------------------
# Every loop holds the same number of engine cycles in the same number of
# samples. The game plays them locked together and blends between them, so the
# firing pulses always line up.

BANDS = [1000, 1700, 2600, 3600, 4700, 5800, 6800, 7800]
CYCLES = 64
PER_CYCLE = 1024
COUNT = CYCLES * PER_CYCLE
STRENGTH = [1.0, 0.90, 1.05, 0.94]  # No two cylinders are quite alike.
HEADER = [0.0, 0.42, 0.95, 0.30]  # Extra pipe for each cylinder, in ms.


def firings(rate, jitter, timing):
    x = np.zeros(COUNT)
    for cycle in range(CYCLES):
        for k in range(4):
            at = (cycle + k / 4 + rng.normal(0, timing)) * PER_CYCLE + HEADER[k] * 0.001 * rate
            low_index = int(np.floor(at))
            part = at - low_index
            strength = STRENGTH[k] * max(0.05, 1 + rng.normal(0, jitter))
            x[low_index % COUNT] += strength * (1 - part)
            x[(low_index + 1) % COUNT] += strength * part
    return x


def spread(x, kernel):
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(kernel, COUNT), COUNT)


def exhaust(rpm, on_load):
    rate = rpm / 120 * PER_CYCLE
    t = np.arange(COUNT) / rate
    pulses = firings(rate, 0.05 if on_load else 0.30, 0.0012 if on_load else 0.005)
    crank = 60 / rpm / 360  # Seconds per degree.
    # A sharp crack as the valve opens, then the piston pushes the rest out.
    crack = (0.00016 if on_load else 0.0005) + 5 * crank
    push = 150 * crank
    kernel = t / crack * np.exp(1 - t / crack)
    kernel += (0.30 if on_load else 0.5) * np.where(t < push, np.sin(np.pi * t / push), 0)
    x = spread(pulses, kernel)
    x -= x.mean()
    # Hot gas rushing out with every pulse.
    gust = spread(pulses, np.exp(-t / (60 * crank)) * np.minimum(t / (6 * crank), 1))
    hiss = noise(COUNT) * gust
    hiss = shape(hiss, band(700, 6500, 1), rate)
    x = x / rms(x) + hiss / rms(hiss) * (0.34 if on_load else 0.20)

    def pipe(f):
        # Pulses bounce between the open end of the pipe and the turbo.
        s = 1j * f
        bounce = 0.62 / (1 + s / 1100) * np.exp(-2j * np.pi * f * 0.0078)
        middle = 0.35 / (1 + s / 2600) * np.exp(-2j * np.pi * f * 0.0029)
        answer = 1 / (1 + bounce) / (1 - middle * 0.8)
        answer *= s / (s + 70)
        answer *= peak(f, 210, 0.45, 0.9) * peak(f, 560, 0.35, 0.8) * peak(f, 1500, 0.4, 1.3 if on_load else 0.3)
        answer *= peak(f, 2900, 0.35, 0.9 if on_load else 0.0)
        return answer * low(5200 if on_load else 2300, 1)(f) * low(13000, 6)(f)
    x = shape(x, pipe, rate)
    x = np.tanh(x / rms(x) * (0.95 if on_load else 0.6))
    x = shape(x, lambda f: low(13500, 6)(f) * high(35)(f), rate)
    return x


def mechanical(rpm):
    """Valves, timing gears and the intake, as heard from inside."""
    rate = rpm / 120 * PER_CYCLE
    t = np.arange(COUNT) / rate
    ticks = np.zeros(COUNT)
    for cycle in range(CYCLES):
        for k in range(16):
            at = int((cycle + k / 16 + rng.normal(0, 0.0015)) * PER_CYCLE)
            ticks[at % COUNT] += rng.uniform(0.4, 1.0) * (1.4 if k % 4 == 1 else 0.8)
    x = shape(noise(COUNT) * spread(ticks, np.exp(-t / 0.0011)), band(1800, 7000, 1), rate)
    x /= rms(x)
    turn = np.arange(COUNT) / PER_CYCLE * 2 * np.pi
    gears = np.sin(turn * 46) + 0.5 * np.sin(turn * 92 + 1) + 0.35 * np.sin(turn * 61 + 2)
    breath = shape(noise(COUNT) * (1 + 0.8 * np.sin(turn * 4)), band(260, 1100, 1), rate)
    return x + 0.35 * gears + 0.9 * breath / rms(breath)


def engine():
    for i, rpm in enumerate(BANDS):
        share = i / (len(BANDS) - 1)
        save(f"engine_on_{i}", level(exhaust(rpm, True), 0.13 + 0.11 * share), True)
        save(f"engine_off_{i}", level(exhaust(rpm, False), 0.085 + 0.045 * share), True)
    for i, rpm in enumerate([1500, 4000, 7000]):
        save(f"engine_mech_{i}", level(mechanical(rpm), 0.10 + 0.03 * i), True)


# A big V8 with a cross-plane crank. The banks do not fire in turn, so each
# exhaust pulse train is uneven, which is what makes it burble.
V8_BANDS = [800, 1400, 2200, 3100, 4100, 5200, 6300]
V8_ORDER = "LRRLRLLR"


def v8_exhaust(rpm, on_load):
    rate = rpm / 120 * PER_CYCLE
    t = np.arange(COUNT) / rate
    crank = 60 / rpm / 360
    crack = (0.00030 if on_load else 0.0008) + 7 * crank
    push = 170 * crank
    kernel = t / crack * np.exp(1 - t / crack)
    kernel += (0.45 if on_load else 0.6) * np.where(t < push, np.sin(np.pi * t / push), 0)
    banks = {"L": np.zeros(COUNT), "R": np.zeros(COUNT)}
    lengths = rng.uniform(0.0, 0.8, 8)  # Pipe for each cylinder, in ms.
    strengths = rng.uniform(0.86, 1.08, 8)
    for cycle in range(CYCLES):
        for k, bank in enumerate(V8_ORDER):
            at = (cycle + k / 8 + rng.normal(0, 0.0010 if on_load else 0.004)) * PER_CYCLE + lengths[k] * 0.001 * rate
            low_index = int(np.floor(at))
            strength = strengths[k] * max(0.05, 1 + rng.normal(0, 0.06 if on_load else 0.28))
            banks[bank][low_index % COUNT] += strength * (1 - at + low_index)
            banks[bank][(low_index + 1) % COUNT] += strength * (at - low_index)

    def pipe(length):
        def answer(f):
            s = 1j * f
            bounce = 0.55 / (1 + s / 800) * np.exp(-2j * np.pi * f * length)
            a = 1 / (1 + bounce) * s / (s + 45)
            a *= peak(f, 95, 0.5, 1.1) * peak(f, 240, 0.4, 0.9) * peak(f, 780, 0.4, 0.9 if on_load else 0.2)
            a *= peak(f, 2100, 0.4, 0.8 if on_load else 0.0)
            return a * low(3400 if on_load else 1500, 1)(f) * low(12000, 6)(f)
        return answer
    # The near pipe is louder than the far one.
    x = np.zeros(COUNT)
    for bank, gain, length in (("L", 1.0, 0.0112), ("R", 0.62, 0.0131)):
        pulses = banks[bank]
        beat = spread(pulses, kernel)
        beat -= beat.mean()
        gust = spread(pulses, np.exp(-t / (70 * crank)) * np.minimum(t / (8 * crank), 1))
        hiss = shape(noise(COUNT) * gust, band(500, 4500, 1), rate)
        x += gain * shape(beat / rms(beat) + hiss / rms(hiss) * (0.26 if on_load else 0.16), pipe(length), rate)
    x = np.tanh(x / rms(x) * (1.05 if on_load else 0.6))
    return shape(x, lambda f: low(13000, 6)(f) * high(28)(f), rate)


def v8():
    global rng
    before, rng = rng, np.random.default_rng(8)
    for i, rpm in enumerate(V8_BANDS):
        share = i / (len(V8_BANDS) - 1)
        save(f"v8_on_{i}", level(v8_exhaust(rpm, True), 0.15 + 0.10 * share), True)
        save(f"v8_off_{i}", level(v8_exhaust(rpm, False), 0.10 + 0.045 * share), True)
    rng = before


def turbo():
    count = RATE * 2
    t = np.arange(count) / RATE
    # Whole numbers of turns keep the loop seamless.
    wobble = 0.8 * np.sin(2 * np.pi * 3 * t) + 0.5 * np.sin(2 * np.pi * 7 * t + 1)
    whistle = sum(a * np.sin(2 * np.pi * f * t + wobble * f / 5000 + p)
                  for f, a, p in ((5200, 1.0, 0), (5207, 0.5, 2), (2600, 0.18, 1), (7800, 0.22, 3)))
    rush = noise(count, band(2500, 8000, 1))
    save("turbo", level(whistle * 0.8 + rush / rms(rush) * 0.7, 0.16), True)
    for i in range(3):
        count = int(RATE * (0.42 + 0.1 * i))
        t = np.arange(count) / RATE
        flutter = 22 - 5 * i
        x = noise(count, band(900, 6000, 1)) * decay(count, 0.11 + 0.03 * i, 0.006)
        # The compressor stalls and chops the air into a flutter.
        x *= 0.25 + 0.75 * np.maximum(np.sin(2 * np.pi * (flutter * t - 9 * t * t)), 0) ** 0.7
        save(f"blowoff_{i}", finish(x, 0.75))


def gearbox():
    count = RATE * 2
    t = np.arange(count) / RATE
    shaft = 1 + 0.25 * np.sin(2 * np.pi * 48 * t) + 0.12 * np.sin(2 * np.pi * 31 * t + 1)
    x = sum(a * np.sin(2 * np.pi * 1000 * n * t + p) for n, a, p in ((1, 1, 0), (2, 0.55, 1), (3, 0.35, 2), (4, 0.12, 4)))
    x = x * shaft + 0.25 * noise(count, band(800, 3500, 1))
    save("whine", level(x, 0.16), True)
    for i in range(3):
        count = int(RATE * 0.26)
        x = ring(count, [(rng.uniform(150, 190), 0.035, 1.0), (rng.uniform(620, 760), 0.02, 0.6),
                         (rng.uniform(1700, 2300), 0.012, 0.5), (rng.uniform(3300, 4200), 0.007, 0.35)])
        x += noise(count, band(300, 5000, 1)) * decay(count, 0.012) * 1.6
        late = int(RATE * 0.055)
        x[late:] += 0.5 * x[:-late].copy()
        save(f"shift_{i}", finish(x, 0.8))
    count = int(RATE * 0.38)
    t = np.arange(count) / RATE
    teeth = np.maximum(np.sin(2 * np.pi * 145 * t), 0) ** 6
    x = noise(count, band(700, 6000, 1)) * teeth + 0.3 * ring(count, [(1240, 1, 1), (2130, 1, 0.7)]) * teeth
    save("grind", finish(x * np.minimum(t / 0.02, 1), 0.7))
    count = int(RATE * 0.95)
    t = np.arange(count) / RATE
    chug = 0.35 + 0.65 * np.abs(np.sin(2 * np.pi * 5.5 * t))
    x = (sum(np.sin(2 * np.pi * 260 * n * t + n) / n for n in range(1, 9)) + 0.7 * noise(count, band(500, 4000, 1))) * chug
    save("starter", finish(shape(x, low(3800)) * np.minimum(t / 0.03, 1), 0.55))


def pops():
    """Unburnt fuel going off in the hot exhaust."""
    for i in range(6):
        count = int(RATE * 0.32)
        big = i / 5
        x = noise(count, low(2600 - 900 * big, 1)) * decay(count, 0.010 + 0.014 * big, 0.0002) * 3
        x += ring(count, [(rng.uniform(85, 130), 0.045 + 0.03 * big, 1.0 + big), (rng.uniform(210, 290), 0.03, 0.8),
                          (rng.uniform(520, 700), 0.016, 0.6)])
        x = shape(np.tanh(x * 1.3), lambda f: 1 / (1 + 0.45 * np.exp(-2j * np.pi * f * 0.0078)))
        save(f"pop_{i}", finish(x, 0.55 + 0.35 * big))


# --- Road and air -----------------------------------------------------------

def stones(count, per_second, pitch, seconds, heavy):
    """Many small knocks at random moments, a few of them hard."""
    x = np.zeros(count)
    number = int(per_second * count / RATE)
    np.add.at(x, rng.integers(0, count, number), np.minimum(rng.pareto(heavy, number), 9) * rng.choice([-1, 1], number))
    grain = np.zeros(count)
    n = int(seconds * RATE * 6)
    grain[:n] = noise(n) * decay(n, seconds, 0.0001)
    grain = shape(grain, band(pitch * 0.6, pitch * 1.6, 1))
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(grain / np.sqrt(np.sum(grain ** 2))), count)


def sway(count, fastest, depth):
    """Slow random swelling."""
    x = noise(count, low(fastest))
    return np.maximum(1 + depth * x / rms(x), 0.1)


def road():
    count = RATE * 3
    sides = []
    for _side in range(2):
        x = stones(count, 2600, 4200, 0.0012, 2.2) + 0.9 * stones(count, 900, 2300, 0.0022, 2.0)
        x += 0.8 * stones(count, 160, 1100, 0.005, 1.9)
        crunch = noise(count, band(500, 3000, 1)) * sway(count, 45, 0.45)
        rumble = noise(count, band(45, 190)) * sway(count, 9, 0.35)
        sides.append(x / rms(x) * 0.75 + crunch / rms(crunch) * 0.6 + rumble / rms(rumble) * 0.9)
    save("gravel_roll", level(np.array(sides), 0.15), True)
    sides = []
    for _side in range(2):
        scrape = noise(count, band(260, 2400, 1)) * sway(count, 30, 0.5)
        x = stones(count, 5200, 2600, 0.0018, 2.4)
        roar = noise(count, band(70, 330)) * sway(count, 14, 0.4)
        sides.append(scrape / rms(scrape) + x / rms(x) * 0.8 + roar / rms(roar) * 0.8)
    save("gravel_slide", level(np.array(sides), 0.17), True)
    sides = []
    for _side in range(2):
        swish = noise(count, band(1100, 6000, 1)) * sway(count, 16, 0.55)
        thud = noise(count, band(40, 160)) * sway(count, 11, 0.5)
        twigs = stones(count, 45, 2600, 0.004, 1.8)
        sides.append(swish / rms(swish) * 0.7 + thud / rms(thud) + twigs / rms(twigs) * 0.45)
    save("grass_roll", level(np.array(sides), 0.14), True)
    sides = [noise(count, band(110, 900, 1)) * sway(count, 2.5, 0.3) for _side in range(2)]
    save("wind", level(np.array(sides), 0.14), True)


def desert():
    count = RATE * 3
    sides = []
    for _side in range(2):
        # Tyres pushing through sand: a soft hiss over a deep, uneven rush.
        hiss = noise(count, band(1500, 7000, 1)) * sway(count, 22, 0.4)
        push = noise(count, band(130, 620, 1)) * sway(count, 8, 0.45)
        thud = noise(count, band(35, 120)) * sway(count, 7, 0.4)
        sides.append(hiss / rms(hiss) * 0.42 + push / rms(push) * 0.8 + thud / rms(thud) * 0.9)
    save("sand_roll", level(np.array(sides), 0.14), True)
    count = RATE * 8
    sides = []
    for _side in range(2):
        # Wind in the open, swelling and falling, with sand carried along.
        gust = noise(count, band(120, 520, 1)) * sway(count, 0.45, 0.55)
        whistle = noise(count, band(620, 780)) * sway(count, 0.6, 0.9)
        grit = noise(count, band(3000, 8000, 1)) * sway(count, 0.9, 0.8)
        sides.append(gust / rms(gust) + whistle / rms(whistle) * 0.16 + grit / rms(grit) * 0.14)
    save("desert_wind", level(np.array(sides), 0.12), True)


def winter():
    count = RATE * 3
    sides = []
    for _side in range(2):
        # Studded tyres on packed snow: a dry crunch that comes in small bites.
        bites = np.maximum(shape(rng.standard_normal(count), band(14, 60)), 0)
        crunch = noise(count, band(700, 3400, 1)) * (0.25 + bites / rms(bites))
        squeak = noise(count, band(1500, 2100)) * sway(count, 18, 0.9) ** 2
        flakes = stones(count, 1500, 2900, 0.0016, 2.6)
        rumble = noise(count, band(40, 170)) * sway(count, 10, 0.35)
        sides.append(crunch / rms(crunch) * 0.8 + squeak / rms(squeak) * 0.16 + flakes / rms(flakes) * 0.4 + rumble / rms(rumble) * 0.95)
    save("snow_roll", level(np.array(sides), 0.14), True)
    sides = []
    for _side in range(2):
        # The studs tick on hard ice, over a thin glassy hum.
        ticks = stones(count, 1900, 5200, 0.0007, 3.0) + 0.6 * stones(count, 420, 3300, 0.0016, 2.4)
        scratch = noise(count, band(2600, 7500, 1)) * sway(count, 30, 0.6)
        hum = noise(count, band(210, 420)) * sway(count, 5, 0.5)
        sides.append(ticks / rms(ticks) * 0.8 + scratch / rms(scratch) * 0.30 + hum / rms(hum) * 0.5)
    save("ice_roll", level(np.array(sides), 0.12), True)
    sides = []
    for _side in range(2):
        # Water thrown out of the tread of a tyre.
        spray = noise(count, band(2200, 9500, 1)) * sway(count, 12, 0.25)
        slosh = noise(count, band(300, 1200, 1)) * sway(count, 7, 0.5)
        road_ = noise(count, band(60, 260)) * sway(count, 8, 0.25)
        sides.append(spray / rms(spray) * 0.7 + slosh / rms(slosh) * 0.4 + road_ / rms(road_) * 0.8)
    save("wet_roll", level(np.array(sides), 0.14), True)
    sides = []
    for _side in range(2):
        # Snow ploughed aside: soft and heavy, with lumps breaking off.
        plough = noise(count, band(180, 1500, 1)) * sway(count, 20, 0.5)
        powder = noise(count, band(2000, 6000, 1)) * sway(count, 26, 0.6)
        lumps = stones(count, 120, 420, 0.012, 1.9)
        sides.append(plough / rms(plough) + powder / rms(powder) * 0.35 + lumps / rms(lumps) * 0.6)
    save("snow_slide", level(np.array(sides), 0.16), True)
    count = RATE * 9
    t = np.arange(count) / RATE
    sides = []
    for _side in range(2):
        # Wind over a ridge. Its howl slides up and down with the gusts.
        gust = noise(count, band(90, 420, 1)) * sway(count, 0.5, 0.6)
        x = gust / rms(gust)
        for centre, loud in ((310, 0.34), (540, 0.22), (870, 0.10)):
            swell = shape(rng.standard_normal(count), low(0.5))
            swell = swell / rms(swell)
            # A narrow band moved about by a slow wave that fits the loop.
            phase = 2 * np.pi * np.cumsum(centre * (1 + 0.10 * swell)) / RATE
            phase -= 2 * np.pi * t / t[-1] * ((phase[-1] / (2 * np.pi)) % 1.0)
            breath = noise(count, low(16))
            other = noise(count, low(16))
            howl = (breath * np.cos(phase) + other * np.sin(phase)) * np.maximum(1 + 0.8 * swell, 0.05)
            x = x + howl / rms(howl) * loud
        ice = noise(count, band(3500, 9000, 1)) * sway(count, 1.2, 0.8)
        sides.append(x + ice / rms(ice) * 0.12)
    save("mountain_wind", level(np.array(sides), 0.13), True)


def knocks():
    for i in range(8):
        # A stone thrown up against the floor or a wheel arch.
        count = int(RATE * 0.13)
        size = rng.uniform(0.7, 1.5)
        x = ring(count, [(420 / size * rng.uniform(0.9, 1.1), 0.014, 0.9), (1150 / size, 0.009, 0.8),
                         (2700 / size, 0.005, 0.6), (5100 / size, 0.003, 0.4)])
        x += noise(count, band(1000, 7000, 1)) * decay(count, 0.002, 0.0001) * 1.5
        save(f"stone_{i}", finish(x, 0.7))
    for i in range(3):
        # Suspension running out of travel.
        count = int(RATE * 0.4)
        x = ring(count, [(rng.uniform(48, 62), 0.07, 1.6), (rng.uniform(105, 130), 0.05, 1.0), (rng.uniform(240, 330), 0.025, 0.5)])
        x += noise(count, low(700, 1)) * decay(count, 0.02) * 1.1
        rattle = stones(count, 60, 2400, 0.004, 2.0) * decay(count, 0.09, 0.02)
        save(f"thump_{i}", finish(np.tanh(x) + 0.25 * rattle / rms(rattle) * rms(x), 0.9))
    for i in range(3):
        # Bodywork meeting a tree.
        count = int(RATE * 0.9)
        x = ring(count, [(rng.uniform(60, 85), 0.09, 1.8), (rng.uniform(170, 260), 0.07, 1.0)] +
                 [(rng.uniform(400, 3200), rng.uniform(0.02, 0.13), rng.uniform(0.1, 0.4)) for _ in range(14)])
        x += noise(count, low(3500, 1)) * decay(count, 0.05) * 2.2
        bits = stones(count, 130, 3600, 0.004, 1.7) * decay(count, 0.28, 0.05)
        x = np.tanh(x * 0.9) + 0.5 * bits / rms(bits) * 0.25
        save(f"crash_{i}", finish(x, 0.95))
    count = int(RATE * 0.55)
    t = np.arange(count) / RATE
    x = noise(count, band(300, 2200, 1)) * np.sin(np.pi * t / t[-1]) ** 1.5
    save("wiper", finish(x, 0.35))


os.makedirs(OUT, exist_ok=True)
wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for make in (engine, turbo, gearbox, pops, road, knocks, desert, v8, winter):
    if not wanted or make.__name__ in wanted:
        make()
print("DONE", len(os.listdir(OUT)))
