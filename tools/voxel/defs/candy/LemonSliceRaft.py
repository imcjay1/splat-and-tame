"""Citrus slice raft: a thick slice of lemon, lime or orange floating on the lagoon, segments separated by pith, a
peel ring round the edge. 10 studs across, walkable. Variants A lemon, B lime, C orange. Anchor = slice centre;
top at 3 voxels."""
from _helpers_candy import *

LOOK = {"A": (LEMON, lt(LEMON), "cloth"), "B": (MINT, lt(MINT), "leaf.shade"), "C": (ORANGE, lt(ORANGE), "wood")}

META = {
    "name": "C_LemonSliceRaft",
    "category": "tile",
    "tags": ["candy", "raft", "walkable"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (22, 4, 22),
    "ground_y": 3,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    flesh, light, peel = LOOK[ctx.params["variant"]]
    c = W // 2
    g.cylinder(c, c, 10.6, 0, 3, peel)
    g.cylinder(c, c, 8.4, 1, 3, flesh)
    dx, dz = g.X + 0.5 - c, g.Z + 0.5 - c
    d = np.sqrt(dx * dx + dz * dz)
    ang = np.arctan2(dz, dx)
    seg = np.floor((ang / np.pi + 1) * 4).astype(int)       # 8 wedges
    top = (g.Y == 2) & (d < 8.4)
    g.paint(top & (seg % 2 == 0), light)
    # pith: thin spokes between the wedges and a pith ring, a centre dot
    spoke = np.abs(((ang / np.pi + 1) * 4) % 1 - 0.0) * d < 0.8
    spoke |= np.abs(((ang / np.pi + 1) * 4) % 1 - 1.0) * d < 0.8
    g.paint(top & spoke & (d > 1.5), CREAM)
    g.paint(top & (d < 2.2), CREAM)
    g.paint(top & (d > 7.2), CREAM)
    g.paint(g.is_(peel) & (g.Y == 0), sh(peel) if peel != "cloth" else "cloth.shade")
