"""Waterfall: 8 wide x 4 deep x 32 high studs. A rock back wall with side cheeks, a stepped fall of translucent water (Glass)
that kicks out over four ledges, and a foam-lipped plunge ledge at the foot. Back is +Z, water faces -Z. Stacks with itself
vertically (closed +y). Variant B shifts the ledge heights and widens the cheeks. Variant C is the END of a fall that
runs off the island into open air (rim falls): the two upper ledges as in A, then the rock pinches out, the sheet narrows
and thins step by step, breaks into droplets that spread as they fall, and a sparse spray cloud (translucent water and
a few foam flecks) thins to nothing at the foot, so the water fades out instead of stopping dead. Use it as the lowest
piece of the stack (compose falls(end=True))."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

META = {
    "name": "T_Waterfall_8x32", "category": "tile", "tags": ["terrain", "water", "waterfall"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (16, 64, 8), "ground_y": 0, "closed": ["+y"],
    "preview_tile": (1, 1), "variants": {"A": {}, "B": {}, "C": {}}, "budget": 1500,
}

LEDGES = {"A": [(50, 2), (36, 3), (22, 4), (10, 5)], "B": [(52, 3), (38, 2), (24, 4), (8, 6)]}


def build_end(g, ctx):
    """Variant C: a taper and a spray ending (see the module docstring). Voxels are half studs: W 16, H 64, D 8."""
    X, Y, Z = g.X, g.Y, g.Z
    W, H, D = g.W, g.H, g.D
    zb = D - 3                                           # front of the back wall
    # rock: wall and cheeks as in A above y 34, then the mass pinches in step by step and ends in a rounded spout at y 10
    inset = np.clip((34 - Y) // 5, 0, 6)                 # voxels lost each side per 5 rows below 34
    wall = (Z >= zb) & (X >= inset) & (X < W - inset) & (Y >= 10 + np.abs(X - (W - 1) / 2).astype(int) // 2)
    cheeks = ((X < 2) | (X >= W - 2)) & (Z >= 2) & (Y >= 34)
    g.fill(wall | cheeks, "stone")
    for y0, role in ((10, "rock.shade"), (22, "rock"), (34, "stone"), (50, "rock")):
        g.fill((wall | cheeks) & (Y >= y0) & (Y < y0 + 12 if y0 < 50 else Y >= y0), role)
    g.speckle(g.is_("stone"), "stone.light", 0.05, seed=4)
    g.speckle(g.is_("rock"), "rock.shade", 0.05, seed=5)
    for top, out in ((50, 2), (36, 3)):                  # the two upper ledges
        ledge = (Y >= top - 4) & (Y < top) & (Z >= zb - out) & (X >= 1) & (X < W - 1)
        g.fill(ledge, "rock")
        g.fill(ledge & (Y == top - 1), "stone.light")
    g.fill(((Y >= H - 2)) & cheeks, "grass")
    g.fill((Z >= zb) & (Y >= H - 2) & (X >= 2) & (X < W - 2), "grass.shade")
    # the sheet: the same stepped flights down to y 36, then it narrows by one voxel a side every 8 rows and thins (3, 2, 1)
    w_in = np.where(Y >= 36, 2, 2 + (36 - Y) // 8)
    thick = np.where(Y >= 36, 1 + (H - Y) // 14, np.where(Y >= 24, 3, np.where(Y >= 16, 2, 1)))
    sheet = (Y >= 14) & (Z >= zb - thick) & (Z < zb) & (X >= w_in) & (X < W - w_in)
    g.fill(sheet, "water")
    # droplets and spray: one-stud cubes (2 voxels) leaving the sheet, spreading and thinning as they fall, a few foam
    # flecks among them. A fixed list, not noise: isolated voxels cost a dozen triangles each. (x, y, z, size, role)
    spray = [(6, 11, 3, 2, "water"), (9, 9, 2, 2, "water"), (4, 7, 2, 2, "water"), (11, 6, 3, 2, "snow"), (7, 4, 1, 2, "water"),
             (2, 4, 3, 2, "water"), (12, 3, 2, 2, "water"), (9, 1, 1, 2, "snow"), (5, 1, 2, 2, "water"), (13, 8, 3, 1, "snow"),
             (3, 10, 4, 1, "water"), (10, 12, 4, 1, "water")]
    for x, y, z, n, role in spray:
        g.box(x, y, z, x + n, y + n, z + n, role)


def build(g, ctx):
    var = ctx.params.get("variant", "A")
    if var == "C":
        return build_end(g, ctx)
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
