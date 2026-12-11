"""Glacier step: an irregular ice-fall climbing back and to the left in uneven blocks (not concentric tiers), three big
colour bands, frost caps, crevasses, tall serac blades and a few crystals. About 32 x 26 x 24 studs. Variants A and B (B with
crystals). Front is -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_GlacierStep", "category": "cliff", "tags": ["cliff", "crystal", "solid", "landmark"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (64, 56, 48), "budget": 4500,
    "variants": {"A": {"cry": False, "seed": 1}, "B": {"cry": True, "seed": 2}},
}


def build(g, ctx):
    W, H, D = g.shape
    rng = np.random.default_rng(ctx.params["seed"] * 11)
    blocks = [(0, 0, 60, 30, 14), (4, 8, 50, 34, 24), (10, 16, 36, 40, 34), (22, 22, 38, 48, 44)]
    tops = []
    for (x0, z0, x1, z1, h) in blocks:
        x0 += int(rng.integers(-2, 3)); x1 += int(rng.integers(-3, 3))
        g.chamfer_box(max(0, x0), 0, z0, min(W, x1), h, z1, "ice", corner=2)
        tops.append((x0, z0, x1, z1, h))
    g.strata([(5, "ice.shade"), (22, "ice"), (99, "ice.light")], wobble=0, scale=6, under=("ice",))
    g.paint(g.exposed_top(), "snow")
    edge_hi(g, ("snow",), "snow.light")
    edge_hi(g, ("ice", "ice.light"), "ice.light")
    for (x0, z0, x1, z1, h) in tops:
        for x in range(max(0, x0) + 4, min(W, x1) - 3, 9):
            icicle(g, x, z0 + 1, h - 3, 3, int(rng.integers(4, 8)), role="ice")
        cx = int(rng.integers(max(0, x0) + 5, max(max(0, x0) + 7, min(W, x1) - 8)))
        g.box(cx, 2, z0, cx + 2, h - 2, z0 + 3, "ice.shade")
    # tall serac blades
    for (x, z, h) in ((14, 26, 18), (36, 36, 16), (52, 32, 20), (28, 40, 14)):
        base = 44 if z > 36 else (34 if z > 28 else 24)
        facet_shard(g, x, z, base, 6, 5, h, "ice" if x % 2 else "leaf_alt", lean=(1, 0), slant=1 if x % 2 else -1)
    if ctx.params["cry"]:
        facet_shard(g, 30, 38, 44, 8, 6, 20, "leaf_alt", lean=(-2, 0), slant=1, core=True)
        facet_shard(g, 42, 40, 44, 5, 4, 12, "ice", lean=(2, 1), slant=-1)
    glow_dots(g, g.exposed_side() & g.is_any("ice", "ice.light") & (g.Y > 6), 3, seed=2)
