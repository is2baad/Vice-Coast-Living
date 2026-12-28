# Changelog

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
