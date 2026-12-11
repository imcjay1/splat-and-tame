"""Marshmallow stack: pillow-edged marshmallows piled in a slightly leaning tower, toasted on top. 8 studs wide and
up to 16 tall. Variants A cream and pink, B pink, cream and mint with a chocolate drizzle, C a squat four-stack of
cream with a toasted cap. Anchor = base centre."""
from _helpers_candy import *

STACKS = {
    "A": dict(H=30, parts=[(0, 0, 7, 6, CREAM), (1, 0, 7, 6, PINK), (0, 1, 6, 6, CREAM), (-1, 0, 5, 5, lt(PINK))]),
    "B": dict(H=34, parts=[(0, 0, 7, 6, PINK), (0, 1, 7, 6, CREAM), (1, 0, 6, 6, MINT), (0, -1, 5, 6, CREAM)]),
    "C": dict(H=28, parts=[(0, 0, 7, 5, CREAM), (0, 0, 7, 5, CREAM), (1, 1, 6, 5, CREAM), (0, 0, 5, 4, CREAM)]),
}

META = {
    "name": "C_MarshmallowStack",
    "category": "prop",
    "tags": ["candy", "decor", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": lambda p, tile: (16, STACKS[p["variant"]]["H"], 16),
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    v = ctx.params["variant"]
    y = 0
    cx = cz = 8
    top_mask = None
    for i, (dx, dz, r, h, role) in enumerate(STACKS[v]["parts"]):
        # pillow edge: the first and last layer of each marshmallow is one voxel narrower
        g.cylinder(cx + dx, cz + dz, r - 1, y, y + 1, role)
        g.cylinder(cx + dx, cz + dz, r, y + 1, y + h - 1, role)
        g.cylinder(cx + dx, cz + dz, r - 1, y + h - 1, y + h, role)
        g.paint(g.is_(role) & (g.Y == y + h - 1) & (g.X > 0), lt(role))
        y += h
    # the top marshmallow: toasted (A, C) or dipped in chocolate with a cream drip (B)
    top = g.exposed_top() & (g.Y >= y - 2)
    if v != "B":
        g.paint(top, "bark")
        g.paint(top & ((g.X + g.Z) % 2 == 0), CARAMEL)
    else:
        dip = g.solid & (g.Y >= y - 3)
        g.paint(dip, CHOC)
        g.paint(dip & g.exposed_top(), MILK)
        g.paint(g.solid & (g.Y == y - 4) & (((g.X // 2 + g.Z // 2) % 3) == 0), CHOC)
