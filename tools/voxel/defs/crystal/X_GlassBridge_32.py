"""X_GlassBridge_32_A: Crystal stage bridge (pass 4, 13 Dec 2026): 32 studs long, 15 wide with 12 studs walkable, a
flush frosted-ice slab deck, glass balustrade panels under an ice top rail, crystal shard finials on the posts, a
crystal keel and icicles underneath (no arch: the path runs below it). Runs along X; deck top 5 studs above the
anchor (ground_y), so place it at y = deck - 5. Collision: the layout's flat deck slab (META collision "layout")."""
import os
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, _HERE)
sys.path.insert(0, os.path.join(os.path.dirname(_HERE), "structures"))
from _crystal_helpers import *  # noqa: E402,F403
import _bridgekit as K  # noqa: E402

DT, THICK, PW, PH = 10, 2, 3, 7
STYLE = {
    "planks": ["ice", "ice.light", "ice", "stone.light", "ice.light"], "seam": "ice.shade", "grain": "snow", "board": 4,
    "kerb": "stone", "kerb_light": "snow", "beam": "leaf.shade", "beam_h": 2, "pier": "stone",
    "post": ["leaf"], "cap": "leaf.light", "finial": "trim",
    "rope": ("leaf", "leaf.light"), "rail": "leaf", "rail_light": "leaf.light", "panel": "glass",
    "panel_frame": "leaf.shade", "panel_light": "glass.light",
}
META = {
    "name": "X_GlassBridge_32", "category": "prop", "tags": ["crystal", "bridge", "deck"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d",
                "crystal_db", "crystal_e", "crystal_eb"],
    "voxel": 0.5, "size": (64, 24, 30), "ground_y": DT, "collision": "layout", "budget": 1800, "variants": {"A": {}},
    "sockets": {"deckTopStuds": 5, "lengthStuds": 32, "widthStuds": 15, "walkStuds": 12},
}


def build(g, ctx):
    posts = [(0, 3), (20, 23), (41, 44), (61, 64)]
    K.span(g, STYLE, DT=DT, thick=THICK, PW=PW, PH=PH, posts=posts, rail="panel",
           beam_bands=[(PW, PW + 2), (13, 17), (30 - PW - 2, 30 - PW)], piers=None, seed=9)
    # crystal keel under the middle and icicles off the stringers
    for x in range(4, 60):
        d = int(round(3 * K.parab(x + 0.5, 4, 60)))
        g.box(x, DT - THICK - 2 - d, 13, x + 1, DT - THICK - 2, 17, "leaf" if x % 9 else "leaf.light")
    for x in range(5, 60, 7):
        icicle(g, x, PW + 1 if x % 2 else 30 - PW - 2, DT - THICK - 3, 1, 3 + int(K.h01(x, 3) * 3), role="ice")
    # shard finials on the posts
    for x0, x1 in posts:
        for z in (1, 30 - 2):
            shard(g, (x0 + x1) // 2, z, DT + PH + 1, 2, 4, role="leaf", tip="trim", lit=False)
