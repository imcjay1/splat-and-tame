"""Giant geode open to walk into: a thick rock-and-stone shell dome with a wide arched mouth in front, a flat lit floor and
a lining of inward-pointing crystals, one with a glowing core (single Neon part). About 36 x 30 x 32 studs, interior walkable.
Variants A ice and lilac, B lilac, C ice. Front is -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_GeodeWalkIn", "category": "cliff", "tags": ["cliff", "crystal", "solid", "landmark", "walkable"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (72, 62, 64), "budget": 9000,
    "variants": {"A": {"roles": ["leaf", "leaf_alt"]}, "B": {"roles": ["leaf_alt", "leaf_alt"]}, "C": {"roles": ["leaf", "leaf"]}},
}


def build(g, ctx):
    W, H, D = g.shape
    r = ctx.params["roles"]; rng = ctx.rng
    cx, cz = 36, 36
    outer = np.zeros(g.shape, bool)
    inner = np.zeros(g.shape, bool)
    for y in range(0, 31, 5):
        k = float(np.sqrt(max(0.0, 1 - (y / 31.0) ** 2)))
        for (m, rx, rz, y0) in ((outer, 35, 27, 0), (inner, 28, 21, 2)):
            if y < y0 or rx * k < 4:
                continue
            t = np.zeros(g.shape, bool)
            t[int(cx - rx * k):int(cx + rx * k), y:y + 5, int(cz - rz * k):int(cz + rz * k)] = True
            ex = (np.abs(g.X - cx) / (rx * k) + np.abs(g.Z - cz) / (rz * k)) < 1.55
            m |= (t & ex)
    mouth = (np.abs(g.X - cx) < 11 - np.clip((g.Y - 10) // 2, 0, 11)) & (g.Z < cz - 8) & (g.Y < 24)
    shell = outer & ~inner & ~mouth
    g.fill(shell, "rock")
    g.fill(outer & ~inner & ~mouth & (g.Y >= 14), "stone")
    floor = (((g.X - cx) / 28.0) ** 2 + ((g.Z - cz) / 21.0) ** 2 < 1.0) & (g.Y < 2)
    g.fill(floor, "stone.light")
    g.paint(floor & (((g.X - cx) ** 2 + (g.Z - cz) ** 2) % 97 < 9), "leaf_alt.light")
    rock_skin(g)
    g.paint(shell & (g.Y >= 14) & g.exposed_top(), "snow")
    # lining: crystals rooted on the inner wall, pointing at the centre
    n = 11
    for i in range(n):
        a = 3.5 * 3.14159 / 2 * (i / n) + 0.5 if False else 6.2832 * i / n + 0.2
        for ring, (ry, hh) in enumerate(((0.0, 14), (0.5, 12))):
            ex, ez = cx + 26 * np.cos(a) * (1 - 0.3 * ry), cz + 19 * np.sin(a) * (1 - 0.3 * ry)
            y0 = 2 + int(ry * 24)
            if (ez < cz - 6 and abs(ex - cx) < 14) and ry < 0.2:
                continue
            lean = (-(np.cos(a)) * 6, -(np.sin(a)) * 5)
            facet_shard(g, int(ex), int(ez), y0, 5, 5, hh + int(rng.integers(-2, 3)), r[(i + ring) % 2],
                        lean=lean, slant=1 if i % 2 else -1)
    facet_shard(g, cx, cz + 14, 2, 8, 6, 26, r[0], lean=(0, -3), slant=1, core=True)
    for dx in (-12, 12):
        facet_shard(g, cx + dx, cz + 10, 2, 5, 5, 14, r[1], lean=(-dx * 0.2, -2), slant=-1)
