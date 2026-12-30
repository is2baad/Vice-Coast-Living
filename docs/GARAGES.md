# Garages, parkings and lifts

**From VCL 0.2.0.** Version 0.1.3 has none of what is on this page.
Garages need VISE 1.0 or newer. They were played with 1.2.0 only, by the author, on one computer, with pretend money.

Each part below is marked:

- **Seen**: seen working in the game.
- **Tested**: automatic tests outside the game only. Nobody has looked at it in the game yet.
- **Experimental**: it may change or fail.

In a hurry? [Drive in](#drive-in-park-go-home) · [How a car is kept](#a-car-that-is-kept) · [How many cars](#how-many-cars) · [Keep a copy](#keep-a-copy-of-your-garages) · [Cars from other mods](#cars-from-other-mods)

## What you get

- **A place with each of the twelve furnished homes**, two at Bayside Tower Residence and Ocean Drive Penthouse. You can buy more while some are free: 15 000 $ each, or 25 000 $ in those two buildings.
- **In a building**: a parking of its own, under the street. One building, one parking: two homes at the same address share it, each with its own places.
- **At Belville House and Coral Bay Villa**: a private garage. You go in by the garage door of the house.
- **Three driveways**, in the open air, sold apart: Belville House, Starter Home and Coral Bay Villa.
- **With a villa**: its own garage, at the level of the street ([VILLAS.md](VILLAS.md)).
- **A home you create at a door**: a small parking, when the game has a place for a car nearby. Experimental: that entrance is found by computation and can be badly placed.

Home by home, with the prices and what was seen: [PROPERTIES.md](PROPERTIES.md).

Everything is in the app and in the side menu: **My Garages & Parking**.

## Drive in, park, go home

1. Drive to the entrance (**Locate Garage** sets the GPS) and stop there. `E` drives in, through a short black screen.
2. **The number of each of your places, and the car it is for, show for a few seconds.** At the wheel, "Your place: 1" says which one is yours, and which way to go when you are nearly on it: "Your place: 1 (more to the left)". Stop on it, then `E` keeps the car.
   In a garage with one place only, the car may stand up to 1.2 m from the middle.
3. Get out and walk to the lift. It comes as you walk up to it, or press `E`. `E` again inside opens the list of floors: the lobbies of your homes, **G Street**, **B1 Parking**.
4. **Most lifts stop at a lobby**, common to the homes of that floor. Walk to your own front door and press `E`.
   Only Ocean Drive Penthouse, and a home where you bought a Private Lift, have a lift that opens inside.
5. At your front door, inside, `E` offers **Lobby** or **Street**. The lift of the lobby takes you back to the parking.
6. To leave, drive to the gate, forwards or backwards. It opens as you come near, and `E` takes you to the street.
   A long vehicle that lands with its tail at the gate is asked "Drive out" there. It is never taken out by itself.
7. **On foot**, walk up to the gate: it opens, and `E` ("Walk out") takes you to the street.

The gate closes a few seconds after you. It never closes on a car or on a person: it waits, and goes up again if something comes under it.

**In a private garage there is no lift.** A door leads home or to the street, and the front door of the home offers **Garage** or **Street**.

You cannot go in while the police are after you, or with a stranger in the car. You can always leave.

A car stays in the street when there is water all round the building, or when it pulls a trailer. You are told why. (Tested)

If a building is gone and cars of yours were kept there, **My Garages & Parking** shows **Cars without a place**. `Bring my cars back` moves them to free places of yours, and `Bring it here` puts one beside you in the street. Both are free. (Tested)

Seen: driving in and out, forwards and backwards, keeping a car, the lift, the lobby, the front door and the garage door. Tested: the numbers over the places, the lift that comes by itself, the gate that closes, the way out on foot, the long vehicle at the gate.

## A car that is kept

Stop on a place of yours, press `E`, then **save your game as usual**. The car is there again after a restart, with the same model, plate, paint, rims, parts, dirt and fuel. Seen, with cars and with one motorcycle.

**Its damage stays too**: engine, body and burst tires, until you repair it. A wreck comes back badly damaged. **The shape of the dents is not remembered.**
Seen: the damage written down, and a burnt-out car made again. Tested: the same damage on the car that comes back.

VCL refuses, and says why: a car that a mission uses, a wreck, a vehicle too big for the place, a place that is not yours. Most places are 5.20 m long, some are 6 m: see [PROPERTIES.md](PROPERTIES.md). A pickup, a big SUV or a van goes on a normal place too, but not beside another wide one. Quads and golf carts can be kept. The longest vehicle a normal place takes is 5.85 m: it stands back a little, its tail in the lane.

**You leave a car in the lane and go**: VCL puts it on your nearest free place and tells you its number. With no free place, you are told, and the car waits there. It may be lost when you close the game.

On the page of a car, in **My Garages & Parking**:

| Row | What it does |
|---|---|
| **Bring it to the gate** | You stand beside the car at the gate, its nose to the street. Only for a car of the garage you are in, when nothing stands at the gate |
| **Change its place** | A free place of this garage, or the place of another car: the two change places |
| **Transfer** | To another garage of yours that has a free place it fits |
| **Rename Car** | Ten names to choose from: there is no keyboard on the tablet. "Original name" goes back |
| **Bring it back** | For a car that is out: it stands on its place again, as you last parked it |
| **Let it go** | The garage does not keep it any more. It stays where it stands, as an ordinary car |

A home cannot be sold while its garage holds a car. **Move its cars to your other garages** does it when they have room.

Seen: a transfer to another garage. Tested: the other rows.

## How many cars

All your garages of one story share the room of your save.

- **The first evening: about 20 to 25 cars.** Then VCL says "No room for one more car yet. Save, then start the game again: there will be room."
- **After each restart: 6 to 18 more**, and fewer each time once you have more than 100.
- **About 145 at most.** Then it says "The save has no room for another car. Let one go first."

It always says so before it takes the car. Tested. In the game, up to 23 cars were kept, with an earlier storage.

**Why a restart?** A new car is written whole in your save. What it looks like (its parts and paints) is then copied in two of six small files beside VCL's settings. The save only gets lighter once both copies were read back at a later start of the game. It takes a little longer, and nothing depends on a file that was not checked.

## Keep a copy of your garages

A mod can fail, a disk too. VCL protects your cars in several ways, and none of them replaces a copy.

| What | Where |
|---|---|
| **Which cars you own**, their place, plate and damage | In your story saves |
| **What they look like** | In your saves at first, then in `<game>\scripts\.data\vcl_garage_shelf_1.json` to `_6.json`, each look twice |
| The names of your cars and garages, the plans drawn in the Studio | `<game>\scripts\.data\vcl.json` |

What is protected: an old save finds its own cars as they were then. One lost or damaged file is made again from its other copy. If both copies of a look are gone, the car stays, plain, in its own color, and waits for its look.

What is not: a car you did not keep, a save that is damaged or deleted, a story saved without VCL or with VCL 0.1.3.

**Make a copy.** Save, close the game, then:

- **With VCL Desktop**: **Backups** > **Make a copy now**. Choose the folder of your story saves in **Settings** first, or they are not in the copy.
- **With the ZIP**: drop the folder of the game on `install\Backup-Garage.cmd`. It makes a new folder, `<game>\vcl-garage-<date>`, with the six files. **It does not hold your saves**: copy their folder too, and `vcl.json` ([BACKUP.md](BACKUP.md)).

**Get it back**, game closed:

- **Cars that came back plain**: drop the folder of the game on `install\Restore-Garage.cmd`. It looks in every copy that is in the game folder (`vcl-garage-…`, `vcl-backup-…`, `vcl-removed-…`), only adds what is missing, and never replaces a good look. A copy you kept elsewhere: put its folder back in the game folder first.
  VCL Desktop does it too: **Backups** > **Restore**. It puts back a file that is missing or cannot be read.
- **Cars that are no longer in the list**: load a save made while you had them.

Tested, never used on a real loss.

## Cars from other mods

**Experimental. No car from another mod was tried in the game**, and VCL does not say of any mod that it works with it.

- **When you keep such a car, or one a trainer changed**, a hidden copy is made first and compared. Stay near it. If a few things may not come back, VCL names them ("its paint, window tint and 2 other parts") and asks: press `E` at its wheel to keep it anyway. If too much is missing, the car is not kept. Your car is not touched.
- **Kept with the car**: its parts, paints and rims, the build of a police car or a taxi, an open roof, bulletproof tires.
- **Not kept**: ride height, wheel stance, engine sound and handling set by another mod. The game has no way to read them for us.
- **A part the game refuses** when the car is made again stays in its record. You are told, and it is tried again each time.
- **The mod loads its cars late**: "Its mod is not ready yet. The car comes when it is."
- **The mod is gone**: "Vehicle unavailable - required model or mod missing." The car stays in your list and comes back with the mod.
- **The mod replaced the model**: the car has the shape of today, and you are told. Too big for its place, it waits: give it a bigger one.

**Do not keep one car in two garage mods.** Each would make its own, and VCL cannot know what the other one holds. The same goes for a mod that puts cars back where they stood when you load a save.

**Before you remove a mod that adds cars.** The author of one such mod warns that a car of the mod left in the save can stop the game from loading (black screen). This is what we would do. **It is untested**:

1. Follow what the author of that mod says first.
2. Park its cars in VCL, and go more than 200 m away.
3. Save, close the game, and copy the folder of your story saves.
4. Remove the mod, then try that save. If it does not load, put the mod and the copy back.

## Stations and equipment

Bought once for each garage, they stand in it and stay there. They go with the home when you sell, and are not paid back.

| Station | Price | What you do |
|---|---|---|
| Repair Station | 12 500 $ | See the price of the parts, pay once, then work on the engine, the tires and the body by hand |
| Paint Station | 20 000 $ | Up to 28 colors, with a free preview on your own car |
| Customization | 30 000 $ | Rims and their color, when the car takes them |
| Private Workshop Bay | 45 000 $ | A wide bay of your own that does all three |

**Only four homes have room for a workshop bay**: Downtown Loft, Coral Bay Villa, Bayside Tower Residence and Ocean Drive Penthouse. So does a parking you draw with a workshop place in it.

**A new look** costs 1 500 $, whatever you change at once. Try colors and rims on the car, free. Then **Keep it** (you do the work, and pay with the last gesture) or **Put it back**. Walk away, die or load a save before the end, and the car has its own look again: nothing was paid. A paint that would erase a livery is refused.
**There is no window tint**: no way was found to change it.

**Washing**: with a Repair Station or a wash corner, press `E` at the hood of a dirty car, then do each side. A side against a wall is left out.

**Equipment**: you place it in VCL Studio, in the plan of your garage ("Equipment you buy in the game"), send the plan, then buy it in the game under **Purchase Upgrade**.

| Equipment | Price | Use |
|---|---|---|
| Wash corner | 9 000 $ | Washes your parked cars, without a Repair Station |
| Engine hoist | 6 500 $ | For the look |
| Battery charger | 3 500 $ | For the look |
| Lockers | 2 400 $ | For the look |
| Creeper | 900 $ | For the look |

Seen: a repair, a paint, new rims, a wash, the bay of Downtown Loft. Tested: the wash that goes round the car, the equipment.

## Let a home with its place

When you put a home up for rent, choose **With a parking place** (the rent is 6 % higher) or **Without**. Some visitors ask for a place: you can say no.
While it is let you cannot park there. The place is yours again when the lease ends. A place that holds your car is never let, nor is a driveway or a workshop bay. You do not see the car of your tenant.

Seen: a home let with its place. Tested: the place that comes back.

## A lift of your own

The **Private Lift** opens inside a home and skips the lobby. It costs 1 500 000 $. Place it on an outer wall in VCL Studio, send the plan, import it in the game, then buy it in **Furnishing** > **VCL Studio**.
It needs a home that is one rectangular room, in a building with a VCL parking. Moving it to another wall of the same home is free. It goes with the home when you sell, and is not paid back.

Seen in one home: bought, and ridden from the parking up into it. Tested: the way down.

## Draw your own

In VCL Studio, **Project** > **New garage or parking** has ten ready-made plans and a parking space tool. With the game closed, **Send to the game** gives your plan to a parking you own.
A plan can never remove a place that is owned or that holds a car. A place you draw as "Compact" is too short for an ordinary saloon.

Seen: a parking drawn in the Studio, sent, and used in the game.
