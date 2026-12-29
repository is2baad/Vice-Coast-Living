# Changelog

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
