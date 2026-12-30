# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Writes to the game's storage file never happen on a guess, never lose the copy of what they replace, and a
damaged file is left as it is. Scratch files only; never the game's folder.

Usage:  python tests/reliability.py
"""
import json
import os
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import studio_bridge as bridge  # noqa: E402
import vcl_trial  # noqa: E402

PROJECT = {"format": "vcl-project", "version": 1, "property": {"id": "test.flat", "name": "Test"},
           "frame": {"x": 0, "y": 0, "z": 0, "heading": 0}, "zones": [], "floors": [],
           "models": ["prop_test"], "items": [[1, 1, 2, 0, 90, 0]]}


class Run:
    def __init__(self, code, out):
        self.returncode, self.stdout = code, out


def raises(fn):
    try:
        fn()
    except SystemExit as e:
        return str(e) or "exit"
    except ValueError as e:
        return "value: " + str(e)
    return None


def read(path):
    with open(path, "rb") as f:
        return f.read()


def detection():
    """What each answer allows. How the game is recognised is tested in game_open.py."""
    kept = bridge.game_state
    try:
        for state, want in (("closed", False), ("running", True), ("unknown", "unknown")):
            bridge.game_state = lambda run=None, s=state: s
            assert bridge.game_running() == want and bool(bridge.game_running()) == (state != "closed")
    finally:
        bridge.game_state = kept
    return 3


def no_write_on_a_guess(tmp):
    storage = os.path.join(tmp, "guess", "vcl.json")
    os.makedirs(os.path.dirname(storage))
    with open(storage, "w", encoding="utf-8") as f:
        json.dump({"other": 1}, f)
    project = os.path.join(tmp, "p.json")
    with open(project, "w", encoding="utf-8") as f:
        json.dump(PROJECT, f)
    before = read(storage)
    kept = bridge.game_state
    try:
        for state in ("unknown", "running"):
            bridge.game_state = lambda run=None, s=state: s
            why = raises(lambda: bridge.main(["push", project, "--file", storage]))
            assert why and ("could not be checked" in why) == (state == "unknown"), why
            assert read(storage) == before, "written while the game is " + state
            why = raises(lambda: bridge.main(["layout", "some_building", "default", "--file", storage]))
            assert why and read(storage) == before, "layout written while the game is " + state
        # the place of a private lift: a short text, or the project is refused (the game judges the place itself)
        assert bridge.check(dict(PROJECT, lift="b-2.00")) is None and bridge.check(dict(PROJECT, lift=None)) is None
        assert all(bridge.check(dict(PROJECT, lift=bad)) == "damaged (lift)" for bad in ({}, 3, "b" * 11, "b\n1.00"))
        bridge.game_state = lambda run=None: "closed"
        assert bridge.main(["push", project, "--file", storage]) == 0
        assert json.loads(read(storage))["other"] == 1 and read(storage) != before
        # the trial tool: the same rule
        kept_trial = vcl_trial.game_state
        try:
            now = read(storage)
            for state in ("unknown", "running"):
                vcl_trial.game_state = lambda path=None, s=state: s
                assert vcl_trial.main(["--storage", storage, "on"]) == 2 and read(storage) == now
        finally:
            vcl_trial.game_state = kept_trial
    finally:
        bridge.game_state = kept
    return 9


def copies_never_shared(tmp):
    storage = os.path.join(tmp, "copies", "vcl.json")
    os.makedirs(os.path.dirname(storage))
    bridge.save(storage, {"n": 0})
    stamp = time.strftime("%Y%m%d-%H%M%S")
    for n in range(1, 6):                      # five changes, most of them in the same second
        bridge.save(storage, {"n": n})
    copies = sorted(n for n in os.listdir(os.path.dirname(storage)) if ".before-" in n)
    assert len(copies) == 5, copies
    seen = sorted(json.loads(read(os.path.join(os.path.dirname(storage), c)))["n"] for c in copies)
    assert seen == [0, 1, 2, 3, 4], "a copy was overwritten: %r (first second %s)" % (seen, stamp)
    assert json.loads(read(storage)) == {"n": 5} and not os.path.exists(storage + ".tmp")
    return 3


def damaged_file_left_alone(tmp):
    project = os.path.join(tmp, "p2.json")
    with open(project, "w", encoding="utf-8") as f:
        json.dump(PROJECT, f)
    done = 0
    kept = bridge.game_state
    bridge.game_state = lambda run=None: "closed"
    try:
        for name, text in (("cut", '{"vcl_studio":{"outbox":{"a":'), ("list", "[1,2,3]"), ("empty", ""), ("binary", "\x00\x01")):
            folder = os.path.join(tmp, "bad-" + name)
            os.makedirs(folder)
            storage = os.path.join(folder, "vcl.json")
            with open(storage, "w", encoding="utf-8") as f:
                f.write(text)
            before = read(storage)
            why = raises(lambda: bridge.main(["push", project, "--file", storage]))
            assert why, "a damaged file (%s) was accepted" % name
            assert read(storage) == before and os.listdir(folder) == ["vcl.json"], "a damaged file (%s) was touched" % name
            raises(lambda: vcl_trial.main(["--storage", storage, "on"]))      # refused or not: never a write
            assert read(storage) == before and os.listdir(folder) == ["vcl.json"]
            done += 1
        # an interrupted write of ours (a .tmp left behind) does not stop the next one, and is not read
        folder = os.path.join(tmp, "tmp-left")
        os.makedirs(folder)
        storage = os.path.join(folder, "vcl.json")
        with open(storage, "w", encoding="utf-8") as f:
            json.dump({"other": 2}, f)
        with open(storage + ".tmp", "w", encoding="utf-8") as f:
            f.write('{"half":')
        assert bridge.main(["push", project, "--file", storage]) == 0
        data = json.loads(read(storage))
        assert data["other"] == 2 and "test.flat" in data[bridge.KEY]["inbox"] and not os.path.exists(storage + ".tmp")
        done += 1
        # over VISE's size limit: refused, nothing written
        folder = os.path.join(tmp, "big")
        os.makedirs(folder)
        storage = os.path.join(folder, "vcl.json")
        with open(storage, "w", encoding="utf-8") as f:
            json.dump({"other": "x" * (bridge.CAP - 200)}, f)
        before = read(storage)
        why = raises(lambda: bridge.main(["push", project, "--file", storage]))
        assert why and "limit" in why and read(storage) == before, why
        done += 1
        # full of the copies the game made: those of the homes he was not in lately make room, the last one and one that waits stay
        copy = {"t": "x" * 12000}
        with open(storage, "w", encoding="utf-8") as f:
            json.dump({"mine": ["y" * 8640] * 2, bridge.KEY: {"inbox": {"home.d": {"t": "z"}}, "recent": ["home.a", "home.d", "home.b"],
                "outbox": {"home.a": copy, "home.b": copy, "home.c": copy, "home.d": copy}}}, f)
        assert bridge.main(["push", project, "--file", storage]) == 0
        data = json.loads(read(storage))
        box = data[bridge.KEY]
        assert os.path.getsize(storage) <= bridge.CAP and len(data["mine"]) == 2 and "test.flat" in box["inbox"]
        assert sorted(box["outbox"]) == ["home.a", "home.b", "home.d"] and box["recent"] == ["home.a", "home.d", "home.b"], sorted(box["outbox"])
        done += 1
    finally:
        bridge.game_state = kept
    return done


def letter_for_letter():
    """Identifiers and names packed for the game come back as they were, never read as numbers."""
    p = dict(PROJECT, natives=[["0x0123456789abcdef", 1.5, -2, 0, 90], ["prop_chair_01a", 1, 2, 3, 4]],
             floors=[{"name": n, "z": 3 * i, "height": 2.8} for i, n in enumerate(("007", "1e3", "1_0", "0x10", "2.0"))])
    back = bridge.open_project(bridge.close_project(p))
    assert back["natives"] == p["natives"], back["natives"]
    assert back["floors"] == p["floors"], back["floors"]
    return 1


def main():
    n = detection() + letter_for_letter()
    with tempfile.TemporaryDirectory(prefix="vcl-reliability-") as tmp:
        n += no_write_on_a_guess(tmp)
        n += copies_never_shared(tmp)
        n += damaged_file_left_alone(tmp)
    print("%d passed (storage reliability)" % n)
    return 0


if __name__ == "__main__":
    sys.exit(main())
