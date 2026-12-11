"""Lightning-rod tower: a four-legged braced scaffold that narrows as it climbs, a railed platform with a lamp and a rod on top.
About 16 x 36 studs. Variants A iron lattice, B timber lattice with yellow flags. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_RodTower", "category": "building", "tags": ["storm", "landmark", "solid", "building"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (32, 76, 32), "budget": 4000,
    "variants": {"A": {"leg": "metal", "brace": "metal.light", "flag": False}, "B": {"leg": "wood", "brace": "bark", "flag": True}},
}


def build(g, ctx):
    p = ctx.params
    plinth(g, 16, 16, 11, 11, 3, "rock", seed=1)
    H0, H1 = 3, 52
    for (sx, sz) in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
        for y in range(H0, H1):
            t = (y - H0) / (H1 - H0)
            off = int(round(12 - 7 * t))
            x, z = 16 + sx * off, 16 + sz * off
            g.box(x - 1, y, z - 1, x + 2, y + 1, z + 2, p["leg"] if (y // 4) % 2 else p["leg"] + ".light" if p["leg"] != "wood" else "wood")
    for y in range(8, H1 - 2, 11):
        t = (y - H0) / (H1 - H0)
        off = int(round(12 - 7 * t))
        for a in (-off, off):
            g.box(16 + a - 1, y, 16 - off, 16 + a + 2, y + 2, 16 + off + 1, p["brace"])
            g.box(16 - off, y, 16 + a - 1, 16 + off + 1, y + 2, 16 + a + 2, p["brace"])
    # platform, rails, lamp
    g.chamfer_box(7, H1, 7, 25, H1 + 2, 25, "stone", corner=2)
    for (a, b, c, d) in ((7, 7, 25, 8), (7, 24, 25, 25), (7, 7, 8, 25), (24, 7, 25, 25)):
        g.box(a, H1 + 2, b, c, H1 + 5, d, "metal")
    g.box(7, H1 + 5, 7, 25, H1 + 6, 25, "metal.light")
    pole(g, 16, 16, H1 + 2, H1 + 22, w=2, rings=(H1 + 8, H1 + 14), ring_role="gold")
    g.box(15, H1 + 22, 15, 17, H1 + 24, 17, "gold")
    g.box(15, H1 + 24, 15, 17, H1 + 25, 17, "glow")
    g.box(9, H1 + 2, 9, 12, H1 + 5, 12, "wood"); g.box(9, H1 + 5, 9, 12, H1 + 6, 12, "glow")
    if p["flag"]:
        for (x, z) in ((7, 7), (24, 24)):
            g.box(x, H1 + 6, z, x + 1, H1 + 14, z + 1, "bark")
            g.box(x + 1, H1 + 10, z, x + 6, H1 + 14, z + 1, "accent")
    slate_skin(g, drip=1)
