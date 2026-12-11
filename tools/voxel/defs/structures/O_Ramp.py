"""O_Ramp_A / B: walk-up ramps, 6 studs wide. A: rise 2 studs over 8 studs (stone, side kerbs). B: rise 4 studs over
16 studs (timber deck on stringers). 0.5 stud steps, so the Humanoid walks up without jumping. Climb towards +X (bottom at
-X). Anchor = bottom centre; walkable surface is the stepped top."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_Ramp",
    "category": "prop",
    "tags": ["ramp", "walkable", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": lambda p, tile: (16, 6, 12) if p["variant"] == "A" else (32, 10, 12),
    "budget": 900,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    B = ctx.params["variant"] == "B"
    rise = Hh - 2
    for x in range(W):
        top = 1 + (x * rise) // W + 1
        if B:
            g.box(x, top - 1, 0, x + 1, top, D, "wood")
            if x % 4 == 0:
                for z in (0, D - 2):
                    g.box(x, 0, z, x + 2, top - 1, z + 2, "bark")
        else:
            g.box(x, 0, 1, x + 1, top, D - 1, "path")
            g.box(x, 0, 0, x + 1, top + 1, 1, "stone.light")
            g.box(x, 0, D - 1, x + 1, top + 1, D, "stone.light")
    if B:
        m = g.is_("wood")
        g.paint(m & ((g.X // 4 + g.Z // 6) % 2 == 0), "wood.light")
        g.paint(m & (g.X % 4 == 0), "wood.shade")
        # plank end studs
        for x in range(2, W, 8):
            g.set(x, 1 + (x * rise) // W + 1 - 1, 2, "metal")
            g.set(x, 1 + (x * rise) // W + 1 - 1, D - 3, "metal")
    else:
        p = g.is_("path")
        g.paint(p & ((g.X // 4 + g.Z // 4) % 2 == 0), "path.light")
        g.paint(p & (H(g, g.X, g.Y, g.Z, 3) > 0.9), "path.shade")
        g.paint(g.is_("stone.light") & (H(g, g.X, g.Y, g.Z, 4) > 0.6), "stone")
        g.paint(g.is_("stone.light") & (g.X % 5 == 0), "stone.shade")
        moss(g, g.is_any("stone", "stone.light", "stone.shade") & (g.Y < 2), role="grass", chance=0.25, seed=5)
