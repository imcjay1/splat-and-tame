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
    "size": (56, 18, 56),
    "budget": 1500,
    "variants": {"A": {}},
    "sockets": {"gateGapFront": {"widthStuds": 8, "centreX": 0}},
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
    # tall gateposts: extend and add lanterns
    for p in (16, 36):
        g.box(p, 8, 0, p + 4, 11, 4, "wood")
        g.box(p, 11, 0, p + 4, 12, 4, "wood.light")
        g.paint(region(g, p, 8, 0, p + 4, 11, 4) & g.is_("wood"), "wood")
        g.box(p + 1, 12, 1, p + 3, 13, 3, "metal")
        lantern(g, p + 1, 13, 1, size=2)
    # a bit of turf at the post feet
    moss(g, g.is_any("wood", "wood.shade") & (g.Y < 2), role="grass", chance=0.3, seed=5)
