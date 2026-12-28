# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Is the game seen as open? A made-up game folder, with a harmless program of Windows in the place of the game.

  python tests/game_open.py            (Windows)
"""
import os
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools"))
import studio_bridge as bridge  # noqa: E402

if os.name != "nt":
    print("not on Windows: nothing to test")
    sys.exit(0)
with tempfile.TemporaryDirectory(prefix="vcl \u00e9 game ") as d:
    game = os.path.join(d, "My game")
    os.makedirs(os.path.join(game, "scripts", ".data"))
    place = os.path.join(game, "scripts", ".data", "vcl.json")
    assert bridge.game_state(place) == "unknown", "a folder without any program"
    program = shutil.copy(os.path.join(os.environ["SystemRoot"], "System32", "ping.exe"), os.path.join(game, "AnyName.exe"))
    assert bridge.game_state(place) == "closed" and bridge.game_running(place) is False
    p = subprocess.Popen([program, "-n", "60", "127.0.0.1"], stdout=subprocess.DEVNULL)
    try:
        assert bridge.game_state(place) == "running" and bridge.game_running(place) is True
        assert bridge.game_state(place.upper()) == "running", "however the path is written"
        assert bridge.game_state(os.path.join(d, "a copy.json")) == "closed", "a copy that no game reads"
    finally:
        p.kill()
        p.wait()
    assert bridge.game_state(place) == "closed"
    # a program Windows says nothing about counts by its name, and only when the folder has one of that name
    assert bridge.game_state(place, lambda: [("System", ""), ("anyname.EXE", "")]) == "running"
    assert bridge.game_state(place, lambda: [("System", ""), ("other.exe", "")]) == "closed"
    # a folder beside, whose name only starts the same
    assert bridge.game_state(place, lambda: [("x.exe", game + " 2\\x.exe")]) == "closed"

    def broken():
        raise OSError("no list")
    assert bridge.game_state(place, broken) == "unknown" and bridge.BUSY["unknown"]
print("1 passed, 0 failed (is the game open)")
