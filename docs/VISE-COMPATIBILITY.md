# VCL and the versions of VISE

Vice Coast Living is one mod for every version of VISE from 0.9.7. It does not ask which version runs: it looks at what is there, and turns off what cannot work.

**VCL is made and played on VISE 0.9.7. It was also played with VISE 1.1.0**, in trial mode (simulated bank). The table says what was checked, and how, on 27 December 2026.

| VISE | Expected, from reading | Tests outside the game | Tests in the game | Limitations | Fixes needed in VCL |
|---|---|---|---|---|---|
| before 0.9.7 | Not looked at | None | None | The installer refuses it when it can read its version | - |
| **0.9.7** | Works | The whole Luau suite passes, with this version's own test program | **Yes**: the version VCL is made and played on, with the game's own bank too (in a copy of a save) | See [KNOWN-ISSUES](../KNOWN-ISSUES.md) | None |
| 0.9.8 | Works. Everything VCL uses is the same; the dot on the phone app is new | The whole Luau suite passes, with this version's own test program | None | None known | None |
| 0.9.9 | Should work | None | None | Creation of objects and people was reworked | None known |
| 0.9.10 | Should work | The whole Luau suite (1,452 tests) passes, with this version's own test program | None | The last settings written can be lost if the computer loses power | None known |
| 1.0.0, 1.0.1 | Should work. Same commands, same menus, same limits | 1.0.1: the whole Luau suite (1,452 tests) passes, with this version's own test program. 1.0.0: none | None | As 0.9.10. Settings are written to the disk a moment later | None known |
| **1.1.0** (newest on that day) | Works | The whole Luau suite (1,452 tests) passes, with this version's own test program | **Yes, in trial mode**, on an installation of its own: see below | As 1.0.1. VISE's own page lists open problems with it (phone, controller, antivirus alerts) | None known |
| 1.2.0 (came out on 28 December 2026) and later | Unknown | None | None | Unknown | Unknown |

"Expected, from reading" means that the public sources and the list of changes were read, or that a file has the same fingerprint in both versions. It is not a test.
"Tests outside the game" run VCL's scripts against a made-up game: they show that the functions VCL calls are there and answer as expected. They say nothing of the picture, the memory, the speed or the real saves.

## What was played with VISE 1.1.0

Buying, going in and out by the door, the app on the tablet and the side menu, the catalogue, placing a piece, a plan sent from the Studio, partitions, a tenant found and a lease ended,
twelve furnished homes in one save, going round them sixty times with furniture copied, moved, undone and removed each time, closing the game and finding everything again. No error of VCL in the log.
Not played with it: the real bank, painting and repairs done by hand to the end, a gamepad, the phone in the hand.

## What VCL does when it starts

It looks for the functions, the libraries and the game commands it needs, without using any of them.

- **Everything is there, and the VISE looks like 0.9.7**: nothing is said.
- **Everything is there, and this VISE is newer than 0.9.7**: VCL runs. It cannot tell 1.1.0 from the versions after it, so it says once, on each of them: "Vice Coast Living was played with VISE 0.9.7 and 1.1.0. With another version, keep a copy of your save."
- **Something optional is missing**: that feature is off and the rest runs. `vise.log` names it (`VCL|COMPAT|OFF`). If the bank cannot be reached, you are told: homes cannot be bought or sold.
- **Something needed is missing**: VCL does not start, tells you so, and writes nothing. Your homes stay in the save.

VISE does not tell scripts its own version. VCL recognises a newer one by the functions it added, so an unusual build may be taken for another.

## Your saves

- A part of a save written by a later version of VCL is never written over by an older one.
- A part that could not be read is never written over.
- Homes and their furniture are kept inside the story saves, through the same functions in every version above. The list of homes made at doors, the options and the exchange with VCL Studio are in `scripts\.data\vcl.json`, whose place, format and limits did not change up to 1.1.0.

## Before you change your version of VISE

1. Close the game and the launcher.
2. Copy your saves and the whole `scripts\.data` folder somewhere else.
3. Update VISE with its own instructions.
4. Load a save you can afford to lose. Look for `VCL|COMPAT|` in `vise.log`.
5. If something is wrong: close the game, put back the former VISE and the copies.

## Rules of support

- A version is called **tested** only after VCL was played with it: buying, selling, saving and loading, furniture, rooms at doors, the phone, a restart of the script.
- A problem on another version is welcome in the issues, with the `VCL|COMPAT|` lines of `vise.log`.
- There is one VCL. A difference between versions of VISE is dealt with by a check in `vcl_compat.luau` (`core/` in the source, `scripts/lib/` in the package), never by a second edition of the mod.
