"""B_BridgeGrand_32_A: the Puff Bridge span (pass 4, 13 Dec 2026): 32 studs long, 24 wide with 20 studs walkable
between the rail posts, a 1.5-stud plank deck whose tops are all flush, rope rails on bark posts, kerb beams, two
bark stringers and a segmental support arch per side with spandrel struts, and stone pendant piers at the joints
(half a pier at each end, so two spans make one). Runs along X (rotate 90 for Z); deck top 10 studs above the anchor
(ground_y), so place it at y = deck - 10. Collision: the layout's flat deck slab (META collision "layout"); see
structures/_bridgekit.py for the walk rules."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _bridgekit as K  # noqa: E402

DT, THICK, PW, PH = 20, 3, 4, 9
STYLE = {
    "planks": ["wood", "wood", "wood.light", "wood.shade", "wood", "wood.dark", "wood.light"],
    "seam": "wood.dark", "grain": "wood.light", "nail": "metal", "board": 3,
    "kerb": "bark", "kerb_light": "bark.light", "beam": "bark", "beam_light": "bark.dark",
    "rib": "bark", "rib_light": "bark.light", "strut": "bark.shade",
    "pier": "stone", "pier_band": "stone.light", "pier_foot": 0,
    "post": ["bark"], "cap": "bark.light", "finial": "metal",
    "rope": ("path", "path.shade"), "sag": 1.8, "lamp_cap": "metal", "hanger_every": 16,
}
META = {
    "name": "B_BridgeGrand_32", "category": "prop", "tags": ["bridge", "deck"], "island": "meadow",
    "islands": ["meadow", "hub"], "voxel": 0.5, "size": (64, 32, 48), "ground_y": DT, "collision": "layout",
    "budget": 2200, "variants": {"A": {}},
    "sockets": {"deckTopStuds": 10, "lengthStuds": 32, "widthStuds": 24, "walkStuds": 20, "joint": "x faces, half pier and half post"},
}


def build(g, ctx):
    K.span(g, STYLE, DT=DT, thick=THICK, PW=PW, PH=PH, posts=[(0, 2), (30, 34), (62, 64)], rail="rope",
           arch_spring=3, arch_soffit=11, rib_bands=[(PW + 1, PW + 4), (48 - PW - 4, 48 - PW - 1)],
           beam_bands=[(PW + 1, PW + 4), (48 - PW - 4, 48 - PW - 1)], piers=((0, 2), (62, 64)), seed=3)
