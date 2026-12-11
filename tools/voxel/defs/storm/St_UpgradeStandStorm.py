"""Storm upgrade stand shell: a slate plinth carrying a dark metal sign board with a rod and a yellow trim, no Neon. Same footprint
and socket convention as O_UpgradeStand: 6 x 6 stud plinth 3 studs high, plate flush on the +Z face. Variants A to C change the trim."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_UpgradeStandStorm", "category": "prop", "tags": ["stand", "interactable", "solid", "storm"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (16, 24, 12), "budget": 1100, "sockets": {"plateBack": {"face": "Back", "sizeStuds": [7, 4], "centreStuds": [0, 7, 3.0], "note": "plate flush with the +Z bounding face; SurfaceGui Face = Back"}, "standOn": "the 6 x 6 stud plinth, centred; the plinth top is 3 studs up"},
    "variants": {"A": {"t": "accent"}, "B": {"t": "accent2"}, "C": {"t": "trim"}},
}


def build(g, ctx):
    t = ctx.params["t"]
    g.chamfer_box(2, 0, 0, 14, 6, 12, "rock", corner=2)
    g.chamfer_box(3, 6, 1, 13, 8, 11, "stone", corner=1)
    g.paint(g.exposed_top() & g.is_("stone"), "stone.light")
    g.box(2, 8, 9, 14, 24, 12, "metal.shade")                        # back panel
    g.box(1, 9, 10, 15, 19, 12, "metal")
    g.box(2, 10, 11, 14, 18, 12, "metal.shade")                      # plate area (flush on +Z)
    g.box(1, 19, 10, 15, 20, 12, t)
    g.box(1, 9, 10, 15, 10, 12, t)
    g.box(1, 9, 10, 2, 19, 12, t); g.box(14, 9, 10, 15, 19, 12, t)
    pole(g, 8, 10, 20, 24, w=2, role="metal", rings=(), ring_role="metal.light")
    g.box(7, 24 - 1, 9, 9, 24, 11, "metal.light")
    for x in (3, 12):
        g.box(x, 8, 9, x + 1, 11, 10, "rock.light")
