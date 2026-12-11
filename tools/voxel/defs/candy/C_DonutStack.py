"""Giant donut stack, a Sugar Shelf hero: five glazed donuts piled up, narrowing and shifting a little as they rise, each
with a wavy drip glaze, sprinkles and a cherry on top. 20 studs wide, about 27 tall. Variants A to C change glaze colours.
Anchor = base centre."""
from _helpers_candy import *

GLAZE = {"A": [PINK, MILK, LEMON, MINT, LILAC], "B": [MINT, PINK, LILAC, LEMON, PINK], "C": [LILAC, LEMON, PINK, MINT, MILK]}
DON = [(13.5, 6.5, 5.5, 0), (12.5, 6.0, 5.0, 2), (11.5, 5.5, 5.0, -2), (10.0, 5.0, 4.5, 1), (8.5, 4.5, 4.0, -1)]  # R0, a, b, ox

META = {
    "name": "C_DonutStack",
    "category": "building",
    "tags": ["candy", "setpiece", "tall", "solid"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (40, 64, 40),
    "budget": 6000,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    cx = cz = W // 2
    glazes = GLAZE[ctx.params["variant"]]
    yc = DON[0][2]
    for i, ((R0, a, b, ox), gl) in enumerate(zip(DON, glazes)):
        dx, dz = g.X + 0.5 - (cx + ox), g.Z + 0.5 - cz
        rho = np.maximum(np.maximum(np.abs(dx), np.abs(dz)), (np.abs(dx) + np.abs(dz)) * 0.7071)   # octagon: chunky and cheap
        m = (((rho - R0) / a) ** 2 + (((g.Y // 3) * 3 + 1.5 - yc) / b) ** 2) <= 1.0
        g.fill(m, BISCUIT)
        ang = np.arctan2(dz, dx)
        thr = np.floor((yc + 0.5 - 2.0 * (np.sin(ang * 2 + i * 1.7) > 0.3)) / 3) * 3
        glaze = m & (g.Y >= thr)
        g.paint(glaze, gl)
        g.paint(glaze & g.exposed_top(), lt(gl))
        g.paint(m & ~glaze & (g.Y < yc - b * 0.55), sh(BISCUIT))
        sprinkles(g, glaze, [PINK, MINT, LEMON, LILAC, CREAM], chance=0.07, seed=i)
        yc += 2 * b - 1.2 + (DON[i + 1][2] - b if i + 1 < len(DON) else 0) * 1.0
    top = yc - DON[-1][2] + DON[-1][2] * 0.2
    ball(g, cx - 1, int(top) + 1, cz, 2.8, "berry")
    g.box(cx - 1, int(top) + 3, cz, cx, int(top) + 7, cz + 1, CHOC)
