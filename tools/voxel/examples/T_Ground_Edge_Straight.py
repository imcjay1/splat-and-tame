"""T_Ground_Edge_Straight: island rim tile (T tier, 16 x 16 studs, 14 tall). The front (-Z) is the drop: a grass lip
that overhangs the soil by one voxel with hand-placed drips, then a soil band, then two rock bands that step back as
they go down (each ledge has a lit top), ending in a shaded foot. Bands are clean and separate so the cliff reads
from across a stage instead of turning to mud. X sides are closed for chaining; variants change the drip rhythm."""
import numpy as np

META = {
    "tier": "T",
    "tags": ["ground", "walkable", "edge", "tileable-x"],
    "palettes": ["meadow_a", "candy_a", "crystal_a", "storm_a"],
    "size": (16, 14, 16),
    "ground_y": 14,
    "closed": ["+x", "-x"],
    "preview_tile": (3, 1),
    "variants": {
        "A": {"drips": [(1, 2, 2), (5, 1, 1), (9, 2, 3), (13, 1, 2)], "jog": [0, 0, 1, 1, 0, 0, 0, 1, 1, 1, 0, 0, 1, 1, 0, 0]},
        "B": {"drips": [(2, 1, 3), (7, 2, 1), (11, 1, 2), (14, 1, 1)], "jog": [1, 1, 0, 0, 0, 1, 1, 0, 0, 0, 1, 1, 1, 0, 0, 1]},
    },
}

# (y0, y1, front z, role) from the top down; the front steps back as the bands go down
BANDS = [(12, 14, 0, "grass"), (9, 12, 1, "soil"), (6, 9, 2, "rock"), (3, 6, 3, "rock"), (0, 3, 5, "rock.shade")]


def build(g, ctx):
    W, H, D = g.shape
    jog = np.array(ctx.params["jog"])  # per-column extra setback on the lower rock band: a hand-drawn edge
    for y0, y1, zf, role in BANDS:
        for x in range(W):
            extra = int(jog[x]) if y1 <= 6 else 0
            g.box(x, y0, zf + extra, x + 1, y1, D, role)
    g.paint((g.Y >= 9) & (g.Y < 12) & (g.Z >= 6), "soil.shade")  # inner soil (only seen at a cut) stays darker
    # lit ledge tops where each band steps back, shaded undersides on the lip and the foot
    for y in (8, 5):
        g.paint(g.exposed_top() & (g.Y == y), "rock.light")
    g.paint((g.Y == 12) & (g.Z == 0), "grass.shade")  # underside row of the lip
    g.paint((g.Y == 13) & (g.Z <= 1), "grass.light")  # bright lip edge catches the sun
    # drips: (x, width, length) hanging in front of the soil face
    for x, w, n in ctx.params["drips"]:
        g.box(x, 12 - n, 0, x + w, 12, 1, "grass")
        g.box(x, 12 - n, 0, x + w, 13 - n, 1, "grass.shade")
    # stone flecks in the upper rock band, in a fixed pattern (period 16, so tiles chain)
    for x, y in ((3, 7), (10, 6), (14, 8), (6, 4)):
        g.paint((g.X == x) & (g.Y == y) & g.exposed_side(), "stone")
