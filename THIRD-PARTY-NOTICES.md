# Third-party notices

The third-party parts remain under their own licences. VCL's changes to them are under VCL's licence.

## 1. Software under the MIT License

| Project | Copyright line | What VCL holds of it |
|---|---|---|
| [three.js](https://github.com/mrdoob/three.js), r160 | Copyright (c) 2010-2023 three.js authors | `studio/lib/three.min.js`, **unchanged**. Readable source: `build/three.js` and `src/` at https://github.com/mrdoob/three.js/tree/r160. Its licence is also in `studio/lib/THREE-LICENSE.txt` |
| [VISE](https://github.com/letilav0/VISE), 0.9.7 and 1.1.0 | Copyright (c) 2026 letilav0 | In `core/vcl_ports.luau`: three lists of control codes from `scripts/lib/ui_kit_game.luau` (regrouped, renamed) and the removal of an object, adapted from `scripts/lib/npc_director.luau`. In `core/vcl_phone_glass.luau`: a list of control names from `plugins/vise-console/src/plugin.cpp`. In `tools/studio_bridge.py`: the hash of a model name, adapted from `scripts/stream-map/zmap_inspect.py` and `scripts/stream-prop/rhash.py`. In `core/vcl_garage_names.luau`: the names of the game's cars, from the vehicle list of its menu, `plugins/vise-menu/src/vehicle_catalog.hpp` (1.1.0), shortened and without the year. In `core/vcl_garage_models.luau`: which models are cars or motorcycles, found with the same list. VISE itself is not included |
| [OpenRage](https://github.com/ragetools/openrage), commit `5f5c0d5` | Copyright (c) 2026 OpenRage contributors | In `tools/drawable.py`, `tools/mapdata.py` and `tools/survey_map.py`: how a model and a map file are laid out, adapted from Rust (`headerless/drawable.rs`, `streams.rs`) to Python. These tools read the player's own copy of the game; nothing they write is in this repository |
| [rage.tools](https://github.com/ragetools/rage.tools), commit `e23967b` | Copyright (c) 2026 rage.tools contributors | Names, groups and sizes of game objects: see section 2 |

The following permission applies to each of them, with its own copyright line:

    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
    associated documentation files (the "Software"), to deal in the Software without restriction, including
    without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the
    following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial
    portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT
    LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO
    EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
    IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE
    USE OR OTHER DEALINGS IN THE SOFTWARE.

## 2. Names and numbers that concern the game

No right is claimed on them. VCL's licence covers its own selection, labels, layout and code, not the names and facts of the game. **No model, texture, sound, image, animation, text, map or archive of the game is
included.**

| What | Where | Origin |
|---|---|---|
| Names, groups and sizes of the 6,975 objects of the furniture catalogue, for example `prop_am_sofa_07a_3s` | `core/vcl_furniture_data*.luau`, `core/vcl_selection_data.luau`, `studio/js/catalog-data.js` | `data/gta6/objects.json` of rage.tools, commit `e23967b`, MIT (notice above); selected, sorted, labelled and rounded to the centimetre by VCL |
| Names of the few other objects used by the finishes, windows, inner doors and lamps | `core/` | Identifiers of the game, in the same list |
| Sizes of the wall, floor, ceiling and light pieces of the finishes | `core/vcl_finishes.luau`, `studio/js/finishes-data.js`, `build.js`, `vcl-project.js` | The values of the list of RAGE Tools |
| Places where a person sits or lies, handles, leaf thickness | `core/vcl_living.luau`, `studio/js/seats-data.js`, `core/vcl_inner_doors.luau` | Computed by this project from the shapes of the models |
| 52 kinds of door that VCL can open | `core/vcl_entry.luau` | Names found by this project in the author's copy of the game's map |
| Where 7,623 door leaves stand (position, heading, kind) | `core/vcl_doors_data.luau` | Computed by this project from the author's copy of the game (`tools/build_doors.py`) |
| How high the city stands, in cells of 8 m | `core/vcl_skyline.luau` | Computed by this project from the author's copy of the game (`tools/build_skyline.py`) |
| 15,788 places where the map parks a car (position, heading) | `core/vcl_parking_points_1.luau`, `core/vcl_parking_points_2.luau` | Computed by this project from the author's copy of the game (`tools/build_parking_sites.py`) |
| Where a car reaches each home for sale | `core/vcl_parking_sites.luau` | The same tool, then corrected by this project in the game |
| Names and sizes of the objects a parking, a lift, a lobby or a villa is made of | `core/vcl_parking_plan_data.luau`, `core/vcl_villa_plan_data.luau`, `studio/js/garage-data.js`, `studio/js/villa-data.js` | Identifiers of the game; sizes from the list of RAGE Tools, or measured by this project |
| Identifiers of 184 cars and motorcycles, and their names | `core/vcl_garage_models.luau`, `core/vcl_garage_names.luau` | Identifiers of the game, from the vehicle list of VISE's menu, MIT (notice above) |
| Two homes: position, limits, identifiers of 12 doors | `core/vcl_catalog.luau`, `core/vcl_buildings.luau` | Measured by this project in the game |
| 167 other buildings and 240 addresses: position of a door, direction, height | `core/vcl_sites.luau`, `studio/js/buildings-data.js` | Computed by this project from the author's copy of the game |
| Names of the places, streets and districts of those buildings | the same two files | GTADB, see below |
| Names of some gestures and of the people a tenant can look like | `core/vcl_wall_use.luau`, `core/vcl_handwork*.luau`, `core/vcl_people*.luau`, `core/vcl_tenant_people.luau` | Identifiers of the game, looked up in the public lists of VISE and of [vi-data](https://github.com/ragetools/vi-data) (which states no licence); the lists themselves are not included |
| Names of commands, controls and animations | `core/` | Identifiers of the game, as documented by VISE |

Labels, categories, styles, colours, prices, layouts and texts are the project's own.

**Place names.** The names of landmarks, streets and districts come from the map of [GTADB](https://gtadb.org), which calls its content "Public domain,
unless otherwise stated" (https://faq.gtadb.org, read on 27 December 2026). Earlier notes of this project recorded that data as
[CC BY 4.0](LICENSES/CC-BY-4.0.txt): this notice meets both. **Changed by VCL**: written in plain letters, shortened, and combined with a direction or a
distance ("NE of Heath Tower"). A few identifiers of buildings (`heath_tower_z3`) first came from names listed by
[Open All Interiors](CREDITS.md) (GPL-3.0-or-later).

## 3. Nothing else

The sounds of doors, lifts, gates, televisions and work done by hand (`core/vcl_assets/*.wav`) are made by this project, from tones and noise, by `tools/build_sounds.py`, `tools/build_tv_sounds.py` and `tools/vcl_reach_sounds.py`. No recording is used.

No font, no package and no file is loaded from the Internet. The interface in the game is drawn by VISE's own library, at run time.
