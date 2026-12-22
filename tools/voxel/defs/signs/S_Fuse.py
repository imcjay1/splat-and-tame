"""S_Fuse_*: the FUSE PETS sign over the fusion forge: two words on a brass rail with a gap between them. Two half paws
orbit over the gap, slam into one gold paw, and it drops in between the words and shoves them apart. Moving: WordL,
WordR, HalfL, HalfR, Gold."""
from _sign import canvas, finish, grow, lettering, slab

M = {"tags": ["sign", "exempt-span", "floating"], "collision": "none", "palettes": ["hub"]}
PAWM = {"size": (26, 24, 10), "voxel": 0.25, "budget": 820, "texture": "unique"}
META = {"name": "S_Fuse", "size": (84, 10, 10), "budget": 900, **M, "variants": {
    "Rail": {},
    "Post": {"meta": {"size": (8, 36, 8), "budget": 400}},
    "WordL": {"meta": {"size": (36, 18, 8), "budget": 900}},
    "WordR": {"meta": {"size": (36, 18, 8), "budget": 900}},
    "HalfL": {"meta": PAWM}, "HalfR": {"meta": PAWM}, "Gold": {"meta": PAWM}}}


def rail(g):
    g.box(1, 3, 4, 83, 6, 7, "gold"); g.box(1, 5, 4, 83, 6, 7, "gold.light"); g.box(1, 3, 4, 83, 4, 7, "gold.shade")
    for u in (0, 80):
        g.box(u, 1, 2, u + 4, 9, 9, "metal"); g.box(u, 8, 2, u + 4, 9, 9, "metal.light")
    # the seat the gold paw lands on
    g.chamfer_box(35, 1, 1, 49, 7, 10, "metal", corner=2); g.chamfer_box(36, 7, 2, 48, 8, 9, "scorch", corner=2); g.box(38, 8, 3, 46, 9, 8, "orange")


def post(g):
    g.chamfer_box(0, 0, 0, 8, 4, 8, "stone", corner=1); g.box(0, 3, 0, 8, 4, 8, "stone.light")
    g.box(2, 4, 2, 6, 36, 6, "metal"); g.box(2, 4, 2, 3, 36, 3, "metal.light")
    for y in (8, 16, 24):
        g.box(1, y, 1, 7, y + 2, 7, "gold")


def _word(g, t, edge):
    lettering(g, [(t, 4, 5)], z=0, fill="trim", lit="snow", low="cloth2.light", edge=edge, edge_lit=edge + ".light", depth=(2, 2, 3))
    for u in (8, 24):  # the runners that ride the rail
        g.box(u, 0, 3, u + 4, 3, 7, "metal")


def wordl(g):
    _word(g, "FUSE", "jelly")


def wordr(g):
    _word(g, "PETS", "jelly_blue")


def paw_mask(g, cx, cy, s=1.0):
    """The game's paw: four toes and a pad, as a (u, y) mask."""
    import numpy as np
    uu, yy = np.meshgrid(np.arange(g.W) + 0.5, np.arange(g.H) + 0.5, indexing="ij")
    m = canvas(g)
    for a, b, ra, rb in ((-8.6, 1.6, 2.6, 3.4), (-3.4, 7.0, 2.7, 3.7), (3.4, 7.0, 2.7, 3.7), (8.6, 1.6, 2.6, 3.4), (0, -4.6, 6.6, 5.2)):
        m |= ((uu - cx - a * s) / (ra * s)) ** 2 + ((yy - cy - b * s) / (rb * s)) ** 2 <= 1
    return m


def _paw(g, role, side):
    m = paw_mask(g, 13, 12)
    if side:
        cut = canvas(g)
        for y in range(g.H):  # a zigzag join
            k = 13 + (1 if (y // 3) % 2 else -1)
            cut[:k, y] = side < 0
            cut[k:, y] = side > 0
        m &= cut
    slab(g, m, 0, 2, role + ".light"); slab(g, m, 2, 9, role)
    slab(g, grow(m, 1, round_=False), 2, 8, "ink")


def halfl(g):
    _paw(g, "jelly", -1)


def halfr(g):
    _paw(g, "jelly_blue", 1)


def gold(g):
    _paw(g, "gold", 0)


def build(g, ctx):
    globals()[ctx.params["variant"].lower()](g)
    finish(g)
