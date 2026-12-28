VCL STUDIO - the apartment editor of Vice Coast Living
======================================================

Open
  Double-click index.html (Chrome or Edge). Nothing is installed, nothing is sent over the Internet.
  To exchange projects with the game: Start-VCL-Studio.cmd (needs Python 3.8+), then http://127.0.0.1:8765/. See INSTALLATION.md.
  "Link the game" (top right) means that the game was not found. Drop its exchange file, <game folder>\scripts\.data\vcl.json, on
  Start-VCL-Studio.cmd once: it is remembered. The game writes that file the first time it runs with VCL.
  The first time, a short welcome proposes three ways to start. It comes back with Display > Welcome page.

What you see
  - Project > New apartment: ready-made plans, furnished or not, or an empty room of any size. Capri Villa can be furnished too.
  - The catalogue: 6,975 models of the game, by name and size ("Premium": the ones seen in the game). Everyday words
    work: couch, fridge, television. The Studio draws them as simplified volumes, because the models belong to the makers of the game: the size is the
    real one, the colour is that of the model or of its category, and an arrow marks the front of the piece selected.
  - Left rail: Select (V), Measure (M), Build (B), Windows (N), the catalogue (C), Buildings, Help. Right: Selection, Finishes, Rooms and
    entrance, Sets and compositions, Check, Technical weight (I shows or hides them). Ctrl+K finds any action. "?" lists every shortcut.

Plan
  Drag to move (Alt: free), R turns, Ctrl+D duplicates, Ctrl+C / Ctrl+V copies, Ctrl+G groups, Ctrl+Z / Ctrl+Y: 100 steps.
  Shift+click or draw a box to select several items: "Align" brings their edges on one line. X mirrors, A types an angle, K locks, H hides for now.
  Without a mouse: "/" searches the catalogue, the down arrow goes to the pieces, Enter places one; on the plan, Enter chooses the next piece.
  Project > Print the plan: the plan with its dimensions and the list of the furniture, on paper or as a PDF.

Partitions (B)
  Press and drag between two points. Select a partition to add an opening, then a door. The game cannot resize an object: a partition is
  made of fixed panels, at least 1.5 m long, and so is each stretch beside an opening.

Windows (N)
  A ready-made set, or click an outer wall and drag. Only for a home that is one rectangular room. Such a home is built high in the air.

3D aerial and Walk
  Arrows X, Y, Z and a ring move and turn the pieces; one drag is one step of undo. Esc gives a drag up. To floor (End), Against wall (W),
  On top (T). "View" cuts the walls, shows lights and collisions. Walk: W A S D or the arrows.
  Pieces are never resized: the game cannot. Which side of a model is its back is not known: turn it if needed.

Auto Design (Project menu)
  Size, bedrooms, bathrooms, style, amount of furniture, windows, budget: up to four furnished proposals. It follows fixed rules on this PC.
  Prices are estimates.

Check
  Overlaps, pieces outside, seats without room for the feet, doors that cannot turn, rooms nobody can reach, and the weight of the home:
  the number of objects the game has to hold. Two pieces of the same model less than 12 cm apart: the game builds only one.

Send a home to the game (game closed)
  1. "From the game" loads the home as the game last exported it (in the game: O > Furnishing > VCL Studio > "Export this home to VCL Studio").
  2. "Send to the game" asks which home gets the plan when it was made for none (a ready-made plan, an empty room), then shows what would change. Nothing is written until you confirm. It is refused while the game runs.
  3. In the game, inside that home: O > Furnishing > VCL Studio > "Import it here" (empty home), "Import and replace the furniture" or "Import and keep the furniture too". It can be undone.
  Each home has its own project: a send only touches the home it was made for.

A new home at a door
  "Buildings" has two lists. "Homes at doors": 240 buildings with an entrance; choose a door and a size, with your plan or an empty room.
  "Other buildings": The Borough and 167 places found by computation; each of the 167 points to its entrance when one is known. Most were never visited.
  The home appears in the game at the next load of a save, and is bought there. Then go in and
  import the plan (O > Furnishing > VCL Studio). "Copy" gives the position of the door.

Projects
  "My projects" keeps them in this browser. "Export" and ".vcl" files are for other computers, and are the only copies that survive when the
  data of the browser is deleted. A damaged file is offered for repair: what can still be read is opened as a new project, and the file stays as it is.

Backups
  Before a send, what it replaces is kept in studio\backups (the last 10 per home). "Backups" opens or restores one.

By hand
  python serve.py --storage <vcl.json> --remember     where the game is      --port 8790     another port
  python tools\studio_bridge.py status | push <file> | pull <folder> | backups | restore <id>        (--file says where the exchange file is)

Demonstration pages (nothing is read from or written to your projects)
  index.html?demo=<plan>   studio, hotel, one_bed, two_bed, family, loft, penthouse.   &view=3d or walk   &empty=1

three.js (3D view): MIT License, see lib\THREE-LICENSE.txt. The rest: see THIRD-PARTY-NOTICES.md.
