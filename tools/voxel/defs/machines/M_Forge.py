"""M_Forge: the Fusion Forge, 12 x 10 x 14 studs. Two arms drop two colours of paint into the pot, the ram stamps three
times and one star comes out. Front faces -Z. Parts: Body, Pot (jolts), Core (the glow that climbs), ArmL and BallL (pink),
ArmR and BallR (blue), Ram, Star, Gear (two)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_Forge", (24, 28, 20), ["Body", "Pot", "Core", "ArmL", "ArmR", "BallL", "BallR", "Ram", "Star", "Gear"], budget=2600)
MACHINE = {
    "kind": "Forge", "radius": 130, "cost": 3,
    "parts": [{"n": "Body"}, {"n": "Pot", "j": (12, 5, 9)}, {"n": "Core", "j": (12, 11, 9)},
              {"n": "ArmL", "j": (3, 20, 11)}, {"n": "BallL", "j": (12, 18, 9), "p": "ArmL"},
              {"n": "ArmR", "j": (21, 20, 11)}, {"n": "BallR", "j": (12, 18, 9), "p": "ArmR"},
              {"n": "Ram", "j": (12, 21, 9)}, {"n": "Star", "j": (12, 8, 9)},
              {"n": "Gear", "i": 1, "j": (8, 25, 7)}, {"n": "Gear", "i": 2, "j": (16, 25, 7), "at": [4, 0, 0, 0]}],
    "spots": {"pot": (12, 13, 9), "star": (12, 17, 9)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        g.chamfer_box(0, 0, 0, 24, 2, 20, "stone", corner=3)
        g.chamfer_box(1, 2, 1, 23, 4, 19, "stone.light", corner=3)
        g.chamfer_box(2, 4, 2, 22, 5, 18, "scorch", corner=2)
        g.paint(R(g, 0, 1, 0, 24, 2, 20) & (((g.X + g.Z) // 3) % 2 == 0), "stone.shade")
        for x in (2, 20):                                                 # inlaid paint gutters from tower to pot
            g.box(x if x < 12 else 17, 4, 8, 7 if x < 12 else 22, 5, 10, "accent" if x < 12 else "accent2")
        for x0, role in ((1, "accent"), (19, "accent2")):                 # towers: a tank of each colour
            g.box(x0, 4, 9, x0 + 4, 24, 14, "metal")
            g.box(x0, 7, 8, x0 + 4, 18, 9, role)
            g.box(x0 + 1, 8, 7, x0 + 3, 17, 8, role + ".light")
            for y in (4, 6, 18):
                g.box(x0, y, 8, x0 + 4, y + 1, 14, "gold")
            g.box(x0, 22, 8, x0 + 4, 24, 14, "ink.light")
        g.chamfer_box(0, 23, 7, 24, 28, 15, "orange", corner=1)           # crossbeam
        g.box(4, 24, 7, 20, 27, 8, "ink.light")
        g.box(0, 23, 7, 24, 24, 8, "gold")
        for x in (1, 21):
            g.box(x, 25, 6, x + 2, 27, 7, "gold")
        g.box(9, 22, 7, 15, 25, 12, "metal.shade")                        # ram guide
        # an anvil and three finished stars at the front corners
        g.box(17, 5, 3, 22, 6, 6, "metal.shade")
        g.box(18, 6, 4, 21, 7, 5, "metal.shade")
        g.box(16, 7, 3, 22, 9, 6, "metal.light")
        g.box(3, 5, 3, 7, 6, 6, "gold.dark")
        g.box(4, 6, 3, 6, 7, 6, "gold")
        lit(g, "metal", "orange", foot=False)
    elif v == "Pot":
        for y in range(5, 13):
            r = 5.2 + 0.9 * (1 - abs(y - 9) / 4)
            g.fill(disc(g, "y", 12, 9, r, y, y + 1), "metal.dark")
        g.fill(disc(g, "y", 12, 9, 6.4, 11, 13), "gold")
        g.fill(disc(g, "y", 12, 9, 5.2, 12, 13), None)
        m = disc(g, "y", 12, 9, 5.2, 11, 12)                              # two colours, not yet mixed
        sw = np.sin(np.arctan2(g.Z + 0.5 - 9, g.X + 0.5 - 12) - 0.5 * np.hypot(g.X + 0.5 - 12, g.Z + 0.5 - 9)) > 0
        g.fill(m & sw, "accent")
        g.fill(m & ~sw, "accent2")
        for x in (8, 11, 14):                                             # three windows on the fire
            g.box(x, 7, 2, x + 2, 10, 4, "orange")
            g.box(x, 7, 2, x + 2, 8, 4, "gold")
    elif v == "Core":
        g.fill(disc(g, "y", 12, 9, 4.9, 10, 11), "glow")
    elif v in ("ArmL", "ArmR"):
        g.box(2, 19, 10, 5, 21, 13, "gold")                               # shoulder
        g.box(3, 20, 10, 12, 22, 12, "ink.light")
        g.box(4, 21, 10, 12, 22, 12, "accent" if v == "ArmL" else "accent2")
        g.box(10, 19, 7, 14, 22, 12, "ink.light")
        g.box(11, 18, 8, 13, 19, 10, "gold")                              # nozzle
        if v == "ArmR":
            g.data[:] = g.data[::-1].copy()
    elif v in ("BallL", "BallR"):
        role = "accent" if v == "BallL" else "accent2"
        g.fill(ball(g, 12, 16, 9, 2.3), role)
        g.box(11, 17, 7, 12, 18, 8, role + ".light")
        g.box(11, 14, 6, 13, 15, 8, role + ".shade")
    elif v == "Ram":
        g.box(10, 21, 8, 14, 27, 11, "metal.light")
        g.fill(disc(g, "y", 12, 9, 4.4, 19, 21), "metal")
        g.fill(disc(g, "y", 12, 9, 4.4, 20, 21), "gold")
        g.fill(disc(g, "y", 12, 9, 3.2, 18, 19), "ink.light")
    elif v == "Star":
        bitmap(g, STAR7, 8, 5, 8, 10, {"#": "gold"})
        g.box(11, 7, 7, 12, 9, 8, "gold.light")
        g.paint(R(g, 0, 9, 0, 24, 28, 20) & g.is_("gold"), "gold.light")
    else:
        g.fill(gear(g, "z", 8, 25, 2.6, 6, 5, 7, inner=0), "gold")
        g.box(7, 24, 5, 9, 26, 7, "gold.dark")
        g.box(7, 27, 5, 8, 28, 7, "accent")
