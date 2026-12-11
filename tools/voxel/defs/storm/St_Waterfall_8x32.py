"""Storm waterfall: 8 wide x 4 deep x 32 high studs, the Thunderhead version of T_Waterfall_8x32 (same footprint and
stacking, so the composer's falls() swaps it in). A slate back wall and cheeks in cool bands with moss tufts on top, a
dark, fast water sheet that kicks out over four ledges, a white foam band where it breaks on each ledge, and a churned
foam apron at the foot. Back is +Z, water faces -Z. Stacks with itself vertically (closed +y). B shifts the ledges and
widens the cheeks. No Neon."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_Waterfall_8x32", "category": "tile", "tags": ["terrain", "water", "waterfall"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"],
    "size": (16, 64, 8), "ground_y": 0, "closed": ["+y"], "preview_tile": (1, 1), "budget": 1500,
    "variants": {"A": {"ledges": [(50, 2), (36, 3), (22, 4), (10, 5)], "cheek": 2},
                 "B": {"ledges": [(52, 3), (38, 2), (24, 4), (8, 6)], "cheek": 3}},
}


def build(g, ctx):
    X, Y, Z = g.X, g.Y, g.Z
    W, H, D = g.W, g.H, g.D
    cheek = ctx.params["cheek"]
    ledges = ctx.params["ledges"]
    back = Z >= D - 3
    cheeks = ((X < cheek) | (X >= W - cheek)) & (Z >= 2)
    g.fill(back | cheeks, "rock")
    for y0, role in ((0, "rock.shade"), (16, "rock"), (34, "stone.shade"), (50, "rock")):
        g.fill((back | cheeks) & (Y >= y0) & (Y < y0 + 16), role)
    g.fill((back | cheeks) & ((Y % 8) == 3), "stone")
    water = np.zeros((W, H, D), bool)
    foam = np.zeros((W, H, D), bool)
    for top, out in ledges:
        ledge = (Y >= top - 4) & (Y < top) & (Z >= D - 3 - out) & (X >= 1) & (X < W - 1)
        g.fill(ledge, "rock")
        g.fill(ledge & (Y == top - 1), "stone.light")
        # foam where the sheet breaks on the ledge lip
        foam |= (Y >= top) & (Y < top + 2) & (Z >= D - 3 - out) & (Z < D - 3) & (X >= cheek) & (X < W - cheek)
    bounds = [H] + [t for t, _ in ledges] + [0]
    for i in range(len(bounds) - 1):
        hi, lo = bounds[i], bounds[i + 1]
        thick = 1 + i
        z1 = D - 3
        water |= (Y >= lo) & (Y < hi) & (Z >= z1 - thick) & (Z < z1) & (X >= cheek) & (X < W - cheek)
    foot = (Y < 3) & (Z < D - 3) & (X >= 1) & (X < W - 1)
    g.fill(foot, "rock.shade")
    water |= (Y >= 3) & (Y < 5) & (Z < D - 3) & (Z >= 2) & (X >= cheek) & (X < W - cheek)
    g.fill(water & ~foam, "water")
    g.fill(foam, "snow")
    # churned apron: foam lumps over the plunge, streaks of white running down the sheet
    apron = (Y >= 5) & (Y < 7) & (Z >= 1) & (Z < D - 3) & (X >= cheek) & (X < W - cheek)
    g.fill(apron & (noise.hash3(X, Y, Z, g.seed + 9) < 0.7), "snow")
    streak = water & (Z == D - 4) & (noise.hash3(X, Y // 6, Z, g.seed + 4) < 0.18)
    g.fill(streak & (Y > 8), "cloud")
    g.fill(cheeks & (Y >= H - 2), "grass")
    g.fill(back & (Y >= H - 2), "grass.shade")
