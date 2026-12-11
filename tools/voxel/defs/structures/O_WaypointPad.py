"""O_WaypointPad_A: travel pad. 8 x 8 stud round dais, 1 stud high, F tier (0.25 stud voxels): stepped stone rim, an
inlaid disc with a ring of eight carved rune slots (Neon at the bottom of each groove, about 90 small voxels in total,
never a large face) and a central accent medallion. Colours come from the island palette (accent medallion, glow runes).
Walkable: ground_y = 1 stud. Anchor = pad centre at ground level."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_WaypointPad",
    "category": "prop",
    "tags": ["waypoint", "walkable"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 4, 32),
    "voxel": 0.25,
    "ground_y": 4,
    "budget": 600,
    "variants": {"A": {}},
    "sockets": {"standHere": [0, 1, 0], "note": "functional pad snaps to the same grid; art never relies on it"},
}


def build(g, ctx):
    W, Hh, D = g.shape
    c = W / 2.0
    dx, dz = g.X + 0.5 - c, g.Z + 0.5 - c
    r = np.sqrt(dx ** 2 + dz ** 2)
    ang = np.arctan2(dz, dx)
    # layers: outer rim 0..2 (r < 16), inner step up to the top (r < 13)
    g.fill((r < 15.8) & (g.Y < 2), "stone")
    g.fill((r < 13.4) & (g.Y >= 2) & (g.Y < 4), "stone.light")
    # outer rim: alternating segment blocks (24 wedges), the pad's lower step darker
    wedge = ((ang + np.pi) / (2 * np.pi) * 24).astype(int)
    rim = g.is_any("stone") & (r > 13.0) | (g.is_any("stone") & (g.Y < 2))
    g.paint(rim & (wedge % 2 == 0), "stone.light")
    g.paint(rim & (wedge % 2 == 1), "stone")
    g.paint(rim & (g.Y < 1), "stone.shade")
    # inner floor: ring of path colour between r 5.5 and 9, with a stone medallion in the middle
    g.paint((g.Y == 3) & (r < 13.4) & (r >= 4.6), "stone")
    cob = ((g.X // 2 + g.Z // 2) % 2 == 0)
    g.paint((g.Y == 3) & (r < 11.0) & (r >= 6.0) & cob, "stone.light")
    g.paint((g.Y == 3) & (r < 11.0) & (r >= 6.0) & ~cob, "path")
    g.paint((g.Y == 3) & (r >= 11.0) & (r < 13.4), "stone.shade")
    # centre medallion in the accent colour, with a light star
    g.paint((g.Y == 3) & (r < 4.6), "accent")
    g.paint((g.Y == 3) & (r < 3.2), "accent.light")
    g.paint((g.Y == 3) & (r < 1.6), "accent.shade")
    # eight rune slots on the rim step (r ~ 9), small upright glyphs carved one layer deep, Neon at the bottom
    names = ["fehu", "algiz", "ansuz", "kenaz", "tiwaz", "uruz", "hagal", "nauth"]
    for i in range(8):
        a = i * np.pi / 4
        px, pz = c + 8.7 * np.cos(a), c + 8.7 * np.sin(a)
        for (gx, gy) in rune_cells(names[i], small=True):
            x, z = int(round(px - 1)) + gx, int(round(pz - 2)) + gy
            if 0 <= x < W and 0 <= z < D:
                g.set(x, 3, z, "glow")
    g.paint((g.Y == 3) & (r >= 6.0) & (r < 11.0) & (H(g, g.X, g.Z, 0, 66) < 0.06), "stone.shade")
