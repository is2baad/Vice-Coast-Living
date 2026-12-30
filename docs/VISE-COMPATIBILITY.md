# VCL and the versions of VISE

Vice Coast Living is one mod for every version of VISE from 0.9.7. It does not ask which version runs: it looks at what is there, and turns off what cannot work.

**VCL is made and played on VISE 0.9.7. It was also played with VISE 1.1.0**, in trial mode (simulated bank), **and with VISE 1.2.0**, mostly in trial mode.
The table says what was checked, and how. Except for the line of 1.2.0, it was filled on 27 December 2026 with VCL 0.1.0. The line of 1.2.0 was filled on 28 December with VCL 0.1.1, and VCL 0.2.0 was played with it on 29 and 30 December.
On that day the whole Luau suite of 0.1.1 (1,585 tests) was also run again, and passed, with the test programs of 0.9.7, 0.9.10, 1.0.1, 1.1.0 and 1.2.0.

| VISE | Expected, from reading | Tests outside the game | Tests in the game | Limitations | Fixes needed in VCL |
|---|---|---|---|---|---|
| before 0.9.7 | Not looked at | None | None | The installer refuses it when it can read its version | - |
| **0.9.7** | Works | The whole Luau suite passes, with this version's own test program | **Yes**: the version VCL is made and played on, with the game's own bank too (in a copy of a save) | See [KNOWN-ISSUES](../KNOWN-ISSUES.md) | None |
| 0.9.8 | Works. Everything VCL uses is the same; the dot on the phone app is new | The whole Luau suite passes, with this version's own test program | None | None known | None |
| 0.9.9 | Should work | None | None | Creation of objects and people was reworked | None known |
| 0.9.10 | Should work | The whole Luau suite (1,452 tests) passes, with this version's own test program | None | The last settings written can be lost if the computer loses power | None known |
| 1.0.0, 1.0.1 | Should work. Same commands, same menus, same limits | 1.0.1: the whole Luau suite (1,452 tests) passes, with this version's own test program. 1.0.0: none | None | As 0.9.10. Settings are written to the disk a moment later | None known |
| **1.1.0** | Works | The whole Luau suite (1,452 tests) passes, with this version's own test program | **Yes, in trial mode**, on an installation of its own: see below | As 1.0.1. VISE's own page lists open problems with it (phone, controller, antivirus alerts) | None known |
| **1.2.0** (came out on 28 December 2026) | Works | The whole Luau suite passes, with this version's own test program | **Yes, mostly in trial mode**, with both characters: see below | None seen with VCL | None known |
| 1.2.1 (29 December 2026) | Not known | None | None | A player told us of an endless black screen at loading. The same was reported to VISE, by somebody for whom 1.2.0 works: [report 655](https://github.com/letilav0/VISE/issues/655) | Not known: the cause is not established |
| 1.2.2 (30 December 2026) | Not known | None | None | Its notes repair one cause of a black screen at loading | Not known |
| after 1.2.2 | Unknown | None | None | Unknown | Unknown |

"Expected, from reading" means that the public sources and the list of changes were read, or that a file has the same fingerprint in both versions. It is not a test.
"Tests outside the game" run VCL's scripts against a made-up game: they show that the functions VCL calls are there and answer as expected. They say nothing of the picture, the memory, the speed or the real saves.

## What was played with VISE 0.9.7 and VCL 0.1.1

On 28 December 2026, on a copy of a save made with VCL 0.1.0, with the game's own bank. The installer put 0.1.1 over 0.1.0. Homes, furniture and balance were kept. A home was sold, another one bought and furnished again,
an inner door opened and closed, the television shown, the game restarted, and a plan of the Studio imported. No error of VCL in the log.

## What was played with VISE 1.1.0

Buying, going in and out by the door, the app on the tablet and the side menu, the catalogue, placing a piece, a plan sent from the Studio, partitions, a tenant found and a lease ended,
twelve furnished homes in one save, going round them sixty times with furniture copied, moved, undone and removed each time, closing the game and finding everything again. No error of VCL in the log.
Not played with it: the real bank, painting and repairs done by hand to the end, a gamepad, the phone in the hand.

## What was played with VISE 1.2.0

On 28 December 2026, over about ten sessions, on an installation of its own and a copy of a save. In trial mode, except where it is said otherwise.

- With VCL 0.1.0, as Lucia: buying a furnished home, going in, an inner door, going out.
- With VCL 0.1.1, as Jason and as Lucia: buying and selling, going in and out, six furnished homes and their inner doors, a restart inside a home, floor pieces that come back, the television, switches, blinds, the fridge, a sofa, painting a wall,
  a whole lease with its repairs, one session of more than half an hour. One purchase with the game's own bank, in a copy of a save. No error of VCL in the log.
- Not played with it: a gamepad, the phone in the hand, a real save over a long time.

## What VCL does when it starts

It looks for the functions, the libraries and the game commands it needs, without using any of them.

- **Everything is there, and the VISE looks like 0.9.7**: nothing is said.
- **Everything is there, and the VISE looks like 1.1.0 or 1.2.0**: nothing is said either. A small update of these two may look the same.
- **Everything is there, and this VISE is newer**: VCL runs, and says once: "Vice Coast Living was played with VISE 0.9.7, 1.1.0 and 1.2.0. With another version, keep a copy of your save."
- **Something optional is missing**: that feature is off and the rest runs. `vise.log` names it (`VCL|COMPAT|OFF`). If the bank cannot be reached, you are told: homes cannot be bought or sold.
- **Something needed is missing**: VCL does not start, tells you so, and writes nothing. Your homes stay in the save.

VISE does not tell scripts its own version. VCL recognises a newer one by the functions it added, so an unusual build may be taken for another.

**A newer VISE that does not start your game**: VCL Desktop can go back to 1.2.0 when you ask (**Settings**, **Look at VISE**), and put the newer one back later. It never does it by itself. This was tested outside the game only.

**VCL 0.2.0**: garages need VISE 1.0 or newer. With an older one the page says so, and the rest of VCL works. They were played with 1.2.0 only.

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
