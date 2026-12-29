# Questions and answers

**Is it free?** Yes. Free of charge and free software ([licence](LICENSE)). Nothing to buy, no account, no advertising. If somebody sells it to you, it does not come from us.

**Is it official? Does it work online?** No and no. It is an unofficial fan project, not affiliated with Rockstar Games or Take-Two Interactive. It is for **single player only** and has
no online function. Never use mods online.

**Must the game be open to use the Studio?** No. It works without the game. To send a plan, the game must even be **closed**: while it runs, it would overwrite what was sent.

**How do I create a home?** Go to a real door, `O` > Homes at doors > Create a home here, choose a size. On flat free ground: Build a home on this ground. Or from the Studio, **Buildings** >
**Homes at doors**: choose a place and a door; the home appears the next time you load a save. Creating is free; you pay when you buy it.
Step by step: [docs/FIRST-APARTMENT.md](docs/FIRST-APARTMENT.md).

**How do I buy?** Open a home for sale (`M` or `O`), choose Buy, say Yes. The price leaves your BuckMe balance. If you are short, nothing is taken and you are told by how much.

**How do I install a `.vcl` project?** In the Studio: Project > **Open a file...** and choose it. Then **Buildings** to put this plan behind a door of the game, and send, game closed. Load a
save, buy the home, go in, `O` > Furnishing > VCL Studio > Import. For a home you already own: open the `.vcl`, `Ctrl+A`, `Ctrl+C`, choose your home at the top of the page, `Ctrl+V`.
This copies the furniture, not the partitions or the colours.
A `.vcl` file is only data: nothing in it is ever run.

**Why is the furniture simplified in the Studio?** The models belong to the makers of the game, so they are not in this package. Each piece is a plain volume with its real size and the
colour of the model or of its kind. If you have your own copy of the game, a tool of the source code (not of this package) can make the real shapes, for your computer only: [docs/REAL-SHAPES.md](docs/REAL-SHAPES.md).

**How do I rent a home out?** Put a bed in it, then Put up for rent on its page. The rent is about 1 % of the price you paid, every 20 minutes of play: more after works, less when the home is worn. End the lease takes the home back.
Tenants, repairs, requests, conflicts: [docs/RENTING.md](docs/RENTING.md).

**How do works go?** Two ways. *Development* > your building > your home > Order works: the page shows the price, the time and the standing after it; builders do it while you play, and the
home must be neither rented nor up for rent. You can cancel and get a part back. *By hand*: Renovations > your home > Paint it ... myself, one row per colour (a home without a tenant), or Do it myself on a repair; buy the materials, go in, press `E` at the spot.

**How do I save?** Save your game as usual. Homes, furniture and leases are inside your story save. Homes made at doors and the settings are in `scripts\.data\vcl.json`: copy both ([docs/BACKUP.md](docs/BACKUP.md)).

**How do I sell?** On the page of the home. The button shows the price, about 80 % of what you paid. The furniture goes with it.

**How do I uninstall?** Sell your homes if you want the money back, save, close the game, drop the game folder on `install\Uninstall-VCL.cmd`. [UNINSTALL.md](UNINSTALL.md).

**How do I go back to an older version?** Drop the game folder on `install\Restore-VCL.cmd`. [INSTALLATION.md](INSTALLATION.md#go-back-to-the-former-version).

**Which versions are supported?** VCL is made on game build 1.0.2.1 with VISE 0.9.7, and was also played with VISE 1.1.0 and 1.2.0 (mostly in trial mode). The others, one by one: [docs/VISE-COMPATIBILITY.md](docs/VISE-COMPATIBILITY.md).

**How do I open an inner door?** Walk into it: it opens away from you, and comes back by itself. `E` opens it and leaves it open. `G` locks it while it is closed, and unlocks it. If it does not give way, furniture is too close behind it: use `E`.

**The door says "Step aside and the door will close".** You stand where it turns. Step away and it closes by itself. Press `E` again to leave it open; it also stays open if you walk off, or after 12 seconds.

**An inner door of my plan is not there. Why?** Something would keep it from opening by at least 60 degrees, so VCL leaves the way free. **Check** in the Studio names it. Move the furniture, or turn the door the other way.

**How do I update?** Close the game, then press **Update** in VCL Desktop. The button exists since 0.1.2: from 0.1.0 or 0.1.1, install the new version over the old one by hand, one last time. Your homes are kept.

**What does 0.1.3 change?** You push inner doors open by walking into them, and you can lock them. [CHANGELOG.md](CHANGELOG.md) says what each version changed, and what was seen in the game.

**Can a tenant attack me?** At the worst of a conflict, yes, after a warning. To never see it: `M` > Settings > Hostile events, off.

**May I share my apartment, or a video of it?** Yes, it is yours. Share a `.vcl` file from the Studio: it holds no file of the game and nothing about your computer.

**May I change VCL and share my version?** Yes, under the same licence, with its source, and please under another name ([TRADEMARKS.md](TRADEMARKS.md)).

**Can you help me get the game?** No. VCL does not provide the game and gives no help with that.

**I found a problem.** [TROUBLESHOOTING.md](TROUBLESHOOTING.md) first, then [KNOWN-ISSUES.md](KNOWN-ISSUES.md), then the issues page of the project with the lines of `vise.log` that hold `VCL|`.
