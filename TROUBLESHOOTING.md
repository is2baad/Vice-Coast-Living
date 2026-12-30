# Troubleshooting

Start with `install\Check-VCL.cmd`: drop the game folder on it. It looks at everything below and changes nothing.

## The installer refuses

| The reason it gives | What to do |
|---|---|
| VISE was not found | You dropped another folder. It must hold `scripts\lib\ui_kit.luau`. Install VISE first |
| VISE is too old | Update VISE, 0.9.7 at least. Copy your saves before |
| "VCL was not tried in the game with VISE ..." | Not a refusal: VCL is installed. Read [docs/VISE-COMPATIBILITY.md](docs/VISE-COMPATIBILITY.md) and keep a copy of your save |
| The game is running | Close it, and its launcher |
| This copy of VCL is not complete | Extract the whole archive again, in a new folder |
| A file cannot be written | Close the programs that use the folder. If the file is read-only, remove that in its properties. A game under `Program Files` may refuse: start the `.cmd` as administrator |
| Windows forbids the script | A computer managed by a company or a school can do that. Install [by hand](INSTALLATION.md#by-hand) |

When it stops, it puts back what was there. If it could not finish, run it again.

## In the game

| What you see | What to do |
|---|---|
| Nothing on `M` | Try `O`: another mod may use `M`. Are you in story mode, with your character on foot? |
| The loading screen ends in a black screen that does not go away | Look at the version of VISE, at the top of `vise.log`. With 1.2.1, the same fault was reported to VISE, by somebody for whom 1.2.0 works ([report 655](https://github.com/letilav0/VISE/issues/655)). Close the game and go back to VISE 1.2.0, the version VCL was played with. In VCL Desktop: **Settings**, **Look at VISE**, **Go back to VISE 1.2.0**. By hand: the installer of [1.2.0](https://github.com/letilav0/VISE/releases/tag/v1.2.0). Still black? Take VCL out with its uninstaller, which keeps a copy, and do not save the game without it: if the screen stays black, VCL is not the cause. If it goes away, please report it with `vise.log` |
| Nothing at all | Open `vise.log` in the game folder. No `matched target image`: VISE does not know this version of the game. No line with `VCL`: VISE did not start the script. A line with `VCL` and `ERROR`: add it to your report |
| "The game save is not read yet" | Wait a few seconds after loading |
| "This save was made with a newer version" | Install the newer VCL again. The older one changes nothing in that save |
| Stuck in a home | `O` > Homes at doors > **Leave this home** |
| `E` does nothing at the door | Step back, then up to the door again, on foot. A rented home opens only when the tenant expects you: Tenants > the tenant > Ask to come over. Or end the lease |
| An inner door does not open when you walk into it | It is locked: `G`. Or furniture is too close behind it: open it with `E`. Doors that slide need `E` too |
| An inner door does not close | "Step aside and the door will close": you stand in its way, move and it closes. "Something is in the way of the door": a piece of furniture is, move it. `E` again leaves a waiting door open |
| "A door was taken out: it has no room to open" | The piece you placed is in the way of a door. Move it, or keep the opening without a door |
| "Unable to load the floor of this home", or "this home" | Use the door again: VCL asks for what is missing. After the third failure it says to restart the game: do so. If it comes back, report it with the lines of `vise.log` that hold `VCL` |
| "Your home is still loading. Use its door in a moment." | You loaded a save inside, or changed the finish from inside, and it took too long. Go in again: nothing is lost |
| "The floor of this home is missing. You are back at its door." | VCL took you out so that you do not fall. Go in again |
| After a long session, doors no longer answer and nobody comes | Save, and start the game again. If you have VCL 0.1.0, update: it kept places that all scripts share ([KNOWN-ISSUES.md](KNOWN-ISSUES.md)) |
| A tenant should come and nobody does | Stay in the home and leave some free floor: VCL asks again. If nobody comes, report it with the lines of `vise.log` that hold `PEOPLE`: they say why |
| A home is gone | Homes are in the save: load one made after you bought it. In trial mode (orange banner) your real homes are not shown |
| Homes of another story after New Game | Settings > **I started a new game**: [KNOWN-ISSUES.md](KNOWN-ISSUES.md) |
| "VCL cannot write its file on the disk" | The home was not created and nothing was taken. Look at the free space of the disk, and that `scripts\.data\vcl.json` is not read-only |
| A payment "to verify" | The game stopped in the middle of a payment. Look in BuckMe's transactions, then answer where VCL asks: Inbox, Maintenance, or the page of the home in Development. Nothing is paid twice without your answer |
| The game closes when a file is changed in `scripts` | Close the game before you add, replace or remove a script, of VCL or of another mod. Seen by the author: taking out a script that shows a menu, while the game runs, sometimes closes the game |
| VCL stops after a while, with "memory" in the log | VISE gives 16 MB to each script, and accepts up to 32 MB. Close the game. In VCL Desktop: **Settings**, **Look at memory**, **Give VCL more memory**. By hand: in `vise.ini`, under `[vise]`, add the line `max_memory_bytes = 33554432`. Then start the game again |

## Garages, lifts and villas

From 0.2.0.

| What you see | What to do |
|---|---|
| "Garages need VISE 1.0 or newer." | Update VISE. The rest of VCL works without it |
| "No room for one more car yet. Save, then start the game again: there will be room." | Do that. Your cars are safe, and there is room for more after each restart ([why](docs/GARAGES.md#how-many-cars)) |
| "The save has no room for another car. Let one go first." | About 145 cars is the most. Open the page of a car, **Let it go** |
| "A car has lost its look and comes back plain." | Its files are missing. Close the game, drop the game folder on `install\Restore-Garage.cmd` ([more](docs/GARAGES.md#keep-a-copy-of-your-garages)) |
| A car is not in the list any more | Was the save made without VCL, with 0.1.3, or before you kept the car? Load a save made while you had it. Do not save over it |
| "Vehicle unavailable - required model or mod missing." | The mod that adds this car is not there. Put it back: the car comes back with it. **Forget this car** removes it for good |
| "Its mod is not ready yet" | Wait: the car comes when its mod has loaded it |
| "This car may not come back as it is. Stay here: a copy is tried first." | Stay near the car a few seconds. Then VCL says what may be missing, and you choose |
| The same car is there twice | Another garage mod keeps it too. Keep each car in one mod only |
| "Lose the police first." "Someone else is in the car." | You cannot go into a parking then. You can always leave one |
| "This home is full." | A home stands with 266 objects at most, walls and doors counted. Remove a piece before you add one |
| The front door of a villa stays shut | A car stands where a wall must be built. Drive it away |
| A villa is as it was sold, not as you drew it | Its plan is no longer in `vcl.json`. Send the same plan again from the Studio: no new bill |

## vcl.json is damaged

`<game>\scripts\.data\vcl.json` holds the homes made at doors, the settings, the plans of your parkings and villas, and the exchange with the Studio. If it cannot be read, `vise.log` says `VCL|KEPT|UNREADABLE` and VCL leaves your
bank alone. **Do not save over your last good save.**

1. Close the game. Copy the damaged file somewhere else.
2. Take the latest good copy: `vcl.json.before-<date>` beside it, or the one inside `vcl-backup-<date>` in the game folder. Put it in its place, under the name `vcl.json`.
3. No copy: delete `vcl.json`. VCL starts again, but settings and homes at doors are lost.

## The Studio

| What you see | What to do |
|---|---|
| "Link the game" | Start it with `Start-VCL-Studio.cmd`, not `index.html`. Then drop `scripts\.data\vcl.json` on that file once. The file exists once VCL has run in the game |
| Python was not found | The Studio works without it, except its link with the game. Install Python 3.8 or later from python.org for the link |
| "VCL Studio is already running" | It is open in another window. Or use another port: `python studio/serve.py --port 8790` |
| "The game is running" | Close the game to send a plan |
| "Some files are missing next to this one" | Right-click the archive, **Extract All**, in a folder of this computer (not a network folder), and start the file from there |
| The plan does not show in the game | Go **into that home**, then `O` > Furnishing > VCL Studio > Import. A plan goes only to the home it was made for |
| The 3D view is empty | Use a recent desktop browser with graphics acceleration on |
| Your projects are gone | They are kept by the browser, one set for `index.html`, another for `Start-VCL-Studio.cmd`, another for each port. Open the Studio the same way as before, or use Export and Import |

## Report a problem

Say the version of VCL, of VISE and of the game, what you did, and add the lines of `vise.log` with `VCL|`. **Read them first**: the log can hold the path of your folders.
The issues page of the [repository](https://github.com/is2baad/Vice-Coast-Living/issues) has a form for bugs and one for compatibility reports.
