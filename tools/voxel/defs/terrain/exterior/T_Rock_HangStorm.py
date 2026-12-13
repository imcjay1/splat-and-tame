"""Rim dressing, 16 wide (0.5-stud tier): slate shards, moss and rain drips (Storm), hung under a lip or ledge."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_HangStorm", "category": "cliff", "tags": ["terrain", "exterior", "decor", "floating"], "island": "storm", "palettes": X.island_palettes('storm'),
    "voxel": 0.5, "size": (32, 28, 6), "variants": {"A": {}, "B": {}}, "budget": 1050,
    "texture": "shared", "collision": "none",
}


def build(g, ctx):
    X.build_hang(g, ctx, "storm")
