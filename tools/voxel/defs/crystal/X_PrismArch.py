"""Prism arch: two clustered crystal legs that lean together into a lancet, locked by a gem keystone with a glowing heart.
About 28 x 26 x 7 studs, opening 17 studs at the foot. Variants A ice, B lilac, C ice with a lilac keystone. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_PrismArch", "category": "gate", "tags": ["crystal", "gate", "landmark", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (56, 54, 14), "budget": 4000,
    "variants": {"A": {"leg": "leaf", "key": "leaf"}, "B": {"leg": "leaf_alt", "key": "leaf_alt"}, "C": {"leg": "leaf", "key": "leaf_alt"}},
}


def build(g, ctx):
    W, H, D = g.shape
    leg, key = ctx.params["leg"], ctx.params["key"]
    for sgn, cx in ((1, 9), (-1, W - 9)):
        g.chamfer_box(cx - 8, 0, 0, cx + 8, 3, D, "rock", corner=2)
        g.chamfer_box(cx - 7, 3, 1, cx + 7, 5, D - 1, "rock", corner=2)
        shard(g, cx, 7, 4, 7, 44, lean=(sgn * 11, 0), role=leg, depth=8, taper_from=0.78, tip=None, q=3, pt=1.0)
        shard(g, cx - sgn * 4, 9, 4, 5, 22, lean=(-sgn * 3, 0), role=leg, depth=6, q=2)
        shard(g, cx + sgn * 4, 5, 4, 4, 15, lean=(sgn * 3, 0), role=key if leg != key else leg, depth=5, q=1)
    cx = W // 2
    diamond(g, cx, 46, 7, 6, 8, 5, key, tip="trim", ry_down=6, q=2)
    g.box(cx - 1, 44, 6, cx + 1, 49, 8, "glow")
    g.grass_cap("grass", depth=1, drip=2, under=("rock",))
    g.paint(g.is_any("rock") & (g.Y < 2), "rock.shade")
