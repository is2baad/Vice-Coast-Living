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

**Is VISE part of VCL?** No. It is made by letilav0, under the MIT License. VCL Desktop holds no file of it: it downloads the official release when you press Install VISE, and only the version that was tried with VCL.

**Why not the newest VISE?** VCL Desktop installs only a version its author played with. A newer one you installed yourself is left alone.

**Should I give VCL more memory?** Not unless VCL stops: it is made to fit in the usual limit. If you want room to spare, VCL Desktop has a button for it (Settings, *Look at memory*). The limit then counts for all your mods, and you can go back.

**Can VCL Desktop remove VISE?** Yes, if it installed it: Settings, *Look at VISE*. Remove VCL first. Other mods that need VISE stop too.

**How do I open an inner door?** Walk into it: it opens away from you, and comes back by itself. `E` opens it and leaves it open. `G` locks it while it is closed, and unlocks it. If it does not give way, furniture is too close behind it: use `E`.

**The door says "Step aside and the door will close".** You stand where it turns. Step away and it closes by itself. Press `E` again to leave it open; it also stays open if you walk off, or after 12 seconds.

**An inner door of my plan is not there. Why?** Something would keep it from opening by at least 60 degrees, so VCL leaves the way free. **Check** in the Studio names it. Move the furniture, or turn the door the other way.

**How do I update?** Close the game, then press **Update** in VCL Desktop. The button exists since 0.1.2: from 0.1.0 or 0.1.1, install the new version over the old one by hand, one last time. Your homes are kept.

**What does 0.2.0 change?** Parkings and garages where your cars stay, lobbies and lifts, and a villa with several floors. [CHANGELOG.md](CHANGELOG.md) says what each version changed, and what was seen in the game.

**Can a tenant attack me?** At the worst of a conflict, yes, after a warning. To never see it: `M` > Settings > Hostile events, off.

**May I share my apartment, or a video of it?** Yes, it is yours. Share a `.vcl` file from the Studio: it holds no file of the game and nothing about your computer.

**May I change VCL and share my version?** Yes, under the same licence, with its source, and please under another name ([TRADEMARKS.md](TRADEMARKS.md)).

**Can you help me get the game?** No. VCL does not provide the game and gives no help with that.

**I found a problem.** [TROUBLESHOOTING.md](TROUBLESHOOTING.md) first, then [KNOWN-ISSUES.md](KNOWN-ISSUES.md), then the issues page of the project with the lines of `vise.log` that hold `VCL|`.

## Version 0.2.0

What was seen in the game: [KNOWN-ISSUES.md](KNOWN-ISSUES.md#version-020). How to update: [docs/UPGRADING.md](docs/UPGRADING.md).

### Cars

**Where do I park?** `M` > **My Garages & Parking** > your garage > **Locate Garage**. The GPS shows the entrance. Stop there and press `E`.

**How do I keep my car?** Stop on a place of yours and press `E` ("Keep this car here"). Then save your game as usual.

**How many places do I have?** One with each furnished home, two at Bayside Tower Residence and Ocean Drive Penthouse. More cost 15 000 $ each, or 25 000 $ in those two buildings, while some are free.

**How many cars can I keep?** About 20 to 25 the first evening, more after each restart of the game, about 145 at most in one story. VCL tells you before it takes one too many. [Why](docs/GARAGES.md#how-many-cars).

**My car is damaged. Does it come back repaired?** No. Its engine, body and burst tires stay as they are until you repair it. The shape of the dents is not remembered.

**My kept car burnt out. Is it lost?** No. It comes back badly damaged. Repair it, or let it go.

**Can I keep any vehicle?** No. VCL refuses a car of the story, a wreck, and one too big for the place. It says why. A motorcycle was kept in the game, and was there after a restart.

**A car from another mod?** VCL tries a hidden copy first, and tells you what may not come back. You choose. This was tested outside the game only, with no real mod: [docs/GARAGES.md](docs/GARAGES.md#cars-from-other-mods).

**Can I use another garage mod too?** Not for the same car: it may appear twice.

**Can I lose a car?** Yes, as with any mod: a car you did not keep, a damaged save, a story saved without VCL. Copy your saves: [docs/GARAGES.md](docs/GARAGES.md#keep-a-copy-of-your-garages). Selling a home does not take your cars: it cannot be sold while its garage holds one, and a place that holds your car is not let.

**Can I give my car a name?** Yes, from a list of ten: its page > **Rename Car**.

**Can I tint the windows?** No. Nothing we tried changes them.

**Why is there no workshop bay for my garage?** Only four homes have room for one: Downtown Loft, Coral Bay Villa, Bayside Tower Residence and Ocean Drive Penthouse. The three stations can be bought for every garage.

**"Lose the police first." "Someone else is in the car."** You cannot go into a parking while you are wanted, or with a stranger on board. You can always leave one.

### Homes and money

**Why does the lift stop at a lobby?** It is the lift of the whole building. Walk to your own front door and press `E`. Only Ocean Drive Penthouse, and a home where you bought a Private Lift, have one that opens inside.

**A home costs more than BuckMe can hold. How do I pay?** In parts: open its page and choose **Make a payment**, as many times as you need. The home is yours with the last payment. Before that, **Cancel and get the money back** returns everything.

**I sold a home and BuckMe did not get all the money.** BuckMe was full. The rest is not lost: "waiting for you: collect" is at the top of the VCL menu. Spend some money, then collect it.

**"This home is full."** A home stands with 266 objects at most, its walls, doors, switches and blinds counted. Remove a piece before you add one. What is "kept but not shown" is still in your save.

### Villas

**Can I change my villa?** Yes, in VCL Studio, then you order the works in the game. Tested outside the game only: [docs/VILLAS.md](docs/VILLAS.md#change-it-or-draw-your-own).

**Can I swim in the pool of a villa?** No. It is ornamental.

**My villa disappeared.** It goes away while you are in another home or in a parking, and when you are far. It comes back when you return.

**"A car stands where your villa is built. Move it."** A wall would stand in that car, so it waits, and the front door stays shut. Drive the car away.
