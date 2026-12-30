# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Builds the package to install from this source: a folder, the same folder as a .zip, and the SHA-256 of that archive.

    python tools/build_package.py [output folder]        without a folder: dist/, which Git ignores

Python 3.8 or later, nothing else to install, no connection. Nothing is compiled: the package is this source, laid out for the
installer (core/ becomes scripts/, the tests and most tools stay here), plus SHA256SUMS.txt, the list of its files.

The same source gives the same files, and the same archive with the same version of Python. Another Python may pack the bytes in
another way: to compare a package with the official one, compare SHA256SUMS.txt inside, not the two archives.
"""
import glob
import hashlib
import os
import shutil
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACKAGE_TOOLS = ("studio_bridge.py", "vcl_trial.py")        # what a player needs of tools/
TESTS_ONLY = ("vcl_definition",)                             # modules of core/ that only the tests load
FOLDERS = ("install", "studio", "docs", "LICENSES")
TOP = ("*.md", "PLAYER-GUIDE.html", "LICENSE", "LICENSE-EXCEPTION.txt", "DCO.txt", "REUSE.toml", "VERSION")
# What a computer adds beside the source by itself: never packed.
SKIP = shutil.ignore_patterns("__pycache__", "*.pyc", "storage-path.txt", "backups", "models", "edition-local.js")
SUMS = "SHA256SUMS.txt"


def digest(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def files(top):
    return sorted(os.path.relpath(os.path.join(d, f), top).replace("\\", "/") for d, _, fs in os.walk(top) for f in fs)


def version(src):
    with open(os.path.join(src, "VERSION"), encoding="ascii") as f:
        return f.readline().strip()


def lay_out(src, to):
    """The folder of the package, in `to`."""
    core = os.path.join(src, "core")
    os.makedirs(os.path.join(to, "scripts", "lib"))
    os.makedirs(os.path.join(to, "tools"))
    shutil.copy(os.path.join(core, "vcl.luau"), os.path.join(to, "scripts"))
    for f in glob.glob(os.path.join(glob.escape(core), "shelves", "vcl_garage_shelf_*.luau")):       # scripts of their own: VISE gives each its file
        shutil.copy(f, os.path.join(to, "scripts"))
    for f in glob.glob(os.path.join(glob.escape(core), "vcl_*.luau")):
        if os.path.basename(f)[:-5] not in TESTS_ONLY + ("vcl_builder",):
            shutil.copy(f, os.path.join(to, "scripts", "lib"))
    shutil.copytree(os.path.join(core, "vcl_assets"), os.path.join(to, "scripts", "vcl_assets"))
    for d in FOLDERS:
        shutil.copytree(os.path.join(src, d), os.path.join(to, d), ignore=SKIP)
    for f in PACKAGE_TOOLS:
        shutil.copy(os.path.join(src, "tools", f), os.path.join(to, "tools"))
    for p in TOP:
        for f in glob.glob(os.path.join(glob.escape(src), p)):
            shutil.copy(f, to)
    with open(os.path.join(to, SUMS), "w", encoding="ascii", newline="\n") as f:
        f.writelines("%s  %s\n" % (digest(os.path.join(to, n)), n) for n in files(to) if n != SUMS)


def zip_up(folder, name, to):
    """Names in order and one date for all: nothing in the archive says when, where or by whom it was made."""
    with zipfile.ZipFile(to, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for n in files(folder):
            i = zipfile.ZipInfo(name + "/" + n, (2026, 1, 1, 0, 0, 0))
            i.create_system, i.compress_type, i.external_attr = 0, zipfile.ZIP_DEFLATED, 0o100644 << 16
            with open(os.path.join(folder, n), "rb") as f:
                z.writestr(i, f.read(), compresslevel=9)


def main(argv):
    if len(argv) > 1 or argv and argv[0].startswith("-"):
        print(__doc__)
        return 2
    out = os.path.abspath(argv[0]) if argv else os.path.join(ROOT, "dist")
    name = "Vice-Coast-Living-" + version(ROOT)
    folder, archive, sums = os.path.join(out, name), os.path.join(out, name + ".zip"), os.path.join(out, SUMS)
    if os.path.isdir(folder):
        if not os.path.isfile(os.path.join(folder, SUMS)):
            print("%s is there and was not made by this script. Nothing was done." % folder)
            return 1
        shutil.rmtree(folder)
    lay_out(ROOT, folder)
    zip_up(folder, name, archive)
    with open(sums, "w", encoding="ascii", newline="\n") as f:
        f.write("%s  %s\n" % (digest(archive), os.path.basename(archive)))
    print("%s\n%d files, %d KB\nSHA-256 %s" % (archive, len(files(folder)), os.path.getsize(archive) // 1024, digest(archive)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
