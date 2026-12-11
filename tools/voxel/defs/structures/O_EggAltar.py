"""O_EggAltar_A: egg altar, 6 x 6 x 8 studs. A two-step stone dais with four rune studs (Neon, tiny), a woven nest
of straw and a big speckled egg in the island's cream and accent colours. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_EggAltar",
    "category": "prop",
    "tags": ["altar", "interactable", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (12, 18, 12),
    "budget": 900,
    "variants": {"A": {}},
}


def build(g, ctx):
    c = 6.0
    r = np.sqrt((g.X + 0.5 - c) ** 2 + (g.Z + 0.5 - c) ** 2)
    g.fill((r < 5.9) & (g.Y < 2), "stone")
    g.fill((r < 4.9) & (g.Y >= 2) & (g.Y < 4), "stone")
    st = g.is_("stone")
    wedge = ((np.arctan2(g.Z + 0.5 - c, g.X + 0.5 - c) + np.pi) / (2 * np.pi) * 12).astype(int)
    g.paint(st & (wedge % 2 == 0), "stone.light")
    g.paint(st & (g.Y < 1), "stone.shade")
    g.paint(st & (g.Y == 3), "stone.light")
    # nest: a ring of straw with a dip in the middle
    g.fill((r < 4.4) & (g.Y >= 4) & (g.Y < 6), "path")
    g.fill((r < 2.6) & (g.Y >= 5) & (g.Y < 6), None)
    nest = g.is_("path")
    rr = H(g, g.X, g.Y, g.Z, 81)
    g.paint(nest & (rr < 0.3), "path.shade")
    g.paint(nest & (rr > 0.85), "cloth")
    # the egg
    g.ellipsoid(c, 10.5, c, 3.2, 4.6, 3.2, "trim")
    egg = g.is_("trim")
    sp = noise.value3d(g.shape, 2.5, g.seed + 3, octaves=1)
    g.paint(egg & (sp > 0.72), "accent")
    g.paint(egg & (sp < 0.2), "accent.light")
    g.paint(egg & (g.Y > 13) & (g.Y < 15), "trim")
    g.paint(egg & (H(g, g.X, g.Y, g.Z, 82) > 0.93), "flower_a")
    # four rune studs on the dais step
    for dx, dz in ((0, -4), (0, 4), (-4, 0), (4, 0)):
        x, z = int(c + dx - (0 if dx >= 0 else 0) - (1 if dx < 0 else 0) + (0 if dx else 0)), int(c + dz - (1 if dz < 0 else 0))
        g.set(int(c + dx * 0.95 - (0.5 if dx < 0 else 0)), 3, int(c + dz * 0.95 - (0.5 if dz < 0 else 0)), "glow")
