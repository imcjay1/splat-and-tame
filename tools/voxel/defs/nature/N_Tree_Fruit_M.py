"""Orchard tree M: rounder crown with hand-placed 1 stud fruit (A red apples, B yellow pears, C apples). Anchor = trunk base centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _trees import *  # noqa

META = {
    "name": "N_Tree_Fruit_M", "category": "foliage", "tags": ["tree", "decor", "solid-trunk"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (24, 32, 24), "budget": 1500, "tier": "S",
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    fruit = (("roof", APPLES) if ctx.params["variant"] != "B" else ("leaf_alt", PEARS))
    puff_tree(g, "M", ctx.params["variant"], kind="fruit", fruit=fruit)
