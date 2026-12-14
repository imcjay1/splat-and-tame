"""H_PlotHedge_12_A (pass 9b): the 12-stud length of H_PlotHedge (see H_PlotHedge.py)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from H_PlotHedge import hedge  # noqa: E402

META = {
    "name": "H_PlotHedge_12",
    "category": "prop",
    "tags": ["hub", "hedge", "plot"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 0.5,
    "size": (24, 5, 3),
    "budget": 80,
    "variants": {"A": {}},
}


def build(g, ctx):
    hedge(g)
