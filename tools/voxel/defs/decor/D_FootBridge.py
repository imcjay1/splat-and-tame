"""Footbridges over streams (rebuilt in pass 4, world/bridges4, 13 Dec 2026): 16 studs long along X, 14 wide with 12
studs walkable between the rails, a flush deck 2 studs above the anchor (ground_y), so place it at y = walk - 2 and the
deck meets both banks with no lip. A plank deck with rope rails on bark posts and a shallow arch, B stone slab with
low parapet walls and a stone arch, C plank deck with a lantern on each corner post. Art only (META collision
"layout"): the layout lays one flat deck slab; see structures/_bridgekit.py for the walk rules. (Before pass 4: 4 wide,
an arched deck 1.5 to 2.5 studs up and bank blocks at each end, which the walk dipped under.)"""
import os
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, _HERE)
sys.path.insert(0, os.path.join(os.path.dirname(_HERE), "structures"))
from _helpers_decor import *  # noqa: E402,F403
import _bridgekit as K  # noqa: E402

DT, THICK, PW, PH = 4, 2, 2, 7
WOOD = {
    "planks": ["wood", "wood", "wood.light", "wood.shade", "wood"], "seam": "wood.shade", "grain": "wood.light",
    "board": 3, "kerb": "bark", "kerb_light": "bark.light", "beam": "bark", "beam_h": 2, "rib": "bark", "rib_t": 2,
    "strut": "bark", "strut_every": 8, "pier": "stone", "post": ["bark"], "cap": "bark.light",
    "rope": ("trim", "path.shade"), "sag": 1.2, "hanger_every": 6, "lamp_cap": "metal",
}
STONE = dict(WOOD, planks=["stone", "stone.light", "stone", "stone.shade"], seam="stone.shade", grain="stone.light",
             board=4, kerb="stone", kerb_light="stone.light", beam="stone.shade", rib="stone", strut="stone",
             post=["stone"], cap="stone.light", rail="stone", rail_light="stone.light", baluster="stone.shade",
             baluster_every=5)
META = {"name": "D_FootBridge", "category": "prop", "tags": ["decor", "bridge", "deck"], "island": "any",
        "islands": ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"], "voxel": 0.5, "size": (32, 16, 28),
        "ground_y": DT, "collision": "layout", "budget": 1200,
        "variants": {"A": {}, "B": {}, "C": {}},
        "sockets": {"deckTopStuds": 2, "lengthStuds": 16, "widthStuds": 14, "walkStuds": 12}}


def build(g, ctx):
    v = variant(ctx)
    posts = [(0, 2), (15, 17), (30, 32)]
    if v == "B":
        K.span(g, STONE, DT=DT, thick=THICK, PW=PW, PH=5, posts=posts, rail="beam", arch_spring=0, arch_soffit=1,
               piers=None, seed=2)
        g.speckle(g.is_any("stone", "stone.light") & (g.Y >= DT), "leaf", 0.08, seed=4)
    else:
        K.span(g, WOOD, DT=DT, thick=THICK, PW=PW, PH=PH, posts=posts, rail="rope", arch_spring=0, arch_soffit=1,
               piers=None, lamps=(0, 2) if v == "C" else (), seed=1 if v == "A" else 3)
