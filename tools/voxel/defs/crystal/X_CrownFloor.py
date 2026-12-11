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
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "tier": "T", "size": (80, 8, 80), "budget": 3500, "ground_y": 4,
    "variants": {"A": {"ring": "ice", "spoke": "ice.light", "disc": "stone.light"}, "B": {"ring": "leaf_alt.light", "spoke": "leaf_alt", "disc": "snow"}, "C": {"ring": "ice.shade", "spoke": "ice", "disc": "snow"}},
}


def build(g, ctx):
    # T tier (1 stud voxels): a flat floor loses nothing at this scale
    p = ctx.params
    c = 40
    g.chamfer_box(0, 0, 0, 80, 2, 80, "rock", corner=22)
    g.chamfer_box(0, 2, 0, 80, 4, 80, "stone.light", corner=22)
    d = np.hypot(g.X - c + 0.5, g.Z - c + 0.5)
    top = (g.Y >= 2) & (g.Y < 4) & g.solid
    for r0 in (37, 29, 21):
        g.paint(top & (d >= r0) & (d < r0 + 2), p["ring"])
    g.paint(top & (d >= 35.5) & (d < 36.5), "snow")
    ang = np.arctan2(g.Z - c + 0.5, g.X - c + 0.5)
    for k in range(4):
        g.paint(top & (np.abs(np.sin(ang - k * 1.5708)) * d < 2.5) & (np.cos(ang - k * 1.5708) > 0) & (d > 19), p["spoke"])
    g.paint(top & (d < 18), p["disc"])
    g.paint(top & (d < 18) & (d >= 16.5), p["ring"])
    g.paint(top & (noise.value2d(80, 80, 4.0, g.seed + 3, octaves=2)[:, None, :] > 0.7) & (d >= 18), "grass")
    if ctx.name.endswith("_C"):
        n = noise.value2d(80, 80, 7.0, g.seed + 4, octaves=2)[:, None, :]
        g.paint(top & (np.abs(n - 0.5) < 0.02), "ice.shade")
    g.paint((g.Y == 3) & (d >= 39) & g.solid, "ice.light")
    for i in range(16):
        a = 6.2832 * i / 16
        facet_shard(g, c + int(round(38.5 * np.cos(a))), c + int(round(38.5 * np.sin(a))), 4, 2, 2, 4, "leaf" if i % 2 else "leaf_alt",
                    lean=(np.cos(a), np.sin(a)), slant=1 if i % 2 else -1)
