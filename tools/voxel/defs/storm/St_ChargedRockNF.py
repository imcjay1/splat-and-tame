"""Neon-free variant (teal accent2 instead of Neon glow): Charged rocks: a trio of small slate rocks crackling with yellow glints and a Neon spark ring. About 10 x 6 x 8 studs.
Variants A, B, C change the layout and the spark colour. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_ChargedRockNF", "category": "rock", "tags": ["rock", "storm", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (20, 12, 16), "budget": 1000,
    "variants": {"A": {"spots": [(6, 6, 6, 4.5, 4), (14, 5, 4, 3.5, 3.5), (13, 11, 3.5, 3, 3)]},
                 "B": {"spots": [(10, 7, 7, 5, 4.5), (4, 11, 3.5, 3.5, 3), (16, 11, 3, 3, 3)]},
                 "C": {"spots": [(5, 5, 4, 4, 3.5), (11, 9, 6, 5, 5), (17, 5, 3, 3, 3)]}},
}


def build(g, ctx):
    m = np.zeros(g.shape, bool)
    for (x, z, ry, rx, rz) in ctx.params["spots"]:
        m |= g.ellipsoid(x, 0.0, z, rx + 1, ry, rz + 1, None, wobble=0.14, wobble_scale=2.5, seed=g.seed + int(x))
    g.fill(m, "rock")
    g.strata([(2, "rock.shade"), (5, "rock"), (99, "stone")], wobble=1, scale=3, under=("rock",))
    g.speckle(g.exposed_top() & g.solid, "accent", 0.09, seed=2)
    g.speckle(g.exposed_side() & g.solid & (g.Y > 1), "accent", 0.06, seed=3)
    glow_dots(g, g.exposed_top(), 3, seed=2, role="accent2")
    g.grass_cap("grass", depth=1, drip=0, under=("stone",))
    edge_hi(g, ("stone", "rock"), "stone.light")
