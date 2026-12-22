"""S_Plot_*: the carved frame round the name plate on every pet stage (plate 34 x 3.6 studs, World/PlotStage) with a
rosette at each end that carries a paw (Paw, it claps), and the two hands over the group board (Hand)."""
import numpy as np

from _sign import canvas, disc, finish, grow, slab

M = {"tags": ["sign", "exempt-span", "floating"], "collision": "none", "palettes": ["hub"]}
META = {"name": "S_Plot", "size": (92, 11, 4), "budget": 900, **M, "variants": {
    "Frame": {}, "Paw": {"meta": {"size": (12, 12, 4), "budget": 460, "texture": "unique"}},
    "Hand": {"meta": {"size": (14, 16, 6), "budget": 420}}}}


def frame(g):
    # opening 66 x 7 voxels: a hair inside the plate, so the plate's own edge never shows
    m = np.zeros((g.W, g.H), bool)
    m[8:84, 0:11] = True
    hole = np.zeros_like(m); hole[13:79, 2:9] = True
    slab(g, m & ~hole, 1, 4, "ink")
    r = m & ~grow(hole, 1, round_=False)
    slab(g, r, 0, 3, "gold", only_empty=False)
    for u in range(18, 76, 8):  # studs
        g.box(u, 10, 0, u + 2, 11, 1, "trim"); g.box(u, 0, 0, u + 2, 1, 1, "gold.shade")
    for u in (6, 86):
        disc(g, u, 5.5, 5.7, 1, 4, "ink"); disc(g, u, 5.5, 4.8, 0, 4, "trim")


def paw(g):
    from _sign import art
    art(g, ["...PP..PP...", "...PP..PP...", ".P.PP..PP.P.", "PP........PP", "PP..PPPP..PP", ".P.PPPPPP.P.", "..PPPPPPPP..", "..PPPPPPPP..", "..PPP..PPP.."], 0, 1, 0, 3, {"P": "jelly"})
    m = g.data[:, :, 0] > 0
    slab(g, m & ~np.roll(m, -1, 1), 0, 1, "jelly.light", only_empty=False)
    slab(g, grow(m, 1, round_=False), 1, 4, "ink")


def hand(g):
    # an open paw held up, seen from its palm side; the other one is the same piece turned round
    g.chamfer_box(3, 0, 0, 11, 10, 6, "jelly_blue", corner=1); g.box(4, 0, 0, 10, 3, 6, "jelly_blue.shade")
    for u, h in ((1, 11), (4, 14), (8, 14), (11, 11)):
        g.box(u, 7, 1, u + 2, h, 5, "jelly_blue"); g.box(u, h - 1, 1, u + 2, h, 5, "jelly_blue.light")
        g.box(u, h - 4, 0, u + 2, h - 2, 1, "jelly.light")
    g.box(5, 4, 0, 9, 8, 1, "jelly.light")


def build(g, ctx):
    globals()[ctx.params["variant"].lower()](g)
    finish(g)
