"""Ground tile: 16 x 16 studs, 4 thick, walkable top at 4 studs. Two-voxel grass cap over soil, soft tone patches that
wrap at the tile edge, and a few half-stud dips as micro-relief (variants A to D differ in dip layout and dressing; D has
none, so it is the one to lay under PathTile overlays). All four sides are closed: neighbours hide them."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import carve_dips, grass_flecks, paint_dots

META = {
    "name": "T_Ground_Flat", "category": "tile", "tags": ["terrain", "ground", "walkable", "tileable"],
    "island": "any", "islands": ["meadow", "storm"],
    "size": (32, 8, 32), "ground_y": 8, "closed": ["+x", "-x", "+z", "-z"],
    "preview_tile": (3, 3), "budget": 500,
    "variants": {"A": {"dips": 5}, "B": {"dips": 8}, "C": {"dips": 4, "flowers": 5}, "D": {"dips": 0}},
}


def build(g, ctx):
    p = ctx.params
    g.box(0, 0, 0, 32, 6, 32, "soil")
    g.box(0, 6, 0, 32, 8, 32, "grass")
    g.box(0, 0, 0, 32, 2, 32, "soil.shade")
    rng = ctx.rng
    carve_dips(g, 8, rng, p.get("dips", 0), margin=3)
    grass_flecks(g, period=32, seed=ctx.seed % 97)
    if p.get("flowers"):
        paint_dots(g, rng, 8, p["flowers"], ["flower_a", "flower_b"])
    paint_dots(g, rng, 8, 3, ["grass.light"])
