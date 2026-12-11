"""Sprinkle scatter: loose candy sprinkles and sugar pearls lying on the ground (the Sprinkle Landing beach, or any
bare floor). 12 x 12 studs, half a stud thick, so it lays over a ground tile like a decal. Variants A sparse, B dense,
C sparse with sugar pearls. Anchor = patch centre."""
from _helpers_candy import *

META = {
    "name": "C_SprinkleScatter",
    "category": "prop",
    "tags": ["candy", "decor", "decal"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (24, 2, 24),
    "variants": {"A": {"n": 20, "pearl": 0}, "B": {"n": 40, "pearl": 0}, "C": {"n": 16, "pearl": 7}},
}


def build(g, ctx):
    W, H, D = g.shape
    rng = ctx.rng
    taken = np.zeros((W, D), bool)
    roles = [PINK, MINT, LEMON, LILAC, BLUE, ORANGE]

    def place(w, d, role):
        for _ in range(40):
            x, z = int(rng.integers(1, W - w)), int(rng.integers(1, D - d))
            if not taken[max(0, x - 1):x + w + 1, max(0, z - 1):z + d + 1].any():
                taken[x:x + w, z:z + d] = True
                g.box(x, 0, z, x + w, 1, z + d, role)
                g.box(x, 1, z, x + w, 2, z + d, None)
                if w * d > 1:
                    g.paint((g.X == x) & (g.Z == z) & (g.Y == 0), lt(role))
                return
    for i in range(ctx.params["pearl"]):
        place(2, 2, CREAM if i % 2 else lt(PINK))
    for i in range(ctx.params["n"]):
        w, d = (3, 1) if rng.random() < 0.5 else (1, 3)
        place(w, d, roles[i % len(roles)])
