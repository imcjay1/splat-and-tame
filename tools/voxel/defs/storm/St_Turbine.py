"""Wind turbine set-piece: a banded white tower on a slate plinth with a door and lit window, a nacelle and a three-blade
rotor with yellow tips. About 22 x 42 x 14 studs. The rotor faces front (-Z). Variants A yellow tips, B teal tips with a
glow hub. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_Turbine", "category": "building", "tags": ["building", "landmark", "solid", "storm"], "island": "storm",
    "islands": ["storm"], "size": (64, 100, 36), "budget": 6000,
    "variants": {"A": {"tip": "accent", "hub": "gold"}, "B": {"tip": "leaf_alt", "hub": "glow"}},
}


def build(g, ctx):
    W, H, D = g.shape
    p = ctx.params
    cx, cz = 32, 20
    plinth(g, cx, cz, 13, 12, 4, "rock", seed=1, th=2)
    g.chamfer_box(cx - 9, 4, cz - 9, cx + 9, 8, cz + 9, "stone", corner=3)
    for y in range(8, 58):
        t = (y - 8) / 50
        hw = int(round(8 - 3.2 * t))
        band = (y // 8) % 2
        r = "trim" if band else "snow"
        if y >= 48:
            r = "accent" if p["tip"] == "accent" else "leaf"
        g.chamfer_box(cx - hw, y, cz - hw, cx + hw, y + 1, cz + hw, r, corner=max(1, hw // 2))
    g.box(cx - 2, 8, cz - 8, cx + 2, 17, cz - 7, "roof.shade")
    g.box(cx - 1, 10, cz - 9, cx + 1, 11, cz - 8, "gold")
    g.box(cx - 1, 26, cz - 7, cx + 1, 31, cz - 6, "glow")
    # nacelle and hub, rotor
    g.chamfer_box(cx - 5, 58, cz - 6, cx + 5, 66, cz + 9, "trim", corner=2)
    g.chamfer_box(cx - 4, 66, cz - 5, cx + 4, 67, cz + 8, "snow", corner=1)
    g.chamfer_box(cx - 4, 58, cz - 11, cx + 4, 66, cz - 6, p["hub"] if p["hub"] != "glow" else "gold", corner=2)
    g.box(cx - 2, 60, cz - 12, cx + 2, 64, cz - 11, p["hub"])
    hubx, huby = cx, 62
    for k in range(3):
        blade(g, hubx, huby, cz - 10, 1.5708 + k * 2.0944, 32, 8, 3, "snow", p["tip"])
    g.paint(g.solid & (g.Y < 4) & g.is_("rock"), "rock.shade")
    g.grass_cap("grass", depth=1, drip=1, under=("rock",))
