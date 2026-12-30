# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Makes the sounds of the doors and of the lift of VCL (core/vcl_assets/door-*.wav, lift-*.wav, gate.wav) out of nothing: decaying tones and filtered noise.

    python tools/build_sounds.py

No recording and no file of the game is used, so they are ours to distribute. The same command always writes the
same bytes. 44.1 kHz, 16 bits, mono.
"""

import math
import os
import random
import struct
import wave

RATE = 44100


def silence(seconds):
    return [0.0] * int(RATE * seconds)


def tones(out, at, modes, gain=1.0):
    """modes: (frequency, level, decay in seconds)."""
    start = int(at * RATE)
    for f, level, decay in modes:
        n = min(len(out) - start, int(decay * 7 * RATE))
        for i in range(max(0, n)):
            t = i / RATE
            out[start + i] += gain * level * math.exp(-t / decay) * math.sin(2 * math.pi * f * t) * min(1, i / 20)


def noise(out, at, seconds, low, high, gain, attack, rng):
    """Noise between two frequencies (one pole on each side), swelling over `attack` then dying."""
    start, a, b = int(at * RATE), math.exp(-2 * math.pi * high / RATE), math.exp(-2 * math.pi * low / RATE)
    lp = lp2 = 0.0
    n = int(seconds * RATE)
    for i in range(min(n, len(out) - start)):
        t = i / RATE
        x = rng.uniform(-1, 1)
        lp = (1 - a) * x + a * lp
        lp2 = (1 - b) * lp + b * lp2
        env = min(1, t / attack) * math.exp(-max(0, t - attack) / (seconds / 4))
        out[start + i] += gain * env * (lp - lp2)


CLICK = [(1850, .5, .006), (3120, .35, .004), (4700, .22, .003), (920, .35, .010), (410, .25, .016)]
BOLT = [(260, .7, .022), (540, .5, .016), (1240, .4, .009), (2600, .25, .005)]


def make(name, rng):
    if name == "handle":                        # the lever goes down, the latch gives
        out = silence(0.45)
        noise(out, 0.0, 0.13, 700, 3200, 0.5, 0.05, rng)
        tones(out, 0.10, CLICK, 0.75)
        noise(out, 0.10, 0.03, 900, 7000, 0.6, 0.001, rng)
        tones(out, 0.155, CLICK, 0.35)
    elif name == "close":                       # the leaf meets its frame, the latch falls in
        out = silence(0.7)
        tones(out, 0.0, [(72, 1.0, .060), (118, .7, .045), (205, .45, .030), (390, .2, .018)], 0.9)
        noise(out, 0.0, 0.10, 90, 900, 1.2, 0.002, rng)
        tones(out, 0.022, CLICK, 0.55)
        noise(out, 0.022, 0.03, 900, 6000, 0.5, 0.001, rng)
    elif name == "unlock":                      # a turn of key: two clicks and the bolt
        out = silence(0.6)
        tones(out, 0.0, CLICK, 0.4)
        noise(out, 0.02, 0.15, 1500, 5000, 0.18, 0.06, rng)
        tones(out, 0.19, BOLT, 0.8)
        noise(out, 0.19, 0.04, 400, 4500, 0.7, 0.001, rng)
    else:                                       # locked: the lever is tried twice, nothing gives
        out = silence(0.8)
        for at, gain in ((0.0, .7), (0.10, .4), (0.33, .8), (0.43, .4)):
            tones(out, at, BOLT, gain * 0.7)
            tones(out, at, CLICK, gain * 0.3)
            noise(out, at, 0.05, 300, 3500, gain * 0.7, 0.002, rng)
    top = max(abs(v) for v in out)
    fade = int(0.02 * RATE)
    for i in range(fade):
        out[-1 - i] *= i / fade
    return [v / top * 0.7 for v in out]


def hum(out, freqs, rough, rng):
    """A motor: steady tones that end where they began, and a breath of noise, both swelling at the start."""
    n = len(out)
    turns = [(round(f * n / RATE) * 2 * math.pi / n, level) for f, level in freqs]
    lp = 0.0
    for i in range(n):
        lp += 0.03 * (rng.uniform(-1, 1) - lp)
        out[i] += (sum(level * math.sin(w * i) for w, level in turns) + rough * lp) * min(1, i / (0.4 * RATE), (n - i) / (0.4 * RATE))


def lift(name, rng):
    if name == "lift-ding":                     # two soft bells
        out = silence(1.6)
        tones(out, 0.0, [(1046, 1.0, .22), (2093, .3, .12)], 0.9)
        tones(out, 0.32, [(784, 1.0, .28), (1568, .3, .15)], 0.9)
    elif name == "lift-doors":                  # they roll on their rail, then meet
        out = silence(1.5)
        hum(out, [(96, .12), (143, .07)], 1.6, rng)
        tones(out, 1.27, [(105, .5, .03), (240, .3, .02)], 0.5)
    elif name == "lift-run":                    # the cabin travels
        out = silence(4.0)
        hum(out, [(48, .5), (96, .3), (145, .12), (291, .04)], 1.0, rng)
    else:                                       # the gate of the parking: a chain and slats
        out = silence(2.4)
        hum(out, [(62, .3), (124, .22), (187, .1)], 1.4, rng)
        for k in range(20):
            noise(out, 0.15 + k * 0.105, 0.05, 500, 3200, 0.35, 0.003, rng)
        tones(out, 2.28, [(80, .8, .04), (170, .4, .03)], 0.8)
    top = max(abs(v) for v in out)
    fade = int(0.02 * RATE)
    for i in range(fade):
        out[-1 - i] *= i / fade
    return [v / top * 0.6 for v in out]


def main():
    folder = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "core", "vcl_assets")
    os.makedirs(folder, exist_ok=True)
    for k, name in enumerate(("handle", "close", "unlock", "locked")):
        write(folder, "door-" + name, make(name, random.Random(1000 + k)))
    for k, name in enumerate(("lift-ding", "lift-doors", "lift-run", "gate")):
        write(folder, name, lift(name, random.Random(2000 + k)))


def write(folder, name, samples):
    path = os.path.join(folder, name + ".wav")
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(b"".join(struct.pack("<h", int(v * 32767)) for v in samples))
    print(name, os.path.getsize(path), "bytes")


if __name__ == "__main__":
    main()
