"""O_RuinArch_A/B/C: a ruined stone arch (12 x 4 x 14 studs): A = left pillar stands to the springing with a broken arch
stub, right pillar shorter; B = mirror of A with a hanging fragment; C = both pillars broken short with rubble. Mossy,
with ivy painted on. Anchor = bottom centre; walk through along Z."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_RuinArch",
    "category": "gate",
    "tags": ["ruin", "decor", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (24, 28, 8),
    "budget": 1500,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    v = ctx.params["variant"]
    # pillars 6 wide, passage 12 wide; heights by variant
    hl, hr = {"A": (24, 15), "B": (15, 24), "C": (13, 9)}[v]
    for (x0, x1, h) in ((0, 6, hl), (W - 6, W, hr)):
        g.chamfer_box(x0, 0, 0, x1, 2, D, "stone", corner=1)
        g.chamfer_box(x0, 2, 0, x1, h, D, "stone", corner=1)
        g.chamfer_box(x0 - 0, h - 2, 0, x1, h, D, "stone", corner=1) if False else None
    # broken tops: knock steps out of the tops
    for (x0, x1, h) in ((0, 6, hl), (W - 6, W, hr)):
        for x in range(x0, x1):
            cut = int(H(g, np.array([x]), np.array([0]), 0, 91)[0] * 4)
            for z in range(D):
                cz = int(H(g, np.array([x]), np.array([z]), 1, 92)[0] * 3)
                g.box(x, h - cut - cz, z, x + 1, h, z + 1, None)
    # arch stubs growing out of the tall pillar(s)
    def stub(side, h, reach):
        for i in range(reach):
            y = h - 1 - (i * i) // 6
            x = (6 + i) if side == "L" else (W - 7 - i)
            g.box(x, y - 2, 0, x + 1, y + 1, D, "stone")
    if v == "A":
        stub("L", hl, 8)
    elif v == "B":
        stub("R", hr, 8)
        # hanging fragment: a keystone block floating mid span
        g.chamfer_box(W // 2 - 2, 19, 1, W // 2 + 2, 22, D - 1, "stone", corner=1)
    else:
        pass
    stone = g.is_("stone")
    ashlar(g, stone, course=3, lens=(4, 5, 3), roles=("stone", "stone", "stone", "stone.light", "stone.shade"), seed=5)
    # rubble at the foot
    rng = np.random.default_rng(g.seed)
    for _ in range(9 if v != "C" else 16):
        x = int(rng.integers(6, W - 7)) if rng.random() < 0.5 else int(rng.integers(0, W - 2))
        z = int(rng.integers(0, D - 2))
        g.box(x, 0, z, x + 2, 1 + int(rng.integers(0, 2)), z + 2, "stone.shade" if rng.random() < 0.4 else "stone")
    moss(g, g.is_any("stone", "stone.light", "stone.shade"), role="grass", chance=0.10, seed=11)
    g.grass_cap("grass", depth=1, drip=1, drip_chance=0.3, light_chance=0.2, under=("stone", "stone.light", "stone.shade"))
    g.paint(g.is_any("grass", "grass.light", "grass.shade") & (H(g, g.X, g.Y, g.Z, 95) < 0.55), "stone")
    for x in range(1, W - 1, 3):
        if H(g, np.array([x]), np.array([0]), 0, 93)[0] < 0.5:
            top = int(np.max(np.nonzero(g.solid[x, :, 0])[0])) if g.solid[x, :, 0].any() else 0
            ln = 3 + int(H(g, np.array([x]), np.array([1]), 0, 94)[0] * 8)
            for y in range(top, max(1, top - ln), -1):
                if g.data[x, y, 0]:
                    g.set(x, y, 0, "leaf" if (x + y) % 3 else "leaf.shade")
