"""Waterfall: 8 wide x 4 deep x 32 high studs. A rock back wall with side cheeks, a stepped fall of translucent water (Glass)
that kicks out over four ledges, and a foam-lipped plunge ledge at the foot. Back is +Z, water faces -Z. Stacks with itself
vertically (closed +y). Variant B shifts the ledge heights and widens the cheeks."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

META = {
    "name": "T_Waterfall_8x32", "category": "tile", "tags": ["terrain", "water", "waterfall"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (16, 64, 8), "ground_y": 0, "closed": ["+y"],
    "preview_tile": (1, 1), "variants": {"A": {}, "B": {}}, "budget": 1500,
}

LEDGES = {"A": [(50, 2), (36, 3), (22, 4), (10, 5)], "B": [(52, 3), (38, 2), (24, 4), (8, 6)]}


def build(g, ctx):
    var = ctx.params.get("variant", "A")
    X, Y, Z = g.X, g.Y, g.Z
    W, H, D = g.W, g.H, g.D
    cheek = 2 if var == "A" else 3
    # rock mass: back wall 3 voxels thick at the top, thickening downwards in courses
    back = Z >= D - 3
    cheeks = ((X < cheek) | (X >= W - cheek)) & (Z >= 2)
    g.fill(back | cheeks, "stone")
    # strata bands
    for y0, role in ((0, "rock.shade"), (16, "rock"), (34, "stone"), (50, "rock")):
        g.fill((back | cheeks) & (Y >= y0) & (Y < y0 + 16), role)
    g.speckle(g.is_("stone"), "stone.light", 0.12, seed=4)
    g.speckle(g.is_("rock"), "rock.shade", 0.12, seed=5)
    # ledges: rock steps jutting out, water kicks out over each
    water = np.zeros((W, H, D), bool)
    for top, out in LEDGES[var]:
        ledge = (Y >= top - 4) & (Y < top) & (Z >= D - 3 - out) & (X >= 1) & (X < W - 1)
        g.fill(ledge, "rock")
        g.fill(ledge & (Y == top - 1), "stone.light")
    # water sheet: stepped, each flight thicker as it falls
    bounds = [H] + [t for t, _ in LEDGES[var]] + [0]
    for i in range(len(bounds) - 1):
        hi, lo = bounds[i], bounds[i + 1]
        thick = 1 + i  # sheet thickness grows downwards
        z1 = D - 3
        z0 = z1 - thick
        water |= (Y >= lo) & (Y < hi) & (Z >= z0) & (Z < z1) & (X >= cheek) & (X < W - cheek)
    # plunge pool at the foot: foam lip
    foot = (Y < 3) & (Z < D - 3) & (X >= 1) & (X < W - 1)
    g.fill(foot, "rock.shade")
    water |= (Y >= 3) & (Y < 5) & (Z < D - 3) & (Z >= 2) & (X >= cheek) & (X < W - cheek)
    g.fill(water, "water")
    g.fill(((Y >= 5) & (Y < 6) & (Z >= 1) & (Z < D - 3) & (X >= cheek) & (X < W - cheek)), "snow")
    # grass tufts atop the cheeks
    g.fill(cheeks & (Y >= H - 2), "grass")
    g.fill(back & (Y >= H - 2), "grass.shade")
