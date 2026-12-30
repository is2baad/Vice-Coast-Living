# Villas

**From VCL 0.2.0.** Version 0.1.3 has no villa.

- **Seen**: seen working in the game by the author, with pretend money.
- **Tested**: automatic tests outside the game only.

A villa is a house with several floors, in the open air. You walk in from the street, without a black screen. Prices and places: [PROPERTIES.md](PROPERTIES.md#villas).

## Visit, buy, live in it

1. In **M** or **O**, open **Leaf Links Coastal Villa** and **Set GPS**. It appears when you come near. You can visit it before you buy it.
2. **Pay in parts**: BuckMe holds 2 000 000 $ at most. Open the page of the villa, **Make a payment**, as many times as you need. The villa is yours with the last one. Before that you can cancel and get everything back.
3. Its garage is at the level of the street, and all its places come with the house. How a car is kept: [GARAGES.md](GARAGES.md#a-car-that-is-kept).
4. Its furniture is yours to use: sit, lie down, watch the television, open the fridge.

**The pools are ornamental.** You cannot swim in them. A villa has no lift.
It goes away while you are in another home or in a parking, and comes back after.
A car left where the house stands keeps a wall from being built: VCL says so, and the front door stays shut until you move the car.

Seen: a villa bought in two payments, walked on both floors, used with its garage, found again after a restart. Tested: cancelling the payments.

## Change it, or draw your own

**Seen**: a plan sent for Leaf Links Coastal Villa, its works ordered and built, and the house found again after a restart. The rest of this part is **Tested** only.

In VCL Studio, **Project** > **New villa**, then **Start from this villa**, or draw one **From nothing**, on an empty plot.

- **Floors**: add one, bare or as a copy with its furniture, or remove one. Stairs open the floor above by themselves.
- **Walls and windows**: change a wall, fill it with windows or glass, paint all the outside walls at once.
- **Outside**: balconies and terraces with guards and pillars, a garage for one to three cars, fences, a gate for the car and one for you, trees, hedges, a path, a pergola, a fountain, an ornamental pool.
- **In 3D**, parts move and turn with the mouse. **Check** uses the same rules as the game.

A plan holds 250 objects at most, walls, garden and furniture together: a large house cannot have every floor furnished. There is no basement, and stairs do not turn.

**Every floor must be reached on foot**: one that has walls, furniture or stairs leading to it, with a named room or not. The Studio and the game refuse the others. The bare top of a porch or of a garage, and a roof, may stay out of reach.

**Put it in the game.** You must own the villa, or the plot.

1. Save, close the game. In the Studio, **Send to the game**, and choose the villa.
2. Start the game and load your save. Open the page of the villa, then **Building works**: your plan is there, with its price.
3. **Order the works**. If they cost more than you have on BuckMe, **Pay … ahead** in parts. **Take this money back** gives it back as long as nothing was ordered.
4. The works begin when you leave the plot. If you save and load before that, your cars and your furniture are looked at again: when something would be lost, nothing is built, the house you had stays, and VCL says why. What you paid stays paid: the works begin once it is put right.

**What it costs**: what the new plan is worth above what you already paid for, at least 25 000 $ for each change. The page shows the price before you order. **What the works take down is never paid back.** A roof with walls or furniture on it, or with stairs leading to it, is paid as a floor.

**When it is refused, nothing is paid**, and the reason is written: a piece of furniture would lose its floor or stand in a wall, a car would lose its place, a tenant lives there.

**When your furniture will not all be shown**, the page says how many pieces before you pay. They stay in your save.

**Good to know**

- Five plans at most for each villa, and about six large ones in all, for all your saves. When the storage of VISE is full, VCL says so: delete a plan you no longer use. **The house as it was sold** is always in the list. Each save remembers which plan stands.
- You cannot sell the villa while money is paid ahead.
- The plans are in `vcl.json`. If the one that stands is lost, you find the house as it was sold. Send the same plan again: it comes back without a new bill. An **Export** from the Studio is your own copy.

## Building plots

**Experimental, in trial mode only.** Three empty plots, for a villa drawn from nothing. **Seen**: a house built at Hamlet and one at Belville. Nothing was built at Capri yet.

| Plot | Size | Price |
|---|---|---|
| Hamlet | 28 x 38 m | 1 600 000 $ |
| Belville | 28 x 38 m | 1 150 000 $ |
| Capri | 22 x 30 m | 780 000 $ |

Trial mode, with pretend money: [INSTALLATION.md](../INSTALLATION.md#try-with-a-pretend-balance).
