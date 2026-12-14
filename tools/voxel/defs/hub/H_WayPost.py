"""H_WayPost_A: hub signpost (pass 9), 12 x 11 studs: a 1-stud timber post on a stone foot with a blue Kaizen cap and two
arrow boards: A has the upper one pointing +X and the lower one -X, B has both pointing +X. The boards are cream with a wood border; their words are
drawn at play time (src/Client/World/HubSigns.luau) on both faces at the sockets below, so one post reads from either
side. Place with yaw so the upper arrow points at the first destination. No collision piece: hub.py adds a post box.
Anchor = post foot centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_WayPost",
    "category": "prop",
    "tags": ["hub", "sign", "decor"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 0.5,
    "size": (26, 23, 4),
    "budget": 400,
    # A: upper board points +X, lower -X (two destinations either way); B: both point +X (two destinations the same way)
    "variants": {"A": {"lower": -1}, "B": {"lower": 1}},
    # board faces in studs from the pivot (bottom centre); x is the board centre, both faces (Front -Z, Back +Z)
    "sockets": {"boardUpper": {"sizeStuds": [5.5, 1.5], "centreStuds": [2.75, 8.75, 0], "depthStuds": 1.0,
                               "note": "points +X"},
                "boardLower": {"sizeStuds": [5.5, 1.5], "centreStuds": [-2.75, 6.25, 0], "depthStuds": 1.0,
                               "note": "A: points -X; B: centre x +2.75, points +X"}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    cx = W // 2                       # post occupies x cx-1 .. cx+1
    g.box(cx - 3, 0, 0, cx + 3, 1, 4, "stone")                     # stone foot
    g.paint(region(g, cx - 3, 0, 0, cx + 3, 1, 4) & (H(g, g.X, g.Y, g.Z, 3) > 0.6), "stone.light")
    g.box(cx - 1, 1, 1, cx + 1, 21, 3, "wood")
    g.paint(region(g, cx - 1, 1, 1, cx + 1, 21, 3) & (H(g, g.X, g.Y, g.Z, 5) > 0.7), "wood.shade")
    g.box(cx - 2, 21, 0, cx + 2, 22, 4, "accent2")                 # blue cap
    g.box(cx - 1, 22, 1, cx + 1, 23, 3, "cloth2")                  # gold knob

    def board(y0, sign):
        # 11 voxels long from the post, 3 tall, 2 deep (1 stud): a border of wood round a cream face, arrow tip of 2
        x_in, x_out = (cx, cx + 11) if sign > 0 else (cx - 11, cx)
        g.box(x_in, y0, 1, x_out, y0 + 3, 3, "wood.dark")
        g.box(x_in + 1 if sign < 0 else x_in, y0, 1, x_out - 1 if sign > 0 else x_out, y0 + 3, 3, "trim")
        # arrow tip: one more voxel column at the middle row
        tip = cx + 11 if sign > 0 else cx - 12
        g.box(tip, y0 + 1, 1, tip + 1, y0 + 2, 3, "wood.dark")
        g.paint(region(g, x_in, y0, 1, x_out, y0 + 1, 3) | region(g, x_in, y0 + 2, 1, x_out, y0 + 3, 3), "trim")
        edge = (region(g, x_in, y0, 1, x_out, y0 + 3, 3)) & ((g.Y == y0) | (g.Y == y0 + 2))
        g.paint(edge & ((g.Z == 1) | (g.Z == 2)) & ((g.X == x_in) | (g.X == x_out - 1)), "wood.dark")
    board(16, +1)
    board(11, ctx.params["lower"])
