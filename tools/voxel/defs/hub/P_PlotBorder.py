"""P_PlotBorder_A (straight, 16 studs) / _B (corner post): low stone kerb that outlines a plot on the plaza: 3 studs wide,
2.5 studs high, with a lit coping, grass fringe and a gold stud every 4 studs. The corner post is a 3 x 3 stud block with a
small lantern (Neon core). Straight runs along X (rotate 90 for Z); butt a corner against each end. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "P_PlotBorder",
    "category": "fence",
    "tags": ["plot", "border", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": lambda p, tile: (32, 6, 6) if p["variant"] == "A" else (6, 14, 6),
    "budget": 300,
    "variants": {"A": {}, "B": {"meta": {"voxel": 0.25, "tier": "F"}}},
}


def build(g, ctx):
    if ctx.params["variant"] == "A":
        W = g.W
        g.box(0, 0, 0, W, 4, 6, "stone")
        g.chamfer_box(0, 4, 1, W, 5, 5, "stone.light", corner=0)
        g.box(0, 5, 2, W, 6, 4, "stone.light")
        ashlar(g, g.is_("stone"), course=2, lens=(6, 8, 5), seed=12, joint_chance=0.5)
        g.paint(g.is_("stone.light") | (g.Y == 4), "stone.light")
        g.paint(g.is_("stone") & (g.Y < 1), "stone.shade")
        for x in range(4, W, 8):
            g.set(x, 5, 3, "gold")
        # grass fringe on the front/back lower edge
        for z in (0, 5):
            r = H(g, g.X[:, 0, z], g.Z[:, 0, z], 0, 55)
            for x in range(W):
                if r[x] < 0.45:
                    g.set(x, 0, z, "grass.shade")
                    if r[x] < 0.2:
                        g.set(x, 1, z, "grass")
    else:
        g.chamfer_box(0, 0, 0, 6, 8, 6, "stone", corner=1)
        g.chamfer_box(0, 8, 0, 6, 9, 6, "stone.light", corner=1)
        g.box(1, 9, 1, 5, 10, 5, "stone")
        ashlar(g, g.is_("stone"), course=2, lens=(3, 4), seed=13, joint_chance=0.5)
        lantern(g, 2, 10, 2, size=2)
        g.paint(g.is_("stone") & (g.Y < 1), "stone.shade")
        g.paint(region(g, 0, 3, 0, 6, 4, 6) & g.is_any("stone", "stone.light", "stone.shade"), "stone.light")


META["size"] = double(META["size"])
build = build_half(build)
