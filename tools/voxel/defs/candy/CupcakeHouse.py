"""Cupcake: a pleated paper case with a piped frosting swirl and a cherry. House = the outpost (a door and round
windows in the case, front is -Z); Treat = a plain decor cupcake. House is 14 studs wide and 19 tall.
Variants A pink frosting and pink case, B mint, C lilac with lemon case. Anchor = base centre."""
from _helpers_candy import *

LOOK = {"A": dict(case=[PINK, lt(PINK)], ice=ICING, trim=CREAM), "B": dict(case=[MINT, lt(MINT)], ice=lt(MINT), trim=CREAM),
        "C": dict(case=[LEMON, lt(LEMON)], ice=LILAC, trim=CREAM)}

META = {
    "name": "C_CupcakeHouse",
    "category": "building",
    "tags": ["candy", "building", "outpost", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": lambda p, tile: ((30, 40, 30) if p["kind"] == "House" else (20, 28, 20)),
        "variants": {"House_A": {"kind": "House", "look": "A"}, "House_B": {"kind": "House", "look": "B"},
                 "House_C": {"kind": "House", "look": "C"}, "Treat_A": {"kind": "Treat", "look": "A"},
                 "Treat_B": {"kind": "Treat", "look": "B"}, "Treat_C": {"kind": "Treat", "look": "C"}},
}


def build(g, ctx):
    W, H, D = g.shape
    L = LOOK[ctx.params["look"]]
    house = ctx.params["kind"] == "House"
    cx = cz = W // 2
    hc = 15 if house else 10                       # case height
    r0, r1 = (10, 13.5) if house else (6.5, 9)
    case = pleated_cup(g, cx, cz, 0, hc, r0, r1, L["case"], pleats=10 if house else 8)
    g.paint(case & (g.Y == hc - 1), L["trim"])                       # rolled rim
    g.paint(case & (g.Y == 0), sh(L["case"][0]))
    # frosting: a lip over the rim that drips a little, then the piped swirl
    ice = L["ice"]
    ring(g, cx, cz, r1 + 1.6, 0, hc - 2, hc + 1, ice)
    rng = ctx.rng
    for k in range(14 if house else 9):
        a = rng.random() * 2 * np.pi
        px, pz = int(cx + (r1 + 1.0) * np.cos(a)), int(cz + (r1 + 1.0) * np.sin(a))
        g.box(px, hc - 2 - int(rng.integers(1, 4)), pz, px + 2, hc - 1, pz + 2, ice)
    top = icing_dollop(g, cx, cz, hc + 1, r1 + 0.6, ice, layers=6 if house else 5)
    g.paint(g.exposed_top() & g.is_(ice), lt(ice))
    g.paint(g.is_(ice) & (g.Y == hc - 2), sh(ice))
    sprinkles(g, g.is_(lt(ice)) | g.is_(ice), [MINT, LEMON, LILAC, CREAM, PINK], chance=0.06)
    # cherry on top
    ball(g, cx, top + 2, cz, 2.2, "roof.shade")
    g.paint(g.exposed_top() & g.is_("roof.shade"), PINK)
    g.box(cx, top + 4, cz, cx + 1, top + 6, cz + 1, "bark")
    if not house:
        return
    # door in the front of the case: carve a recess, hang a chocolate door in a cream frame with a gold knob
    zf = cz - 8
    g.box(cx - 4, 1, 0, cx + 4, 11, zf, None)
    g.box(cx - 3, 11, 0, cx + 3, 12, zf, None)
    g.box(cx - 4, 1, zf, cx + 4, 11, zf + 1, CHOC)
    g.box(cx - 3, 11, zf, cx + 3, 12, zf + 1, CHOC)
    g.paint((g.X % 2 == 0) & g.is_(CHOC), sh(CHOC) if False else MILK)
    g.box(cx - 5, 0, zf - 4, cx - 4, 12, zf + 1, CREAM)
    g.box(cx + 4, 0, zf - 4, cx + 5, 12, zf + 1, CREAM)
    g.box(cx - 5, 12, zf - 4, cx + 5, 13, zf + 1, CREAM)
    g.box(cx - 4, 13, zf - 3, cx + 4, 14, zf + 1, CREAM)
    g.set(cx + 3, 5, zf, "gold")
    g.box(cx - 5, 0, zf - 6, cx + 5, 1, zf - 4, CREAM)              # step
    # round windows on both sides (glass is a flat window colour, not Neon), cream rings
    for sx in (-1, 1):
        wx = cx + sx * 11
        for yy, zz in ((8, 0), ):
            g.box(wx - (1 if sx < 0 else 0), yy - 2, cz - 3, wx + (1 if sx > 0 else 0) + (0 if sx < 0 else 0), yy + 3, cz + 3, None)
    side = g.exposed_side() & case
    for sx in (-1, 1):
        wx = cx + sx * 11.5
        near = (np.abs(g.X + 0.5 - wx) < 3.2) & (np.abs(g.Z + 0.5 - cz) < 3) & (g.Y >= 5) & (g.Y < 11)
        g.paint(near & side, CREAM)
        near2 = (np.abs(g.X + 0.5 - wx) < 3.2) & (np.abs(g.Z + 0.5 - cz) < 2) & (g.Y >= 6) & (g.Y < 10)
        g.paint(near2 & side, "window")
