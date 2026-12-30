# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Runs the tests, several at a time. No game is needed and nothing is written outside a temporary folder.

  python tests/run.py            every suite that can run on this machine
  python tests/run.py studio     only VCL Studio (needs Node.js 18 or newer)

The Python suites need the "lupa" package. The Luau suites need VISE's own test host, told by three environment
variables: VCL_TEST_HOST (vise-mod-test), VCL_TEST_LIB (VISE's scripts/lib) and VCL_TEST_NATIVES (VISE's natives profile).
A suite that cannot run is reported as SKIPPED, never as passed. Exit code 1 when one fails.
"""
import concurrent.futures
import glob
import importlib.util
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)


def run(name, command):
    start = time.time()
    p = subprocess.run(command, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=600)
    text = p.stdout.decode("utf-8", "replace")
    return "%s (%d s)" % (name, round(time.time() - start)), p.returncode == 0, text


PARTS = 7


def luau_folder(kind, part=0):
    """A folder laid out as the test host wants it: the modules in lib/, the tests in tests/."""
    d = tempfile.mkdtemp(prefix="vcl-test-")
    core = os.path.join(ROOT, "core")
    os.makedirs(os.path.join(d, "lib"))
    if kind == "entry":
        shutil.copytree(os.path.join(HERE, "entry", "tests"), os.path.join(d, "tests"))
        for f in glob.glob(os.path.join(core, "shelves", "*.luau")):       # scripts of their own, beside vcl.luau
            shutil.copy(f, d)
    else:
        os.makedirs(os.path.join(d, "tests"))
        files = sorted(glob.glob(os.path.join(HERE, "luau", "tests", "*.luau")), key=lambda f: (-os.path.getsize(f), f))
        for f in files[part::PARTS]:
            shutil.copy(f, os.path.join(d, "tests"))
        for f in glob.glob(os.path.join(HERE, "luau", "lib", "*.luau")):
            shutil.copy(f, os.path.join(d, "lib"))
        shutil.copy(os.path.join(HERE, "luau", "vcl_mod.luau"), d)
    # last: a copy of core/ left in tests/luau/lib must never replace the real one
    for f in glob.glob(os.path.join(core, "*.luau")):
        shutil.copy(f, d if kind == "entry" and os.path.basename(f) == "vcl.luau" else os.path.join(d, "lib"))
    return d


def whole_folder(lib):
    """The whole script over a pretend game (tests/whole): each call of the game goes to vcl_pretend instead of VISE's native table."""
    d = tempfile.mkdtemp(prefix="vcl-test-")
    os.makedirs(os.path.join(d, "lib"))
    os.makedirs(os.path.join(d, "tests"))
    for f in glob.glob(os.path.join(HERE, "luau", "lib", "*.luau")) + [os.path.join(HERE, "whole", n) for n in ("vcl_pretend.luau", "vcl_loads.luau")]:
        shutil.copy(f, os.path.join(d, "lib"))
    shutil.copy(os.path.join(HERE, "whole", "vcl_budget.test.luau"), os.path.join(d, "tests"))
    for f in glob.glob(os.path.join(ROOT, "core", "*.luau")) + glob.glob(os.path.join(lib, "ui_kit*.luau")):
        name = os.path.basename(f)
        with open(f, encoding="utf-8", newline="") as t:
            s = t.read()
        text = re.sub(r"\bvise\.(native|memory|mm3_64)\b", r"PRETEND.\1", s)
        if text != s:                                       # (after "--!strict", that must stay the first line)
            text = re.sub(r"^(--!\w+[^\n]*\n)?", lambda m: (m.group(0) or "") + 'local PRETEND: any = require("vcl_pretend") ', text, count=1)
        text = text.replace("local function load_atlas(): boolean", "local function load_atlas(): boolean if true then return true end")
        if name == "vcl.luau":
            mark = "telly.main = function(dt)"              # its tick begins with part of its steps taken (vcl_pretend, burn)
            assert text.count(mark) == 1
            text = text.replace(mark, mark + " PRETENDED.burn()")
            text = ('local PRETENDED = require("vcl_pretend") PRETENDED.begin() vise.storage.set("vcl_trial", vise.storage.get("vcl_trial") or { on = true, balance = 100000000, blocks = {} }) ' + text +
                    "\nPRETENDED.ctx = { remote = function() return remote end, telly = telly, core = core, menu = openMenu, app = openBig, big = big, ui = UI }\n")
        else:                                               # each module says when it is compiled
            told = 'require("vcl_loads").add("%s", %d) ' % (name[:-5], len(s))
            text = re.sub(r"^(--!\w+[^\n]*\n)?", lambda m: (m.group(0) or "") + told, text, count=1)
        with open(os.path.join(d, name) if name == "vcl.luau" else os.path.join(d, "lib", name), "w", encoding="utf-8", newline="") as t:
            t.write(text)
    return d


def main():
    only = sys.argv[1] if len(sys.argv) > 1 else ""
    jobs, skipped, folders = [], [], []
    node = shutil.which("node")
    for f in sorted(glob.glob(os.path.join(HERE, "studio", "*.test.js"))):
        name = "studio/" + os.path.basename(f)
        if not node:
            skipped.append((name, "Node.js not found"))
        elif name == "studio/autodesign.test.js":          # the longest one, in four parts
            jobs.extend(("%s %d/4" % (name, k + 1), [node, f, "%d/4" % k]) for k in range(4))
        else:
            jobs.append((name, [node, f]))
    serve = os.path.join(ROOT, "studio", "serve.py")
    if os.path.exists(serve):
        jobs.append(("studio/serve.py --check", [sys.executable, "-B", serve, "--check"]))
    if only != "studio" and os.path.isdir(os.path.join(ROOT, "core")):
        lupa = importlib.util.find_spec("lupa")
        for f in sorted(glob.glob(os.path.join(HERE, "*.py"))):
            name = os.path.basename(f)
            with open(f, encoding="utf-8") as t:
                ours = "SPDX-License-Identifier" in t.read(400)        # not a script of somebody else left there
            if name != "run.py" and ours:
                jobs.append((name, [sys.executable, "-B", f])) if lupa else skipped.append((name, "lupa not installed"))
        host, lib, natives = (os.environ.get(k, "") for k in ("VCL_TEST_HOST", "VCL_TEST_LIB", "VCL_TEST_NATIVES"))
        for kind, part in [("luau", n) for n in range(PARTS)] + [("entry", 0), ("whole", 0)]:
            name = "luau %d/%d" % (part + 1, PARTS) if kind == "luau" else kind
            if host and lib and natives:
                folders.append(whole_folder(lib) if kind == "whole" else luau_folder(kind, part))
                # entry/ waits for the clock on the wall: a busy computer needs more of the pretend time ; every door of every
                # home (vcl_inner_doors_walk) takes about 160 seconds of it, and the others of its part need theirs
                jobs.append((name, [host, folders[-1], "--lib", lib, "--natives", natives] + {"entry": ["--seconds", "600"], "whole": ["--seconds", "3000", "--tick", "0.0166667"]}.get(kind, ["--seconds", "400"])))
            else:
                skipped.append((name, "VCL_TEST_HOST, VCL_TEST_LIB and VCL_TEST_NATIVES are not set"))
    bad = 0
    with concurrent.futures.ThreadPoolExecutor(max(2, min(14, (os.cpu_count() or 4) // 2))) as pool:
        for name, ok, text in pool.map(lambda j: run(*j), jobs):
            said = [l.strip() for l in text.splitlines() if re.search(r"passed|tests:|checked", l)]
            print("%-4s %-38s %s" % ("ok" if ok else "FAIL", name, said[-1][:110] if said else ""))
            if not ok:
                bad += 1
                lines = [l for l in text.splitlines() if re.search(r"FAIL|Error|error:|assert", l)] or text.splitlines()[-8:]
                print("\n".join("       " + l.strip()[:220] for l in lines[:int(os.environ.get("VCL_TEST_LINES", "12"))]))
    for name, why in skipped:
        print("SKIPPED %s: %s" % (name, why))
    for d in folders:
        shutil.rmtree(d, ignore_errors=True)
    print("%d suites run, %d failed, %d skipped" % (len(jobs), bad, len(skipped)))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
