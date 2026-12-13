"""B_BridgeGrand_End_A: Puff Bridge bridgehead (pass 4): land side on -X with two 4 x 4 stud gate posts (stone plinth,
bark post, iron bands, a lantern each) under a timber lintel with a hanging sign; the mouth between them is 16 studs.
The deck runs on to the joint on +X (a half post and half pier there, meeting B_BridgeGrand_32). A stone abutment
steps down under the land side and an arch runs from it to the joint. 16 studs long, 24 wide, deck top 10 studs
above the anchor; rotate 180 for the far end. Collision: the layout's flat deck slab and post boxes."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _bridgekit as K  # noqa: E402
from B_BridgeGrand_32 import DT, THICK, PW, PH, STYLE  # noqa: E402

STYLE_END = dict(STYLE, gate_base="stone", gate="bark", gate_band="metal", lintel="bark", lintel_light="bark.light",
                 sign="wood.light")
META = {
    "name": "B_BridgeGrand_End", "category": "prop", "tags": ["bridge", "deck"], "island": "meadow",
    "islands": ["meadow", "hub"], "voxel": 0.5, "size": (32, 46, 48), "ground_y": DT, "collision": "layout",
    "budget": 2200, "variants": {"A": {}},
    "sockets": {"deckTopStuds": 10, "mouthStuds": 16, "landFace": "-X", "jointFace": "+X"},
}


def build(g, ctx):
    K.head(g, STYLE_END, DT=DT, thick=THICK, PW=PW, PH=PH, GW=8, GZ=8, GH=18, rail="rope", arch_spring=5,
           arch_soffit=12, rib_bands=[(PW + 1, PW + 4), (48 - PW - 4, 48 - PW - 1)],
           beam_bands=[(PW + 1, PW + 4), (48 - PW - 4, 48 - PW - 1)], joint=(30, 32), seed=5)
