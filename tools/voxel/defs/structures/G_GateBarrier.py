"""G_GateBarrier: the paint wall that fills a gate passage until the stage is unlocked (created client-side, set
Transparency about 0.25 and CanCollide true locally). A 1-voxel sheet painted as a splatter wall: base paint in the
island accent colour, bigger blobs in two companion colours and drips running off the bottom edge. All colour is in the
atlas, so the mesh is a handful of triangles. Footprint 16 x 0.5 x 20 studs; anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "G_GateBarrier",
    "category": "prop",
    "tags": ["gate", "barrier", "client"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 40, 1),
    "budget": 200,
    "variants": {"A": {}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    g.box(0, 0, 0, W, Hh, 1, "accent")
    X, Y = g.X[:, :, 0], g.Y[:, :, 0]
    n1 = noise.value2d(W, Hh, 7.0, g.seed + 1, octaves=2)
    n2 = noise.value2d(W, Hh, 5.0, g.seed + 2, octaves=2)
    n3 = noise.value2d(W, Hh, 9.0, g.seed + 3)
    flat = g.data[:, :, 0].copy()
    layer = np.zeros((W, Hh), dtype=object)
    sel = np.full((W, Hh), "accent", dtype=object)
    sel[n3 > 0.62] = "accent.light"
    sel[n3 < 0.30] = "accent.shade"
    sel[n1 > 0.68] = "flower_a"
    sel[n2 > 0.70] = "flower_b"
    sel[(n2 > 0.78) & (n1 > 0.55)] = "trim"
    for x in range(W):
        for y in range(Hh):
            g.set(x, y, 0, str(sel[x, y]))
    # drips: ragged bottom edge, cut away so the sheet looks wet
    for x in range(W):
        h = H(g, np.array([x]), np.array([0]), 0, 5)[0]
        cut = 0 if h < 0.5 else int(1 + h * 5)
        g.box(x, 0, 0, x + 1, cut, 1, None)
    # and a rim of darker paint on the left and right edges
    g.paint((g.X < 1) | (g.X >= W - 1), "accent.shade")
