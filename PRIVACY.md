# Privacy

**Nothing is sent anywhere.** No account, no statistics, no cookie, no advertising, no update check, in the mod or in the Studio.
VCL Desktop connects to GitHub only, and only for this: it reads the list of versions when you press "Check now", or once a day if you said yes to it, and it downloads a new version when you press "Update". It also downloads the official VISE when you press "Install VISE", and reads the number of its newest version when you ask. GitHub sees the address of your connection, as for any page. Nothing else is sent.

| What | Where it stays | How to remove it |
|---|---|---|
| Homes, furniture, rentals, cars of your garages (from 0.2.0) | Your story saves, in VCL's own blocks | [UNINSTALL.md](UNINSTALL.md) |
| Settings, homes at doors, names of cars and garages, exchange with the Studio | `<game>\scripts\.data\vcl.json` | Delete the file, game closed |
| What those cars look like: parts, paints, plate (from 0.2.0) | `<game>\scripts\.data\vcl_garage_shelf_1.json` to `_6.json` | Delete the files, game closed |
| The copies made by `Backup-Garage.cmd` | `<game>\vcl-garage-<date>` | Delete the folders |
| Dated copies made by the Studio and the trial tool | `<game>\scripts\.data\vcl.json.before-<date>` | Delete the files |
| Earlier versions kept by the installer, with a copy of `vcl.json` | `<game>\vcl-backup-<date>` | Delete the folders |
| A copy of `vcl.json`, and of the folder of story saves if you gave it, made by the uninstaller | `<game>\vcl-removed-<date>` | Delete the folder |
| What the mod did, with positions in the game | `<game>\vise.log`, written by VISE | Delete the file |
| Studio projects, versions, favourites | This browser's storage, entries that start with `vcl-studio/` | `?` (Help), "Delete all Studio data from this browser" |
| What a send replaced: the project still waiting, and the home as the game had exported it (the last 10 per home) | `studio\backups` | Delete the folder |
| The place of your game folder | `studio\storage-path.txt`, written by the installer | Delete the file |

**Before you attach `vise.log` to a report, read it**: other mods write in it too, and it can hold the path of your folders.

Opened as a plain file, the Studio shares its storage with other pages opened as files in the same browser. Use the local server if that matters to you.
A shared `.vcl` file holds the plan, the names of the pieces, the name and description you typed, and a date. It holds no path and no computer name.
