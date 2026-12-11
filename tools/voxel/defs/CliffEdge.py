"""Cliff edge: the island rim. Top is flush with the grass ground (grass lip to the very front), the face steps
back as it drops so a ring of these reads as a floating island's tapering underside. Front is -Z (the drop).
Tiles along X: every noise is wrapped with period = width, and the X sides are closed so neighbours join seamlessly.
Put GrassTile behind it (+Z) at the same groundY."""
import numpy as np
from voxkit import noise

META = {
    "name": "CliffEdge",
    "category": "cliff",
    "tags": ["ground", "edge", "tileable-x", "island-rim"],
    "island": "any",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": lambda p, tile: (tile, 40, tile),
    "ground_y": 40,
    "closed": ["+x", "-x"],
    "preview_tile": (3, 1),
}


def build(g, ctx):
    W, H, D = g.shape
    # front line z_front(x, y): stepped taper (3-voxel steps) plus wrapped noise so the face is not a ruler line
    y = np.arange(H)
    t = (H - 1 - (y // 3) * 3) / (H - 1)  # 0 at top, 1 at bottom
    base = 1 + np.floor(9 * t ** 1.5)
    n = noise.value2d(W, H, 5, ctx.seed + 1, octaves=2, period=W)  # (x, y)
    jag = np.round((n - 0.5) * 4).astype(int)
    front = np.clip(base[None, :] + jag, 0, D - 4)  # (W, H)
    front[:, H - 6:] = 0  # soil-and-grass lip reaches the very front, so grass can drip down it
    front[:, H - 9:H - 6] = np.minimum(front[:, H - 9:H - 6], 1)
    solid = g.Z >= front[:, :, None]
    # ledges: a few 1-voxel shelves that stick out a step, where rock layers change
    for ly in (12, 22):
        shelf = (g.Y == ly) & (g.Z >= front[:, :, None] - 1)
        solid |= shelf & (noise.value2d(W, H, 4, ctx.seed + ly, period=W)[:, :, None] > 0.45)
    g.fill(solid, "rock")
    g.strata([(9, "rock.shade"), (17, "rock"), (23, "stone"), (29, "rock"), (H - 2, "soil")],
             wobble=1, scale=5, period=W)
    g.fill(solid & (g.Y >= H - 9), "soil")
    g.speckle(g.is_("soil"), "soil.shade", 0.18)
    g.speckle(g.is_("rock"), "rock.shade", 0.12, seed=2)
    g.speckle(g.is_("stone"), "stone.light", 0.15, seed=3)
    g.grass_cap("grass", depth=2, drip=4, drip_chance=0.6, period=W, under=("soil", "soil.shade"))
    # grass only belongs on the lip: ledges further down the face go back to soil
    g.paint(g.is_any("grass", "grass.light", "grass.shade") & (g.Y < H - 6), "soil")
    top = g.Y == H - 1
    g.patches(top & g.is_("grass"), "grass.light", scale=7, threshold=0.64, period=W)
