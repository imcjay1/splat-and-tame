"""M_PortalCrystal: Glassreach's hub portal, 24 x 29 x 6 studs: ice spires carrying an arch that is in pieces. Seven shards
float over the gap and pull themselves together when a player comes. No candy pink anywhere: ice blue, lilac and white.
Players arrive from +Z. Parts: Body (with the pane), Shard (seven, set round the arch by MachineLogic), Heart."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_PortalCrystal", PORTAL, ["Body", "Shard", "Heart"], budget=2600, palettes=["crystal_a"])
MACHINE = {
    "kind": "PortalCrystal", "radius": 150, "cost": 2, "palette": "crystal_a",
    "parts": [{"n": "Body"}, {"n": "Heart", "j": (24, 49, 9)}] + [{"n": "Shard", "i": i, "j": (24, 34, 6)} for i in range(1, 8)],
    "spots": {"crown": (24, 49, 10)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        for s in (0, 1):
            x0 = 0 if s == 0 else 34
            g.chamfer_box(x0, 0, 0, x0 + 14, 4, 12, "rock", corner=3)
            g.chamfer_box(x0 + 1, 4, 1, x0 + 13, 6, 11, "snow", corner=3)
            out, inn = (4, 10) if s == 0 else (43, 37)
            # a tall spire by the passage, a middle one, and small ones in front: every one a real crystal
            for x, z, h, r, a, b in ((inn, 6, 33, 3.6, "ice", "snow"), (out, 6, 24, 3.0, "leaf_alt", "ice.light"), ((out + inn) / 2, 9, 15, 2.2, "ice.shade", "ice"),
                                     (out - (1 if s == 0 else -1), 10, 9, 1.6, "ice", "snow"), ((out + inn) / 2, 2.5, 13, 2.0, "leaf_alt", "ice.light")):
                gem(g, x, z, 5, h, r, a, b)
                cx = x
                near = (np.abs(g.X + 0.5 - cx) <= r) & (np.abs(g.Z + 0.5 - z) <= r) & (g.Y >= 5) & (g.Y < 5 + h - 2)
                g.paint(near & g.is_(a) & (g.X + 0.5 < cx - r * 0.35), (a + ".light") if a in ("ice", "leaf_alt") else "ice")
        g.box(14, 0, 0, 34, 2, 12, "rock.light")
        for x in (12, 35):                                                # lit veins either side of the way in
            g.box(x, 9, 11, x + 1, 13, 12, "glow")
        g.fill(R(g, 0, 0, 0, 48, 58, 12) & opening(g) & g.is_any("ice", "ice.light", "ice.shade", "snow", "leaf_alt", "leaf_alt.light"), None)
        pane(g)
    elif v == "Shard":                                                    # the keystone's place; the others are turned round the arch
        for k in range(9):
            w = 3 if 2 <= k <= 6 else (2 if k in (1, 7) else 1)
            g.box(24 - w, 46 + k, 6 - min(3, w + 1), 24 + w, 47 + k, 6 + min(3, w + 1), "ice" if k < 6 else "ice.light")
        g.paint(g.solid & (g.X < 23), "ice.light")
        g.paint(g.solid & (g.X >= 26), "leaf_alt")
        g.box(23, 49, 9, 25, 51, 9, "glow")
    else:
        gem(g, 24, 9, 46, 6, 1.8, "glow", None)
