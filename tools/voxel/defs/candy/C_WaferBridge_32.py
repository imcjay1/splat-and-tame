"""C_WaferBridge_32_A: Candy stage bridge (pass 4, 13 Dec 2026): 32 studs long, 15 wide with 12 studs walkable, a
flush wafer-slab deck (every top at the deck height), candy-cane posts with gumdrop caps, twisted licorice rope rails,
a chocolate kerb with sprinkles, chocolate stringers and an icing arch underneath. Runs along X; deck top 5 studs above
the anchor (ground_y), so place it at y = deck - 5. Collision: the layout's flat deck slab (META collision "layout");
see structures/_bridgekit.py for the walk rules."""
import os
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, _HERE)
sys.path.insert(0, os.path.join(os.path.dirname(_HERE), "structures"))
from _helpers_candy import *  # noqa: E402,F403
import _bridgekit as K  # noqa: E402

DT, THICK, PW, PH = 10, 2, 3, 8
STYLE = {
    "planks": [WAFER, lt(WAFER), WAFER, sh(WAFER), lt(WAFER)], "seam": sh(WAFER), "grain": CREAM, "board": 4,
    "kerb": CHOC, "kerb_light": MILK, "beam": CHOC, "beam_h": 2, "rib": ICING, "rib_light": lt(ICING), "rib_t": 2,
    "strut": CREAM, "strut_every": 8, "pier": CHOC,
    "post": [PINK, CREAM], "stripe": 2, "cap": MINT, "finial": lt(MINT),
    "rope": (LIC, CREAM), "sag": 1.4, "hanger_every": 6,
}
META = {
    "name": "C_WaferBridge_32", "category": "prop", "tags": ["candy", "bridge", "deck"], "island": "candy",
    "islands": ISLANDS, "voxel": 0.5, "size": (64, 20, 30), "ground_y": DT, "collision": "layout", "budget": 1800,
    "variants": {"A": {}},
    "sockets": {"deckTopStuds": 5, "lengthStuds": 32, "widthStuds": 15, "walkStuds": 12},
}


def build(g, ctx):
    K.span(g, STYLE, DT=DT, thick=THICK, PW=PW, PH=PH, posts=[(0, 3), (30, 34), (61, 64)], rail="rope",
           arch_spring=1, arch_soffit=5, rib_bands=[(PW, PW + 2), (30 - PW - 2, 30 - PW)],
           beam_bands=[(PW, PW + 2), (30 - PW - 2, 30 - PW)], piers=None, seed=7)
    # sprinkles along the outer face of the chocolate kerbs
    for z in (0, g.D - 1):
        for x in range(1, g.W - 1, 3):
            if K.h01(x, z, 21) < 0.5:
                g.set(x, DT - 1, z, SWEETS[int(K.h01(x, z, 22) * len(SWEETS))])
