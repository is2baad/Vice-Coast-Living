# Changelog

## 0.2.0 (garages, lobbies and villas), 30 December 2026

Homes, leases and saves are kept as they are. How to update, what changes and how to go back: [docs/UPGRADING.md](docs/UPGRADING.md).
**Garages need VISE 1.0 or newer.** With an older one the page says so, and the rest works.

**Seen** means seen in the game by the author, on one computer, with VISE 1.2.0 and pretend money. **Tested** means automatic tests outside the game only.

**A place for your cars** ([docs/GARAGES.md](docs/GARAGES.md), home by home: [docs/PROPERTIES.md](docs/PROPERTIES.md))

- **A parking under your building, or the private garage of your house.** Drive in, park, and go home on foot. One place comes with each furnished home, two at Bayside Tower Residence and Ocean Drive Penthouse. (Seen for the twelve homes)
- **Cars that stay.** A car you keep is there after a restart, with its plate, paint, rims, parts, dirt and fuel. (Seen, with 106 vehicles, motorcycles among them)
- **About 145 cars at most** in one story, in all your garages together: about 20 to 25 the first evening, more after each restart of the game. When there is no room, VCL says so before it takes the car. My Garages & Parking also says when a car lost its look with its files. (106 cars: Seen. The rest: Tested)
- **Your cars and your furniture share one count.** The game has 400 lines for what mods and missions make, and it stops when they are all taken. VCL now counts your cars too, and one more waits when there is no room. (Tested)
- **Damage stays** until you repair it: engine, body and burst tires. The shape of the dents does not. (Seen) A burnt-out car comes back badly damaged. (Seen)
- **More places to buy, and three driveways** in the open air: Belville House, Starter Home and Coral Bay Villa. (Seen)
- **My Garages & Parking**, in the app and the side menu: places, cars, stations, the way there, a name for the garage, and moving a car to another garage of yours. (Seen)
- **Have a car brought to the gate.** (Seen) **Choose the place of a car, swap two cars, give a car a name.** (Tested)
- **The number and the car of each of your places** show when you arrive, then beside you. At the wheel, "Your place: 1" says which way to go. (Seen)
- **The gate** opens for your car, and for you on foot: `E` walks out to the street. It closes behind you, never on a car or a person. The lamps come up around you. (Seen)
- **Repair, paint and rims by hand**, at stations you buy for each garage. A new look is tried for free, and paid with the last gesture. (Seen) The answers "Keep it" and "Put it back" are on top of each page. While you work, the view stays on your hands. (Seen)
- **Private Workshop Bay**: a wide bay that does all three, in four homes. (Seen at Downtown Loft)
- **Wash a car by hand**, going round it. (Seen)
- **Equipment you place in VCL Studio and buy in the game**: a wash corner, which washes without a Repair Station, and four pieces for the look. (Seen)
- **Cars from other mods, and cars changed by a trainer**: a hidden copy is tried first. If something may not come back, you are told what, and you choose. Police and taxi builds, an open roof and bulletproof tires are remembered. If the mod is late, removed, or replaces the model, the car stays in your list and you are told why it is not there. (Tested on a pretend game, with no real mod)
- **When a level goes away under you or your car** (a loaded save, a death, the other character), you go back to the street and your kept cars go back to their places. (Seen, except the change of character)
- **Cars without a place**: a page in My Garages & Parking brings back, for free, the cars whose garage is gone. (Seen)
- A car does not go into a parking that has water all round, and a car with a trailer stays in the street: you are told why. (Tested)

**Lifts and lobbies**

- **The lift of a building goes to the lobby of your floor.** Walk to your own front door from there. A private garage has a door in place of a lift. (Seen) The lift comes when you walk up to it. (Seen)
- **Ocean Drive Penthouse has a lift that opens inside.** (Seen)
- **Private Lift for another home**, 1 500 000 $: place it in VCL Studio, buy it in the game. (Seen on the way up)

**Villas** ([docs/VILLAS.md](docs/VILLAS.md))

- **The furniture that comes with a villa is used like yours**: sit, lie down, turn on the television, take something from the fridge, on every floor. Before, only what you added yourself was. (Tested)
- A villa changed by a plan of yours: its upper floors are part of your home again. Before, nothing could be used or placed there. (Tested)
- **Houses with several floors, in the open air**, furnished, with stairs, a garden and a garage. Leaf Links Coastal Villa is for sale. (Seen) Two others are in trial mode only. (Seen standing)
- **Change your villa in VCL Studio**, send it, then order the works in the game. Five plans at most are kept for each villa, and about six large ones in all. A plan that would take away the floor of your furniture or the place of your car is refused, and nothing is paid. (Seen)
- A floor nobody can walk to is refused, a roof used as a floor is paid as one, furniture that will not be shown is told before you pay, and works ordered before a load are checked again. (Tested)
- **Three building plots** for a villa drawn from nothing, in trial mode only. (Seen: a house built on two of them)
- The pools are ornamental: you cannot swim in them.

**Money**

- **Homes above the limit of BuckMe (2 000 000 $) are paid in parts.** The home is yours with the last payment. (Seen, a villa in two payments) Before that you can cancel and get everything back. (Tested)
- **A home can be sold when BuckMe is full.** What does not fit waits at the top of the VCL menu, and you collect it when there is room. (Seen)
- **Let a home with or without its parking place.** With it, the rent is 6 % higher. (Seen) The place comes back when the lease ends. (Tested)

**VCL Studio**

- **Garages and parkings**: ten ready-made plans, a parking space tool, the checks of the game, a 3D view and a walk. (A plan was sent, and seen in the game)
- **Villas**: floors you add, copy or remove, stairs, balconies, fences and gates, a garage, a garden, an ornamental pool. Parts move and turn in 3D. (Tested)
- A home can have a parking level in the same `.vcl` file. An older Studio says that such a file comes from a newer version.

**The tablet**

- Each garage shows its home and its free places, and the one you stand in comes first. A home opens its garage. After a purchase or a change you stay on the page. (Seen)
- Clearer texts, and two new help pages: keep a car, build your own villa. (Tested)

**Under the hood**

- VCL uses about 2 MB less memory: code and tables that are not in use are given back. (Seen: 7 to 12 MB in the game, of the 16 MB of VISE)
- A car with a short plate is no longer given its plate again and again. (Seen)
- **Furnishing** chosen in the menu away from home says where to go, and no longer closes the menu for a few seconds. (Tested)
- **The edit mode closes by itself** when you are taken away with a piece in hand (another save loaded, for example): the piece goes back and you see your character again. (Seen)
- When the file shared with VCL Studio is full, Studio and VCL Desktop make room in it, as the game does, instead of refusing your plan. (Tested)
- VCL no longer stops when several villa plans wait at the start, nor when VCL Studio surveys a villa. (Tested)
- A home is never built before the villa you left is gone. Work done at the workshop is never kept without being paid after a load. (Tested)

**Copies**

- **`Backup-Garage.cmd` and `Restore-Garage.cmd`** copy the looks of your cars and put back those that are missing. The installer and VCL Desktop also copy them before an update and before a removal. (Tested)

**VCL Desktop**

- **More memory for mods**, if you want it. *Settings*, *Look at memory*: one button lets each script use 32 MB instead of the usual 16, and one takes it back. It changes one setting of VISE, in `vise.ini`, and says so first. The diagnostics tell you when VISE stopped a script for want of memory. (Tested on made-up folders, not in the game)
- **It can install the official VISE 1.2.0**, by letilav0, or update an older one, when you ask. It downloads it from its author's page, checks it, copies what it replaces, and can put it back. (Tested, never with the game)
- **Go back to VISE 1.2.0** from a newer one, when you ask: for example if the game stays on a black screen. What is replaced is copied first, and the newer one can be put back. (Tested, never with the game)
- The folder of a game without VISE can be chosen. (Tested)

**Changed**

- **A home stands with 266 objects at most**, everything counted: walls, doors, switches, blinds and furniture. The Furnishing page and the Studio show the number. Pieces above it are kept in your save and not shown. (Tested)
- **Homes sold furnished are lighter**: everything in them stands, with room for at least 15 pieces of your own. Homes you already own keep their furniture. (Tested)
- A home is only built once the place before is really gone: too many objects at once could stop the game. You may wait a few seconds more. (Tested)
- A home for sale says what parking it has. You are told before a sale what goes with the home.
- A home cannot be sold while its garage holds a car, nor move to another door when you paid for something in its garage or for its Private Lift.
- Studio: turning the 3D view of a home full of furniture takes about half the drawing work. (Tested)

**Repaired**

- What you paid for is no longer forgotten when the save is almost full. (Tested)
- The first opening of a menu or of the app no longer stops the picture for a moment. (Seen)
- The home sent to VCL Studio is written in several small steps. (Tested)
- Menus: every line of a long page can be read, long names are no longer cut, and all the warnings show before a sale. (Tested)
- Messages that only said "no" now say what to do. (Tested)
- A piece you hold while you look at the sky stands on the floor, not half in it, and stays on your side of a balcony rail. (Tested)
- Studio: a window dragged along its wall is kept, and can be undone. (Tested)

### Also put right before the release

- At a car, a fixed view now shows the hands of your character, the tool and the wheel. The mouse is only for the work.
- A car left in the lane of a parking is put on your nearest free place and kept, instead of a mere warning.
- Quads and golf carts can be kept: they were refused as if a mission used them.
- Pickups, big SUVs and vans up to 5.85 m fit normal parking places: the long ones stand back a little. Two wide ones do not stand side by side.
- Works on the knees (wheel nuts, pipes, sockets, furniture): the hands work in front of him. Before, they lay on his thigh.
- A car left in the lane is never kept twice, never put into another car, and a wreck no longer takes the only free place.
- A wide vehicle can change places with the car beside it.
- Before a home is sold, the places promised to wide vehicles are the ones they really get.
- VCL Desktop no longer puts back a VISE that is too old while VCL is installed.
- A car that VCL puts down between two others no longer pushes them away.
- The work is never offered between two cars that stand too close: it is done from a free side.
- Sell a home whose garage still holds cars: you are told before the question, not after your Yes.
- The page of a home tells the workshop bay of its parking.
- Fixed: with more than about sixty cars, "Bring my cars back" and the list of places for a car asked for more than one frame may take.
- Smoother parkings: the plate of a car that was just made is read about a third less often, and never in the same frame as the parts of another car.
- Fixed: a plate the game changed late could stay wrong.
- Fixed: the page of a parking with about ten cars or more could stop VCL.
- Fixed: a parking plan sent from the Studio could be refused with "not yours" and lost at a start. It now waits until the garages are loaded.
- Fixed: a plate the game keeps changing was put back without end.
- Fixed: on a car with a long nose, the wheel nuts were tightened beside the wheel.
- Fixed: the open curtains of a window beside a partition hung through it, into the next room.
- Fixed: a message asked again and again was shown as many times, for minutes. The same words now come once while they are on the screen.
- Garages: a car that stands up to 1.6 m forward or back of the middle of its place is parked there (it was 0.9 m), and one that stands between two free places of yours is parked on the nearest. At the wheel, no work by hand on the next car is offered any more: it hid the words of the place.
- In a lift, your character turns to the doors once they are shut, and the camera with him.
- With VISE 1.1.0 or 1.2.0, which were played, VCL no longer warns about the version.
- In a parking, the line about your place now says on which side it is when you do not see it.
- The place that comes with a home, and those you buy, are first the ones a car drives into in one turn.
- Fixed: after `Bring it to the gate`, he turned his back to the car, and F could take another one.
- Beside a low car, washing, polishing and painting are done on his knees.
- Luxury Tower Parking: the lift is no longer behind the car of the workshop bay, and the bench leaves its place to what you put there.
- Studio: equipment you buy (wash corner, hoist, lockers...) is put against a free wall, not all in the middle.
- Tablet: Enter on a line of information goes to the button under it. Before, nothing happened.
- Tablet: a long line no longer runs under the bar on the right.
- Tablet: when a color is being tried, the car's other pages say so, instead of "not ready yet".
- "Bring my cars back" says that no free place fits a car, not that there is no free place.
- Villas: drives, paved squares and path stones are now light concrete and stone, and follow the ground.
- Villas: a garden gate may be anywhere along the street, not only in front of the arrow.
- Studio: doors and windows go by themselves to the nearest place where the wall can be built; when there is none, the length needed is told.
- Studio: "Fix it" in CHECK puts right walls, floors, roofs, stairs, closed rooms and furniture that stands in a wall.
- Studio: furniture clicked near a wall stands with its back to it; walls may be drawn either way round.
- Removing VCL while another program holds its start file now changes nothing, instead of leaving that file alone.
- After an installation cut by a power failure, the ZIP keeps the right copy of the earlier version.
- When Windows refuses something, VCL says why in plain English, without folder names.
- Memory for mods: an empty or read-only vise.ini comes back exactly as it was.
- The health check no longer blames VCL when the game was not started since the installation.

## 0.1.3 (inner doors you push)

Homes, leases and saves are kept as they are. From 0.1.2, press "Update" in VCL Desktop.

**In the game: inner doors you push, and their lock.** Played by the author on 28 December 2026 on one computer, in trial mode: two doors of the Rockridge Family Home with Lucia (VISE 1.2.0), and two doors of an apartment with Jason (VISE 0.9.7).

- **Walk into an inner door and it opens**, away from you, from either side, walking or running. It comes back by itself about a second after you have left its way. `E` still opens and closes it by hand; opened with `E`, it stays open.
- **Lock it** with `G`, from either side, while it is closed. A locked door opens neither to your walk nor to `E`; `G` unlocks it. The lock is kept in the save.
- A door does not give way on a side where furniture or a wall leaves it less than 60 degrees: there, `E` opens it towards you. Doors that slide along the wall are still opened with `E`.

**In VCL Desktop**

- A new version is still told when you close VCL and open it again. It used to be forgotten until the next check, up to a day later. When you press "Update", GitHub is asked again, so that you get the newest one.
- **Community** in the credits and in Settings opens the Fluxer of the project, and **Report a problem** the issues on GitHub. Both in your browser.

## 0.1.2 (updates from inside VCL Desktop)

The mod and the Studio are those of 0.1.1, unchanged. Only VCL Desktop is new. If you use the ZIP without the application, you do not need this version.

- **"Update" button.** When a newer version is out, VCL Desktop downloads it from the releases of this project, checks that the file is exactly the published one (size and SHA-256), closes, replaces itself and opens again.
  VCL in your game goes along when it is older and in order, and the game is closed. What was there is copied first. If you changed files of the mod by hand, they are left to you.
- **If it fails, you keep the version you had.** In the portable copy, a file that cannot be replaced brings all the former ones back.
- **One question, asked once**: may VCL look for new versions when it opens, once a day at most? Nothing connects before you say yes. Nothing is downloaded before you press "Update".
- **Coming from 0.1.0 or 0.1.1**, download this version by hand one last time: those have no "Update" button.

Tested outside the game: updates of the installed and of the portable application from the button to the new version, wrong, cut and unexpected files, a cancelled download, a full disk, a file in use.
The applications are still not signed: Windows may ask before it starts the new version.

## 0.1.1 (repairs)

Repairs only. Homes, leases and saves of 0.1.0 are kept as they are. Close the game, then install over 0.1.0.

**Repaired, and seen working in the game** by the author, on one computer, with VISE 1.2.0 and, for the update from 0.1.0, with VISE 0.9.7:

- **Searches that stopped answering.** The game shares about 256 places between all its scripts for the lists of what stands near a point. VCL kept a list open for its searches. Once no place is left, every search
  near a point answers nothing: doors, people and the clean-up of objects, until the game is started again. This was measured in the game. VCL now gives each list back at once: 1,500 searches in a row lost no place.
  It may explain some odd reports, such as a door that no longer answers after a long session. That is not proven for any of them.
- **Interior doors.** Two of them opened and never closed again, in the Starter Home and in the Little Havana home: a partition beside them was taken for an obstacle. Fifteen doors of five furnished homes (Belville House, Starter Home,
  Little Havana, Family Home, Downtown Loft) were opened and closed in the game from both sides, and one of a tower apartment.
- **Standing in the way of a door**, your character takes a step aside by himself, and the door closes. Any movement key stops it. If there is no room to step aside, VCL says "Step aside and the door will close", and closes when the way is clear.
- Pressing `E` again closes the door you just opened, not the one next to it. A switch near a door no longer takes the key meant for the door.
- **Television.** The picture is now on the screen of the set itself, and no longer laid over it: it stays sharp and in place whatever way you turn the camera, and what stands in front of the set hides it. Seen in the game on a wall set and on a set that
  stands on a cabinet. The other models were tested outside the game only. The old round set keeps the former picture.
- **Fridge.** Your character stops in front of it, takes the soda, the sandwich or the apple, and has it. The can stays in the hand until it is empty: it used to fall through the floor. The door opens and closes on most of the models that have one.
- **Blinds.** The hand goes to the window, and the blind moves. Nobody goes down to the floor any more.
- **The floor of a home.** A floor piece that disappears comes back by itself. Pieces were taken away on purpose in the game: they came back in 0.3 to 1.4 seconds, with the player outside, going in, or standing on them, and nobody fell.
  Why pieces went missing for one player is not known.
- **Tenants in person.** When the game brings nobody, VCL asks again after about five seconds and at another place, then less and less often. The reason is written in `vise.log`. A tenant was found at home, talked to, and moved out.
- If a piece of furniture leaves a door no room to open, you are told that the door was taken out.
- **Kitchen tap.** The repair by hand takes place at the tap, for the 15 wide kitchen sinks where it is not in the middle.
- **Light.** Rooms with pale walls are no longer washed out by day. Every home sold with its furniture now has switches: three had none, the Starter Home among them.
- **The app.** The arrows no longer bring up the health bars and the money of the game, behind the tablet or under the side menu. The inbox shows the newest message first, with what must be repaired on top.
  The page of a tenant shows an open problem and what you can do about it before the rest.
- The page of a furnished home you sold says that its furniture comes with the purchase: it is empty while it is for sale.

**Changed, tested outside the game only**, not seen in the game yet:

- A home is prepared while you wait at its door, in plain view, and no longer behind a black screen. If a wall or a floor piece does not come, only that piece is asked for again, then another kind of floor is tried.
  If the floor still does not come, you are back at the door with a message.
- A save loaded inside a home, or a new finish chosen from inside: if its floor does not come within about 4 seconds, or the rest within about 10, you are put at its door instead of waiting in the dark. Go in again: nothing is lost.
- Inner doors are there when you arrive: in five of the furnished homes, one near the entrance came only after you walked away from it. They also wait for a tenant who stands in the way.
- In the free view of the edit mode, your character stays held when a floor piece goes and comes back.
- Fridge: the Family Home and the Ocean Beach Flat come with a model whose door can turn. A home bought before keeps its fridge: change it in the furniture menu if you like.
- Sitting and lying down: moved elsewhere by a mission, or with the other character taken in the middle of it, nobody is brought back to the seat or left in the pose.
- Works and materials are never ordered at another price than the one you said yes to. Works whose payment is "to verify" can no longer be given up, which lost the materials.
- If the main part of VCL is stopped by an error, a spare one takes over, once.
- VCL Studio: the 3D view rests when nothing moves. It draws about once a second in place of all the time.

Not repaired: the minimap still shows behind the tablet. What remains is in [KNOWN-ISSUES.md](KNOWN-ISSUES.md).

## 0.1.0 (first public release)

First public version. What is in it:

- Tenants with a character, a history and a patience; upkeep, repairs, unpaid rents, rules of the house.
- Repairs and painting done by hand in the home, with the gestures of the game.
- Television, fridge, light switches, blinds, inner doors that fit their opening, white dots in place of long prompts.
- An app for everything but furnishing: on a tablet in front of you, in your character's hands, or flat on the screen.
- The 167 buildings have names, with credit to GTADB, and 240 addresses join them.
- The survey of 7,623 door leaves and the heights of the roofs are included: homes with windows stand just above the roofs around.
- In the source code: tools to give the Studio the real shapes of the furniture and the view of a building, from the player's own copy of the game.
- VCL Desktop, a Windows application: it installs the mod, keeps copies, goes back to an earlier version and opens the Studio in its own window.
- The Studio has a Presentation mode.
- The tablet is loaded ahead, so that the app opens quickly the first time too.
- `PLAYER-GUIDE.html`: how everything works, in plain words, on one page.
- Twelve homes sold with their furniture, from a small room to a penthouse, and a Guide with the first steps and the answers to "How do I...?".
- The installer keeps the former version whole, finishes or undoes an installation that was stopped, and can go back to an earlier version (`Restore-VCL.cmd`).
- `Check-VCL.cmd` says what is installed and what is wrong, and changes nothing. `Uninstall-VCL.cmd` removes the mod.
- The rain stays outside, front doors open with the hand of the character on the handle where the game allows it, and the app needs far less memory.
- VCL looks at what VISE offers when it starts, and turns off what cannot work.
- In the source code: `tools/build_package.py` builds the package to install, so that anybody can make it again and compare.

Not included: the script that builds an apartment inside a building's own empty volume (see KNOWN-ISSUES.md).
