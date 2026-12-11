"""Soda geyser: a crater of rock candy holding a fizzing pool, with a tall jet of soda topped by froth, droplets round it
and bubbles in the pool. 20 studs across, 28 tall. The jet is the Glass part (translucent). Variants A lemonade with a
single jet, B strawberry fizz with three opaque pink jets. Anchor = crater centre."""
from _helpers_candy import *

META = {
    "name": "C_SodaGeyser",
    "category": "building",
    "tags": ["candy", "setpiece", "bounce", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (40, 58, 40),
    "budget": 6000,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    v = ctx.params["variant"]
    cx = cz = W // 2
    rock = MINT if v == "A" else LILAC
    jet = JELLY if v == "A" else PINK
    # crater: stepped cone of rock candy, a bowl hollowed in the top, a sugar rim
    cone = g.stepped_frustum(cx, cz, 19, 11, 0, 15, rock)
    bowl = ((g.X + 0.5 - cx) ** 2 + (g.Z + 0.5 - cz) ** 2 <= 8.5 ** 2) & (g.Y >= 11)
    g.fill(bowl & g.solid, None)
    g.paint(g.is_(rock) & (g.Y < 4), sh(rock))
    g.strata([(4, sh(rock)), (9, rock), (99, lt(rock))], wobble=1, under=(rock, sh(rock), lt(rock)), scale=4)
    g.paint(g.exposed_top() & g.is_(lt(rock)), CREAM)
    speckle_light(g, g.is_any(rock, lt(rock)), rock, 0.06, seed=2)
    # pool
    pool = ((g.X + 0.5 - cx) ** 2 + (g.Z + 0.5 - cz) ** 2 <= 8.4 ** 2) & (g.Y >= 10) & (g.Y < 12)
    g.fill(pool, jet if v == "A" else lt(PINK))
    # jets
    if v == "A":
        g.stepped_frustum(cx, cz, 4, 3, 12, 40, JELLY)
        tops = [(cx, cz, 40)]
    else:
        g.stepped_frustum(cx, cz, 3, 2, 12, 40, PINK)
        g.stepped_frustum(cx - 6, cz + 3, 2, 2, 12, 28, PINK)
        g.stepped_frustum(cx + 6, cz - 3, 2, 2, 12, 24, PINK)
        tops = [(cx, cz, 40), (cx - 6, cz + 3, 28), (cx + 6, cz - 3, 24)]
    for (tx, tz, ty) in tops:
        r = 4.6 if (tx, tz) == (cx, cz) else 3.2
        ball(g, tx, ty + 2, tz, r, CREAM)
        ball(g, tx + 2, ty + 4, tz - 1, r * 0.6, lt(CREAM))
    g.paint(g.exposed_top() & g.is_(CREAM), lt(CREAM))
    # droplets and bubbles: 2 x 2 cubes at fixed pseudo-random spots round the jet
    rng = ctx.rng
    for i in range(14):
        a = rng.random() * 2 * np.pi
        rr = 6 + rng.random() * 8
        x, z = int(cx + rr * np.cos(a)), int(cz + rr * np.sin(a))
        y = int(18 + rng.random() * 30)
        g.box(x, y, z, x + 2, y + 2, z + 2, jet if i % 3 else CREAM)
    for i in range(7):
        a = rng.random() * 2 * np.pi
        rr = rng.random() * 6
        x, z = int(cx + rr * np.cos(a)), int(cz + rr * np.sin(a))
        g.box(x, 12, z, x + 2, 13, z + 2, CREAM)
