"""H_BoardMount_A: a reserved leaderboard mount for the plaza (pass 9): a 14 x 3 stud stone plinth, two stone pillars with
gold caps and a blue Kaizen header beam, open between the pillars (12 x 10 studs) where the leaderboard builder hangs
its board. The mount spot is an invisible part tagged LeaderboardMount (hub.json functional.markers). Collision: a
plinth box in hub.py. Anchor = plinth bottom centre; the board faces -Z."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_BoardMount",
    "category": "prop",
    "tags": ["hub", "board"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 0.5,
    "size": (32, 30, 6),
    "budget": 500,
    "variants": {"A": {}},
    "sockets": {"boardFront": {"face": "Front", "sizeStuds": [12, 10], "centreStuds": [0, 7.5, 0],
                               "note": "the open frame between the pillars, plinth top 1 to header 14"}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    g.chamfer_box(0, 0, 0, W, 2, D, "stone", corner=1)
    g.paint(region(g, 0, 1, 0, W, 2, D), "stone.light")
    for x0 in (0, W - 4):
        g.box(x0, 2, 1, x0 + 4, 26, 5, "stone")
        ashlar(g, region(g, x0, 2, 1, x0 + 4, 26, 5))
        g.box(x0, 26, 0, x0 + 4, 28, 6, "cloth2")
    g.box(2, 26, 1, W - 2, 29, 5, "accent2")                # header beam
    g.paint(region(g, 2, 26, 1, W - 2, 27, 5), "cloth2")
    g.box(W // 2 - 1, 29, 2, W // 2 + 1, 30, 4, "accent")    # pink keystone
    moss(g, g.is_any("stone", "stone.light") & (g.Y < 3), role="grass", chance=0.25, seed=2)
