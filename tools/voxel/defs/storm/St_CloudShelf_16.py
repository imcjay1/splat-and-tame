"""Cloud shelf: a 16-stud walkable cloud platform, flat on top, scalloped round the rim and hanging in puffs underneath.
Surface at 4.5 studs. Variants A fair-weather white, B dark thundercloud, C grey mist with teal wisps. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_CloudShelf_16", "category": "tile", "tags": ["ground", "walkable", "storm", "cloud"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (32, 18, 32), "ground_y": 9, "budget": 2500,
    "variants": {"A": {"tone": "light"}, "B": {"tone": "dark"}, "C": {"tone": "mist"}},
}


def build(g, ctx):
    tone = ctx.params["tone"]
    top, mid, bot = TONES[tone]
    rng = ctx.rng
    g.chamfer_box(3, 5, 3, 29, 9, 29, mid, corner=6)
    for i in range(10):
        a = 6.2832 * i / 10 + rng.uniform(-0.15, 0.15)
        r = 12.5 + rng.uniform(-0.8, 0.6)
        puff(g, 16 + np.cos(a) * r, 6, 16 + np.sin(a) * r, 5, 3, 5, tone, ry_down=2, flat_top=True)
    for (x, z, rx, rz, d) in ((10, 11, 7, 6, 5), (21, 13, 6, 7, 6), (14, 21, 7, 5, 5), (22, 22, 5, 5, 4)):
        puff(g, x, 6, z, rx, 1, rz, tone, ry_down=d)
    g.box(0, 9, 0, 32, 18, 32, None)
    g.paint(g.solid & (g.Y == 8), top)
    g.patches(g.solid & (g.Y == 8), mid, scale=4, threshold=0.6)
    g.speckle(g.solid & (g.Y == 8), "snow" if tone == "light" else "trim", 0.1, seed=2)
    if tone == "mist":
        glow_dots(g, g.solid & (g.Y == 5), 2, seed=1)
        for (x, z) in ((6, 16), (25, 20), (16, 5)):
            g.box(x, 8, z, x + 1, 11, z + 1, "leaf.light"); g.box(x, 11, z, x + 1, 12, z + 1, "leaf_alt")
    if tone == "dark":
        g.speckle(g.solid & (g.Y == 8), "stone.light", 0.1, seed=4)
