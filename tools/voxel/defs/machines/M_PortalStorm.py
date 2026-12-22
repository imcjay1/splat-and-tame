"""M_PortalStorm: Thunderhead's hub portal, 24 x 29 x 6 studs: an iron gate under pressure. The coils on the towers squeeze,
the needle on the big dial climbs into the red, the two valves lift and the whole gate sighs. Players arrive from +Z.
Parts: Body (with the pane and the dial), Needle, Coil (two), Valve (two)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_PortalStorm", PORTAL, ["Body", "Needle", "Coil", "Valve"], budget=2600, palettes=["storm_a"])
MACHINE = {
    "kind": "PortalStorm", "radius": 150, "cost": 2, "palette": "storm_a",
    "parts": [{"n": "Body"}, {"n": "Needle", "j": (24, 49, 11)},
              {"n": "Coil", "i": 1, "j": (7, 36, 6)}, {"n": "Coil", "i": 2, "j": (41, 36, 6), "at": [17, 0, 0, 0]},
              {"n": "Valve", "i": 1, "j": (7, 48, 6)}, {"n": "Valve", "i": 2, "j": (41, 48, 6), "at": [17, 0, 0, 0]}],
    "spots": {"valve1": (7, 49, 6), "valve2": (41, 49, 6)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        for x0 in (0, 34):
            g.chamfer_box(x0, 0, 0, x0 + 14, 5, 12, "rock", corner=2)
            g.chamfer_box(x0 + 1, 5, 1, x0 + 13, 32, 11, "roof", corner=2)
            for y in (5, 14, 23, 30):
                g.chamfer_box(x0 + 1, y, 1, x0 + 13, y + 2, 11, "metal", corner=2)
                for x in range(x0 + 3, x0 + 12, 3):
                    for z in (0, 11):
                        g.box(x, y, z, x + 1, y + 1, z + 1, "accent")
            for y0 in (8, 17):                                            # a lit amber window on each storey
                for z in (0, 10):
                    g.box(x0 + 5, y0, z, x0 + 9, y0 + 4, z + 2, "metal.shade")
                    g.box(x0 + 6, y0 + 1, 0 if z == 0 else 11, x0 + 8, y0 + 3, 1 if z == 0 else 12, "window")
            g.chamfer_box(x0, 32, 0, x0 + 14, 35, 12, "metal.light", corner=2)
            g.box(x0 + 5, 35, 4, x0 + 9, 47, 8, "metal")                  # the pipe the coils squeeze
            g.chamfer_box(x0 + 3, 46, 2, x0 + 11, 48, 10, "accent.shade", corner=1)
        arch = (np.hypot((g.X + 0.5 - 24) / 14.5, np.maximum(g.Y + 0.5 - 34, 0) / 16.0) <= 1) & (g.Y >= 33) & (g.Z >= 1) & (g.Z < 11)
        g.fill(arch & ~g.solid, "roof")
        ang = np.degrees(np.arctan2(g.Y + 0.5 - 34, g.X + 0.5 - 24))
        g.paint(arch & g.is_("roof") & ((ang // 18).astype(int) % 2 == 0), "metal")
        g.fill(opening(g), None)
        # the dial on the crown: teal is calm, yellow is weather, red is trouble; the same face behind
        dx, dy = g.X + 0.5 - 24, g.Y + 0.5 - 49
        r, a = np.hypot(dx, dy), np.degrees(np.arctan2(dy, dx))
        g.fill((r <= 8.0) & (g.Z >= 1) & (g.Z < 11), "metal")
        g.fill((r <= 8.0) & (r > 6.6) & ((g.Z == 0) | (g.Z == 11)), "accent")
        for z in (1, 10):
            g.paint((r <= 6.6) & (g.Z == z), "trim")
            arc = (r <= 6.6) & (r > 4.4) & (g.Z == z) & (dy > -3)
            aa = a if z == 10 else 180 - a
            aa = (aa + 360) % 360
            g.paint(arc & ((aa > 115) & (aa < 230)), "accent2")
            g.paint(arc & (aa >= 65) & (aa <= 115), "accent")
            g.paint(arc & ((aa < 65) | (aa > 320)), "berry")
        g.box(14, 0, 0, 34, 2, 12, "rock.light")
        pane(g)
    elif v == "Coil":
        for k, r in enumerate((4.6, 3.8, 3.0)):
            g.fill(disc(g, "y", 7, 6, r, 36 + k * 3, 38 + k * 3, inner=r - 1.6), "accent2" if k % 2 == 0 else "accent2.light")
    elif v == "Needle":
        g.box(23, 48, 11, 25, 54, 12, "ink")                              # drawn pointing straight up
        g.box(23, 53, 11, 25, 55, 12, "berry")
        g.fill(disc(g, "z", 24, 49, 1.6, 10, 12), "ink")
    else:
        g.chamfer_box(3, 48, 2, 11, 50, 10, "accent", corner=1)
        g.box(5, 50, 4, 9, 52, 8, "accent.light")
        g.box(6, 44, 5, 8, 48, 7, "metal.light")                          # the stem that shows when it lifts
