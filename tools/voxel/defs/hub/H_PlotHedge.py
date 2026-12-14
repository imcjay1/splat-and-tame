"""H_PlotHedge (pass 9b): the low clipped hedge that rings each plot (a garden room), 2.5 studs tall and 1.5 deep, in
two lengths: _24_A (24 studs) and _12 (see H_PlotHedge12.py). A flat-topped leafy box with a lighter clipped top and
a few blossoms, kept to a handful of colour merges so 64 of them stay cheap. Collision: a box in hub.py. Anchor = bottom
centre, long axis X."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_PlotHedge_24",
    "category": "prop",
    "tags": ["hub", "hedge", "plot"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 0.5,
    "size": (48, 5, 3),
    "budget": 120,
    "variants": {"A": {}},
}


def hedge(g):
    W, Hh, D = g.shape
    g.box(0, 0, 0, W, Hh, D, "leaf")
    g.paint(region(g, 0, Hh - 1, 0, W, Hh, D), "leaf.light")
    for x in range(5, W - 3, 11):
        g.set(x, Hh - 1, 1, "flower_a")
        g.set(x + 4, Hh - 2, 0, "flower_b")


def build(g, ctx):
    hedge(g)
