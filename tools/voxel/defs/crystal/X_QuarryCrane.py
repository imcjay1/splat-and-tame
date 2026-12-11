"""Quarry crane: a stone footing, a braced metal mast, a cab, a long jib with counterweight and a rope that lowers a
crystal block on a gold hook. About 20 x 30 x 12 studs. Variants A ice block, B lilac block. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_QuarryCrane", "category": "building", "tags": ["building", "decor", "solid", "crystal"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (40, 60, 24), "budget": 4000,
    "variants": {"A": {"block": "leaf"}, "B": {"block": "leaf_alt"}},
}


def build(g, ctx):
    blk = ctx.params["block"]
    g.chamfer_box(2, 0, 4, 18, 4, 20, "stone", corner=2)
    g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), length=3, height=1)
    g.box(7, 4, 9, 13, 46, 15, "metal")
    for y in range(6, 46, 8):
        g.box(6, y, 8, 14, y + 2, 16, "bark")
    g.planks(g.is_("metal"), ("metal", "metal", "metal.light", "metal.shade"), width=1, axis="y")
    # cab
    g.box(13, 14, 8, 20, 22, 16, "wood"); g.box(12, 22, 7, 21, 23, 17, "roof")
    g.box(20, 16, 10, 21, 20, 14, "window")
    # jib and counter-jib
    g.box(1, 46, 10, 37, 48, 14, "metal")
    g.box(3, 44, 11, 35, 46, 13, "bark")
    for x in range(5, 34, 6):
        g.box(x, 44, 10, x + 2, 46, 14, "metal.light")
    g.box(1, 40, 8, 7, 46, 16, "stone.shade")
    g.paint(g.is_("stone.shade") & (g.Y > 40), "rock")
    g.box(9, 48, 10, 11, 52, 14, "metal"); g.set(10, 52, 12, "glow")
    # rope, hook and the hanging crystal block
    g.box(33, 22, 11, 34, 44, 12, "bark")
    g.box(32, 20, 10, 36, 22, 14, "gold")
    lt, md, sh = ramp(blk)
    g.chamfer_box(28, 8, 8, 40, 20, 16, md, corner=2)
    g.paint(g.solid & (g.X >= 28) & (g.Y >= 8) & (g.Y < 20) & (g.Z == 8), lt)
    g.box(27, 14, 9, 41, 15, 15, "bark")
    shard(g, 34, 12, 20, 4, 5, role=blk, q=1, lit=False)
    # ground clutter
    shard(g, 24, 4, 0, 4, 8, lean=(1, -1), role="leaf", q=1)
    shard(g, 28, 20, 0, 3, 6, lean=(1, 1), role="leaf_alt", q=1)
    g.box(21, 0, 17, 26, 4, 22, "wood"); g.planks(g.is_("wood") & (g.X >= 21), ("wood", "wood.shade"), width=1, axis="y")
    g.grass_cap("grass", depth=1, drip=0, under=("stone", "rock"))
