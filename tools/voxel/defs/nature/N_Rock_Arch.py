"""Mossy rock arch (A even, B lopsided tall, C low wide)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _extras2 import *  # noqa

META = {
    "name": "N_Rock_Arch", "category": "rock", "tags": ["rock", "decor", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy", "crystal", "storm"], "size": (28, 20, 14), "budget": 2500, "tier": "S",
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    arch(g, ctx.params["variant"])
