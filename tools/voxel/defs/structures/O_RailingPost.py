"""O_RailingPost: Railing end post. See _railing.py for lattice rules. Variants A (timber and rope) and B (stone balustrade)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _railing  # noqa: E402

META = {
    "name": "O_RailingPost",
    "category": "fence",
    "tags": ["railing", "edge", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": lambda p, tile: _railing.size_for("Post"),
    "budget": 300,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    _railing.build(g, ctx, "Post", ctx.params["variant"] == "B")
