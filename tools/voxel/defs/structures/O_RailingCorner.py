"""O_RailingCorner: Railing corner. See _railing.py for lattice rules. Variants A (timber and rope) and B (stone balustrade)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _railing  # noqa: E402

META = {
    "name": "O_RailingCorner",
    "category": "fence",
    "tags": ["railing", "edge", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": lambda p, tile: _railing.size_for("Corner") if "Corner" != "Post" else (4, 8, 4),
    "budget": 300,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    _railing.build(g, ctx, "Corner", ctx.params["variant"] == "B")
