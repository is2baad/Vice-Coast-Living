# Uninstall

1. Keep a copy of your saves and of `vcl.json`: [docs/BACKUP.md](docs/BACKUP.md).
2. In the game, sell your homes first if you want the money back: removing the mod refunds nothing. From 0.2.0, take out the cars you want to keep driving, and choose **Let it go** on their page: a car in a VCL garage leaves with VCL. Save.
3. Close the game.
4. Drop the folder of the game on `install\Uninstall-VCL.cmd`. Read what it says.
5. It asks for the folder of your story saves, to copy it first. Type or paste its path, or press Enter to skip. VCL does not look for this folder itself.
6. Type `YES` to remove VCL. Anything else stops there, and nothing is removed.

It removes the files it installed. A file you changed since is kept and named (the record `vcl-installed.json` then stays too).

Before it removes anything, it copies `vcl.json`, the garage files (from 0.2.0), and the folder of story saves you gave (300 MB and 5,000 files at most), to a new folder, `<game>\vcl-removed-<date>`. The file
`HOW-TO-PUT-BACK.txt` in it says how to use them. The originals are only read. If a copy fails, nothing is removed. If you skipped the question, your story saves are **not** copied: do it yourself.

**Loading a story and saving it without VCL can lose the homes in that save for good**, and from 0.2.0 the cars kept in its garages too.

Without questions, in a terminal opened in the extracted folder (`-Saves` can be left out):

    powershell -ExecutionPolicy Bypass -File install\Install-VCL.ps1 -Target "D:\MyGame" -Uninstall -Saves "<folder of your saves>" -Yes

What stays, on purpose:

| What | Where | To remove it |
|---|---|---|
| Settings, homes made at doors, exchange with the Studio | `<game>\scripts\.data\vcl.json` | Delete it with the game closed. These homes are then lost |
| What the cars of your garages look like (from 0.2.0) | `<game>\scripts\.data\vcl_garage_shelf_1.json` to `_6.json` | Delete them with the game closed. Without them, cars kept in a save come back plain |
| Copies made by `Backup-Garage.cmd` | `<game>\vcl-garage-<date>` | Delete the folders |
| Dated copies made by the Studio and the trial tool | `<game>\scripts\.data\vcl.json.before-<date>` | Delete the files |
| Earlier versions, with a copy of `vcl.json` | `<game>\vcl-backup-<date>` | Delete the folders |
| The copies made by the uninstaller | `<game>\vcl-removed-<date>` | Delete the folder once you no longer need it |
| VCL's blocks inside saves made with the mod | the saves | Nothing to do: according to VISE's documentation, the game ignores blocks it does not know (not tested by us). **A save made while VCL is not installed may no longer hold your homes, even if you install VCL again**: keep the saves made with the mod |
| Links and copies kept by the Studio | `studio\storage-path.txt`, `studio\backups` in the extracted folder | Delete the extracted folder |
| Projects of the Studio | your browser | Studio, `?` (Help), "Delete all Studio data from this browser" |

By hand: delete `scripts\vcl.luau`, `scripts\vcl_garage_shelf_1.luau` to `_6.luau` (from 0.2.0), `scripts\lib\vcl_*.luau`, `scripts\vcl_assets\` and `vcl-installed.json`.

To go back to an earlier version instead: [INSTALLATION.md](INSTALLATION.md#go-back-to-the-former-version).
