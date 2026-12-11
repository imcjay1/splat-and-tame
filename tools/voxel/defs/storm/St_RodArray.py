"""Lightning-rod array hero: a mossy slate platform carrying seven tall rods of differing heights on a shallow arc, banded
collars, cross cables and two copper coil drums; glowing tips are the only Neon (one part). About 40 x 45 x 28 studs.
Variants A, B, C differ in rod layout. Front is -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

# exempt-span: hero set-piece, S-tier detail needed at eye level
META = {
    "name": "St_RodArray", "category": "building", "tags": ["exempt-span", "building", "storm", "solid", "landmark"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (80, 92, 56), "budget": 5000,
    "variants": {"A": {"s": 1}, "B": {"s": 2}, "C": {"s": 3}},
}


def build(g, ctx):
    rng = np.random.default_rng(ctx.params["s"] * 13)
    g.chamfer_box(0, 0, 0, 80, 4, 56, "rock", corner=8)
    g.chamfer_box(6, 4, 6, 74, 8, 50, "stone", corner=5)
    g.paint(g.is_("stone") & g.exposed_top(), "stone.light")
    n = 7
    tops = []
    for i in range(n):
        x = 10 + i * 10
        z = 28 + int(round(10 * np.sin(i * 0.9 + ctx.params["s"])))
        h = 52 + int(rng.integers(0, 4)) * 9 - (6 if i in (0, n - 1) else 0)
        g.chamfer_box(x - 4, 8, z - 4, x + 4, 12, z + 4, "stone", corner=2)
        pole(g, x, z, 12, h, w=3, role="metal", rings=(18, 30, 42), ring_role="metal.light")
        g.chamfer_box(x - 2, h, z - 2, x + 3, h + 3, z + 3, "metal.light", corner=1)
        g.box(x - 1, h + 3, z - 1, x + 2, h + 8, z + 2, "metal")
        g.box(x, h + 8, z, x + 1, h + 12, z + 1, "glow")
        tops.append((x, z, h))
    for (a, b) in zip(tops, tops[1:]):                       # cross cables
        for yy in (30, 44):
            for t in range(a[0], b[0]):
                u = (t - a[0]) / max(1, b[0] - a[0])
                g.set(t, yy - int(3 * np.sin(u * 3.14159)), int(a[1] + (b[1] - a[1]) * u), "metal")
    for (x, z) in ((14, 12), (64, 14)):                      # coil drums
        g.chamfer_box(x - 6, 8, z - 6, x + 6, 20, z + 6, "gold.shade", corner=3)
        for y in (10, 14, 18):
            g.chamfer_box(x - 7, y, z - 7, x + 7, y + 1, z + 7, "gold", corner=3)
        g.chamfer_box(x - 4, 20, z - 4, x + 4, 22, z + 4, "metal", corner=2)
    slate_skin(g, drip=1)
