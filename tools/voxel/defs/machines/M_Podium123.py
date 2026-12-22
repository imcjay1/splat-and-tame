"""M_Podium123: the winners' podium in front of the TOP PLAYERS boards, 28 x 15 x 8 studs: gold in the middle, silver on the
left as you look at it, bronze on the right, each with a name plate face and a spot to stand on. Front faces -Z. Parts:
Body, Cannon (two: paint party cannons), Flag (two: they run up their poles after the bang)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_Podium123", (56, 30, 16), ["Body", "Cannon", "Flag"], budget=2200)
MACHINE = {
    "kind": "Podium123", "radius": 120, "cost": 2,
    "parts": [{"n": "Body"}, {"n": "Cannon", "i": 1, "j": (4, 4, 9)},
              {"n": "Cannon", "i": 2, "j": (52, 4, 9), "at": [24, 0, 0, 0]},
              {"n": "Flag", "i": 1, "j": (7.5, 17, 14.5)}, {"n": "Flag", "i": 2, "j": (48.5, 17, 14.5), "at": [20.5, 0, 0, 0]}],
    "spots": {"first": (28, 14, 9), "second": (41, 11, 9), "third": (15, 9, 9), "muzzle1": (4, 11, 9), "muzzle2": (52, 11, 9)},
}


D2 = ["###..", "...#.", ".##..", "#....", "####."]
D3 = ["###..", "...#.", ".##..", "...#.", "###.."]


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        g.chamfer_box(0, 0, 0, 56, 1, 16, "stone.shade", corner=3)
        g.chamfer_box(0, 1, 0, 56, 2, 16, "stone", corner=3)
        for x0, x1, h, base, rows in ((9, 21, 9, "orange", D3), (35, 47, 11, "metal", D2), (21, 35, 14, "gold", DIGITS["1"])):
            g.chamfer_box(x0, 2, 3, x1, h - 1, 15, base if base != "metal" else "metal.light", corner=1)
            g.box(x0, 2, 2, x1, 3, 16, base + ".shade")
            g.chamfer_box(x0, h - 1, 2, x1, h, 16, "trim", corner=1)
            g.box(x0 + 2, h - 1, 4, x1 - 2, h, 14, base if base != "metal" else "metal.light")
            bitmap(g, rows, (x0 + x1) // 2 - 2 - (1 if (x0 + x1) % 2 else 0), h - 1 - len(rows), 2, 3, {"#": "ink"}, flip=True)
            for x, n in ((x0 + 1, 3), (x0 + 2, 1), (x1 - 2, 2)):          # paint running off each step's lip
                g.box(x, h - 1 - n, 2, x + 1, h, 3, "accent" if base != "orange" else "accent2")
        for x in (7, 48):                                                 # flag poles
            g.box(x, 2, 14, x + 1, 28, 15, "trim")
            g.box(x, 28, 14, x + 1, 30, 15, "gold")
    elif v == "Flag":                                                     # a swallow-tailed pennant with a star
        g.box(7, 15, 13, 8, 23, 14, "gold")
        for k, (y0, y1) in enumerate(((15, 23), (15, 23), (15, 23), (15, 23), (15, 23), (15, 18), (15, 17))):
            g.box(6 - k, y0, 13, 7 - k, y1, 14, "accent2" if k % 2 else "accent2.light")
            if k > 4:
                g.box(6 - k, 23 - (y1 - y0), 13, 7 - k, 23, 14, "accent2")
        g.box(3, 18, 12, 5, 20, 13, "gold")
    else:
        g.box(1, 2, 6, 7, 4, 12, "ink.light")
        g.fill(disc(g, "x", 4, 9, 2.0, 0, 1) | disc(g, "x", 4, 9, 2.0, 7, 8), "gold")
        g.box(2, 3, 7, 6, 11, 11, "jelly")
        g.box(2, 10, 7, 6, 11, 11, "gold")
        g.box(2, 5, 7, 6, 6, 11, "trim")
        g.box(2, 7, 7, 6, 8, 11, "jelly_blue")
        g.box(3, 10, 8, 5, 11, 10, "ink")
