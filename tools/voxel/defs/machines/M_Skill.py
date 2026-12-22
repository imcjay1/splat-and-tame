"""M_Skill: the Skill Shrine, 12 x 12 x 28 studs: three rings of stars that turn like a combination lock round a crystal;
when they line up, the crown star jumps. Parts: Body, Core, Ring1, Ring2, Ring3, Crown."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_Skill", (24, 56, 24), ["Body", "Core", "Ring1", "Ring2", "Ring3", "Node", "Crown"], budget=2600)
RINGS = ((22, 9.6, 3), (31, 7.8, 3), (39, 6.0, 2))                        # y, radius, stars


def nodes():
    """Eight copies of one star, set round the rings and facing outward (Node index = ring * 10 + number)."""
    out = []
    for k, (y, r, n) in enumerate(RINGS):
        for i in range(n):
            a = 2 * np.pi * i / n                                         # yaw 0 faces -Z, the street
            in_, up = (9.6 - r) * 0.5, (y - 22) * 0.5
            out.append({"n": "Node", "i": (k + 1) * 10 + i, "p": f"Ring{k + 1}",
                        "j": (12 - np.sin(a) * r, y + 0.5, 12 - np.cos(a) * r),
                        "at": [round(float(in_ * np.sin(a)), 4), up, round(float(in_ * np.cos(a)), 4), round(360 * i / n, 3)]})
    return out


MACHINE = {
    "kind": "Skill", "radius": 170, "cost": 2,
    "parts": [{"n": "Body"}, {"n": "Core", "j": (12, 26, 12)}, {"n": "Ring1", "j": (12, 22, 12)}, {"n": "Ring2", "j": (12, 31, 12)},
              {"n": "Ring3", "j": (12, 39, 12)}, {"n": "Crown", "j": (12, 46, 12)}] + nodes(),
    "spots": {"crown": (12, 50, 12), "heart": (12, 30, 12)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        octagon(g, 12, 12, 11.7, 0, 2, "stone")
        octagon(g, 12, 12, 10.2, 2, 4, "sky.shade")
        octagon(g, 12, 12, 9.2, 4, 6, "stone.light")
        octagon(g, 12, 12, 9.4, 5, 6, "gold")
        octagon(g, 12, 12, 8.0, 5, 6, "stone.light")
        for sx in (4, 20):                                                # four seed crystals on the step
            for sz in (4, 20):
                gem(g, sx, sz, 2, 9, 1.6, "sky", "sky.light")
        octagon(g, 12, 12, 5.0, 6, 9, "sky.shade")
        octagon(g, 12, 12, 3.6, 9, 14, "stone.light")
        for x, z, dx, dz in ((9, 8, 6, 1), (9, 15, 6, 1), (8, 9, 1, 6), (15, 9, 1, 6)):
            g.box(x + (1 if dx > 1 else 0), 9, z + (1 if dz > 1 else 0), x + dx - (1 if dx > 1 else 0), 13, z + dz - (1 if dz > 1 else 0), "sky")
        octagon(g, 12, 12, 5.0, 14, 16, "gold")
        octagon(g, 12, 12, 3.6, 15, 16, "ink.light")
        for x, z in ((7, 11), (15, 11), (11, 7), (11, 15)):               # claws holding the crystal
            g.box(x, 16, z, x + 2, 19, z + 2, "gold.dark")
    elif v == "Core":
        gem(g, 12, 12, 17, 27, 3.2, "sky", "sky.light")
        m = g.is_("sky")
        g.paint(m & (g.X < 11) & (g.Z < 12), "sky.light")
        g.paint(m & (g.X >= 13) & (g.Z >= 12), "sky.shade")
        g.box(11, 27, 8, 13, 31, 9, "glow")
        g.box(11, 27, 15, 13, 31, 16, "glow")
    elif v in ("Ring1", "Ring2", "Ring3"):
        y, r, n = RINGS[int(v[-1]) - 1]
        g.fill(disc(g, "y", 12, 12, r + 0.4, y, y + 1, inner=r - 0.8), "gold")
    elif v == "Node":
        bitmap(g, STAR7, 9, 19, 1, 4, {"#": "trim"})                      # cream, so it reads off the gold ring; 7 wide: shifted home below
        g.paint(R(g, 0, 0, 3, 24, 56, 4), "gold.shade")
        g.data[8:15] = g.data[9:16].copy()
        g.data[15:17] = 0
        g.box(11, 21, 0, 13, 23, 1, "glow")
    else:
        for w, rows in ((0, STAR9), (1, STAR7)):                          # two depths, so it is a jewel and not a cut-out
            bitmap(g, rows, 7 + w, 46 + w, 11 - w, 13 + w, {"#": "gold"})
        g.box(10, 48, 9, 13, 51, 15, "glow")
