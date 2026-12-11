"""Knife ridge: a long slate crest with a razor-sharp stepped spine and jagged teeth, banded in three big colour bands with
bright edge highlights, for Knife Ridge. About 32 x 20 x 12 studs. Variants A straight, B curved, C twin spines. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_KnifeRidge", "category": "cliff", "tags": ["cliff", "storm", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (64, 44, 28), "budget": 3500,
    "variants": {"A": {"k": 0}, "B": {"k": 1}, "C": {"k": 2}},
}


def build(g, ctx):
    W, H, D = g.shape
    k = ctx.params["k"]; rng = ctx.rng
    xs = np.arange(W)
    peak = 20 + 22 * noise.value2d(W, 4, 7.0, g.seed + 5)[:, 0]
    teeth = (rng.integers(0, 3, W // 4 + 1).repeat(4)[:W]) * 3
    peak = np.round((peak + teeth) / 3) * 3
    env = np.clip(np.minimum(xs, W - 1 - xs) / 14.0, 0.25, 1.0)
    hgt = np.zeros((W, D), int)
    zc = D / 2 + (np.round(6 * np.sin(xs / 12.0) / 3) * 3 if k == 1 else 0)
    zz = np.arange(D)[None, :]
    spines = [(zc, 1.0)] if k != 2 else [(zc - 5, 0.9), (zc + 6, 0.7)]
    for (c, sc) in spines:
        c = np.asarray(c, float)[:, None] if np.ndim(c) else c
        hw = 6.5 if k != 2 else 5.0
        prof = np.clip(1 - np.abs(zz - c) / hw, 0, 1) ** 0.9
        hgt = np.maximum(hgt, np.round(prof * (peak * env * sc)[:, None] / 2).astype(int) * 2)
    hgt = np.where(hgt > 0, np.maximum(hgt, 3), 0)
    g.heightfield(hgt, "rock")
    g.strata([(3, "rock.shade"), (14, "rock"), (99, "stone")], wobble=0, scale=6, under=("rock",))
    edge_hi(g, ("stone", "rock"), "stone.light")
    g.paint(g.exposed_top() & (g.Y < 5), "grass")
    bolt(g, 30, 30, 8, 16, seed=3) if False else None
    for x in range(8, W - 8, 15):
        ys = np.where(g.solid[x, :, D // 2 - 1])[0]
        if len(ys):
            for yy in range(int(ys.max()) - 2, max(3, int(ys.max()) - 9), -1):
                g.set(x, yy, int(D // 2 - 1) if False else int(np.where(g.solid[x, yy, :])[0].min()), "glow") if k == 0 and x == 23 else None
