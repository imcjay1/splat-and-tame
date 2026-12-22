"""S_Skills_*: the SKILLS sign by the skill shrine: a night-sky plate on two tall posts with a brass orrery ring. A
comet draws a paw of five stars on it. Moving: Star (lit), LineS and LineL (lit), Comet, Ring."""
import numpy as np

from _sign import canvas, disc, finish, grow, lettering, slab

M = {"tags": ["sign", "exempt-span", "floating"], "collision": "none", "palettes": ["crystal_c"]}
N = {"palettes": ["hub"]}
META = {"name": "S_Skills", "size": (52, 56, 8), "budget": 2400, **M, "variants": {
    "Sign": {},
    "Post": {"meta": {"size": (6, 72, 6), "budget": 500}},
    "Star": {"meta": {"size": (8, 8, 2), "budget": 120, **N}},
    "LineS": {"meta": {"size": (6, 2, 2), "budget": 40, **N}},
    "LineL": {"meta": {"size": (12, 2, 2), "budget": 40, **N}},
    "Comet": {"meta": {"size": (12, 7, 4), "budget": 200, **N}},
    "Ring": {"meta": {"size": (54, 54, 4), "budget": 1500}}}}
# star centres on the plate, voxels from its centre (CU, CY): four toes and the pad
STARS = [(-12, 1), (-6, 10), (6, 10), (12, 1), (0, -9)]
CU, CY = 26, 20


def star_mask(g, u, y, r):
    m = canvas(g)
    for a in range(-r, r + 1):
        for b in range(-r, r + 1):
            if abs(a + 0.0) + abs(b) <= r and min(abs(a), abs(b)) <= max(1, r // 2):
                if 0 <= u + a < g.W and 0 <= y + b < g.H:
                    m[u + a, y + b] = True
    return m


def sign(g):
    disc(g, CU, CY, 19.2, 5, 8, "gold"); disc(g, CU, CY, 18.2, 4, 8, "ink"); d = disc(g, CU, CY, 17.2, 3, 8, "sky.dark")
    for u, y in ((17, 31), (30, 34), (39, 25), (12, 17), (36, 10), (24, 24), (30, 17), (17, 8)):
        g.box(u, y, 3, u + 1, y + 1, 4, "snow")
    # a faint paw behind the stars, so the drawing means something before it is lit
    uu, yy = np.meshgrid(np.arange(g.W) + 0.5 - CU, np.arange(g.H) + 0.5 - CY, indexing="ij")
    paw = ((uu / 8.5) ** 2 + ((yy + 7) / 6.2) ** 2 <= 1)
    for a, b in STARS[:4]:
        paw |= ((uu - a - 0.5) / 4.3) ** 2 + ((yy - b - 0.5) / 5.2) ** 2 <= 1
    slab(g, paw & d, 3, 4, "sky", only_empty=False)
    # where the stars go: dim, so the paw reads before it is lit
    for a, b in STARS:
        slab(g, star_mask(g, CU + a, CY + b, 3), 2, 4, "roof", only_empty=False)
    for i in range(5):
        (a, b), (c, e) = STARS[i], STARS[(i + 1) % 5]
        n = 6 if i in (0, 1, 2) else 9
        for k in range(1, n):
            t = k / n
            if k % 2:
                g.box(int(round(CU + a + (c - a) * t)), int(round(CY + b + (e - b) * t)), 2, int(round(CU + a + (c - a) * t)) + 1, int(round(CY + b + (e - b) * t)) + 1, 4, "roof.shade")
    for u in (15, 34):
        g.box(u, 34, 5, u + 3, 42, 8, "gold")
    lettering(g, [("SKILLS", 7, 42)], z=0, fill="snow", lit="snow", low="leaf_alt", edge="roof", edge_lit="roof.light", depth=(2, 2, 3))


def post(g):
    g.chamfer_box(0, 0, 0, 6, 4, 6, "stone", corner=1); g.box(0, 3, 0, 6, 4, 6, "snow")
    g.box(1, 4, 1, 5, 66, 5, "roof"); g.box(1, 4, 1, 2, 66, 2, "roof.light"); g.box(4, 4, 1, 5, 66, 5, "roof.shade")
    for y in (14, 34, 54):
        g.box(0, y, 0, 6, y + 2, 6, "gold")
    for y, k in ((66, 6), (67, 6), (68, 4), (69, 4), (70, 2), (71, 2)):
        g.box(3 - k // 2, y, 3 - k // 2, 3 + k // 2, y + 1, 3 + k // 2, "ice.light")


def star(g):
    m = star_mask(g, 4, 4, 3)
    slab(g, m, 0, 2, "glow")


def lines(g):
    g.box(0, 0, 0, 6, 1, 1, "glow")


def linel(g):
    g.box(0, 0, 0, 12, 1, 1, "glow")


def comet(g):
    g.chamfer_box(6, 1, 0, 11, 6, 4, "snow", corner=1); g.box(7, 2, 0, 10, 5, 1, "gold.light")
    g.box(3, 2, 1, 6, 5, 3, "gold"); g.box(1, 2, 1, 3, 4, 3, "orange"); g.box(0, 3, 1, 1, 4, 3, "jelly")


def ring(g):
    uu, yy = np.meshgrid(np.arange(54) + 0.5 - 27, np.arange(54) + 0.5 - 27, indexing="ij")
    r, a = np.hypot(uu, yy), np.degrees(np.arctan2(yy, uu)) % 45
    slab(g, (r > 21.6) & (r < 23.4), 1, 3, "gold")
    slab(g, (r > 20.6) & (r < 24.4) & (a > 19) & (a < 26), 0, 4, "gold.light")
    disc(g, 27, 50, 4.0, 0, 4, "cloth"); disc(g, 28, 51, 2.2, 0, 1, "snow")
    disc(g, 27, 4, 2.6, 0, 4, "leaf_alt")


def build(g, ctx):
    globals()[ctx.params["variant"].lower()](g)
    finish(g)
