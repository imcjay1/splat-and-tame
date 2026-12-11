"""Sugar sphinx statue, the Caramel Dunes set-piece: a lying cat-sphinx in sugar, front paws forward, striped
headdress, cat ears, gumdrop eyes and a gold brow band, on a wafer plinth. Faces front (-Z). About 22 x 30 studs and
27 tall. Variants A caramel with a pink headdress, B cream sugar with a mint headdress. Anchor = plinth centre."""
from _helpers_candy import *

LOOK = {"A": dict(body=CARAMEL, face=BISCUIT, hd=[PINK, CREAM]), "B": dict(body=CREAM, face=lt(CARAMEL), hd=[MINT, CREAM])}

META = {
    "name": "C_SphinxStatue",
    "category": "building",
    "tags": ["candy", "setpiece", "landmark", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (46, 56, 62),
    "budget": 6000,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    L = LOOK[ctx.params["variant"]]
    body, face, hd = L["body"], L["face"], L["hd"]
    cx = W // 2
    # plinth: two wafer slabs
    g.chamfer_box(0, 0, 0, W, 3, D, WAFER, corner=2)
    g.chamfer_box(2, 3, 2, W - 2, 5, D - 2, WAFER, corner=2)
    pl = g.is_(WAFER)
    g.paint(pl & g.exposed_top(), lt(WAFER))
    g.paint(pl & (((g.X % 4) == 0) | ((g.Z % 4) == 0)) & g.exposed_top(), sh(WAFER))
    g.paint(pl & (g.Y < 2), sh(WAFER))
    # haunches and back: a long low body running to +Z, higher at the rump
    g.chamfer_box(cx - 12, 5, 30, cx + 12, 26, 58, body, corner=4, top=2)
    g.chamfer_box(cx - 9, 24, 34, cx + 9, 28, 54, body, corner=3)
    # chest rising to the head, fore-legs and paws
    g.chamfer_box(cx - 11, 5, 18, cx + 11, 30, 36, body, corner=3, top=1)
    for sx in (-1, 1):
        x0 = cx + sx * 7 - 4
        g.chamfer_box(x0, 5, 4, x0 + 8, 11, 26, body, corner=2, top=1)           # paw and fore-leg
        for k in range(3):                                                         # toes
            g.box(x0 + 1 + k * 3 - (0), 5, 4, x0 + 1 + k * 3, 8, 5, None) if False else None
        g.paint((g.X >= x0) & (g.X < x0 + 8) & (g.Z <= 5) & (g.Y >= 5) & (g.Y < 11) & (((g.X - x0) % 3) == 2), sh(body))
        g.chamfer_box(x0 + 1, 11, 14, x0 + 7, 17, 28, body, corner=2)             # shoulder
    # tail curling out on the right
    g.chamfer_box(cx + 12, 5, 46, cx + 17, 9, 60, body, corner=2)
    g.chamfer_box(cx + 14, 5, 38, cx + 19, 9, 50, body, corner=2)
    g.box(cx + 15, 9, 40, cx + 19, 13, 44, CREAM)
    # head
    g.chamfer_box(cx - 10, 28, 12, cx + 10, 48, 32, face, corner=3, top=1)
    g.chamfer_box(cx - 5, 29, 8, cx + 5, 37, 13, face, corner=1)                   # muzzle
    g.box(cx - 2, 33, 7, cx + 2, 36, 8, "roof.shade")                              # nose
    g.box(cx - 3, 30, 7, cx + 3, 31, 9, sh(face))                                  # mouth line
    for sx in (-1, 1):
        ex = cx + sx * 6 - (2 if sx < 0 else 1)
        g.box(ex - 1, 38, 11, ex + 3, 42, 12, CREAM)                               # eye white
        g.box(ex, 38, 10, ex + 2, 41, 12, "ink" if False else LIC)                 # pupil
        g.set(ex, 40, 10, CREAM)                                                   # glint
        g.chamfer_box(cx + sx * 7 - 2, 48, 18, cx + sx * 7 + 2, 54, 24, face, corner=0)   # cat ears
        g.chamfer_box(cx + sx * 7 - 1, 48, 17, cx + sx * 7 + 1, 52, 18, PINK, corner=0)
    # headdress: striped top band and two lappets hanging down either side of the face
    g.chamfer_box(cx - 11, 44, 11, cx + 11, 50, 33, hd[0], corner=2, top=1)
    for sx in (-1, 1):
        x0 = cx + (11 if sx > 0 else -14)
        g.box(x0, 24, 14, x0 + 3, 46, 32, hd[0])
        g.box(x0 + (0 if sx > 0 else 0), 24, 12, x0 + 3, 36, 14, hd[0])
    hdm = g.is_(hd[0])
    g.paint(hdm & (((g.Z + g.Y) // 3).astype(int) % 2 == 1), hd[1])
    g.paint(g.exposed_top() & g.is_(hd[0]), lt(hd[0]))
    g.box(cx - 11, 43, 11, cx + 11, 45, 13, "gold")                                # brow band
    g.box(cx - 2, 44, 10, cx + 2, 48, 11, "roof.shade")                            # gem
    g.set(cx, 46, 9, GLOW)
    # shading: lighter tops, warm shade low, sugar sparkle
    for r in (body, face):
        m = g.is_(r)
        g.paint(g.exposed_top() & m, lt(r))
        speckle_light(g, m, r, 0.07, seed=5)
    g.paint(g.is_(body) & (g.Y < 8) & (g.Y >= 5), sh(body))
