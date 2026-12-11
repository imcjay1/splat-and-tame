"""O_PaintChest_A (closed) / _B (open, glowing paint inside): hidden chest, F tier (0.25 stud voxels), about 4 x 3 x
3.5 studs. Domed (stepped) lid, iron corner straps and bands, a gold lock plate, plank body with a darker base course.
The open variant has the lid hinged back and a mound of paint (accent + glow flecks, glow kept to a few voxels).
Walk-through decor with a solid-ish collider added by the loader; front faces -Z."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_PaintChest",
    "category": "prop",
    "tags": ["chest", "interactable", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (18, 18, 14),
    "voxel": 0.25,
    "budget": 500,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    openv = ctx.params["variant"] == "B"
    # body
    g.chamfer_box(0, 0, 0, W, 8, D, "wood", corner=1)
    body = g.is_("wood")
    boards_y(g, body, width=2, seed=8, grain=0.1)
    g.paint(body & (g.Y < 1), "wood.shade")
    g.paint(body & (g.Y == 7), "bark")
    if not openv:
        # domed lid: stepped barrel vault along X
        for i, (y, inset) in enumerate(((8, 0), (9, 0), (10, 1), (11, 2), (12, 4), (13, 6))):
            g.box(inset, y, 0 + (1 if i > 3 else 0), W - inset, y + 1, D - (1 if i > 3 else 0), "wood")
        lid = g.is_("wood") & (g.Y >= 8)
        boards_x(g, lid, width=2, seed=9, grain=0.0)
    else:
        g.box(1, 8, 1, W - 1, 9, D - 1, "wood.shade")                              # inner rim
        g.box(2, 8, 2, W - 2, 9, D - 2, None)
        # paint mound
        for y, ins in ((8, 3), (9, 5), (10, 7)):
            g.box(ins, y, ins - 1, W - ins, y + 1, D - ins + 1, "accent")
        r = H(g, g.X, g.Z, g.Y, 67)
        g.paint(g.is_("accent") & (r < 0.25), "accent.light")
        g.paint(g.is_("accent") & (r > 0.9), "glow")
        # lid propped open behind (+Z): a slab leaning back
        for i in range(6):
            g.box(0, 9 + i, D - 1 - 0, W, 10 + i, D, "wood") if False else None
        g.box(0, 8, D - 2, W, 17, D, "wood")
        boards_y(g, region(g, 0, 8, D - 2, W, 17, D) & g.is_("wood"), width=2, seed=10)
        g.paint(region(g, 0, 15, D - 2, W, 17, D), "bark")
    # iron straps: two vertical bands + corner caps
    for x in (3, W - 5):
        g.paint(region(g, x, 0, 0, x + 2, 8, D) & g.is_any("wood", "wood.light", "wood.shade", "bark"), "metal")
        if not openv:
            g.paint(region(g, x, 8, 0, x + 2, 14, D) & g.is_any("wood", "wood.light", "wood.shade", "bark"), "metal")
    g.paint(region(g, 0, 0, 0, 2, 2, D) | region(g, W - 2, 0, 0, W, 2, D), "metal")
    g.paint(region(g, 0, 7, 0, W, 8, D) & g.is_("bark"), "metal.shade")
    # lock plate on the front
    g.box(W // 2 - 2, 4 if not openv else 3, 0, W // 2 + 2, 9 if not openv else 8, 1, "gold")
    g.paint(region(g, W // 2 - 1, 5 if not openv else 4, 0, W // 2 + 1, 7 if not openv else 6, 1), "gold.shade")
