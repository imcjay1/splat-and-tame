"""Large gingerbread house, a Sugar Shelf hero: caramel-brown gingerbread walls piped with cream icing, a steep gable roof of
candy tiles, gumdrop windows, a chocolate door between candy-cane posts and a tall chimney with a sugar puff. The door
faces -Z. 28 studs wide, about 27 tall. Variants A pink tiles, B mint, C lilac and lemon. Anchor = base centre."""
from _helpers_candy import *

TILES = {"A": [PINK, CREAM], "B": [MINT, CREAM], "C": [LILAC, LEMON]}

META = {
    "name": "C_GingerbreadHouse",
    "category": "building",
    "tags": ["candy", "setpiece", "tall", "solid", "house"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (56, 60, 48),
    "budget": 6000,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    cx, cz = W // 2, D // 2
    tiles = TILES[ctx.params["variant"]]
    x0, x1, z0, z1 = cx - 20, cx + 20, cz - 16, cz + 16
    WALL = 22
    g.box(x0 - 1, 0, z0 - 1, x1 + 1, 3, z1 + 1, CARAMEL)                 # foundation
    g.box(x0, 3, z0, x1, WALL, z1, CARAMEL)
    wall = g.is_(CARAMEL)
    g.paint(wall & (g.Y < 3), sh(CARAMEL))
    g.paint(wall & ((g.X // 4 + g.Y // 3) % 3 == 0), lt(CARAMEL))
    # roof prism along X: height falls from the ridge toward the front and back eaves
    roof = np.zeros(g.shape, bool)
    for z in range(z0 - 3, z1 + 3):
        h = int(round(20 - abs(z + 0.5 - cz) * 1.2))
        if h > 0:
            g.box(x0 - 3, WALL, z, x1 + 3, WALL + h, z + 1, tiles[0])
            roof[x0 - 3:x1 + 3, WALL:WALL + h, z] = True
    s = g.Y + np.abs(g.Z + 0.5 - cz) * 0.95
    g.paint(roof & (((s // 3).astype(int) % 2) == 1), tiles[1])
    g.paint(roof & (g.X % 5 == 0) & (((s // 3).astype(int) % 2) == 0), sh(tiles[0]))
    # gable ends: gingerbread triangles under the eaves are the wall; trim the roof edge with icing
    g.box(x0 - 3, WALL - 1, z0 - 3, x1 + 3, WALL + 1, z0, CREAM)
    g.box(x0 - 3, WALL - 1, z1, x1 + 3, WALL + 1, z1 + 3, CREAM)
    g.box(x0 - 3, WALL + 19, cz - 2, x1 + 3, WALL + 21, cz + 2, CREAM)       # ridge icing
    sprinkles(g, g.is_(CREAM) & (g.Y > WALL), [PINK, MINT, LEMON, LILAC], chance=0.08)
    # icing piping on the front corners and base
    for xx in (x0, x1 - 2):
        g.box(xx, 3, z0 - 1, xx + 2, WALL, z0, CREAM)
    g.box(x0, WALL - 2, z0 - 1, x1, WALL, z0, CREAM)
    for k in range(x0 + 2, x1 - 2, 4):                                      # icing scallops under the eave
        g.box(k, WALL - 5, z0 - 1, k + 2, WALL - 2, z0, CREAM)
    # door and candy-cane posts
    zf = z0
    g.box(cx - 4, 3, zf - 1, cx + 4, 17, zf + 3, None)
    g.box(cx - 4, 3, zf + 2, cx + 4, 15, zf + 3, CHOC)
    g.box(cx - 3, 15, zf + 2, cx + 3, 17, zf + 3, CHOC)
    g.paint(g.is_(CHOC) & (g.Z == zf + 2) & (g.X % 2 == 0), MILK)
    g.box(cx - 5, 3, zf - 1, cx - 4, 18, zf + 3, CREAM)
    g.box(cx + 4, 3, zf - 1, cx + 5, 18, zf + 3, CREAM)
    g.box(cx - 5, 18, zf - 1, cx + 5, 19, zf + 3, CREAM)
    g.set(cx + 2, 9, zf + 1, "gold")
    for px in (cx - 8, cx + 7):
        g.box(px, 3, zf - 3, px + 2, 19, zf - 1, "grass")
        g.paint(g.is_("grass") & (((g.Y + g.X) // 2) % 2 == 0) & (g.Z < zf - 0), CREAM)
        ball(g, px + 1, 19.5, zf - 2, 2.2, "grass")
    # gumdrop windows with icing frames
    for wx in (cx - 16, cx + 11):
        g.box(wx - 1, 9, zf - 1, wx + 7, 19, zf, CREAM)
        g.box(wx, 10, zf - 1, wx + 6, 18, zf, LEMON)
        g.box(wx + 2, 10, zf - 1, wx + 4, 18, zf, CREAM)
        g.box(wx, 13, zf - 1, wx + 6, 14, zf, CREAM)
        g.paint(g.is_(LEMON) & g.exposed_top(), lt(LEMON))
    for wz in (cz - 6, cz + 4):
        g.box(x1, 9, wz, x1 + 1, 17, wz + 6, LEMON)
        g.box(x0 - 1, 9, wz, x0, 17, wz + 6, LEMON)
    # chimney with a sugar puff
    chx, chz = x1 - 10, cz + 4
    g.box(chx, WALL, chz, chx + 6, WALL + 32, chz + 6, CARAMEL)
    g.paint(g.is_(CARAMEL) & (g.X >= chx) & (g.X < chx + 6) & (g.Y >= WALL + 4) & ((g.Y // 3) % 2 == 0), sh(CARAMEL))
    g.chamfer_box(chx - 1, WALL + 30, chz - 1, chx + 7, WALL + 33, chz + 7, CREAM, corner=1)
    ball(g, chx + 3, WALL + 37, chz + 3, 3.2, CREAM)
    ball(g, chx + 4, WALL + 41, chz + 3, 2.4, lt(CREAM))
