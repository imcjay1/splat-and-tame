"""Pastel stream tile: a candy-ground tile (16 x 16 studs, walkable top at 4 studs) with an 8-stud channel running along Z,
biscuit banks stepping down to a sugar bed and a Glass water layer (the palette's water: aqua, chocolate river on candy_c,
lemonade on candy_d). A is straight, B meanders. The channel is at the same place on every tile edge, so tiles join end to
end (rotate 90 degrees for X)."""
from _helpers_candy import *

META = {
    "name": "C_Stream",
    "category": "tile",
    "tags": ["candy", "water", "tileable"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (32, 8, 32), "ground_y": 8, "closed": ["-x", "+x"],
    "budget": 1200,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    X, Z = g.X[:, 0, :] + 0.5, g.Z[:, 0, :] + 0.5
    centre = 16 + (3.0 * np.sin(2 * np.pi * Z / 32) if ctx.params["variant"] == "B" else 0.0)
    d = np.abs(X - centre)
    wmask = d <= 7
    shelf = (d > 7) & (d <= 9)
    top = np.full(X.shape, 8)
    top[shelf] = 6
    top[wmask] = 3
    Y = g.Y
    t3 = top[:, None, :]
    g.fill(Y < t3, "soil")
    g.fill((Y < t3) & (Y >= t3 - 2) & (t3 == 8), "grass")
    g.fill((Y < t3) & (Y >= t3 - 2) & (t3 == 6), BISCUIT)
    g.fill((Y < t3) & (Y >= t3 - 1) & (t3 == 3), "soil.shade")
    g.fill((t3 == 3) & (Y == 2), CREAM)
    g.fill(wmask[:, None, :] & (Y >= 3) & (Y < 6), "water")
    g.paint((t3 == 8) & (Y == 7) & np.broadcast_to(((d > 9) & (d <= 11))[:, None, :], g.shape), "grass.light")
    g.paint(g.solid & (Y == 0), "soil.shade")
