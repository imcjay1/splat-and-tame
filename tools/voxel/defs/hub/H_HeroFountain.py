"""H_HeroFountain_A: the hub's hero centrepiece (pass 5, world/hub5), 24 x 24 studs, 40 tall. A round stone basin with a
walkable rim and water, a stepped rock spire rising out of it with grassy ledges and three falls pouring from a bowl
near the top, and on the summit a giant tamed sky creature: a chubby round body with a paint splat on its belly, a
big head with round eyes and two curled horns, small wings, a gold collar and a curled tail, looking out over the
plots. Replaces H_Fountain_A at the Golden Flock ring (the flock gathers on the plaza ring round it). No Neon. Front
faces -Z. Anchor = bottom centre."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_HeroFountain",
    "category": "prop",
    "tags": ["fountain", "hub", "solid", "landmark"],
    "island": "hub",
    "palettes": ["hub"],
    "size": (48, 80, 48),
    "budget": 5200,
    "variants": {"A": {}},
}


def build(g, ctx):
    c = 24.0
    r = np.hypot(g.X + 0.5 - c, g.Z + 0.5 - c)
    # basin: outer wall, rim, water
    g.fill((r < 23.5) & (g.Y < 4), "stone")
    g.fill((r < 23.5) & (r >= 21.5) & (g.Y >= 4) & (g.Y < 5), "stone.light")
    g.fill((r < 21.5) & (g.Y >= 1) & (g.Y < 4), None)
    g.fill((r < 21.5) & (g.Y == 1), "water.dark")
    g.fill((r < 21.5) & (g.Y == 2), "water")
    # the spire: a stepped, wobbly rock column with grassy ledges
    sp = g.stepped_frustum(c, c, 9.0, 4.5, 1, 50, "rock", wobble=0.1, seed=ctx.seed + 3)
    for y0 in (14, 26, 38):
        g.stepped_frustum(c, c, 7.5 - (y0 - 14) * 0.08, 7.0 - (y0 - 14) * 0.08, y0, y0 + 2, "rock.light")
        g.fill(g.exposed_top() & (g.Y == y0 + 1), "grass")
    g.fill(sp & (g.Y < 10), "rock.dark")
    # bowl at the top of the spire and three falls down it
    g.cylinder(c, c, 7.0, 48, 52, "stone.light")
    g.cylinder(c, c, 5.5, 51, 52, "water.light")
    for a in (0.6, 2.7, 4.8):
        x, z = c + np.cos(a) * 6.5, c + np.sin(a) * 6.5
        for y0, rr in ((3, 9.5), (16, 8.0), (28, 6.8), (40, 5.8)):   # the falls step out with the spire's ledges
            xx, zz = c + np.cos(a) * rr, c + np.sin(a) * rr
            g.box(int(xx) - 1, y0, int(zz) - 1, int(xx) + 1, y0 + 12, int(zz) + 1, "water.light")
    # the creature: body, belly splat, head, eyes, horns, wings, collar, tail
    by = 60
    g.ellipsoid(c, by, c, 9.0, 8.0, 8.5, "accent2.light")
    g.ellipsoid(c, by - 2, c - 6.5, 5.0, 4.5, 2.5, "cloud.light")
    splat = (np.hypot(g.X + 0.5 - (c + 1.5), g.Y + 0.5 - (by - 1)) < 2.6) & (g.Z + 0.5 < c - 7.2)
    g.fill(splat & g.solid, "accent")
    g.ellipsoid(c, by + 11, c - 2, 7.0, 6.0, 6.5, "accent2.light")
    for s in (-1, 1):
        g.box(int(c + s * 3) - 1, by + 11, int(c - 8.5), int(c + s * 3) + 2, by + 14, int(c - 7.5), "ink")
        g.set(int(c + s * 3), by + 13, int(c - 8.5), "cloud.light")
        for k in range(6):                                   # curled horns
            g.box(int(c + s * (4 + k * 0.6)), by + 16 + min(k, 3), int(c - 1 - max(0, k - 3)),
                  int(c + s * (4 + k * 0.6)) + 2, by + 18 + min(k, 3), int(c + 1 - max(0, k - 3)), "gold")
        for k in range(7):                                   # wings, swept back
            g.box(int(c + s * (8 + k)), by + 2 + k // 2, int(c + 1 + k // 2), int(c + s * (8 + k)) + 2,
                  by + 6 + k // 2 - k // 4, int(c + 5 + k // 2), "accent.light" if k % 2 else "accent")
    g.cylinder(c, c - 1, 6.5, by + 5, by + 7, "gold")
    for k in range(10):                                      # tail curling up the back
        t = k / 9
        g.box(int(c - 2 + 4 * t), by - 4 + int(8 * t), int(c + 8 + 3 * np.sin(t * 3)), int(c + 1 + 4 * t),
              by - 2 + int(8 * t), int(c + 11 + 3 * np.sin(t * 3)), "accent2")
    g.box(int(c + 2), by + 4, int(c + 12), int(c + 5), by + 7, int(c + 15), "accent")
