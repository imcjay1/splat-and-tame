"""M_Rebirth: the Rebirth Shrine, 10 x 20 x 6 studs: an hourglass of paint hung in a gold clock ring that turns itself over:
start again, with more. The path side is +Z and both faces are finished. Parts: Body (ring and steps), Glass, Tick (three
gems that click round the ring), Orb (the multiplier star over it)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_Rebirth", (20, 40, 12), ["Body", "Glass", "Tick", "Orb"], budget=1500)
MACHINE = {
    "kind": "Rebirth", "radius": 95, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Glass", "j": (10, 20, 6)}, {"n": "Tick", "j": (10, 20, 6)}, {"n": "Orb", "j": (10, 35, 6)}],
    "spots": {"glass": (10, 20, 8), "orb": (10, 35, 6)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        g.chamfer_box(1, 0, 0, 19, 2, 12, "stone", corner=3)
        g.chamfer_box(2, 2, 1, 18, 4, 11, "stone.light", corner=2)
        g.chamfer_box(3, 4, 2, 17, 7, 10, "sky.shade", corner=2)
        g.chamfer_box(3, 6, 2, 17, 7, 10, "gold", corner=2)
        for z in (1, 10):                                                 # a round arrow in relief: again
            g.fill(disc(g, "z", 10, 4, 2.0, z, z + 1, inner=1.0) & (g.Y >= 2), "accent")
        for s in (0, 1):                                                  # two hands lift the ring
            m = R(g, 1, 7, 4, 5, 13, 8) & (g.X + 0.5 > 5 - (g.Y - 6) * 0.7)
            if s:
                m = m[::-1]
            g.fill(m, "sky")
        g.fill(disc(g, "z", 10, 20, 10.0, 4, 8, inner=8.2) & (g.Y >= 8), "gold")
        g.fill(disc(g, "z", 10, 20, 9.2, 3, 9, inner=8.2) & (g.Y >= 10), "gold.dark")
        g.box(8, 29, 3, 12, 32, 9, "sky")                                 # cap the star floats from
        g.box(8, 31, 3, 12, 32, 9, "gold")
        lit(g, "sky", foot=False)
    elif v == "Glass":
        for y0 in (13, 26):                                               # end plates
            g.fill(disc(g, "y", 10, 6, 4.6, y0, y0 + 1), "gold")
            g.fill(disc(g, "y", 10, 6, 3.2, y0 - 1 if y0 < 20 else y0 + 1, y0 if y0 < 20 else y0 + 2), "gold.dark")
        for k in range(6):
            r = (3.9, 3.9, 3.6, 2.8, 1.9, 1.2)[k]
            for y in (14 + k, 25 - k):
                g.fill(disc(g, "y", 10, 6, r, y, y + 1), "ice.light" if k > 2 else "accent")
        for y in (16, 23):
            g.fill(disc(g, "y", 10, 6, 3.7, y, y + 1), "accent.light")
        for x, z in ((6, 3), (13, 3), (6, 8), (13, 8)):                   # four rods
            g.box(x, 14, z, x + 1, 26, z + 1, "gold.dark")
        g.box(9, 19, 5, 11, 21, 7, "glow")
    elif v == "Tick":
        for a in (90, 210, 330):
            x, y = 10 + 9.2 * np.cos(np.radians(a)), 20 + 9.2 * np.sin(np.radians(a))
            x, y = int(round(x - 1)), int(round(y - 1))
            g.box(x, y, 2, x + 2, y + 2, 10, "accent")
            g.box(x, y + 1, 2, x + 2, y + 2, 10, "accent.light")
    else:
        bitmap(g, STAR7, 7, 32, 5, 7, {"#": "gold"})
        g.data[6:13] = g.data[7:14].copy()
        g.data[13:15] = 0
        g.box(9, 33, 4, 11, 36, 8, "glow")
