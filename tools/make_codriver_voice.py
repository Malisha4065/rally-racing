#!/usr/bin/env python3
"""Records the codriver's voice clips with Piper, an offline speech tool.

Usage: tools/make_codriver_voice.py <piper program> <voice.onnx> [--all]
Makes the clips that are missing, or every clip with --all.
Needs ffmpeg. The voice used is listed in CREDITS.md.
"""
import array
import json
import math
import os
import subprocess
import sys
import tempfile
import wave
from concurrent.futures import ThreadPoolExecutor

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "voice")
NUMBERS = ["hairpin", "one", "two", "three", "four", "five", "six"]
DISTANCES = {30: "thirty", 40: "forty", 50: "fifty", 60: "sixty", 70: "seventy", 80: "eighty",
             100: "one hundred", 120: "one twenty", 150: "one fifty", 200: "two hundred",
             250: "two fifty", 300: "three hundred", 400: "four hundred"}
LOUDNESS = 0.16  # RMS of the spoken part
# A headset microphone in a noisy car.
RADIO = ("highpass=f=230,lowpass=f=6200,equalizer=f=2400:t=q:w=1.1:g=4,"
         "acompressor=threshold=0.12:ratio=4:attack=4:release=70:makeup=1.6,alimiter=limit=0.89:level=0")


def phrases():
    clips = {"caution": "caution,", "crest": "crest,", "jump": "jump,", "finish": "over finish.",
             "over_crest": "over crest,", "into": "into,", "and": "and,"}
    for side in ("left", "right"):
        clips[f"{side}_0"] = f"hairpin {side},"
        for grade in range(1, 7):
            clips[f"{side}_{grade}"] = f"{side} {NUMBERS[grade]},"
            for size in ("long", "short"):
                clips[f"{side}_{grade}_{size}"] = f"{side} {NUMBERS[grade]} {size},"
    for count, word in enumerate(["go!", "one.", "two.", "three.", "four.", "five."]):
        clips[f"count_{count}"] = word
    for grade in range(7):
        clips[f"tightens_{grade}"] = f"tightens {NUMBERS[grade]},"
        clips[f"opens_{grade}"] = f"opens {NUMBERS[grade]},"
    clips.update({str(metres): words + "," for metres, words in DISTANCES.items()})
    return clips


def trim(source, target):
    """Cuts the silence off both ends and evens out the loudness."""
    with wave.open(source) as clip:
        rate = clip.getframerate()
        samples = array.array("h", clip.readframes(clip.getnframes()))
    step = rate // 100
    levels = [math.sqrt(sum(s * s for s in samples[i:i + step]) / step) / 32768
              for i in range(0, len(samples) - step, step)]
    gate = max(levels) * 0.035
    loud = [i for i, level in enumerate(levels) if level > gate]
    first, last = max(loud[0] - 2, 0) * step, min((loud[-1] + 4) * step, len(samples))
    spoken = [level for level in levels if level > gate * 4]
    gain = LOUDNESS / math.sqrt(sum(v * v for v in spoken) / len(spoken))
    samples = samples[first:last]
    fade = step
    for i, value in enumerate(samples):
        edge = min(1.0, i / fade, (len(samples) - 1 - i) / (fade * 2))
        samples[i] = int(max(-32767, min(32767, value * gain * edge)))
    with wave.open(target, "wb") as clip:
        clip.setparams((1, 2, rate, 0, "NONE", None))
        clip.writeframes(samples.tobytes())
    return len(samples) / rate


def main():
    piper, voice = sys.argv[1:3]
    os.makedirs(OUT, exist_ok=True)
    clips = phrases()
    if "--all" not in sys.argv:
        clips = {name: text for name, text in clips.items() if not os.path.exists(f"{OUT}/{name}.ogg")}
    if not clips:
        return
    with tempfile.TemporaryDirectory() as work:
        lines = "\n".join(json.dumps({"text": text, "output_file": f"{work}/{name}.wav"})
                          for name, text in clips.items())
        subprocess.run([piper, "--model", voice, "--json-input", "--length_scale", "0.86", "--noise_scale", "0.5",
                        "--noise_w", "0.55", "--sentence_silence", "0", "--quiet"],
                       input=lines, text=True, check=True, stdout=subprocess.DEVNULL)

        def finish(name):
            seconds = trim(f"{work}/{name}.wav", f"{work}/{name}_t.wav")
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", f"{work}/{name}_t.wav", "-af", RADIO,
                            "-ar", "22050", "-ac", "1", "-c:a", "libvorbis", "-q:a", "4", "-map_metadata", "-1",
                            f"{OUT}/{name}.ogg"], check=True)
            return name, seconds
        with ThreadPoolExecutor(4) as pool:
            lengths = dict(pool.map(finish, clips))
    order = sorted(lengths, key=lambda n: lengths[n] / len(clips[n]))
    print(f"{len(clips)} clips, {sum(lengths.values()):.0f} s")
    print("quickest:", ", ".join(f"{n} {lengths[n]:.2f}" for n in order[:6]))
    print("slowest:", ", ".join(f"{n} {lengths[n]:.2f}" for n in order[-8:]))


main()
