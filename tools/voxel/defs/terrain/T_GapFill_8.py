"""Gap fill: the 8-stud border band between stage cells, 8 wide (X) by 16 long (Z) by 4 high (rocks stand up to 1 stud proud, so the grid is 5 high), walkable top at 4 studs. A grass
strip over soil with rock outcrops: A has two flush stone slabs and a low rock step, B a ridge of three rocks. Joins
T_Ground_Flat on the 16-stud lattice (same thickness and top height); X sides closed, Z ends closed."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import grass_flecks, carve_dips

META = {
    "name": "T_GapFill_8", "category": "tile", "tags": ["terrain", "ground", "walkable", "tileable"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (16, 10, 32), "ground_y": 8, "closed": ["+x", "-x", "+z", "-z"],
    "preview_tile": (2, 2), "variants": {"A": {}, "B": {}}, "budget": 400,
}


def rock(g, x, z, w, d, h, role="rock"):
    g.box(x, 8, z, x + w, 8 + h, z + d, role)
    g.box(x, 8 + h - 1, z, x + w, 8 + h, z + d, "stone")


def build(g, ctx):
    g.box(0, 0, 0, 16, 6, 32, "soil")
    g.box(0, 6, 0, 16, 8, 32, "grass")
    g.box(0, 0, 0, 16, 2, 32, "soil.shade")
    if ctx.params["variant"] == "A":
        g.box(4, 7, 8, 12, 8, 14, "stone")
        g.box(5, 7, 20, 11, 8, 25, "stone.light")
        rock(g, 6, 15, 4, 3, 1, "rock")
    else:
        rock(g, 5, 6, 4, 4, 2)
        rock(g, 8, 14, 5, 4, 3, "rock")
        rock(g, 4, 22, 4, 5, 2)
    grass_flecks(g, period=16, seed=3)
