# Installation

## Before

1. **Copy your story saves somewhere safe.** VCL writes a few blocks of its own in the saves made while it runs. How: [docs/BACKUP.md](docs/BACKUP.md).
   To be sure of the archive itself: [is it the real one?](#is-the-archive-the-real-one)
2. Install **[VISE](https://github.com/letilav0/VISE/releases)** with its own instructions, or let VCL Desktop install the official 1.2.0 (see below). VCL needs 0.9.7 or later. From VCL 0.2.0, **garages need 1.0 or newer**. VCL is made on 0.9.7 and was also played with 1.1.0 and 1.2.0;
   what is known of each version is in [docs/VISE-COMPATIBILITY.md](docs/VISE-COMPATIBILITY.md). Start the game once: a file `vise.log` appears in the game folder and says `matched target image`.
3. Close the game.

You do not need Python to install or to play. It is only for the trial mode below and, without VCL Desktop, for the link between VCL Studio and the game.

## With VCL Desktop

1. Start `VCL-Setup.exe`, or extract the whole `VCL-Desktop-Portable.zip` and start `VCL.exe`. Neither asks for administrator rights.
2. In the installer, choose **Complete: VCL Desktop, the Studio, and VCL in my game**, then check the folder it found: the one that holds VISE's `scripts` folder. In the portable copy, choose the same folder, then **Install**.
   **No VISE yet?** Choose *VCL Desktop and the Studio only*, open VCL Desktop, press *With my game* and choose the folder of your game: it can install the official VISE, then VCL.
3. Start the game in story mode, load a save, wait for your character, press **M**.

**Backups** goes back to the version that was there before. **Settings** > **Remove** takes the mod out of the game and keeps a copy.

**Windows may warn you**: the program is new and not signed. Compare the file with the SHA-256 on the page of the release: `Get-FileHash .\VCL-Setup.exe` in PowerShell. Another number: delete the file.
Do not turn your antivirus off. Everything below is for the archive `Vice-Coast-Living-0.2.0.zip`, which needs no program.

## Install from the archive

1. Right-click the archive, **Extract All**. Do not start anything from inside the archive. Keep the extracted folder: the Studio and the uninstaller are in it.
2. Drop the **folder of the game** (the one that holds VISE's `scripts` folder) on `install\Install-VCL.cmd`. Or start that file and type the folder.
3. Start the game in story mode, load a save, wait for your character, press **M**.

The installer checks the package, copies VCL's own files, checks each copy, and writes a record: `vcl-installed.json` in the game folder. It changes nothing when
it sees the game open, a VISE that is too old, a wrong folder or an incomplete package, and says which. It downloads nothing and needs no administrator rights, unless the game is under `Program Files`.
Windows may warn about a script that comes from the Internet: you can read it first, it is plain text (`install\Install-VCL.ps1` and `install\VCL-Common.ps1`).

## Update

Close the game and run the new `Install-VCL.cmd` over the old version. The version that was there is kept whole in `vcl-backup-<date>`, in the game folder, with a
copy of `scripts\.data\vcl.json`, and of the garage files from 0.2.0. Your saves, your homes and the files of other mods are not touched.

From 0.1.3 to 0.2.0, step by step, with the way back: [docs/UPGRADING.md](docs/UPGRADING.md).

**Stopped half way** (power cut, window closed): run it again. Until then VCL does not start, so nothing runs with half of its files. Do not save the game in that state.

## Go back to the former version

With the game closed, drop the game folder on `install\Restore-VCL.cmd`. It puts back the files of the last `vcl-backup-<date>`; the version it replaces is kept too.
Use the tools of the **newest** version you installed: older ones do not know all its files. Your saves and `vcl.json` stay as they are. An older version may not know everything a newer one kept.
**Before you save the game with the older version, copy the folder of your story saves**: a save made with it may lose what the newer version kept.

To choose an earlier copy, in a terminal opened in the extracted folder:

    powershell -ExecutionPolicy Bypass -File install\Install-VCL.ps1 -Target "D:\MyGame" -Restore -From vcl-backup-<date>

## Is everything in order?

Drop the game folder on `install\Check-VCL.cmd`. It reads the versions, the files, `vcl.json` and the log, says what is wrong in plain words, and changes nothing.

## Is the archive the real one?

The release page of the [official repository](https://github.com/is2baad/Vice-Coast-Living) gives the SHA-256 of the archive. In a terminal opened where the archive is:

    powershell -Command "(Get-FileHash .\Vice-Coast-Living-0.2.0.zip).Hash"

The result must be the same, in capitals or not. Once extracted, `SHA256SUMS.txt` lists every file; the installer compares the files of the mod with it before it copies them.

## By hand

| Copy | To |
|---|---|
| `scripts\vcl.luau` | `<game>\scripts\` |
| `scripts\vcl_garage_shelf_1.luau` to `_6.luau` (from 0.2.0) | `<game>\scripts\` |
| `scripts\lib\vcl_*.luau` | `<game>\scripts\lib\` |
| `scripts\vcl_assets\` | `<game>\scripts\vcl_assets\` |

In the source repository, these are `core/vcl.luau`, `core/shelves/`, `core/vcl_*.luau` and `core/vcl_assets/`. Apart from `vcl.luau` and the six `vcl_garage_shelf_` files, never put a `vcl_*.luau` file directly in `scripts\`.

## VCL Studio

- **Alone:** double-click `studio\index.html`. Nothing else is needed.
- What it does, step by step: [docs/STUDIO.md](docs/STUDIO.md).
- **With the game:** double-click `studio\Start-VCL-Studio.cmd`. It needs Python 3.8 or later ([python.org](https://www.python.org)); without it, the Studio opens alone
  and says so. It serves the page to this computer only, at `http://127.0.0.1:8765/`.

The installer tells the Studio where the game is. If the Studio still says "Link the game", drop `<game>\scripts\.data\vcl.json` on `Start-VCL-Studio.cmd` once.
That file exists once VCL has run in the game.

## Try with a pretend balance

With the game closed, in the extracted folder: `python tools/vcl_trial.py on` (Python 3.8 or later). VCL then uses a pretend balance of 5 000 000 $, shows an orange banner, and leaves your saves and
your bank alone. `python tools/vcl_trial.py off` goes back.
After an installation by hand, add `--storage "<game>\scripts\.data\vcl.json"` to both.

Something wrong? [TROUBLESHOOTING.md](TROUBLESHOOTING.md).
