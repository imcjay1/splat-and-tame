"""Candy canes: a striped shaft with a hooked top. M and L are decor, XL are the Candy Cane Forest trees (up to 26
studs). The hook opens to the right (+X). Anchor = shaft base centre, a little sugar mound at the foot.
Variants: A contrast-colour and cream stripes (red and white style), B area colour and contrast colour. Post = short cane used as a path marker."""
from _helpers_candy import *

SIZES = {"M": dict(h=22, t=4, hr=5), "L": dict(h=38, t=5, hr=7), "XL": dict(h=52, t=6, hr=10), "Post": dict(h=14, t=3, hr=4)}
# stripes use the area's own contrast colour (grass: raspberry, dark mint, dusky red, lime, plum) so every palette has contrast
LOOK = {"A": ["grass", CREAM], "B": [PINK, "grass"]}

META = {
    "name": "C_CandyCane",
    "category": "foliage",
    "tags": ["candy", "tree", "decor", "solid-trunk"],
    "island": "candy",
    "islands": ISLANDS,
    "size": lambda p, tile: (2 * (SIZES[p["size"]]["t"] // 2 + 2 * SIZES[p["size"]]["hr"] + SIZES[p["size"]]["t"] + 2),
                             SIZES[p["size"]]["h"] + SIZES[p["size"]]["hr"] + SIZES[p["size"]]["t"] // 2 + 3,
                             max(SIZES[p["size"]]["t"] + 4, 10)),
    "variants": {f"{s}_{k}": {"size": s, "look": k} for s in SIZES for k in ("A", "B")},
}


def build(g, ctx):
    W, H, D = g.shape
    S, roles = SIZES[ctx.params["size"]], LOOK[ctx.params["look"]]
    t, hr, h = S["t"], S["hr"], S["h"]
    cz = D // 2
    sx = W // 2 - t // 2        # the shaft is the anchor; the hook swings out to +X
    mound = t + 3
    mcx = sx + t // 2
    disc(g, mcx, cz, mound, 0, 1, CREAM)
    disc(g, mcx, cz, mound - 2, 1, 2, CREAM)
    # shaft
    shaft = g.chamfer_box(sx, 1, cz - t // 2, sx + t, 1 + h, cz + t // 2, roles[0], corner=1 if t > 2 else 0)
    # hook: half ring above the shaft, centred over the shaft's right edge + hook radius
    hcx = sx + t / 2 + hr
    hcy = 1 + h
    rin, rout = hr - t / 2, hr + t / 2
    dx, dy = g.X + 0.5 - hcx, g.Y + 0.5 - hcy
    d = np.sqrt(dx * dx + dy * dy)
    zin = (g.Z >= cz - t // 2) & (g.Z < cz + t // 2)
    hook = (d >= rin) & (d <= rout) & (g.Y >= hcy) & zin
    # the free end drops a few voxels so it reads as a hook, not a loop
    tipx = int(hcx + hr)
    drop = (g.X >= tipx - t // 2) & (g.X < tipx + (t + 1) // 2) & (g.Y >= hcy - 3) & (g.Y < hcy) & zin
    g.fill(hook | drop, roles[0])
    body = shaft | hook | drop
    # stripes run along the cane, tilted: shaft by height, hook by arc length
    ang = np.arctan2(dy, dx)  # pi on the left .. 0 on the right over the top
    along = np.where(g.Y < hcy, g.Y - 1.0, hcy - 1 + (np.pi - ang) * hr)
    idx = (np.floor((along + (g.X - sx) * 0.6) / 2.5).astype(int)) % 2
    g.paint(body & (idx == 1), roles[1])
    g.paint(g.exposed_top() & g.is_(roles[0]), lt(roles[0]) if roles[0] != "grass" else roles[0])
    sprinkles(g, g.is_(CREAM) & (g.Y < 2), [PINK, MINT, LEMON, LILAC], chance=0.08)
