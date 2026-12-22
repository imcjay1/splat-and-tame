"""M_Showcase: the showcase stage, 7 x 4 x 7 studs: a turning stage for one animal, a rim that takes its rarity colour (the
Glow part of Rim, recoloured by the client) and four lamps that bow to it in a wave. Front faces -Z. Parts: Body, Turn,
Rim, Lamp (four)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_Showcase", (28, 18, 28), ["Body", "Turn", "Rim", "Lamp"], budget=1100, voxel=0.25)
_L = [(45, 1), (135, 2), (225, 3), (315, 4)]
MACHINE = {
    "kind": "Showcase", "radius": 70, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Turn", "j": (14, 5, 14)}, {"n": "Rim", "j": (14, 4, 14)}]
             + [{"n": "Lamp", "i": i, "j": (14 - 12.2 * float(np.sin(np.radians(a))), 9, 14 - 12.2 * float(np.cos(np.radians(a)))), "at": [0, 0, 0, a]} for a, i in _L],
    "mount": (14, 7, 14), "mountParent": "Turn",
    "spots": {"top": (14, 7, 14)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        octagon(g, 14, 14, 13.6, 0, 2, "stone.shade", step=2)
        octagon(g, 14, 14, 13.0, 2, 4, "stone.light", step=2)
        octagon(g, 14, 14, 13.0, 2, 3, "accent2", step=2)
        g.fill(disc2(g, 14, 14, 10.6, 4, 5), "ink.light")
    elif v == "Turn":
        g.fill(disc2(g, 14, 14, 9.6, 5, 7), "trim")
        g.fill(disc2(g, 14, 14, 9.6, 5, 6), "gold")
        m = disc2(g, 14, 14, 9.6, 6, 7)
        a = ((np.arctan2(g.Z + 0.5 - 14, g.X + 0.5 - 14) + np.pi) / (np.pi / 4)).astype(int)
        g.paint(m & (a % 2 == 0) & (np.hypot(g.X + 0.5 - 14, g.Z + 0.5 - 14) < 8.4), "accent.light")
        splat(g, "y", 14, 14, 4.6, 6, 7, "accent", seed=1.1)
    elif v == "Rim":
        g.fill(disc2(g, 14, 14, 11.6, 4, 5, inner=10.4), "glow")
    else:                                                                 # stands on the rim at -Z, turned round by `at`
        g.box(13, 2, 1, 15, 8, 3, "gold.dark")
        g.box(12, 8, 0, 16, 12, 4, "ink.light")
        g.box(12, 8, 4, 16, 12, 5, "gold")
        g.box(13, 9, 5, 15, 11, 6, "glow")
