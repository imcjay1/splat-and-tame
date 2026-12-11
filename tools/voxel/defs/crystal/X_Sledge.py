"""Sledge: a plank seat on two curled metal runners with a pull rope, the sledge tracks of Snowdrift Steps.
About 10 x 5 x 14 studs. Variants A plain, B loaded with a crystal, C with a snow pile. Front is -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_Sledge", "category": "prop", "tags": ["decor", "crystal"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (20, 14, 28), "budget": 900,
    "variants": {"A": {"load": None}, "B": {"load": "crystal"}, "C": {"load": "snow"}},
}


def build(g, ctx):
    ld = ctx.params["load"]
    for x in (3, 15):
        g.box(x, 0, 3, x + 2, 1, 26, "metal")
        g.box(x, 1, 1, x + 2, 2, 3, "metal"); g.box(x, 2, 0, x + 2, 3, 1, "metal")
        g.box(x, 3, 0, x + 2, 5, 1, "metal.light")
        for z in (6, 14, 22):
            g.box(x, 1, z, x + 2, 4, z + 2, "bark")
    g.box(5, 4, 4, 15, 6, 26, "wood")
    g.planks(g.is_("wood"), ("wood", "wood.light", "wood.shade"), width=2, axis="z" if False else "y")
    g.paint(g.is_("wood") & (g.Y == 5) & ((g.Z // 2) % 2 == 0), "wood.light")
    g.box(5, 6, 24, 15, 9, 26, "bark")
    g.box(4, 8, 23, 6, 12, 27, "bark"); g.box(14, 8, 23, 16, 12, 27, "bark")
    g.box(9, 3, 1, 11, 4, 5, "cloth")
    g.box(8, 3, 0, 12, 4, 1, "cloth")
    if ld == "crystal":
        shard(g, 10, 14, 6, 5, 12, lean=(1, 0), role="leaf_alt", q=1)
        shard(g, 6, 18, 6, 3, 7, lean=(-1, 1), role="leaf", q=1)
        g.box(5, 6, 8, 15, 7, 22, "bark")
    if ld == "snow":
        g.chamfer_box(5, 6, 8, 15, 10, 22, "grass", corner=3)
        g.paint(g.exposed_top() & g.is_("grass"), "grass.light")
