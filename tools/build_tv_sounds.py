# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Makes the sounds of VCL's televisions (core/vcl_assets/tv-*.wav) out of nothing: tones and filtered noise.

    python tools/build_tv_sounds.py

No recording and no file of the game is used, so they are ours to distribute. The same command always writes the
same bytes. 16 kHz, 16 bits, mono. All but the click are made to be played again and again.
"""

import math
import os
import random
import struct
import wave

RATE = 16000
LOOP = 12.0


def band(x, low, high):
    """Keeps what lies between two frequencies (one pole on each side)."""
    a, b = math.exp(-2 * math.pi * high / RATE), math.exp(-2 * math.pi * low / RATE)
    lp = lp2 = 0.0
    out = []
    for v in x:
        lp = (1 - a) * v + a * lp
        lp2 = (1 - b) * lp + b * lp2
        out.append(lp - lp2)
    return out


def hiss(seconds, rng):
    return [rng.uniform(-1, 1) for _ in range(int(seconds * RATE))]


def resonator(x, f, width):
    r = math.exp(-math.pi * width / RATE)
    a, b = 2 * r * math.cos(2 * math.pi * f / RATE), -r * r
    y1 = y2 = 0.0
    out = []
    for v in x:
        y = (1 - r) * v + a * y1 + b * y2
        y1, y2 = y, y1
        out.append(y)
    return out


VOWELS = [(730, 1090), (270, 2290), (530, 1840), (570, 840), (300, 870), (660, 1720)]


def talk(rng):
    """Somebody who speaks in the next room: the tune of a voice, no words."""
    out = [0.0] * int(LOOP * RATE)
    t = 0.1
    while t < LOOP - 1.2:
        pitch = rng.uniform(105, 125)
        for k in range(rng.randint(5, 11)):                 # a sentence, its voice going down
            long = rng.uniform(0.10, 0.20)
            if t + long > LOOP - 0.2:
                break
            n, phase, f = int(long * RATE), 0.0, pitch * (1.12 - 0.03 * k) * rng.uniform(0.95, 1.08)
            buzz = []
            for i in range(n):
                phase = (phase + f / RATE) % 1.0
                buzz.append((1 - 2 * phase) * math.sin(math.pi * i / n) ** 0.6)
            f1, f2 = rng.choice(VOWELS)
            for i, (a, b) in enumerate(zip(resonator(buzz, f1, 90), resonator(buzz, f2, 130))):
                out[int(t * RATE) + i] += a + 0.5 * b
            t += long + rng.choice((0.0, 0.02, 0.05))
        t += rng.uniform(0.25, 0.6)
    return out


def music(_rng):
    """Twelve seconds of a slow tune at 100 beats a minute: four chords, a bass, a melody of our own."""
    out = [0.0] * int(LOOP * RATE)
    beat = 0.6

    def note(at, midi, seconds, gain, soft):
        f, start = 440 * 2 ** ((midi - 69) / 12), int(at * RATE)
        for i in range(int(seconds * RATE)):
            t = i / RATE
            env = min(1, t / 0.01) * math.exp(-t / (seconds * 0.45)) * min(1, (seconds - t) / 0.03)
            s = math.sin(2 * math.pi * f * t) + soft * math.sin(4 * math.pi * f * t) + soft / 2 * math.sin(6 * math.pi * f * t)
            out[(start + i) % len(out)] += gain * env * s

    chords = [(45, 60, 64, 69), (41, 60, 65, 69), (48, 60, 64, 67), (43, 59, 62, 67)]
    tune = [76, None, 74, 72, 69, None, 72, None, 74, 72, None, 67, 71, None, 74, None, 76, 79, None, 74]
    for bar in range(5):
        root, *rest = chords[bar % 4]
        for b in range(4):
            at = (bar * 4 + b) * beat
            note(at, root, 0.5, 0.5, 0.3)
            for m in rest:
                note(at + beat / 2, m, 0.25, 0.14, 0.4)
            if tune[bar * 4 + b]:
                note(at, tune[bar * 4 + b], 0.8, 0.28, 0.2)
    return out


def crowd(rng):
    """A stadium: a murmur that swells, a cheer."""
    low, high = band(hiss(LOOP, rng), 250, 900), band(hiss(LOOP, rng), 700, 2600)
    out = []
    for i, (a, b) in enumerate(zip(low, high)):
        t = i / RATE
        cheer = math.exp(-((t - 7.5) / 1.1) ** 2)
        out.append(a * (0.6 + 0.2 * math.sin(2 * math.pi * t / 4) + 0.8 * cheer) + b * (0.15 + 0.9 * cheer))
    return out


def static(rng):
    return [0.5 * v for v in band(hiss(LOOP / 2, rng), 400, 6000)]


def click(rng):
    out = [0.0] * int(0.12 * RATE)
    for i in range(len(out)):
        t = i / RATE
        out[i] = 0.7 * math.sin(2 * math.pi * 1900 * t) * math.exp(-t / 0.005) + 0.5 * math.sin(2 * math.pi * 420 * t) * math.exp(-t / 0.014) \
            + 0.3 * rng.uniform(-1, 1) * math.exp(-t / 0.003)
    return out


def main():
    folder = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "core", "vcl_assets")
    os.makedirs(folder, exist_ok=True)
    for k, (name, make, top) in enumerate((("talk", talk, .7), ("music", music, .6), ("crowd", crowd, .7), ("static", static, .35), ("click", click, .7))):
        samples = make(random.Random(2000 + k))
        peak, fade = max(abs(v) for v in samples), int(0.01 * RATE)
        for i in range(fade):                               # no crack where the loop starts again
            samples[i] *= i / fade
            samples[-1 - i] *= i / fade
        path = os.path.join(folder, "tv-%s.wav" % name)
        with wave.open(path, "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(RATE)
            f.writeframes(b"".join(struct.pack("<h", int(v / peak * top * 32767)) for v in samples))
        rms = math.sqrt(sum((v / peak * top) ** 2 for v in samples) / len(samples))
        print(name, os.path.getsize(path), "bytes", "rms %.3f" % rms)


if __name__ == "__main__":
    main()
