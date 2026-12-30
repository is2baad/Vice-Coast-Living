# From 0.1.3 to 0.2.0

About ten minutes. The installer is tested outside the game, on made-up game folders. This page was written from the installer and the program themselves; the way back to 0.1.3 was tried outside the game, on a pretend one, with a save made by the published 0.1.3. It was not tried with a real game.

## What is kept, what changes

| Kept as it is | Changes |
|---|---|
| Your homes, their furniture and their doors | Each furnished home gets a parking or a garage |
| Your leases, your tenants, your messages | The lift of a building goes to a lobby, then you walk to your door |
| Your settings and your keys | A home shows 266 objects at most. Pieces above it are kept, not shown |
| Your projects in VCL Studio | A home above 2 000 000 $ is paid in parts |

What is new, in one page: [CHANGELOG.md](../CHANGELOG.md).

**Garages need VISE 1.0 or newer.** With an older one, from 0.9.7, everything else works and the garages stay closed: "Garages need VISE 1.0 or newer." VCL 0.2.0 was played with VISE 1.2.0.

## 1. Copy your saves first

1. In the game, save. Close the game and its launcher.
2. Copy the folder of your **story saves** to a safe place. VCL does not know where it is: it depends on how your game is installed.
3. Copy `<game>\scripts\.data\vcl.json` beside it. Write the date in the name of the folder.

`<game>` is the folder of the game, the one that holds a folder named `scripts`. More: [BACKUP.md](BACKUP.md).

## 2. Update VISE, if yours is older than 1.0

The number is at the top of `<game>\vise.log`. Follow the instructions of [VISE](https://github.com/letilav0/VISE/releases). Take [1.2.0](https://github.com/letilav0/VISE/releases/tag/v1.2.0) if you can: it is the one VCL 0.2.0 was played with. Start the game once, look that your other mods still work, then close it.

Or let VCL Desktop 0.2.0 do it: **Settings**, then **Look at VISE**. It installs the official 1.2.0, keeps a copy of what it replaces, and can put your older VISE back. This was tested on made-up folders, not in the game.

## 3. Update VCL

**With VCL Desktop**

1. Game closed, open VCL Desktop, then **Updates** > **Check now** > **Update**.
2. It downloads the new version, closes, opens again, and updates the mod in your game. If the mod was not updated, the button **Update** is on the first page.
3. It makes a copy before ("Before an update", in **Backups**). Your story saves are in it only if you chose their folder in **Settings** > **Folder of your story saves**.

**With the ZIP**

1. Extract the new archive in a **new** folder. Do not start anything from inside the archive.
2. Drop the folder of the game on `install\Install-VCL.cmd`.
3. Read the last lines: "VCL 0.2.0 is installed (it replaces 0.1.3)". The old version is kept whole in `<game>\vcl-backup-<date>`.
4. Your projects of the Studio are in your browser. If you open the Studio with `Start-VCL-Studio.cmd`, use the new folder from now on. Its **Backups** are in the old one, in `studio\backups`: keep it, or copy that folder.

## 4. Check

1. Drop the folder of the game on `install\Check-VCL.cmd`, or open **Diagnostics** in VCL Desktop. It must say that all the files are as installed.
2. Start the game, load your save, press **M**. Your homes are listed.
3. Open **My Garages & Parking**: your homes have their parking.
4. Go into one home and look around. Then save, **in a new slot** if you can.

Something wrong? Do not save. [TROUBLESHOOTING.md](../TROUBLESHOOTING.md).

## Six new files

You will find `vcl_garage_shelf_1.luau` to `vcl_garage_shelf_6.luau` in `<game>\scripts`, beside `vcl.luau`. They are part of VCL. Each one looks after a small file in `scripts\.data`, `vcl_garage_shelf_1.json` to `_6.json`: **what your cars look like is in there.** Do not delete them. How to copy them and put them back: [GARAGES.md](GARAGES.md#keep-a-copy-of-your-garages).

## Go back to 0.1.3

**Copy your story saves again first**, and give that copy a name: it is the one with your cars.

Use the tools **of 0.2.0**. Those of 0.1.3 do not know the six new files and leave them there (alone, they do nothing).

- **VCL Desktop**: game closed, **Backups** > **Earlier versions of VCL in the game** > **Go back to it**. The program stays at 0.2.0 and will offer the update again.
- **ZIP**: drop the folder of the game on `install\Restore-VCL.cmd` of the 0.2.0 folder.

What you lose, as long as you play with 0.1.3:

- **The cars in your garages**, the places, the stations and the Private Lifts you bought. Version 0.1.3 does not know them.
  - Save with 0.1.3 in a **new slot**: that save has no garage at all, even if you come back to 0.2.0 later.
  - Save with 0.1.3 **over a save of 0.2.0**: the garages stay in that slot as they were at your last save with 0.2.0. Do not count on it: a car you sold or lost since then is there again.
  - The sure way to find your cars again: load a save made with 0.2.0.
- **The use of a villa.** Version 0.1.3 does not show it. It is still yours, with its furniture, and its tenant goes on paying. It is there again when you come back to 0.2.0.
- **The payments under way and the money that waits.** They sleep: 0.1.3 neither shows them nor pays them, and they are there again with 0.2.0. If you do not mean to come back, finish your payments and collect your money first.

Your homes, their furniture, their locked doors, your tenants and their rents pass both ways without a change.

The surest way back is the copy of step 1: the saves and `vcl.json` of the same day, with 0.1.3.

## You tried a test version of 0.2.0

- The published version reads the saves of the test versions, and rewrites them in its own way.
- After that, an older test version no longer shows the cars. It writes nothing over them. Install the published version again and they are there.
- Everything you did in trial mode (orange banner) stays in trial mode.
