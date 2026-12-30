# Dependencies

| Component | Version | Licence | Included here | Needed for |
|---|---|---|---|---|
| Grand Theft Auto VI | build 1.0.2.1 | Proprietary, Rockstar Games | **No** | The mod |
| [VISE](https://github.com/letilav0/VISE) | 0.9.7 or later, 1.0 or later for the garages of VCL 0.2.0: see [docs/VISE-COMPATIBILITY.md](docs/VISE-COMPATIBILITY.md) | MIT | **No** | The mod |
| [three.js](https://github.com/mrdoob/three.js) | r160 | MIT | Yes, unchanged | The 3D view of the Studio |
| A desktop browser with WebGL | recent | - | No | The Studio |
| [Python](https://www.python.org) | 3.8+ | PSF | No | The Studio's link with the game, tools, tests |
| [Node.js](https://nodejs.org) | 18+ | MIT | No | Tests of the Studio |
| [lupa](https://github.com/scoder/lupa) | 2.x | MIT | No | Tests of the rules, and the generators in `tools/` |
| VISE's `vise-mod-test`, in its Developer SDK | 0.9.7 to 1.2.0 | MIT | No | Tests of the scripts |

VCL needs no modified version of VISE. The Python and Node.js programs here use only the standard libraries, plus `lupa` where it is said.

`tools/build_furniture_catalog.py` needs one file that is not here: `data/gta6/objects.json` of [rage.tools](https://github.com/ragetools/rage.tools) at commit `e23967b` (MIT).

The real shapes of the furniture and the 3D view of a building are **not included**: they are content of the game. `tools/index_drawables.py`,
`tools/build_studio_meshes.py`, `tools/survey_map.py` and `tools/build_site_views.py` make them on your computer from your own copy of the game, for the
Studio only: see [docs/REAL-SHAPES.md](docs/REAL-SHAPES.md). They read what is stored in clear in the archive, never its encrypted table, and write nothing in the game.
