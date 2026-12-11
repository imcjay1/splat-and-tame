"""O_PierStart: Pier start with stone footing. See O_Pier.py for the lattice rules."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _pier as O_Pier  # noqa: E402

META = {
    "name": "O_PierStart",
    "category": "prop",
    "tags": ["pier", "walkable", "hub"],
    "island": "hub",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": lambda p, tile: O_Pier.size_for("Start"),
    "budget": 900,
    "variants": {"A": {}, "B": {}},
    "ground_y": 4,
}


def build(g, ctx):
    O_Pier.build_k(g, ctx, "Start", ctx.params["variant"] == "B")
