"""E_PodEyes: the one pair of eyes every pod shares: navy with a white spark, like all our animals. Dark behind, so
they read in the crack of any shell."""
from _eggkit import *

META = {"tier": "F", "size": (12, 6, 4), "category": "eggs", "palettes": ["pods"], "collision": "none",
        "tags": ["egg", "floating", "exempt-span"], "budget": 200, "texture": "shared"}


def build(g, ctx):
    for x0 in (1, 7):
        g.box(x0, 0, 1, x0 + 4, 5, 3, "snow.light")
        g.box(x0 + 1, 0, 0, x0 + 4, 4, 1, "ink")
        g.box(x0, 0, 0, x0 + 1, 5, 1, "snow.light")
        g.box(x0, 4, 0, x0 + 4, 5, 1, "snow.light")
        g.box(x0 + 1, 3, 0, x0 + 2, 4, 1, "snow.light")
