"""M_StoreA: the hero store podium, 14 x 14 studs with a 3 stud stage: for one rare pet or egg up to 14 studs tall. The
stage turns, two spotlights sweep across the item, and paint drops drift up round it. Front faces -Z. Parts: Body, Turn,
Rim (Neon, chases round), Lamp (two), DropA and DropB (three of each)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_StoreA", (32, 16, 32), ["Body", "Turn", "Rim", "Lamp", "DropA", "DropB"], budget=2600)
MACHINE = {
    "kind": "StoreA", "radius": 150, "cost": 2,
    "parts": [{"n": "Body"}, {"n": "Turn", "j": (16, 5, 16)}, {"n": "Rim", "j": (16, 5, 16)},
              {"n": "Lamp", "i": 1, "j": (4, 9, 5)}, {"n": "Lamp", "i": 2, "j": (28, 9, 5), "at": [12, 0, 0, 0]}]
             + [{"n": n, "i": i, "j": (16, 6, 16)} for i, n in enumerate(("DropA", "DropB", "DropA", "DropB", "DropA", "DropB"), 1)],
    "mount": (16, 7, 16), "mountParent": "Turn",
    "spots": {"lamp1": (4, 10, 6), "lamp2": (28, 10, 6), "item": (16, 18, 16)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        octagon(g, 16, 16, 15.6, 0, 1, "ink.light")
        octagon(g, 16, 16, 15.6, 1, 2, "gold")
        octagon(g, 16, 16, 14.0, 2, 5, "accent")
        octagon(g, 16, 16, 14.0, 4, 5, "accent.light")
        octagon(g, 16, 16, 12.6, 5, 6, "gold")
        g.fill(disc(g, "y", 16, 16, 10.4, 5, 6), "ink.light")
        for x in (8, 11, 15, 19, 22):                                     # cream paint pours over the front lip
            h = {8: 2, 11: 1, 15: 3, 19: 2, 22: 1}[x]
            g.box(x, 5 - h, 1, x + 2, 5, 3, "trim")
        g.box(8, 4, 1, 24, 5, 3, "trim")
        for x in (2, 26):                                                 # lamp posts
            g.box(x, 0, 3, x + 4, 2, 7, "ink.light")
            g.box(x + 1, 2, 4, x + 3, 8, 6, "gold.dark")
    elif v == "Turn":
        g.fill(disc(g, "y", 16, 16, 9.8, 5, 7), "trim")
        g.fill(disc(g, "y", 16, 16, 9.8, 5, 6), "gold")
        a = ((np.arctan2(g.Z + 0.5 - 16, g.X + 0.5 - 16) + np.pi) / (np.pi / 6)).astype(int)
        d = np.hypot(g.X + 0.5 - 16, g.Z + 0.5 - 16)
        g.paint((g.Y == 6) & (a % 2 == 0) & (d < 8.8), "accent.light")
        splat(g, "y", 16, 16, 5.2, 6, 7, "accent", seed=0.6)
    elif v == "Rim":
        m = disc(g, "y", 16, 16, 12.4, 6, 7, inner=11.0)
        a = ((np.arctan2(g.Z + 0.5 - 16, g.X + 0.5 - 16) + np.pi) / (np.pi / 8)).astype(int)
        g.fill(m & (a % 2 == 0), "glow")
    elif v == "Lamp":
        g.box(2, 8, 3, 6, 12, 7, "ink.light")
        g.box(1, 9, 4, 7, 10, 6, "gold")
        g.box(2, 8, 7, 6, 12, 8, "gold")
        g.box(3, 9, 8, 5, 11, 9, "glow")
        g.box(2, 12, 3, 6, 13, 7, "accent")
    else:
        role = "accent" if v == "DropA" else "accent2"
        g.box(15, 6, 15, 17, 8, 17, role)
        g.box(15, 8, 15, 16, 9, 16, role + ".light")
