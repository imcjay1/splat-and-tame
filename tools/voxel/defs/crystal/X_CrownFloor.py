"""Summit floor under L_GlassCrown: an 80 x 80 stud octagonal plaza (walkable top at 4 studs) with concentric inlay rings, four
spokes to the N, E, S, W arches, a pale landing disc under the landmark base and a ring of small crystals on the rim.
Anchor = plaza centre; the landmark anchor sits at the top face. Variants A ice, B lilac, C cracked. Edges are plain rim
(this is the one-off summit, not a tile)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_CrownFloor", "category": "tile", "tags": ["terrain", "ground", "walkable", "landmark"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (160, 10, 160), "budget": 3500, "ground_y": 8,
    "variants": {"A": {"ring": "ice", "spoke": "ice.light", "disc": "stone.light"}, "B": {"ring": "leaf_alt.light", "spoke": "leaf_alt", "disc": "snow"}, "C": {"ring": "ice.shade", "spoke": "ice", "disc": "snow"}},
}


def build(g, ctx):
    p = ctx.params; rng = ctx.rng
    c = 80
    g.chamfer_box(0, 0, 0, 160, 5, 160, "rock", corner=44)
    g.chamfer_box(0, 5, 0, 160, 8, 160, "stone.light", corner=44)
    d = np.hypot(g.X - c + 0.5, g.Z - c + 0.5)
    top = (g.Y >= 5) & (g.Y < 8) & g.solid
    for r0 in (74, 58, 42):
        g.paint(top & (d >= r0) & (d < r0 + 3), p["ring"])
    g.paint(top & (d >= 71) & (d < 73), "snow")
    ang = np.arctan2(g.Z - c + 0.5, g.X - c + 0.5)
    for k in range(4):
        g.paint(top & (np.abs(np.sin(ang - k * 1.5708)) * d < 5) & (np.cos(ang - k * 1.5708) > 0) & (d > 38), p["spoke"])
    g.paint(top & (d < 36), p["disc"])
    g.paint(top & (d < 36) & (d >= 33), p["ring"])
    g.paint(top & (noise.value2d(160, 160, 8.0, g.seed + 3, octaves=2)[:, None, :] > 0.7) & (d >= 36), "grass")
    if ctx.name.endswith("_C"):
        n = noise.value2d(160, 160, 14.0, g.seed + 4, octaves=2)[:, None, :]
        g.paint(top & (np.abs(n - 0.5) < 0.02), "ice.shade")
    g.paint((g.Y == 7) & (d >= 78) & g.solid, "ice.light")
    for i in range(16):
        a = 6.2832 * i / 16
        facet_shard(g, c + int(round(77 * np.cos(a))), c + int(round(77 * np.sin(a))), 8, 4, 4, 8, "leaf" if i % 2 else "leaf_alt",
                    lean=(np.cos(a) * 2, np.sin(a) * 2), slant=1 if i % 2 else -1)
