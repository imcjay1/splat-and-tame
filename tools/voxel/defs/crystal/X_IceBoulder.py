"""Ice boulder: a lumpy frosted stone with banded layers and, on some variants, ice shards and lilac veins.
About 14 x 10 x 12 studs. Variants A plain, B with ice shards, C lilac-streaked. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_IceBoulder", "category": "rock", "tags": ["crystal", "rock", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (28, 20, 24), "budget": 1600,
    "variants": {"A": {"shards": 0, "streak": "stone"}, "B": {"shards": 3, "streak": "stone"}, "C": {"shards": 2, "streak": "leaf_alt"}},
}


def build(g, ctx):
    p = ctx.params
    rock = np.zeros(g.shape, bool)
    rock |= g.ellipsoid(13.5, 1.0, 12.0, 12.5, 11.0, 10.0, None, wobble=0.12, wobble_scale=4.0)
    rock |= g.ellipsoid(22.0, 0.0, 7.0, 5.0, 7.0, 4.5, None, wobble=0.15, wobble_scale=3.0, seed=g.seed + 7)
    rock |= g.ellipsoid(5.0, 0.0, 17.0, 4.0, 6.0, 3.5, None, wobble=0.15, wobble_scale=3.0, seed=g.seed + 9)
    g.fill(rock, "rock")
    g.strata([(3, "rock.shade"), (8, "rock"), (99, "stone")], wobble=1, scale=5, under=("rock",))
    if p["streak"] == "leaf_alt":
        g.patches(g.solid & (g.Y < 12), "leaf_alt", scale=4, threshold=0.6)
    for i in range(p["shards"]):
        x, z = (19, 9, 14)[i], (9, 14, 18)[i]
        shard(g, x, z, 8, 4, 12, lean=((x - 14) * 0.35, (z - 12) * 0.35), role="leaf", q=1)
    g.patches(g.exposed_top() & g.solid, "grass", scale=4.0, threshold=0.42)
    g.speckle(g.is_("grass"), "grass.light", 0.3, seed=5)
