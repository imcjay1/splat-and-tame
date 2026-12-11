"""O_Railing_8: Railing run, 8 stud slot. See _railing.py for lattice rules. Variants A (timber and rope) and B (stone balustrade)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _railing  # noqa: E402

META = {
    "name": "O_Railing_8",
    "category": "fence",
    "tags": ["railing", "edge", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": lambda p, tile: _railing.size_for("Run") if "Run" != "Post" else (4, 8, 4),
    "budget": 300,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    _railing.build(g, ctx, "Run", ctx.params["variant"] == "B")
