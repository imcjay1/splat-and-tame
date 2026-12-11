"""Crash-site hull (multi-piece set with CrashEnvelope and CrashDebris): a long plank airship hull driven bow-first into a
scorched crater, stern thrown up at an angle, ribs showing through a torn deck, a snapped mast with a yellow rag and a bent
propeller at the stern. About 48 x 36 x 24 studs. Variants A, B, C vary the tilt and breakage. Front is -Z; runs along X.
Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

# exempt-span: hero set-piece, S-tier detail needed at eye level
META = {
    "name": "St_CrashHull", "category": "building", "tags": ["exempt-span", "building", "storm", "solid", "landmark"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (96, 72, 48), "budget": 7000,
    "variants": {"A": {"tilt": 0.40, "seed": 1}, "B": {"tilt": 0.30, "seed": 2}, "C": {"tilt": 0.50, "seed": 3}},
}


def build(g, ctx):
    p = ctx.params; rng = np.random.default_rng(p["seed"] * 7)
    cz = 24
    g.chamfer_box(0, 0, 0, 96, 3, 48, "rock", corner=10)
    g.chamfer_box(2, 3, 6, 40, 5, 42, "scorch", corner=8)
    for x in range(10, 86):
        t = (x - 10) / 76.0
        y0 = 2 + int(t * 76 * p["tilt"] * 0.55)
        hw = int(round(11 - 4 * abs(t - 0.45) * 2 + (0 if t > 0.12 else -4 * (0.12 - t) / 0.12)))
        hh = 14
        g.box(x, y0, cz - hw, x + 1, y0 + 2, cz + hw, "wood")
        top_cut = int(rng.integers(0, 6)) if t < 0.7 else int(rng.integers(0, 3))
        for sgn in (-1, 1):
            zz = cz + sgn * hw - (1 if sgn > 0 else 0)
            g.box(x, y0, zz, x + 1, y0 + hh - top_cut, zz + 1 + (1 if sgn < 0 else 0) - (0), "wood")
            g.box(x, y0, zz - (1 if sgn > 0 else 0), x + 1, y0 + hh - top_cut, zz + 1 + (1 if sgn < 0 else 0), "wood")
        if x % 6 == 0:
            g.box(x, y0, cz - hw - 1, x + 1, y0 + hh - 1, cz - hw, "bark"); g.box(x, y0, cz + hw, x + 1, y0 + hh - 1, cz + hw + 1, "bark")
            g.box(x, y0 + hh - 1, cz - hw, x + 1, y0 + hh, cz + hw + 1, "bark") if rng.random() < 0.5 else None
    g.planks(g.is_("wood"), ("wood", "wood.light", "wood", "wood.shade"), width=1, axis="y")
    for x in (28, 44, 60):                                               # portholes
        t = (x - 10) / 76.0
        y0 = 2 + int(t * 76 * p["tilt"] * 0.55)
        hw = int(round(11 - 4 * abs(t - 0.45) * 2))
        g.box(x, y0 + 5, cz - hw - 1, x + 4, y0 + 9, cz - hw + 1, "window"); g.box(x - 1, y0 + 4, cz - hw - 1, x + 5, y0 + 5, cz - hw, "metal")
    # snapped mast and rag
    ty = 2 + int(0.5 * 76 * p["tilt"] * 0.55)
    g.box(46, ty + 2, cz - 1, 49, ty + 30, cz + 2, "bark"); g.box(47, ty + 30, cz - 1, 49, ty + 38, cz + 1, "bark.shade")
    g.box(49, ty + 18, cz, 62, ty + 32, cz + 1, "accent"); g.box(53, ty + 14, cz, 62, ty + 18, cz + 1, "accent.shade")
    # propeller at the stern
    sx, sy = 86, 2 + int(0.97 * 76 * p["tilt"] * 0.55)
    g.box(sx, sy + 4, cz - 2, sx + 4, sy + 9, cz + 2, "metal")
    for (dy, dz) in ((7, 0), (-7, 0), (0, 7), (0, -7)):
        for t in range(1, 8):
            g.box(sx + 2, sy + 6 + int(dy * t / 7) - 1, cz + int(dz * t / 7) - 1, sx + 4, sy + 6 + int(dy * t / 7) + 1, cz + int(dz * t / 7) + 1, "metal.light" if t < 6 else "accent")
    g.paint(g.is_("rock") & g.exposed_top(), "scorch.light")
