"""Broken airship hull: a plank gondola run aground, ribs showing through a torn top, a round window, a snapped
propeller and shreds of yellow envelope cloth. About 24 x 14 x 14 studs. Variants A whole-ish hull, B snapped bow, C
stern with the propeller. Front is -Z; hull runs along X. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_AirshipHull", "category": "building", "tags": ["storm", "decor", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (52, 34, 30), "budget": 4000,
    "variants": {"A": {"kind": "hull"}, "B": {"kind": "bow"}, "C": {"kind": "stern"}},
}


def build(g, ctx):
    k = ctx.params["kind"]
    L0, L1 = (4, 44) if k == "hull" else ((12, 48) if k == "bow" else (4, 38))
    for y in range(1, 22):
        wd = int(round(5 + 8 * np.sin(min(1.0, y / 14.0) * 1.5708)))
        sh = max(0, 3 - y // 3)
        x0, x1 = L0 + sh * 2, L1 - sh
        g.chamfer_box(x0, y, 15 - wd, x1, y + 1, 15 + wd, "wood", corner=max(1, wd // 3))
        g.box(x0 + 2, y, 15 - wd + 2, x1 - 2, y + 1, 15 + wd - 2, None) if y > 4 else None
    g.box(L0 + 4, 4, 11, L1 - 2, 5, 19, "wood.shade")
    g.planks(g.is_("wood"), ("wood", "wood.light", "wood", "wood.shade"), width=1, axis="y")
    for x in range(L0 + 6, L1 - 3, 6):
        g.box(x, 5, 3, x + 1, 22, 5, "bark"); g.box(x, 5, 25, x + 1, 22, 27, "bark")
    g.box(L0, 12, 14, L0 + 2, 18, 16, "bark")
    # torn top edge
    rng = ctx.rng
    for x in range(L0, L1, 2):
        cut = int(rng.integers(0, 6))
        g.box(x, 22 - cut, 0, x + 2, 22, 30, None)
    g.box(0, 22, 0, 52, 34, 30, None)
    # portholes
    for x in (14, 24, 34):
        if L0 + 4 < x < L1 - 4:
            g.box(x, 11, 2, x + 3, 14, 3, "window"); g.box(x - 1, 10, 1, x + 4, 11, 2, "metal"); g.box(x - 1, 14, 1, x + 4, 15, 2, "metal")
    g.box(L1 - 2, 6, 12, L1 + 3, 10, 18, "wood") if k != "stern" else None
    if k in ("hull", "stern"):
        px = L0 - 1
        g.box(px - 3, 13, 13, px, 16, 17, "metal")
        for (dy, dz) in ((7, 0), (-7, 0), (0, 7), (0, -7)):
            for t in range(1, 8):
                g.box(px - 3, 14 + int(dy * t / 7) - 1, 15 + int(dz * t / 7) - 1, px - 2, 14 + int(dy * t / 7) + 1, 15 + int(dz * t / 7) + 1, "metal.light" if t < 6 else "accent")
    for (x, z, h) in ((20, 4, 8), (30, 24, 10), (14, 26, 7)):
        g.box(x, 14, z, x + 6, 14 + h, z + 1, "accent")
        g.box(x + 2, 14 + h, z, x + 5, 14 + h + 2, z + 1, "accent.shade")
    g.patches(g.is_any("wood", "wood.light") & (g.Y < 7), "grass", scale=3, threshold=0.5)
