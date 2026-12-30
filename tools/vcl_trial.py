# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""VCL trial mode: a simulated bank and a save of its own, for trying things in the game without touching the
player's money or save games.

Usage (game CLOSED):
    python -B tools/vcl_trial.py status
    python -B tools/vcl_trial.py on [--balance 5000000] [--cap 2000000]     switch it on (keeps an earlier trial's homes and money)
    python -B tools/vcl_trial.py off                        switch it off; the trial's data stays, unused
    python -B tools/vcl_trial.py reset                      switch it off and forget the trial's data
    python -B tools/vcl_trial.py home X Y Z HEADING [W D]   add a remote home to the trial (a door spot)

While it is on, VCL shows an orange banner in the game, reads no save game and never calls the game's bank:
the homes owned in the real save are simply not seen until it is switched off.

The file changed is the value VISE keeps for the VCL script (--storage, the environment variable VCL_STORAGE, or what the installer noted).
A dated copy is made before every change. Nothing is written when the game runs, or when that cannot be told.
"""
import argparse
import json
import os
import shutil
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio_bridge import DEFAULT, game_state, make_room  # noqa: E402  (where the exchange file is; whether the game runs)

KEY = "vcl_trial"
HOMES_KEY = "vcl_remote_trial"
CAP = 64 * 1024
BALANCE = 5000000


def load(path):
    if not os.path.exists(path):
        return {}
    with open(path, "r", encoding="utf-8") as f:
        data = json.load(f)
    if not isinstance(data, dict):
        raise SystemExit("The storage file is not a JSON object: nothing was changed. (%s)" % path)
    return data


def save(path, data):
    text = json.dumps(data, ensure_ascii=False, separators=(",", ":"))
    if len(text.encode("utf-8")) > CAP and make_room(data):
        text = json.dumps(data, ensure_ascii=False, separators=(",", ":"))
    if len(text.encode("utf-8")) > CAP:
        raise SystemExit("The file VISE keeps for VCL has reached its limit (%d KB): nothing was written." % (CAP // 1024))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if os.path.exists(path):
        stamp = time.strftime(".before-%Y%m%d-%H%M%S")
        n, copy = 0, path + stamp
        while os.path.exists(copy):          # two changes in the same second never share a copy
            n += 1
            copy = "%s%s-%d" % (path, stamp, n)
        shutil.copy2(path, copy)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    os.replace(tmp, path)


def describe(data):
    t = data.get(KEY)
    if not isinstance(t, dict):
        return "Trial mode: off (no trial data)."
    homes = data.get(HOMES_KEY, {}).get("homes", []) if isinstance(data.get(HOMES_KEY), dict) else []
    blocks = t.get("blocks") if isinstance(t.get("blocks"), dict) else {}
    return "Trial mode: %s. Simulated balance: %s $. Save blocks: %d. Trial homes: %d." % (
        "ON" if t.get("on") is True else "off", t.get("balance", "-"), len(blocks), len(homes))


def add_home(data, x, y, z, heading, w, d):
    box = data.get(HOMES_KEY)
    if not isinstance(box, dict) or box.get("format") != 1 or not isinstance(box.get("homes"), list):
        box = {"format": 1, "next": 1, "homes": []}
    n = max([box.get("next", 1)] + [h.get("n", 0) + 1 for h in box["homes"] if isinstance(h, dict)])
    used = {h.get("slot") for h in box["homes"] if isinstance(h, dict)
            and ((h.get("x", 0) - x) ** 2 + (h.get("y", 0) - y) ** 2) ** 0.5 < 45}
    slot = next(s for s in range(16) if s not in used)
    box["homes"].append({"n": n, "x": round(x, 2), "y": round(y, 2), "z": round(z, 2), "heading": round(heading, 4),
                         "w": w, "d": d, "slot": slot, "name": "Trial home %d" % n})
    box["next"] = n + 1
    data[HOMES_KEY] = box
    return n


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("action", choices=("status", "on", "off", "reset", "home"))
    ap.add_argument("values", nargs="*", type=float)
    ap.add_argument("--balance", type=int, default=None)
    ap.add_argument("--cap", type=int, default=None, help="what the simulated bank can hold, as BuckMe has a limit ; 0: no limit")
    ap.add_argument("--storage", default=DEFAULT)
    a = ap.parse_args(argv)
    if not a.storage:
        print("Where is the exchange file? Add --storage with its place: <game>, then scripts, .data, vcl.json. The installer of VCL notes it by itself.")
        return 2
    data = load(a.storage)
    if a.action == "status":
        print(describe(data))
        return 0
    state = game_state(a.storage)
    if state != "closed":
        print("Nothing was changed: the game %s." % ("is running" if state == "running"
                                                      else "could not be checked (is this the folder of the game?)"))
        return 2
    if a.action == "on":
        t = data.get(KEY) if isinstance(data.get(KEY), dict) else {}
        t["on"] = True
        if a.balance is not None or not isinstance(t.get("balance"), int):
            t["balance"] = a.balance if a.balance is not None else BALANCE
        if a.cap is not None:
            t.pop("cap", None)
            if a.cap > 0:
                t["cap"], t["balance"] = a.cap, min(t["balance"], a.cap)
        if not isinstance(t.get("blocks"), dict):
            t["blocks"] = {}
        data[KEY] = t
    elif a.action == "off":
        if isinstance(data.get(KEY), dict):
            data[KEY]["on"] = False
    elif a.action == "reset":
        data.pop(KEY, None)
        data.pop(HOMES_KEY, None)
        # Everything else the game keeps apart in trial mode (lists, the Studio exchange, site marks).
        for name in [k for k in data if isinstance(k, str) and k.endswith("_trial")]:
            data.pop(name, None)
    elif a.action == "home":
        if len(a.values) not in (4, 6):
            print("home needs X Y Z HEADING, and optionally W D.")
            return 2
        w, d = (a.values[4], a.values[5]) if len(a.values) == 6 else (8, 6)
        if not (3 <= w <= 25 and 3 <= d <= 25):
            print("A room is between 3 and 25 m each way.")
            return 2
        n = add_home(data, a.values[0], a.values[1], a.values[2], a.values[3], w, d)
        print("Trial home %d added." % n)
    save(a.storage, data)
    print(describe(load(a.storage)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
