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
    "tags": ["gate", "barrier", "client", "exempt-span"],  # exempt-span: a 16 x 20 stud membrane, 0.5 deep (tier F lattice), not a modular piece
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 40, 1),
    "voxel": 0.25,
    "tier": "F",
    "budget": 200,
    "variants": {"A": {}, "Candy": {}, "Crystal": {}, "Storm": {}},
}


def build(g, ctx):
    """Clean membrane: flat accent panel, soft inner border, one big central splat of two blobs and a ring of
    droplets, a few glow dots. Symmetric so World can tint and fade it freely."""
    W, Hh, D = g.shape
    g.box(0, 0, 0, W, Hh, 1, "accent")
    X, Y = g.X[:, :, 0], g.Y[:, :, 0]
    edge = np.minimum(np.minimum(X, W - 1 - X), np.minimum(Y, Hh - 1 - Y))
    g.paint(np.broadcast_to((edge < 2)[:, :, None], g.shape), "accent.shade")
    g.paint(np.broadcast_to(((edge >= 2) & (edge < 3))[:, :, None], g.shape), "accent.light")
    cx, cy = W / 2.0, Hh / 2.0
    dx, dy = X + 0.5 - cx, Y + 0.5 - cy
    r = np.sqrt(dx ** 2 + dy ** 2)
    ang = np.arctan2(dy, dx)
    v = ctx.params["variant"]
    splat = r < 8.5 * (1 + 0.22 * np.cos(ang * 6 + 0.4))
    inner = r < 4.5 * (1 + 0.18 * np.cos(ang * 6 + 0.4))
    if v == "Candy":                              # round swirl lollipop
        splat = r < 9.0
        sw = ((ang / (2 * np.pi) * 3 + r / 9.0 * 1.5) % 1.0)
        inner = splat & (sw < 0.4)
    elif v == "Crystal":                          # faceted diamond
        splat = (np.abs(dx) / 7.0 + np.abs(dy) / 11.0) < 1.0
        inner = (np.abs(dx) / 3.5 + np.abs(dy) / 5.5) < 1.0
    elif v == "Storm":                            # round cloud with a bolt
        splat = r < 9.0
        inner = (np.abs(dx - (dy * 0.5)) < 1.8) & (np.abs(dy) < 8)
    m = np.broadcast_to(splat[:, :, None], g.shape)
    g.paint(m, "accent.light")
    g.paint(np.broadcast_to(inner[:, :, None], g.shape), "trim")
    # droplets on a ring
    for k in range(6):
        a = k * np.pi / 3 + 0.5
        for rad, size in ((12.5, 1.6), ):
            ddx, ddy = dx - rad * np.cos(a), dy - rad * np.sin(a)
            g.paint(np.broadcast_to((np.sqrt(ddx ** 2 + ddy ** 2) < size)[:, :, None], g.shape), "accent.light")
    # glow dots: centre and four diagonals
    for (ox, oy) in ((0, 0), (-5, 5), (5, 5), (-5, -5), (5, -5)):
        x, y = int(cx + ox - (1 if ox < 0 else 0)), int(cy + oy - (1 if oy < 0 else 0))
        g.set(x, y, 0, "glow")


build = build_half(build)
META["size"] = double(META["size"])
