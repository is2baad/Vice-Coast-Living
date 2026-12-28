# Known issues and limits

## Read this first

- Tried in the game by its author on 27 and 28 December 2026, **on one computer only**: game build 1.0.2.1, VISE 0.9.7 and 1.1.0, mostly in trial mode (simulated bank), and on a copy of a save.
  Nobody else has tried it yet.
- **Seen working in the game**: the app on the tablet and the side menu; buying, entering and selling each of the twelve furnished homes; renting out, rents paid once,
  tenants who complain, talk or leave; the game's own bank, in a copy of a save, on VISE 0.9.7 (thirty operations, each checked to the dollar, and the same balance after a restart); a repair done by a contractor; plans sent from the Studio; furnishing; inner doors, light switches, blinds, television; sitting on
  chairs and sofas, lying down; painting and repairs by hand; everything still there after a restart.
- **Does not work well yet, repairs come next** (see [ROADMAP.md](ROADMAP.md)):
  - **Fridge**: the character can walk into it and take nothing, with a drink as with a sandwich. Its door does not move.
  - **Blinds**: they go up and down, but the character may go down to the floor and get up again instead of reaching for them.
  - **Television**: the picture is laid over the screen of the set. When you turn the camera it does not stay in place: it can shift, disappear from some angles, or be seen from angles where it should be hidden.
  - **Interior doors**: in some layouts a door is missing or does not work. One cause is known: VCL leaves a door out, and the opening free, when furniture or a wall would keep it from opening by at least 60 degrees.
    **Check** in the Studio names the doors that cannot turn. If nothing is in the way, please report it with the plan.
  - **Kitchen tap**: the repair by hand can take place about one metre away from the tap. The bathroom one is right.
  - **Tenants in person**: somebody who should come to see you does not always appear. The cause is not known yet.
- **Seen with a fault, harmless**: the minimap (and now and then the money of the game) stays visible behind the tablet; a lamp that
  comes on can dazzle for a second; at a few front doors the game has no leaf that can move, so the picture fades instead; in the Starter Home,
  a very thin line of light shows beside the bathroom door, from close by.
- Holding an arrow in the app no longer wakes the phone of the game; if it does, `Ctrl` closes the phone's camera.
- **Seen once and not explained**: a freeze of about 0.7 second when leaving a home, in half an hour of coming and going.
- **Not tried**: a real save over a long time; playing as the other character; a gamepad; versions of VISE other than 0.9.7
  and 1.1.0 (see [docs/VISE-COMPATIBILITY.md](docs/VISE-COMPATIBILITY.md)); most of the addresses (see below).
- A mod can break a save. Keep copies. Putting back the copies made by the uninstaller has not been tried in the game yet.
- **New Game**: VISE does not tell mods that a new story was started from the pause menu, so the homes of the story you played before may still be yours in it. Open Settings > **I started a new game**, and confirm.
  The saves on your disk are not touched. Other mods that keep data in the save are reset too in that game. No such row in the menu: start the game again after New Game, before you save (not tried).

## Limits

- Rooms at a door are private rooms placed elsewhere in the world: you go in through a short fade or a door that opens, not by walking through a wall.
- **Only one such room stands at a time.** Going from one home to another builds the other.
- **All your homes share one space in the save for furniture: about 900 to 1,500 pieces in all**, depending on how varied they are. The twelve furnished homes fit together and use a little over half of it.
  When something does not fit, the app refuses it before any payment, says why, and nothing you placed is lost.
- At most 400 pieces in one home, 24 homes at doors (furnished ones included; about 18 when all of them are let), and 3 building works at a time. VCL says so before it takes any money.
- BuckMe has a limit (2,000,000 $ when we measured it). A home that costs more can be created, not bought.
- The room is not a real interior for the game: rain would fall inside. VCL keeps the sky dry while you are in, and gives the weather back when you leave.
- Homes with windows stand above the roofs around their door, not at the height of the door.
- 167 buildings and 240 addresses were found by computation. Most were never visited: a door can be missing or badly placed. Use "Mark as not usable" on its page.
- The doors VCL can open for you are of 52 known kinds, at the places of its list. At others, a fade is used.
- An apartment built inside a building's own empty volume needs a separate script that is not included: it holds texts of another mod. Homes are made at the doors instead.
- Furniture: 6,975 models (6,247 lines in the Studio: some have variants). 182 were seen in the game by the project ("seen in game" in the Premium list); the others are known by name and size only, and some may look odd or be of no use in a home. The Studio shows simplified volumes, not the look of the pieces.
- The app on the phone in the character's hand is experimental and off.
- The free end of a partition shows the inside of the panel (studs). End it against a wall, or put a piece of furniture there.
  At a corner, a painted partition (16 cm thick) shows a strip of its end beside a thinner one: give both the same thin finish. The twelve furnished homes are drawn that way, the plan "One-bedroom apartment" of the Studio is not yet;
  a home you bought or built from an earlier version keeps its old partitions.
- A part of a home cut off by a partition can stay dark: add a lamp there.
- Second floors in the Studio are a preview: the game builds one level.

## Conflicts

- Keys `M` and `O` are fixed. Another script may use them.
- The launcher also gives `E` and `G` to the game (`bindings.ini`: `E` is the right of a pad's cross, `G` the quick throw). Press `E` shortly: held, it may open a menu of the game. Put grenades away before you use `G` in a home (read in the launcher's file, not tried).
- VISE lets all scripts together keep 16 named blocks in a save. VCL uses 13.
- Another script that moves the player, the camera or the doors at the same place can interfere.

## Studio

- The 3D view draws without stopping: it keeps the computer at work while it is open. Go back to the plan when you do not need it.
- Tested on Chrome, on Windows 11. No phone or tablet. English only.
- The game keeps for the Studio a copy of the homes visited last, up to about 450 pieces together. To see an older one again, go in once.
- Opened as a file and opened through the server are two separate storages.
- The console shows a deprecation notice of three.js r160 and, opened as a file, that `models/index.json` and `js/edition-local.js` are not there. They are optional: all harmless.

## VCL Desktop

- It is not signed, so Windows will probably warn you. Compare its SHA-256 with the release page.
- Tried by its author only, on one computer with Windows 11, with VISE 0.9.7. Not tried: Windows 10, a computer without WebView2, a screen reader, antivirus programs.
- A version of VCL that no installer put in place is shown as "VCL unknown", and the button says "Repair" even when it replaces another version.
