"""S_Way_*: finding your way. Hub: a finger post at every plot (Post, ArmCatch, ArmPods) and the paw prints down the
street (Paw). Islands: a signpost by every waypoint pad (Stake with a plate for the stage's number) whose arrow (Vane, one
colour an island) points at the next gate."""
import numpy as np

from _sign import canvas, finish, grow, mask, put, slab, width

M = {"tags": ["sign", "exempt-span", "floating"], "collision": "none", "palettes": ["hub"]}
ISL = {"Meadow": ("meadow_a", "jelly_lime"), "Candy": ("candy_a", "jelly"), "Crystal": ("crystal_a", "jelly_blue"), "Storm": ("storm_a", "accent")}
META = {"name": "S_Way", "size": (10, 40, 10), "budget": 400, **M, "variants": {
    "Post": {}, "ArmCatch": {"text": "CATCH", "c": "orange", "meta": {"size": (52, 16, 6), "voxel": 0.25, "budget": 460, "texture": "unique"}},
    "ArmPods": {"text": "PODS", "c": "jelly", "meta": {"size": (46, 16, 6), "voxel": 0.25, "budget": 760, "texture": "unique"}},
    "Paw": {"meta": {"size": (10, 2, 10), "budget": 140}},
    "Stake": {"meta": {"size": (12, 24, 8), "budget": 360, "palettes": [p for p, _ in ISL.values()]}},
    **{f"Vane{i}": {"c": c, "meta": {"size": (18, 12, 4), "budget": 360, "palettes": [p]}} for i, (p, c) in ISL.items()}}}


def post(g):
    g.chamfer_box(1, 0, 1, 9, 3, 9, "stone", corner=2); g.box(2, 3, 2, 8, 4, 8, "stone.light")
    g.box(3, 4, 3, 7, 37, 7, "bark"); g.box(3, 4, 3, 4, 37, 4, "bark.light")
    g.box(2, 37, 2, 8, 39, 8, "gold"); g.box(3, 39, 3, 7, 40, 7, "gold.light")


def _arrow(g, head, y0, y1):
    """An arrow that points left as you read it."""
    m = np.zeros((g.W, g.H), bool)
    mid = g.H // 2
    m[head:g.W - 1, y0:y1] = True
    for k in range(head):
        h = min(mid - 1, 1 + k)
        m[1 + k, mid - h:mid + h] = True
    return m


def _faces(g, m, c, d):
    slab(g, m, 0, d, c, only_empty=False)
    slab(g, m & ~np.roll(m, -1, 1), 0, d, c + ".light", only_empty=False)
    slab(g, m & ~np.roll(m, 1, 1), 0, d, c + ".shade", only_empty=False)


def arm(g, t, c):
    m = _arrow(g, 8, 2, 14)
    slab(g, grow(m, 1, round_=False), 1, 5, "ink")
    _faces(g, m, c, 6)
    u0 = 8 + (g.W - 10 - width(t)) // 2
    # the word on both sides, each the right way round for whoever reads it
    for a, b, tm in ((0, 1, mask(t)), (5, 6, mask(t)[::-1])):
        txt = put(canvas(g), tm, u0, 4)
        slab(g, grow(txt, 1, round_=False), a, b, "ink", only_empty=False); slab(g, txt, a, b, "snow", only_empty=False)


PAW = ["..##..##..", "..##..##..", "##.####.##", "##..##..##", "...####...", "..######..", ".########.", ".########.", "..##..##.."]


def paw(g):
    for r, row in enumerate(PAW):
        for i, ch in enumerate(row):
            if ch == "#":
                g.box(i, 0, r, i + 1, 2, r + 1, "orange")


def stake(g):
    g.chamfer_box(2, 0, 1, 10, 2, 7, "stone", corner=2)
    g.box(4, 2, 2, 8, 24, 6, "bark"); g.box(4, 2, 2, 5, 24, 3, "bark.light")
    g.box(0, 9, 1, 12, 19, 7, "ink"); g.box(1, 10, 0, 11, 18, 8, "trim")  # the plate for the number, both sides


def vane(g, c):
    m = _arrow(g, 6, 4, 8)
    slab(g, grow(m, 1, round_=False), 1, 3, "ink")
    _faces(g, m, c, 4)


def build(g, ctx):
    p = ctx.params
    v = p["variant"]
    if "text" in p:
        arm(g, p["text"], p["c"])
    elif v.startswith("Vane"):
        vane(g, p["c"])
    else:
        globals()[v.lower()](g)
    finish(g)
