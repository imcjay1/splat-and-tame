"""Storm outpost hut: a squat slate-block hut with a dark metal pitched roof, a lightning rod, a lean-to porch and a lit window
(no Neon). Same 12 x 14 x 12 stud footprint and -Z door as O_OutpostHut. Variants A to C change trim and roof tone."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_OutpostHutStorm", "category": "building", "tags": ["building", "storm", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (24, 28, 24), "budget": 3500, "sockets": {"door": {"faceStuds": "-Z", "widthStuds": 3, "heightStuds": 4.5}, "standsInFront": True},
    "variants": {"A": {"r": "metal", "t": "accent"}, "B": {"r": "cloth", "t": "accent2"}, "C": {"r": "scorch", "t": "trim"}},
}


def build(g, ctx):
    p = ctx.params
    g.chamfer_box(0, 0, 2, 24, 3, 24, "rock", corner=1)
    g.chamfer_box(1, 3, 3, 23, 18, 23, "rock.light", corner=1)
    g.bricks(1, 3, 3, 23, 18, 23, "rock.light", "stone") if hasattr(g, "bricks") and False else None
    g.paint(g.is_("rock.light") & (g.Y % 4 == 0), "rock")
    g.paint(g.is_("rock.light") & (g.Y % 4 == 2) & ((g.X + g.Z) % 6 < 3), "stone.shade")
    g.box(9, 3, 2, 15, 12, 5, None)                                   # door recess
    g.box(9, 3, 3, 15, 12, 4, "wood.shade")
    g.box(8, 3, 3, 9, 13, 4, p["t"]); g.box(15, 3, 3, 16, 13, 4, p["t"]); g.box(8, 12, 3, 16, 13, 4, p["t"])
    g.box(3, 8, 2, 7, 13, 4, "window"); g.box(17, 8, 2, 21, 13, 4, "window")
    for k in range(10):                                                # pitched roof along X
        y = 18 + k
        z0, z1 = 1 + k, 25 - k
        if z1 - z0 < 2: break
        g.box(0, y, z0, 24, y + 1, z1, p["r"] if k % 2 == 0 else p["r"] + ".shade")
    g.box(0, 18, 1, 24, 19, 2, p["t"]) if False else None
    g.box(11, 27, 12, 13, 28, 14, "metal.light")
    pole(g, 12, 13, 22, 27, w=1, role="metal", rings=(), ring_role="metal.light")
    g.box(2, 3, 0, 8, 5, 3, "stone"); g.box(2, 5, 0, 8, 6, 3, "stone.light")      # step
    g.box(16, 3, 0, 22, 5, 3, "wood.shade"); g.box(16, 5, 0, 22, 6, 3, "wood")    # crate
