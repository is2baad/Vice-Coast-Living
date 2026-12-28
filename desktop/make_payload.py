# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Fills payload/ with what VCL Desktop carries of the mod: its scripts, the Studio, the player's guide and the licences.

    python tools/build_package.py                     from the top of the repository: makes dist/Vice-Coast-Living-<version>
    python desktop/make_payload.py [that folder]      without a folder: the one of dist/ for the version of the repository

Python 3.8 or later. What belongs to VCL Desktop alone in payload/licences is tracked and stays. Everything is copied unchanged."""
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "payload")
NOT_STUDIO = ("README.txt", "Start-VCL-Studio.cmd", "serve.py")          # the application does that work itself
NOTICES = ("AUTHORS.md", "CHANGELOG.md", "CREDITS.md", "DEPENDENCIES.md", "DISCLAIMER.md", "KNOWN-ISSUES.md", "LICENSE",
           "LICENSE-EXCEPTION.txt", "PRIVACY.md", "THIRD-PARTY-NOTICES.md", "TRADEMARKS.md")
GUIDE = ("PLAYER-GUIDE.html", "docs/images/studio-3d.png", "docs/images/studio-plan.png", "studio/icon.svg")


def copy(source, to):
    os.makedirs(os.path.dirname(to), exist_ok=True)
    shutil.copyfile(source, to)


def tree(source, to, leave=()):
    for d, _, names in os.walk(source):
        for n in names:
            full = os.path.join(d, n)
            rel = os.path.relpath(full, source)
            if rel not in leave:
                copy(full, os.path.join(to, rel))


def main(argv):
    if len(argv) > 1 or argv and argv[0].startswith("-"):
        print(__doc__)
        return 2
    if argv:
        package = os.path.abspath(argv[0])
    else:
        top = os.path.dirname(HERE)
        with open(os.path.join(top, "VERSION"), encoding="ascii") as f:
            package = os.path.join(top, "dist", "Vice-Coast-Living-" + f.readline().strip())
    if not os.path.isfile(os.path.join(package, "SHA256SUMS.txt")) or not os.path.isfile(os.path.join(package, "scripts", "vcl.luau")):
        print("This is not a package of VCL: %s" % package)
        return 1
    for d in ("mod", "studio", "guide"):
        shutil.rmtree(os.path.join(OUT, d), ignore_errors=True)
    tree(os.path.join(package, "scripts"), os.path.join(OUT, "mod", "scripts"))
    for n in ("SHA256SUMS.txt", "VERSION"):
        copy(os.path.join(package, n), os.path.join(OUT, "mod", n))
    tree(os.path.join(package, "studio"), os.path.join(OUT, "studio"), NOT_STUDIO)
    for n in GUIDE:
        copy(os.path.join(package, n), os.path.join(OUT, "guide", n))
    tree(os.path.join(package, "LICENSES"), os.path.join(OUT, "licences", "texts"))
    for n in NOTICES:
        copy(os.path.join(package, n), os.path.join(OUT, "licences", n))
    copy(os.path.join(package, "studio", "lib", "THREE-LICENSE.txt"), os.path.join(OUT, "licences", "third-party", "three.js-LICENSE.txt"))
    print("payload: %d files" % sum(len(f) for _, _, f in os.walk(OUT)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
