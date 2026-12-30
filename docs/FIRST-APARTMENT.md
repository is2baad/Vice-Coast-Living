# Make your first apartment

From an empty room to a home you live in. Two ways: all in the game, or drawn in VCL Studio first. You can mix them.

Before: VCL is installed, you have a copy of your saves, and you know `M`, `O` and `E` ([QUICKSTART.md](../QUICKSTART.md)). To try without spending, use the
[trial mode](../INSTALLATION.md#try-with-a-pretend-balance).

## 1. Find a place

- **At a door:** walk up to a real door of the city. `O` > **Buildings** lists places by district and sets the GPS. Most were found by computation and never visited: if there is no
  door, take another one.
- **On open ground:** stand on flat free ground, off the road.

## 2. Create the room

1. `O` > **Homes at doors** > **Create a home here**, or **Build a home on this ground**.
2. Choose a size, from 3 x 3 m to 25 x 25 m. A first apartment is comfortable at about 8 x 7 m: small enough to furnish in one evening, large enough for a bedroom.
3. Creating is free. The home is then **for sale** at the price shown: `E` at the door visits it.
4. Buy it on its page. The price leaves BuckMe.

A home with windows stands high in the air, above the roofs around its door. This is normal.

## 3. Walls, floor and light

On the page of the home, **Materials and light**: walls, floor, ceiling, light, windows. The price is said before any paid work.
Without a tenant you can also paint yourself: `O` > **Renovations** > your home > **Paint it ... myself**, go in, press `E` at a wall.

## 4a. Furnish it in the game

1. Go in. `O` > **Furnishing** > **Catalog**.
2. Start with the large pieces (bed, sofa, table, kitchen), then rugs and lamps, small objects last.
3. The piece follows your view. Left and Right turn it, Up and Down give another colour, left click places it. Pieces catch the walls and their neighbours by themselves.
4. **Edit mode** to correct: hold the left button to carry, Delete removes, `B` gives another one like it, `Ctrl+Z` undoes.

**Presets** holds ready-made groups of furniture. **Layouts** > **Keep this furniture as a layout** remembers yours.

## 4b. Or draw it in the Studio

1. In the game, go once into the home, so that the Studio knows it. Save, and **close the game**.
2. Double-click `studio\Start-VCL-Studio.cmd` (it needs Python 3.8 or later for the link with the game). **From the game** opens your home.
3. Build (`B`): press and drag to draw a partition. Select it to add an opening, then a door. Drag furniture from the catalogue. Look at it in **3D aerial** and in **Walk**.
4. Open **Check** on the right: it names the pieces that overlap, the rooms nobody can reach, and says if the home is too heavy.
5. **Send to the game**, and read what will change before you confirm.
6. Start the game, go **into that home**: `O` > **Furnishing** > **VCL Studio** > **Import it here**, or **Import and replace the furniture**. Not as you like? **Undo**.

No idea to start from? In the Studio, **Project > New apartment** has ready-made plans, and **Auto Design** proposes furnished ones from a size and a style. More: [STUDIO.md](STUDIO.md).

## 5. Live in it, and save

`E` in front of a seat, a bed, the fridge, the television or a light switch uses it. `G` is the second choice of the line on the screen.

**Save your game as usual**: your home and its furniture are in that save. Then make a copy: [BACKUP.md](BACKUP.md).

## How much fits

At most 400 pieces in one home. From 0.2.0, a home shows 266 objects at most, its walls, doors, switches and blinds counted: **Furnishing** shows "Pieces n / limit". The save also has room for a limited quantity of furniture in all your homes together (about 900 to 1,500 pieces, depending on how varied they are):
**Furnishing** shows "Room in the save". When it is full, VCL says so and takes no money. The numbers are in [KNOWN-ISSUES.md](../KNOWN-ISSUES.md#limits).
