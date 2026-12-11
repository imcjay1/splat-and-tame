"""Split geode: a quarried stone egg opened at the top, lined with pale crystal and packed with shards round a glowing
heart. Variants A 16 studs, B 20 studs, C 24 studs wide. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_Geode_Split", "category": "rock", "tags": ["crystal", "landmark", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": lambda p, t: p["size"], "budget": 6000,
    "variants": {"A": {"size": (32, 30, 32), "n": 7, "roles": ["leaf_alt", "leaf"]},
                 "B": {"size": (40, 36, 40), "n": 9, "roles": ["leaf", "leaf_alt"]},
                 "C": {"size": (48, 42, 48), "n": 11, "roles": ["leaf_alt", "leaf"]}},
}


def build(g, ctx):
    W, H, D = g.shape
    R = W // 2
    Rs = R - 1
    cy = Rs * 0.8
    ycut = int(cy + Rs * 0.5)
    rim_y = ycut
    rad_at = lambda y: int(np.sqrt(max(0.0, Rs ** 2 - (y + 0.5 - cy) ** 2)))
    for y in range(0, ycut + 1):
        yq = (y // 2) * 2
        rad = rad_at(yq)
        c = max(1, int(rad * 0.42))
        g.chamfer_box(R - rad, y, R - rad, R + rad, y + 1, R + rad, "rock", corner=c)
    g.strata([(3, "rock.shade"), (ycut - 4, "rock"), (99, "stone")], wobble=1, scale=5, under=("rock",))
    # cavity: carve the top, line it with pale stone, floor in dusty violet
    depth = int(H * 0.22)
    ycav = ycut - depth
    for y in range(ycav, ycut + 1):
        ri = max(2, rad_at((y // 2) * 2) - 3)
        g.chamfer_box(R - ri, y, R - ri, R + ri, y + 1, R + ri, None, corner=max(1, int(ri * 0.42)))
    g.paint(g.exposed_top() & (g.Y >= ycut - 1), "stone.light")
    inside = ((g.X + 0.5 - R) ** 2 + (g.Z + 0.5 - R) ** 2) <= (np.maximum(2, (g.Y // 2) * 2 * 0 + rad_at(ycut) - 2)) ** 2
    g.paint(g.solid & (g.Y >= ycav) & g.exposed_side() & inside & (g.Y >= ycut - depth), "stone.light")
    g.box(R - 4, ycav - 1, R - 4, R + 4, ycav, R + 4, "wood")
    # crystals growing out of the cavity floor
    rng = ctx.rng
    n, ro = ctx.params["n"], ctx.params["roles"]
    inner = rad_at(ycut) - 7
    for i in range(n):
        a = 6.2832 * i / n + rng.uniform(-0.2, 0.2)
        r = inner * rng.uniform(0.55, 0.9)
        c, s = np.cos(a), np.sin(a)
        h = int(depth * rng.uniform(1.1, 1.5)) + int(H * rng.uniform(0.16, 0.34))
        shard(g, R + int(c * r), R + int(s * r), ycav, max(3, h // 4), h, lean=(c * h * 0.3, s * h * 0.3), role=ro[i % 2], q=1 if h < 14 else 2)
    shard(g, R, R, ycav - 1, max(6, depth // 2 + 2), depth + int(H * 0.5), lean=(1, -1), role=ro[1], glow=True, q=2)
    # frost on the outer shoulder only
    g.patches(g.exposed_top() & g.is_("stone"), "grass", scale=4.0, threshold=0.45)
