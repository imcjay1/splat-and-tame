"""B_Bridge_End_A / _B / _C: bridgehead landing. Mouth on the +X face (joins a B_Bridge_16 of the same letter); rotate
180 degrees for the far end. Paved apron at deck height with two gateposts and lanterns (Neon cores)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _bridge  # noqa: E402

META = {
    "name": "B_Bridge_End",
    "category": "prop",
    "tags": ["bridge", "walkable"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (32, 18, 16),
    "ground_y": 4,
    "budget": 1100,
    "variants": {"A": {}, "B": {}, "C": {}},
    "sockets": {"deckTopStuds": 2, "mouthFace": "+X"},
}


def build(g, ctx):
    _bridge.end(g, ctx.params["variant"])
