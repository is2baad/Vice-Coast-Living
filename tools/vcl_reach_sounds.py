# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Makes the sounds of the work done by hand (core/vcl_assets/work-*.wav) out of nothing, as build_sounds.py does.

    python tools/vcl_reach_sounds.py

No recording and no file of the game is used. The same command always writes the same bytes. 44.1 kHz, 16 bits, mono.
"""

import os
import random
import struct
import wave

from build_sounds import CLICK, RATE, noise, silence, tones


def make(name, rng):
    if name == "hammer":                        # steel on a nail, the wood behind it
        out = silence(0.35)
        tones(out, 0.0, [(140, .9, .030), (310, .5, .020), (1650, .35, .012), (3900, .25, .007)], 0.9)
        noise(out, 0.0, 0.05, 200, 5000, 0.8, 0.001, rng)
    elif name == "ratchet":                     # a wrench or a screwdriver: three small teeth
        out = silence(0.30)
        for at, gain in ((0.0, .6), (0.07, .8), (0.14, .5)):
            tones(out, at, CLICK, gain * 0.5)
            noise(out, at, 0.03, 1500, 6000, gain * 0.4, 0.002, rng)
    elif name == "scrub":                       # a wet sponge, one way
        out = silence(0.45)
        noise(out, 0.0, 0.42, 600, 3800, 0.9, 0.14, rng)
    elif name == "roller":                      # paint pressed on a wall, one stroke
        out = silence(0.90)
        noise(out, 0.0, 0.85, 250, 1700, 0.9, 0.30, rng)
        for k in range(9):
            noise(out, 0.08 + k * 0.08, 0.04, 800, 3000, 0.12, 0.01, rng)
    else:                                       # plunge: the rubber takes, then lets go
        out = silence(0.55)
        noise(out, 0.0, 0.25, 80, 600, 1.4, 0.08, rng)
        tones(out, 0.27, [(95, .9, .035), (170, .7, .028), (330, .3, .015)], 0.8)
    top = max(abs(v) for v in out)
    fade = int(0.02 * RATE)
    for i in range(fade):
        out[-1 - i] *= i / fade
    return [v / top * 0.7 for v in out]


def main():
    folder = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "core", "vcl_assets")
    for k, name in enumerate(("hammer", "ratchet", "scrub", "roller", "plunge")):
        samples = make(name, random.Random(2000 + k))
        path = os.path.join(folder, "work-%s.wav" % name)
        with wave.open(path, "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(RATE)
            f.writeframes(b"".join(struct.pack("<h", int(v * 32767)) for v in samples))
        print(name, os.path.getsize(path), "bytes")


if __name__ == "__main__":
    main()
