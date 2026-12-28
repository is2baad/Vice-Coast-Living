# Contributing

Ideas, bug reports and code are welcome. The [issues page](https://github.com/is2baad/Vice-Coast-Living/issues) has a form for each: a bug, a compatibility report (another version of VISE or of the
game), an idea. A security problem goes another way: [SECURITY.md](SECURITY.md).

## Licence of contributions

- What you contribute is under the licence of the file you change: GPL-3.0-or-later for the code, **with the additional permission of
  [LICENSE-EXCEPTION.txt](LICENSE-EXCEPTION.txt)** for the scripts in `core/`; CC BY 4.0 for documents; CC0 for ready-made plans. You keep your copyright.
- Sign off each commit (`git commit -s`): you certify the [Developer Certificate of Origin](DCO.txt), that is, that you have the right to give this work.
  A pseudonym and a no-reply address are fine. The line stays public for good.
- Say if an AI assistant wrote part of it. Only a person can sign off, and that person is responsible for it.

## What cannot be accepted

- Any file taken from a game: models, textures, sounds, images, animations, texts, maps, archives, or shapes made from them.
- Code or data of another project without a licence that allows it. Say where it comes from, and add it to THIRD-PARTY-NOTICES.md.
- Anything for online play, anything that works around a protection, links to copies of a game or help with them.
- Real brands and real people.

## How

1. One subject per pull request, with the reason in a sentence.
2. `python tests/run.py` must pass, and a bug fix comes with a test that fails without it. A suite that cannot run is shown as SKIPPED.

   | Suites | Need |
   |---|---|
   | Studio | Node.js 18+ |
   | Rules (`tests/*.py`) and the generators in `tools/` | Python 3.8+ and `pip install lupa` |
   | Scripts (`tests/luau`, `tests/entry`) | VISE's Developer SDK, from its [releases](https://github.com/letilav0/VISE/releases), and three variables: see below |
   | Installer (`tests/installer.ps1`) | Windows PowerShell |

   In the folder of the SDK (PowerShell, then `python tests/run.py` in the same window):

       $env:VCL_TEST_HOST = "<SDK>\bin\vise-mod-test.exe"
       $env:VCL_TEST_LIB = "<SDK>\scripts\lib"
       $env:VCL_TEST_NATIVES = "<SDK>\profiles\natives.1.0.2.1.json"

3. Nothing is compiled and nothing has to be installed to change the code: Luau, plain JavaScript, Python's standard library. After a change in `core/`, run `tools/build_studio_data.py`,
   `tools/build_finishes_data.py` and `tools/build_seats_data.py`.
4. `python tools/build_package.py` makes the package a player installs, in `dist/`: the same files as the official one for the same source. To try your change in the
   game, install that package, or drop the game folder on `install/Install-VCL.cmd` of the source: it accepts both.
5. Simple English in the interface. Comments say why, not what. Each new file starts with the two SPDX lines of its neighbours.
6. Say what you saw in the game and what you only tested offline. They are not the same.

Be kind. Remarks are about the work, not the person.
