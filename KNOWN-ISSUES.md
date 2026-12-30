# Known issues and limits

What concerns 0.2.0 alone is in [its own part](#version-020). The rest is true of the earlier versions too, unless a line says otherwise.

## Read this first

- Tried in the game by its author on 27 and 28 December 2026, **on one computer only**: game build 1.0.2.1, mostly in trial mode (simulated bank), and on a copy of a save.
  Version 0.1.0 was played with VISE 0.9.7 and 1.1.0, version 0.1.1 with VISE 1.2.0 and 0.9.7. Version 0.1.2 has the same mod: only VCL Desktop changed. Version 0.1.3 changes the inner doors, played with VISE 1.2.0 and 0.9.7.
- **Seen working in the game, with 0.1.0**: the app on the tablet and the side menu; buying, entering and selling each of the twelve furnished homes; renting out, rents paid once,
  tenants who complain, talk or leave; the game's own bank, in a copy of a save, on VISE 0.9.7 (thirty operations, each checked to the dollar, and the same balance after a restart); a repair done by a contractor; plans sent from the Studio; furnishing; inner doors, light switches, blinds, television; sitting on
  chairs and sofas, lying down; painting and repairs by hand; everything still there after a restart.
- **Seen working in the game, with 0.1.1**, as Jason and as Lucia: buying and selling, a restart inside a home, sixteen inner doors of six homes, the television, switches, blinds, the fridge, a sofa, floor pieces taken away on purpose that come back,
  a whole lease (visitors, a tenant at home, rents, a wish, a late rent, a kitchen tap repaired by hand and a repair by a contractor, a tenant who moves out), a wall painted by hand, purchases and a sale with the game's own bank in a copy of a save.
  An installation of 0.1.0 updated to 0.1.1, with VISE 0.9.7: the homes, their 71 pieces of furniture and the balance were still there, and so they were after a restart. A plan changed in the Studio format was imported.
  The full list of changes is in [CHANGELOG.md](CHANGELOG.md).
- **Seen working in the game, with the doors of 0.1.3**, as Jason and as Lucia: four inner doors of two homes, pushed at a walk and at a run, and their lock, kept after a restart. Not seen: a gamepad, the other homes and door models.
- **Changed in 0.1.1**. Please report it if you still see one of these: a character who kneels at a window, a tap repaired a metre away from it, a tenant who should come and does not. The cause of the last one is not established.
- **Still imperfect**:
  - **Television**: the game gives VCL one picture at a time. With several sets on in a home, those near you show the same channel, or the farther one stays dark. Only the nearest one is heard. The old round set has its picture laid over the screen: it can shift when you turn the camera.
    On that one, an object the game does not make solid never hides the picture, and the other characters may not either.
  - **Fridge**: one gesture serves for all of them, so the hand can pass above a low fridge. One double fridge (`prop_am_fridge_03a`) has no door the game can turn, so it stays closed: it is in the Family Homes and Ocean Beach Flats bought before 0.1.1, and in your own homes if you chose it. So does any other whose hinge is not known, or that has no room: you get its light and its sound.
  - **Interior doors**: VCL leaves a door out, and the opening free, when furniture or a wall would keep it from opening by at least 60 degrees.
    **Check** in the Studio names the doors that cannot turn. If nothing is in the way, please report it with the plan. A door does not wait for visitors who come to argue, nor for workmen. A lock stops you, not the people of the home: it is for the look of it. It has no button on a gamepad.
  - **A home whose floor does not load**: seen by one player, and the cause is not known. VCL now asks again for what is missing, and puts you back at the door if it does not come. If the message says to restart the game, do that, and please send the lines of `vise.log` with `VCL|`.
- **Searches near a point**: the game shares about 256 places between all scripts for them. VCL gives its own back at once since 0.1.1, but it cannot free those that something else keeps. If doors, people and objects near you stop answering after a long session,
  save and start the game again.
- **Seen with a fault, harmless**: the minimap stays visible behind the tablet; a lamp that
  comes on can dazzle for a second; at a few front doors the game has no leaf that can move, so the picture fades instead; in the Starter Home,
  a very thin line of light shows beside the bathroom door, from close by.
- Holding an arrow in the app no longer wakes the phone of the game; if it does, `Ctrl` closes the phone's camera.
- **Seen once and not explained**: a freeze of about 0.7 second when leaving a home, in half an hour of coming and going.
- **Not tried**: a real save over a long time; a gamepad; versions of VISE other than 0.9.7,
  1.1.0 and 1.2.0 (see [docs/VISE-COMPATIBILITY.md](docs/VISE-COMPATIBILITY.md)); most of the addresses (see below).
- A mod can break a save. Keep copies. Putting back the copies made by the uninstaller has not been tried in the game yet.
- **New Game**: VISE does not tell mods that a new story was started from the pause menu, so the homes of the story you played before may still be yours in it. Open Settings > **I started a new game**, and confirm.
  The saves on your disk are not touched. Other mods that keep data in the save are reset too in that game. No such row in the menu: start the game again after New Game, before you save (not tried).

- **VISE 1.2.1 and 1.2.2 were not tried with VCL.** With 1.2.1, a player told us of a loading screen that ends in an endless black screen. The same fault was reported to VISE, by somebody for whom 1.2.0 works: [report 655](https://github.com/letilav0/VISE/issues/655). The cause is not established. VCL Desktop can go back to 1.2.0 when you ask: [TROUBLESHOOTING.md](TROUBLESHOOTING.md).

## Limits

- Rooms at a door are private rooms placed elsewhere in the world: you go in through a short fade or a door that opens, not by walking through a wall.
- **Only one such room stands at a time.** Going from one home to another builds the other. In 0.2.0 this counts for homes, parkings and villas alike; only a lobby or the garage of a house can stand beside a home.
- **All your homes share one space in the save for furniture: about 900 to 1,500 pieces in all**, depending on how varied they are. The twelve furnished homes fit together and use a little over half of it.
  When something does not fit, the app refuses it before any payment, says why, and nothing you placed is lost.
- At most 400 pieces kept in one home (0.2.0 shows fewer: see [below](#version-020)), 24 homes at doors (furnished ones included; about 18 when all of them are let), and 3 building works at a time. VCL says so before it takes any money.
- BuckMe has a limit (2 000 000 $ when we measured it). In 0.1.3, a home that costs more can be created, not bought. In 0.2.0 it is paid in parts.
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
- An apartment has one level. Its second floors in the Studio are a preview. Only the villas of 0.2.0 have several floors in the game.

## Version 0.2.0

Garages, lobbies and villas: [docs/GARAGES.md](docs/GARAGES.md), [docs/PROPERTIES.md](docs/PROPERTIES.md), [docs/VILLAS.md](docs/VILLAS.md). Played on one computer, with VISE 1.2.0, mostly with pretend money on a copy of a save, and in a shorter game with the game's own bank on another copy.

**Seen working in the game**

- Driving in and out, also backwards. Keeping a car, and finding it again after a restart with the same paint, rims and parts.
- **106 cars in several garages, all the same after a restart.** They were added over about ten games, with a restart between each: 24 in the first one, then 7 to 15 more each time.
- Convertibles, a quad, golf carts and several motorcycles kept and found again. An ambulance, an armored truck, a tow truck and a tractor refused as too big.
- Selling a home with seven cars in it: refused with a clear message, its cars moved in one go, then sold, and no car lost.
- A save loaded while standing in the parking, at the wheel in it, in the lift and in the lobby: no car lost, none twice, no fall. A death in the parking and one at the wheel.
- A car damaged for real, kept, and found again with its wear. A burnt-out car made again. A car moved to another garage.
- Tires repaired, a car washed all round and a paint given by hand, with the money taken at the last gesture. A look that was not paid goes away after a death. New rims.
- One more place bought, with pretend money and with the game's own bank. A home let with its place, at a higher rent. "Bring it to the gate", "Bring it here" and "Bring my cars back".
- The shared lift, the lobby, the front door, and the private lift of Ocean Drive Penthouse. A Private Lift bought from a Studio plan.
- A parking drawn in the Studio, sent, and used in the game.
- The entrance of each of the twelve furnished homes.
- The villas standing, furnished floor by floor. Leaf Links Coastal Villa bought, changed by a plan, and found again after a restart. A car driven into the garage of a villa.
- A villa paid in two parts. The money of a sale that BuckMe could not hold, collected in two times.
- 42 to 54 pictures a second beside the cars of a parking, on that one computer. VCL used 7 to 11.5 MB of memory, 14.1 MB for a moment.
- Version 0.1.3 updated to 0.2.0 with VCL Desktop beside other mods, and put back to 0.1.3: no other file changed.

**Tested outside the game only**

- More than 106 cars, the copies of the storage files, and what happens when they are lost.
- Swapping two cars, choosing a place, naming a car. Two characters who share the garages.
- What VCL does when the water under a street is only seen once you are in the lift or down there: it takes you back to the street and builds the parking further. A car left there without keeping it comes along.
- Giving up a home that is partly paid. The place that comes back at the end of a lease.
- Some garden pieces of the villas were never looked at in the game.

**Experimental**

- **Cars that come from other mods.** Fifteen cars of the game were changed and made again on purpose: one lost 1 part out of 109. No car that a mod adds was tried: [docs/GARAGES.md](docs/GARAGES.md#cars-from-other-mods).
- The two villas and the three building plots of the trial mode. A house was built on two of the plots.
- The parking of a home you create at another door. Its entrance is found by computation, and there is none when the game has no place for a car nearby.

**Not tried**: garages with both characters, the game's own bank with payments in parts, a gamepad.

**Not possible for now**

- **Window tint.** 160 parts were tried, and none changes the windows.
- **Swimming.** The pools of the villas are ornamental.
- **A basement, or stairs that turn**, in a villa.

**Your cars: what can still go wrong**

- **A car that you did not keep can be lost**, as anywhere in the game. Press `E` on your place, then save.
- **The own car of your character** can be kept like any other, with all its parts. The game still parks another one of it in the city. (Seen)
- **Your cars are in your story save.** A save that is damaged, deleted, or made without VCL or with 0.1.3 no longer holds them. Keep copies.
- **What the cars look like is kept twice in six small files**, `scripts\.data\vcl_garage_shelf_1.json` to `_6.json`. If both copies of a look are lost, that car stays but comes back plain, in its own color. Put the files back, or run `Restore-Garage.cmd`, and it finds its look again.
- **About 20 to 25 cars fit the first evening, in all your garages together.** Save, close the game and start it again: there is room for 6 to 18 more, then for fewer each time past 100. **About 145 is the most.** VCL refuses the next one before it takes it, and nothing is lost.
- The shape of the dents is not remembered. The rest of the damage is.
- Neon, or a special paint, put by a trainer on a car of the game may not come back. VCL remembers it and tells you. Ride height, wheel stance, engine sound and handling set by another mod are not kept.
- On one motorcycle, the Avarus, the game refuses one part when it is made again. No difference was seen side by side. VCL remembers the part. (Seen)
- Studio: stairs in the middle of a room are refused, because they have glass on one side only. Put them along a wall.
- Paved squares are smaller than before: in a villa plan made earlier, squares 5 m apart no longer touch. Move them closer in VCL Studio.
- **Do not keep the same car in VCL and in another garage mod**: it may appear twice.
- Jason's and Lucia's own cars: if the game does not mark one as personal, VCL cannot tell it from any other car.
- **A car you did not keep can still be lost.** Stop on a place of yours, press `E`, then save.
- Two cars with the same model, plate and parts cannot be told apart.
- Where there is water all round a building, its parking is for you on foot only.

**Garages**

- Not every car takes other rims or every color. VCL says so, and you pay nothing.
- The signs over the places are seen through walls and pillars. The garage door of a house does not move when seen from the street.
- "Bring it to the gate" works only for a car of the garage you are in.
- The name you give a car goes with its model and its plate: sold and bought again, it has the same name. A car of another mod is called "Modded car" until you name it.
- The Private Workshop Bay exists in four homes: Downtown Loft, Coral Bay Villa, Bayside Tower Residence and Ocean Drive Penthouse. The other ready-made garages have no room for it.
- Places, stations, equipment and a Private Lift go with the home when you sell. They are not paid back. A home that has some cannot move to another door.
- A Private Lift needs a home that is one rectangular room, in a building with a VCL parking. A villa cannot have one.

**Homes and villas**

- **Memory**: VCL uses 60 to 80 % of the memory VISE gives one script (16 MB). If `vise.log` says "memory budget exceeded", close the game and give it more, up to 32 MB: see [Troubleshooting](TROUBLESHOOTING.md).
- **The game has 400 lines for what mods and missions make, all together**, and it stops when they are full (measured in the game, version 1.0.2.1). VCL keeps to 300, your cars counted. Another mod that makes many objects or cars takes from the same 400. With more than about 34 of your cars out at once, a car may wait, or the last pieces of a very full home may be missing: put some cars back on their places.
- **A home stands with 266 objects at most**, everything counted: its walls, doors, switches, blinds, and the garden of a villa. What is left is for your furniture. The Furnishing page shows "Pieces n / limit", and a full home says so before you pay.
  Pieces above the limit are kept in your save and not shown. Large homes bought furnished before this version may have a few of those. A home you buy now has room for at least 15 more.
- Beside a lobby or the garage of a house, some furniture of a very full home waits until you are inside.
- **BuckMe holds 2 000 000 $ at most.** A home that costs more is paid in parts, three homes at the same time at most. When BuckMe is full, the rest of a sale waits in VCL: collect it at the top of the VCL menu. It does not go to BuckMe by itself.
- A villa goes away while you are in another home or in a parking, and comes back after. If the ground does not fit when you arrive, it is not built.
- **A car left where a villa is built keeps the wall there from standing**, and the front door of the villa stays shut until you move the car. VCL says so.
- A plan for a villa holds at most 250 objects: a large house cannot have every floor furnished. What the works take down is not paid back.
- Five plans at most for each villa, and about six large ones in all. A floor with nothing under it, or a pool under the house, is not refused.
- The plans of your villas are in `vcl.json`, one file for all your saves. If a plan is no longer there, the house stands as it was sold: send the same plan again and it comes back without a new bill.

**Versions**

- **Going back to 0.1.3**: a game that you save with 0.1.3 no longer holds the cars of your garages. Keep a save made with 0.2.0 first: [docs/UPGRADING.md](docs/UPGRADING.md#go-back-to-013). (Read in the code, not tried)
- A test version of 0.2.0 older than the published one does not show the garages of a save made with this one. It writes nothing over them.

## Conflicts

- Keys `M` and `O` are fixed. Another script may use them.
- The game may receive `E` and `G` too, whatever VCL does with them. Press `E` shortly: held, it may open a menu of the game. Put grenades away before you use `G` in a home (not tried).
- VISE lets all scripts together keep 16 named blocks in a save. VCL 0.1.3 uses 13. **VCL 0.2.0 can use all 16**: another mod that also keeps data in the save may then find no room.
- Another script that moves the player, the camera or the doors at the same place can interfere.

## Studio

- The 3D view rests when nothing moves, since 0.1.1: about one picture a second. While you turn it or walk, it keeps the computer at work.
- Tested on Chrome, on Windows 11. No phone or tablet. English only.
- The game keeps for the Studio a copy of the homes visited last, up to about 450 pieces together. To see an older one again, go in once.
- Opened as a file and opened through the server are two separate storages.
- The console shows a deprecation notice of three.js r160 and, opened as a file, that `models/index.json` and `js/edition-local.js` are not there. They are optional: all harmless.

## VCL Desktop

- It is not signed, so Windows will probably warn you. Compare its SHA-256 with the release page.
- Tried by its author only, on one computer with Windows 11, with VISE 0.9.7. Not tried: Windows 10, a computer without WebView2, a screen reader, antivirus programs.
- A version of VCL that no installer put in place is shown as "VCL unknown", and the button says "Repair" even when it replaces another version.
