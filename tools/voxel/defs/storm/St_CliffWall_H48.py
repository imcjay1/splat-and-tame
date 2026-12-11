"""Storm cliff wall, 16 studs long, 6 deep, 48 high: dark slate face in broad strata with recessed cracks and ledges, a plinth foot and a light slate cap with a small overhang. Face is -Z (the lower level), the upper land is behind (+Z). Both ends carry the same profile, so runs join without a seam. Rotate in 90 degree steps. No Neon."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

# exempt-span: hero set-piece, S-tier detail needed at eye level
META = {
    "name": "St_CliffWall_H48", "category": "cliff", "tags": ["exempt-span", "terrain", "cliff", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (32, 96, 12), "budget": 2200, "ground_y": 96, "closed": ["+x", "-x", "+z"], "preview_tile": (3, 1),
    "variants": {"A": {"s": 1}, "B": {"s": 2}, "C": {"s": 3}},
}


def build(g, ctx):
    H2 = 96
    rng = np.random.default_rng(ctx.params["s"] * 31)
    g.box(0, 0, 2, 32, H2, 12, "rock")
    g.box(0, 0, 0, 32, 5, 12, "rock.shade")                                     # plinth foot
    g.box(0, 5, 1, 32, 7, 12, "rock")
    for y in range(12, H2 - 8, 14):                                              # strata ledges, same at both ends
        g.box(0, y, 1, 32, y + 2, 12, "rock.light" if (y // 14) % 2 else "rock")
    for x0 in range(4, 28, 5):                                                   # recessed cracks, clear of the ends
        if rng.random() < 0.7:
            y0 = int(rng.integers(8, max(9, H2 - 14))); ln = int(rng.integers(6, 16))
            g.box(x0, y0, 2, x0 + 1, min(H2 - 8, y0 + ln), 3, "scorch")
    for x0 in range(4, 28, 7):                                                   # shallow bulges
        if rng.random() < 0.6:
            y0 = int(rng.integers(8, max(9, H2 - 16)))
            g.box(x0, y0, 1, x0 + 4, y0 + 6, 2, "rock.light")
    g.box(0, H2 - 7, 1, 32, H2 - 3, 12, "rock.light")
    g.box(0, H2 - 3, 0, 32, H2, 12, "stone.light")                               # light cap with lip
    g.paint(g.exposed_top(), "stone")
    g.paint(g.exposed_top() & (g.Z < 3), "stone.light")
    g.speckle(g.exposed_top() & (g.Z >= 3), "stone.light", 0.06, seed=2)
