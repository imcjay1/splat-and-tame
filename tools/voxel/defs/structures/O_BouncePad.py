"""O_BouncePad_A: bounce pad, 6 x 6 x 1.5 studs. A fat stepped drum with a springy cushion top in the accent colour,
concentric rings and four chevron arrows pointing up. Walkable (the cushion is the surface). Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_BouncePad",
    "category": "prop",
    "tags": ["bouncepad", "walkable"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (12, 4, 12),
    "ground_y": 4,
    "budget": 300,
    "voxel": 0.25, "tier": "F", "variants": {"A": {}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    c = W / 2.0
    r = np.sqrt((g.X + 0.5 - c) ** 2 + (g.Z + 0.5 - c) ** 2)
    g.fill((r < 5.9) & (g.Y < 2), "stone")                         # drum base
    g.fill((r < 5.2) & (g.Y >= 2) & (g.Y < 4), "accent")           # springy cushion
    base = g.is_("stone")
    wedge = ((np.arctan2(g.Z + 0.5 - c, g.X + 0.5 - c) + np.pi) / (2 * np.pi) * 12).astype(int)
    g.paint(base & (wedge % 2 == 0), "stone.light")
    g.paint(base & (g.Y < 1), "stone.shade")
    cu = g.is_("accent")
    g.paint(cu & (g.Y == 2) & (r > 4.4), "accent.shade")
    g.paint(cu & (g.Y == 3) & (r > 3.4) & (r < 4.4), "accent.light")
    g.paint(cu & (g.Y == 3) & (r < 1.6), "accent.light")
    # four small chevrons (trim) pointing outwards
    for ax, az in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        for k, off in enumerate((0, 1, 0)):
            x = int(c + ax * 2.5 - 0.5 + (az * (k - 1)) + 0.0)
            z = int(c + az * 2.5 - 0.5 + (ax * (k - 1)))
            if k == 1:
                x += ax
                z += az
            g.set(x, 3, z, "trim")


META["size"] = double(META["size"]) if True else META["size"]
build = build_half(build)
