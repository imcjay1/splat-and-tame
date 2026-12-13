"""P_PenFence_A: the plot's pen fence, 28 x 28 studs (the 26 x 26 pen plus the fence on its edge), 4.5 studs tall. Two-rail
timber fence on 2 stud posts: corner posts with acorn finials, a post halfway along each side, and an 8 stud gate gap in
the FRONT (-Z) side flanked by taller gateposts with lanterns (Neon cores). Walk-through: CanCollide off in the
loader, as today. Anchor = pen centre at ground level."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403
import _fence  # noqa: E402

META = {
    "name": "P_PenFence",
    "category": "fence",
    "tags": ["pen", "fence", "plot"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (56, 22, 56),
    "budget": 1500,
    "variants": {"A": {}},
    "sockets": {"gateGapFront": {"widthStuds": 8, "centreX": 0},
                "plateFront": {"face": "Front", "sizeStuds": [7, 2.2], "centreStuds": [0, 8.25, -14],
                               "note": "gate lintel sign plate (2.5 studs tall), flush with the front bounding face; "
                                       "the plot sign SurfaceGui (BoardText.SOCKETS.plot)"}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    S = 56
    # posts along the sides: (x or z start, tall, finial, lantern)
    front_posts = [(0, 8, True), (16, 12, False), (36, 12, False), (52, 8, True)]
    side_posts = [(0, 8, True), (17, 8, False), (35, 8, False), (52, 8, True)]
    for (p, tall, fin) in front_posts:
        _fence.post(g, p, 0, fin=fin)
    for (p, tall, fin) in side_posts[1:]:
        _fence.post(g, p, S - 4, fin=fin)                      # back side
    for (p, tall, fin) in side_posts[:-1]:
        if p:
            _fence.post(g, 0, p, fin=fin)                      # left side
            _fence.post(g, S - 4, p, fin=fin)                  # right side
    _fence.post(g, 0, S - 4, fin=True)
    _fence.post(g, S - 4, 0, fin=True) if False else None
    _fence.post(g, S - 4, S - 4, fin=True)
    # rails
    for (a, b) in ((4, 16), (40, 52)):
        _fence.rails(g, a, b, 1)
    for (a, b) in ((4, 17), (21, 35), (39, 52)):
        _fence.rails(g, a, b, S - 3)
    for (a, b) in ((4, 17), (21, 35), (39, 52)):
        _fence.rails(g, a, b, 1, along="z")
        _fence.rails(g, a, b, S - 3, along="z")
    # gate: tall gateposts with a lintel carrying a sign plate 7 x 2.5 studs (flush with the front face, SurfaceGui Front)
    for p in (16, 36):
        g.box(p, 0, 0, p + 4, 14, 4, "wood")
        g.box(p - 1, 13, 0, p + 5, 14, 4, "wood.light") if False else None
    boards_y(g, g.is_("wood") & (g.X >= 16) & (g.X < 40) & (g.Y >= 8) & (g.Z < 4), width=1, seed=9, grain=0.0)
    g.box(16, 14, 0, 40, 19, 4, "bark")                                     # lintel
    g.box(21, 14, 0, 35, 19, 1, "trim")                                     # sign plate, the lintel's full height, flush z = 0
    g.paint(region(g, 20, 14, 0, 36, 19, 1) & ~region(g, 21, 14, 0, 35, 19, 1), "bark.light")
    for (x, y) in ((20, 15), (35, 15), (20, 17), (35, 17)):                 # rivets on the side frame, clear of the text
        g.set(x, y, 0, "gold")
    for p in (16, 38):
        lantern(g, p, 19, 1, size=2)
    # flower boxes inside the rails (both sides of the gateway, back, left, right)
    def planter(x0, z0, x1, z1, seed):
        g.box(x0, 0, z0, x1, 3, z1, "wood")
        g.paint(region(g, x0, 0, z0, x1, 3, z1) & (g.Y < 1), "bark")
        g.paint(region(g, x0, 2, z0, x1, 3, z1), "wood.light")
        g.box(x0 + 1, 3, z0 + 1, x1 - 1, 4, z1 - 1, "leaf")
        rr = H(g, g.X, g.Y, g.Z, seed)
        top = region(g, x0 + 1, 3, z0 + 1, x1 - 1, 4, z1 - 1)
        g.paint(top & (rr > 0.55), "flower_a")
        g.paint(top & (rr < 0.2), "flower_b")
        fl = top & (rr > 0.8) | (top & (rr < 0.06))
        g.fill(np.roll(fl, 1, axis=1) & (g.Y == 4) & (g.is_any("flower_a", "flower_b") | True) & ~g.occupied() if hasattr(g, "occupied") else fl & False, "leaf")
    for (a, b) in ((6, 15), (41, 50)):
        planter(a, 5, b, 8, 71)
    for (a, b) in ((6, 16), (22, 34), (40, 50)):
        planter(a, S - 8, b, S - 5, 72)
    for (a, b) in ((10, 24), (30, 46)):
        planter(5, a, 8, b, 73)
        planter(S - 8, a, S - 5, b, 74)
    # turf at the post feet
    moss(g, g.is_any("wood", "wood.shade") & (g.Y < 2), role="grass", chance=0.3, seed=5)
