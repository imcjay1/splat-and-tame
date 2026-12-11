"""Mirror-lake rim with ice arches: an oval frosted stone rim round a still glass pool, ring crystals on the rim and two
crossing ice arches over the water topped by a crystal with one glowing core (single Neon part). About 44 x 28 x 36 studs.
Variants A ice, B lilac, C mixed. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

# exempt-span: hero set-piece, S-tier detail needed at eye level
META = {
    "name": "X_MirrorLakeRim", "category": "prop", "tags": ["exempt-span", "prop", "crystal", "solid", "landmark"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (88, 60, 72), "budget": 6500,
    "variants": {"A": {"roles": ["leaf", "ice"], "arch": "ice.light"}, "B": {"roles": ["leaf_alt", "leaf_alt"], "arch": "leaf_alt.light"}, "C": {"roles": ["leaf", "leaf_alt"], "arch": "glass.light"}},
}


def build(g, ctx):
    p = ctx.params; r = p["roles"]; rng = ctx.rng
    cx, cz = 44, 36
    rim = (((g.X - cx) / 43.0) ** 2 + ((g.Z - cz) / 35.0) ** 2 < 1.0) & (g.Y < 5)
    pool = (((g.X - cx) / 36.0) ** 2 + ((g.Z - cz) / 28.0) ** 2 < 1.0) & (g.Y >= 1) & (g.Y < 5)
    g.fill(rim & ~pool, "stone")
    g.fill(rim & pool & (g.Y < 3), "ice")
    g.fill(rim & pool & (g.Y >= 3) & (g.Y < 4), "water")
    g.paint(rim & ~pool & (g.Y == 4), "snow")
    g.paint(rim & ~pool & (g.Y == 4) & (((g.X * 7 + g.Z * 3) % 11) < 2), "ice.light")
    g.paint(rim & ~pool & (g.Y < 2), "rock")
    for i in range(10):                                       # ring crystals
        a = 6.2832 * i / 10 + 0.15
        x, z = cx + int(round(39.5 * np.cos(a))), cz + int(round(31.5 * np.sin(a)))
        facet_shard(g, x, z, 4, 4, 4, int(rng.integers(8, 15)), r[i % 2], lean=(np.cos(a) * 4, np.sin(a) * 4), slant=1 if i % 2 else -1)
    for (rx, rz, hh, axis) in ((36.0, 0, 46, "x"), (0, 28.0, 38, "z")):
        for k in range(0, 61):
            t = 3.14159 * k / 60
            u, y = np.cos(t), 4 + hh * np.sin(t)
            x, z = (cx + rx * u, cz) if axis == "x" else (cx, cz + rz * u)
            role = p["arch"] if k % 3 else "ice"
            g.box(int(x) - 2, int(y) - 2, int(z) - 2, int(x) + 2, int(y) + 2, int(z) + 2, role)
    g.chamfer_box(cx - 4, 46, cz - 4, cx + 4, 50, cz + 4, "ice.light", corner=1)
    facet_shard(g, cx, cz, 48, 7, 7, 12, r[0], lean=(0, 0), slant=1, core=True)
    edge_hi(g, ("stone",), "stone.light")
