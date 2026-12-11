"""B_Bridge_16_A / _B / _C: modular bridge segment, 16 studs long x 8 wide, deck top 2 studs (matches ground tiles).
A = plank deck with rope rails, B = stone slab with parapets and piers, C = rope bridge (thin planks, sagging
hand ropes). Place end to end every 16 studs along X (rotate 90 degrees for Z); the Puff Bridge of 96 studs is 6
segments plus two B_Bridge_End. See _bridge.py for the joint rules."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _bridge  # noqa: E402

META = {
    "name": "B_Bridge_16",
    "category": "prop",
    "tags": ["bridge", "walkable"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (32, 14, 16),
    "ground_y": 4,
    "budget": 900,
    "variants": {"A": {}, "B": {}, "C": {}},
    "sockets": {"deckTopStuds": 2, "lengthStuds": 16, "widthStuds": 8, "joint": "x faces, whole post across the joint"},
}


def build(g, ctx):
    _bridge.segment(g, ctx.params["variant"])
