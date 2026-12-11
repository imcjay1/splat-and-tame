"""Rock cluster: one big stepped boulder and two smaller ones, mossy on top, darker at the base. Reads as solid
scenery; about 10 x 6 x 8 studs. Anchor = footprint bottom centre."""
import numpy as np

META = {
    "name": "RockCluster",
    "category": "rock",
    "tags": ["rock", "decor", "solid"],
    "island": "any",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (26, 11, 20),
}


def build(g, ctx):
    rock = np.zeros(g.shape, bool)
    # boulders: flattened lumpy ellipsoids sunk into the ground (centre below the top so the base is wide)
    rock |= g.ellipsoid(10.0, 1.0, 10.5, 7.5, 9.5, 6.5, None, wobble=0.14, wobble_scale=3.0)
    rock |= g.ellipsoid(20.5, 0.0, 6.5, 4.5, 6.0, 4.0, None, wobble=0.18, wobble_scale=2.5, seed=ctx.seed + 7)
    rock |= g.ellipsoid(4.0, 0.0, 16.5, 3.5, 4.5, 3.0, None, wobble=0.18, wobble_scale=2.5, seed=ctx.seed + 9)
    # step the silhouette: knock the outer layer back in 2-voxel terraces so it reads as voxel rock, not a blob
    g.fill(rock, "rock")
    g.strata([(2, "rock.shade"), (5, "rock"), (9, "stone"), (99, "rock")], wobble=1, scale=4)
    g.speckle(g.is_("rock"), "rock.shade", 0.15, seed=1)
    g.speckle(g.is_("stone"), "rock", 0.2, seed=2)
    g.speckle(g.is_any("rock", "stone"), "stone.light", 0.06, seed=3)
    # moss: only on the flatter upper tops, in patches, never dripping down the sides (heavy moss read as a bush)
    rocky = ("rock", "stone", "rock.shade", "stone.light")
    tops = g.exposed_top() & g.is_any(*rocky) & (g.Y >= 4)
    flat = tops.copy()
    for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        flat &= np.roll(tops, (dx, dz), axis=(0, 2)) | np.roll(np.roll(tops, -1, axis=1), (dx, dz), axis=(0, 2))
    g.patches(flat, "grass", scale=3.5, threshold=0.38)
    g.speckle(g.is_("grass"), "grass.light", 0.25, seed=4)
