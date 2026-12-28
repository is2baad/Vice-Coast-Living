# Keep, copy and get back your homes

## Where things are

| What | Where |
|---|---|
| Your homes, their furniture, leases, history | **Inside your story saves**, in VCL's own blocks |
| The list of homes made at doors, the settings, the exchange with the Studio | `<game>\scripts\.data\vcl.json`, one file for all saves |
| The projects of the Studio | Your browser. An **Export** or a `.vcl` file is the only copy that survives when the data of the browser is deleted |
| What a send from the Studio replaced | `studio\backups` in the extracted folder, the last 10 per home |
| What the uninstaller copied before it removed VCL | `<game>\vcl-removed-<date>`, with `HOW-TO-PUT-BACK.txt` |
| Earlier versions of the mod, each with a copy of `vcl.json` | `<game>\vcl-backup-<date>`, made by the installer |

A home made at a door needs **both** the save and `vcl.json`. The mod and its installer do not copy your story saves: do it yourself. Only the uninstaller can, before it removes VCL,
and only from the folder you give it ([UNINSTALL.md](../UNINSTALL.md)).

## Make a copy

1. Save in the game, then close the game and its launcher.
2. Copy the folder of your story saves. Where it is depends on how your game is installed: VCL does not know it.
3. Copy `<game>\scripts\.data\vcl.json` beside it, and write the date in the name of the folder.
4. In the Studio, **Export** the projects you care about.

Do it before you install or update VCL, before you update VISE, and before you uninstall.

## Get everything back

1. Close the game and its launcher.
2. Put the saves back, and `vcl.json` **of the same day**.
3. Start the game, load that save, open **M**: your homes are listed.

A home is gone? Load a save made after you bought it. In trial mode (orange banner) your real homes are not shown.

## Get back only a part

| You want | Do |
|---|---|
| The furniture as it was a moment ago | `O` > Furnishing > **Undo**, or `Ctrl+Z` in Edit mode |
| The furniture from before an import | **Undo**, in the same menu |
| A plan the Studio replaced | In the Studio, **Backups** opens or restores it (game closed) |
| The version of VCL from before an update | Drop the game folder on `install\Restore-VCL.cmd`: [INSTALLATION.md](../INSTALLATION.md#go-back-to-the-former-version). It does not touch your saves nor `vcl.json` |
| A damaged `vcl.json` | [TROUBLESHOOTING.md](../TROUBLESHOOTING.md#vcljson-is-damaged) |

## What VCL does by itself

- A block of a save it could not read, or that a newer version wrote, is never written over.
- The Studio and the trial tool make a dated copy (`vcl.json.before-<date>`) or keep what they replace, and refuse to write while the game runs.

**A save made while VCL is not installed may no longer hold your homes**: see [UNINSTALL.md](../UNINSTALL.md).
