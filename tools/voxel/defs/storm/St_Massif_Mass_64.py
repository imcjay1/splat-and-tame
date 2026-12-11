"""Storm massif mass, 64 x 64 studs on the 1-stud tier, 48 high, for Thunderhead's massif cells. The shape is the terrain
kit's island-shell mass (rolling base, eroded mesas, stepped skirts; border height exactly 28, so it joins
T_Massif_Mass_64_C/D and itself flush), re-skinned for the storm: slate strata in cool bands, drifts of dark storm moss on wet
slate low ground and on the skirts, pale wet slate mesa tops with pale glints and a few rain pools, and dark wet streaks
running down the faces. Sides open. Variants A and B are two shapes."""
import os
import sys
from dataclasses import replace

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "terrain"))
from _helpers_v3 import build_mass  # noqa: E402
from voxkit import noise  # noqa: E402

META = {
    "name": "St_Massif_Mass_64", "category": "cliff", "tags": ["terrain", "massif", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"],
    "voxel": 1.0, "size": (64, 48, 64), "ground_y": None, "closed": [], "texture": "unique",
    "variants": {"A": {"shape": "C"}, "B": {"shape": "D"}}, "budget": 4000, "preview_tile": (2, 2),
}


def build(g, ctx):
    shape = ctx.params["shape"]
    build_mass(g, replace(ctx, params=dict(ctx.params, variant=shape)), 64)
    W, H, D = g.shape
    top = g.exposed_top()
    # height of the column top, for "low ground" vs "mesa top"
    ys = np.where(g.solid, np.arange(H)[None, :, None], -1).max(1)
    hb = 28
    low = (ys <= hb + 3)[:, None, :]
    # 1. faces: the terrain strata become slate (rock.shade foot, rock, pale stone bands near the top)
    side = g.solid & ~top
    Y = g.Y
    g.paint(side & (Y < 12), "rock.shade")
    g.paint(side & (Y >= 12) & (Y < 30), "rock")
    g.paint(side & (Y >= 30), "stone.shade")
    band = side & (((Y - 2) % 7) == 0)
    g.paint(band & (Y >= 12), "stone")
    # wet streaks: dark vertical runs under the mesa lips
    streak = noise.hash3(g.X // 2, 0 * g.Y, g.Z // 2, g.seed + 41) < 0.12
    g.paint(side & streak & (Y >= 14), "rock.shade")
    # 2. tops: the low ground is wet slate with drifts of dark storm moss; mesa tops are pale wet slate with glints
    moss = noise.value2d(W, D, 10.0, g.seed + 5, octaves=2)[:, None, :]
    g.paint(top & low, "stone.shade")
    g.paint(top & low & (moss > 0.5), "grass.shade")
    g.paint(top & low & (moss > 0.62), "grass")
    g.paint(top & low & (moss < 0.28), "rock.light")
    hi = top & ~low
    g.paint(hi, "stone")
    wet = noise.value2d(W, D, 6.0, g.seed + 7, octaves=2)[:, None, :]
    g.paint(hi & (wet > 0.58), "rock.light")
    g.paint(hi & (wet < 0.25), "stone.light")
    # moss drifts creeping onto the skirts (one voxel down the sides from mossy tops)
    drip = np.zeros_like(top)
    drip[:, :-1, :] = g.is_("grass")[:, 1:, :]
    g.paint(drip & side & (noise.hash3(g.X, g.Y, g.Z, g.seed + 3) < 0.5), "grass.shade")
    # 3. rain pools: shallow water in the flattest mesa tops, at most four per mass (one water part)
    rng = np.random.default_rng(g.seed + 77)
    n = 0
    for _ in range(60):
        if n >= 4:
            break
        x, z = int(rng.integers(8, W - 10)), int(rng.integers(8, D - 10))
        w, d = int(rng.integers(3, 6)), int(rng.integers(2, 5))
        patch = ys[x - 1:x + w + 1, z - 1:z + d + 1]
        if patch.min() != patch.max() or patch.min() <= hb + 3:
            continue
        y = int(patch.min())
        g.box(x, y, z, x + w, y + 1, z + d, None)
        g.box(x, y - 1, z, x + w, y, z + d, "water")
        n += 1
