"""M_Luck: the Luck stand, 7 x 14 x 5 studs: a four-leaf clover wheel of fortune over a gold cup. It slows, ticks past the
pointer and lands, and a coin jumps out of the cup. The path side is +Z; both faces are finished. Parts: Body, Clover, Flap
(the pointer the leaves tick against), Coin (three, parked in the cup)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_Luck", (16, 30, 10), ["Body", "Clover", "Flap", "Coin"], budget=1100)
MACHINE = {
    "kind": "Luck", "radius": 80, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Clover", "j": (8, 20, 5)}, {"n": "Flap", "j": (8, 29, 5)}]
             + [{"n": "Coin", "i": i, "j": (8, 7.5, 8)} for i in (1, 2, 3)],
    "spots": {"cup": (8, 10, 8)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        g.chamfer_box(1, 0, 0, 15, 2, 10, "stone", corner=2)
        g.chamfer_box(2, 2, 1, 14, 5, 9, "jelly_lime.shade", corner=1)
        g.chamfer_box(2, 4, 1, 14, 5, 9, "gold", corner=1)
        g.box(4, 5, 4, 12, 6, 9, "gold.dark")                             # the cup, brim up, in front of the post
        g.fill(disc(g, "y", 8, 7, 3.4, 6, 10), "gold")
        g.fill(disc(g, "y", 8, 7, 2.4, 9, 10), "scorch")
        g.box(3, 7, 6, 5, 9, 8, "gold.light")
        g.box(11, 7, 6, 13, 9, 8, "gold.light")
        g.box(7, 7, 9, 9, 9, 10, "accent")                                # paint on the brim
        # the wheel behind the clover: striped like a fortune wheel, in a gold rim with bulbs, on two legs
        for x in (2, 12):
            g.box(x, 5, 1, x + 2, 16, 3, "gold.dark")
        dx, dy = g.X + 0.5 - 8, g.Y + 0.5 - 20
        d, a8 = np.hypot(dx, dy), ((np.arctan2(dy, dx) + np.pi + np.pi / 8) / (np.pi / 4)).astype(int)
        g.fill((d <= 7.9) & (g.Z >= 1) & (g.Z < 3), "trim")
        g.paint((d <= 7.9) & (g.Z >= 1) & (g.Z < 3) & (a8 % 2 == 0), "accent")
        g.fill((d <= 8.0) & (d > 6.9) & (g.Z >= 1) & (g.Z < 4), "gold")
        for k in range(8):
            t = np.pi / 8 + k * np.pi / 4
            x, y = int(round(8 + 7.2 * np.cos(t) - 0.5)), int(round(20 + 7.2 * np.sin(t) - 0.5))
            g.box(x, y, 3, x + 1, y + 1, 4, "trim")
        g.box(6, 27, 1, 10, 29, 4, "jelly_lime.shade")
        g.box(7, 19, 0, 9, 21, 1, "gold.dark")
        lit(g, "stone", foot=False)
    elif v == "Clover":
        ax, ay = np.abs(g.X + 0.5 - 8), np.abs(g.Y + 0.5 - 20)
        z = (g.Z >= 4) & (g.Z < 6)
        lobe = lambda p, q, r: (ax - p) ** 2 + (ay - q) ** 2 <= r * r    # noqa: E731
        leaf = (lobe(2.6, 4.6, 1.75) | lobe(4.6, 2.6, 1.75) | ((ax + ay < 7.2) & (np.abs(ax - ay) < 3.2))) & (ax > 0.9) & (ay > 0.9)
        g.fill(leaf & z, "jelly_lime")                                    # hearts on the diagonals, a clear gap between them
        g.paint(leaf & z & (np.abs(ax - ay) < 0.8) & (ax < 4), "jelly_lime.light")
        g.box(7, 14, 4, 9, 19, 5, "leaf")                                 # the stem: the turn reads from it
        g.box(8, 13, 4, 10, 15, 5, "leaf")
        g.fill(disc(g, "z", 8, 20, 1.5, 3, 7), "gold")
    elif v == "Flap":
        g.box(6, 28, 4, 10, 30, 7, "berry")
        g.box(7, 26, 4, 9, 28, 7, "berry")
        g.box(7, 25, 5, 9, 26, 6, "berry.dark")
    else:
        g.fill(disc(g, "z", 8, 7.5, 2.1, 7, 8.5), "gold")
        g.box(7, 7, 7, 9, 8, 8, "gold.dark")
