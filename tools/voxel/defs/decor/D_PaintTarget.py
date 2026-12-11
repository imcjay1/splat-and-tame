"""Archery-style paint targets on A-frame stands: A single round target, B target peppered with paint splats and a
few arrows, C two boards on hay bales. Face the front (-Z). Rings: trim / flower_a / cloth / gold bullseye."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_PaintTarget", "category": "prop", "tags": ["decor", "target", "paint", "game", "solid"], "island": "any",
        "islands": ISL, "size": lambda p, t: (32, 24, 12) if p["variant"] == "C" else (20, 26, 12),
        "variants": {"A": {}, "B": {}, "C": {}}}

RINGS = [(5.5, "trim"), (4.3, "flower_a"), (3.1, "trim"), (2.0, "cloth"), (0.9, "gold")]


def disc(g, cx, cy, z0, z1, scale=1.0, rings=RINGS):
    d2 = (g.X + .5 - cx) ** 2 + (g.Y + .5 - cy) ** 2
    for r, c in rings:
        g.fill((d2 <= (r * scale) ** 2) & (g.Z >= z0) & (g.Z < z1), c)
    g.paint(g.is_("wood") & (g.Z == z0), "wood.shade")


def frame(g, cx, y1, z, w=9):
    for s in (-1, 1):
        for k in range(y1):
            off = k // 5
            xx = cx + s * (w - 2) - (1 if s > 0 else 0) - s * k // 6 if False else cx + s * (w - 1 - k // 4) - (1 if s > 0 else 0)
            g.box(xx, k, z + 3, xx + 2, k + 1, z + 5, "bark")
    g.box(cx - 2, 3, z + 5, cx + 2, 15, z + 7, "bark")


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    cx = W // 2
    if v in "AB":
        frame(g, cx, 14, 0, 8)
        g.box(cx - 2, 13, 2, cx + 2, 16, 4, "bark")
        g.fill(((g.X + .5 - cx) ** 2 + (g.Y + .5 - 16) ** 2 <= 8.5 ** 2) & (g.Z >= 3) & (g.Z < 5) & (g.Y >= 8), "wood")
        disc(g, cx, 17, 2, 4, 1.0)
        g.set(cx, 25, 3, "gold") if False else None
        if v == "B":
            for x, y, c, r in ((cx - 3, 20, "cloth2", 1.5), (cx + 3, 14, "accent2", 1.6), (cx - 1, 13, "flower_b", 1.2), (cx + 4, 20, "flower_a", 1.3)):
                d2 = (g.X + .5 - x) ** 2 + (g.Y + .5 - y) ** 2
                g.fill((d2 <= r * r) & (g.Z == 1), c)
                g.fill((d2 <= (r * 1.8) ** 2) & (g.Z == 2) & g.is_any("trim", "flower_a", "cloth", "gold") & ((g.X + g.Y) % 2 == 0), c)
            for x, y in ((cx + 1, 18), (cx - 4, 16)):
                g.box(x, y, 0, x + 1, y + 1, 1, "metal"); g.box(x, y, 1, x + 1, y + 1, 6, "wood")
                g.box(x, y - 1, 0, x + 1, y + 2, 1, "cloth")
    else:
        for i, (x0, c) in enumerate(((2, 0), (18, 1))):
            g.chamfer_box(x0, 0, 5, x0 + 12, 8, 11, "gold", corner=1)
            g.paint(g.is_("gold") & ((g.Z + g.Y) % 2 == 0), "gold.shade")
            g.paint(g.is_("gold") & (g.Y == 7), "gold.light")
            g.box(x0 + 5, 8, 6, x0 + 7, 14, 8, "bark")
            g.fill(((g.X + .5 - (x0 + 6)) ** 2 + (g.Y + .5 - 15) ** 2 <= 7 ** 2) & (g.Z >= 3) & (g.Z < 5), "wood")
            disc(g, x0 + 6, 15, 3, 4, 0.85 if i == 0 else 0.7)
            d2 = (g.X + .5 - (x0 + 8)) ** 2 + (g.Y + .5 - 12) ** 2
            g.fill((d2 <= 2.2 ** 2) & (g.Z == 2), ["cloth2", "flower_b"][i])
