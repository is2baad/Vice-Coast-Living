# VCL Studio

An editor for apartments, in your browser. It works alone, without the game. With Python 3.8 or later, it also exchanges plans with the game on your computer.

![The plan view: rooms, dimensions, furniture](images/studio-plan.png)

## Open it

| | Double-click | You get |
|---|---|---|
| Alone | `studio\index.html` | Everything except the link with the game |
| With the game | `studio\Start-VCL-Studio.cmd` | The same, and **From the game** / **Send to the game**. The page is served to this computer only, at `http://127.0.0.1:8765/` |

Always open it the same way: the browser keeps two separate sets of projects for the two. If the Studio says "Link the game", see
[INSTALLATION.md](../INSTALLATION.md#vcl-studio).

## Start a plan

**Project** at the top:

- **New apartment**: ready-made plans, furnished or not, or an empty room of any size from 3 x 3 m to 25 x 25 m.
- **Auto Design**: give the size, the bedrooms, the bathrooms, the style and the budget; it proposes up to four furnished homes. It follows fixed rules on your computer: no online
  service, no artificial intelligence. The prices are estimates.
- **Open a file**: a `.vcl` or `.json` project. It is only data, nothing in it is ever run.

## Work on it

| Tool | What to do |
|---|---|
| Select (`V`) | Drag to move, `R` turns. Shift+click or a box takes several pieces |
| Catalogue (`C`) | Search with everyday words, drag a piece onto the plan. "Premium" holds the pieces seen in the game |
| Build (`B`) | Press and drag for a partition. Select it to add an opening, then a door. Panels have fixed sizes in the game: each stretch is at least 1.5 m long |
| Windows (`N`) | A ready-made set, or drag along an outer wall. Only for a home that is one rectangular room |
| Measure (`M`) | A distance |
| On the right | Finishes, rooms and entrance, ready-made sets of furniture, **Check**, technical weight |

**2D plan**, **3D aerial** and **Walk** show the same home. `Ctrl+K` finds any action, `?` lists every shortcut, `Ctrl+Z` goes back up to 100 steps.

The pieces are **simplified volumes with their real size**: the models belong to the makers of the game. With your own copy of the game you can make the real shapes for your computer
only: [REAL-SHAPES.md](REAL-SHAPES.md).

**Presentation** (Display) shows the home alone on the screen, with camera moves, for your screenshots and recordings.

## Before you send: Check

It names overlaps, pieces outside, seats without room for the feet, doors that cannot turn and rooms nobody can reach, and gives the weight of the home. When the weight is said to be more than anything tried in the
game, remove some pieces.

## To the game and back

1. In the game, go once into the home: the Studio then knows it. Save, close the game.
2. **From the game** opens it.
3. **Send to the game** shows what would change. Nothing is written until you confirm, and never while the game runs.
4. In the game, **inside that home**: `O` > Furnishing > VCL Studio > **Import it here** (empty home), **Import and replace the furniture**, or **Import and keep the furniture too**. **Undo** takes it back.

**A new home, from the Studio:** **Buildings** > **Homes at doors**: choose a place, a door and a size, with your plan or an empty room, and send. The home appears the next time you load a save. Buy it
there, go in, import the plan.

## Keep and share

- `Ctrl+S` keeps the project in this browser. **Export** makes a file for the game, **Share as .vcl** a file for other people. Keep copies: they are safe when the data of the browser is deleted.
- A `.vcl` file holds the plan, the names of the pieces, the name and description you typed, and a date. No path, no computer name, no file of the game.
- **Backups** keeps what a send replaced, the last 10 per home.

Every function in detail: `studio\README.txt`. Problems: [TROUBLESHOOTING.md](../TROUBLESHOOTING.md#the-studio).
