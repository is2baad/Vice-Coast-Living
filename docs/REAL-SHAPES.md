# Real shapes in VCL Studio

The Studio draws simplified volumes at the right size. The real shapes of the furniture, and the building around a door, are content of the game: they are not
included and must not be shared. You can make them for yourself, from your own copy of the game.

The tools named here are in the source code of VCL, not in the package to install.

You need Python 3.8+, the archive `levels.rpf` of your copy, and about 2 GB of free space for every shape. The tools only read the game. They read models that
are stored in clear, never the encrypted table of the archive.

    python tools/index_drawables.py "<game>\...\levels.rpf" my-index
    python tools/index_drawables.py "<game>\...\levels.rpf" my-index 4 ft
    python tools/build_studio_meshes.py my-index "<game>\...\levels.rpf"

The first two take a long time and can be stopped and started again. The result is in `studio/models/`, which Git ignores. Reload the Studio.

The view of a building, in "Buildings":

    python tools/survey_map.py "<game>\...\levels.rpf" my-map
    python tools/build_site_views.py my-index "<game>\...\levels.rpf" my-map --class A

**Do not publish `studio/models/`, `my-index` or `my-map`.**
