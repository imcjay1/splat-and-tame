"""O_Windmill_Sails_A: the four sails of O_Windmill, 20 x 20 studs, 2 studs deep, as a separate part so World can spin
it. The grid is square and the hub is at the centre: the mesh pivot (bottom centre) is NOT the spin axis. Spin about the
hub: centre is 10 studs up from the pivot (sockets). Cloth panels on lattice frames, a gold hub cap. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_Windmill_Sails",
    "category": "prop",
    "tags": ["windmill", "spin"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (40, 40, 4),
    "budget": 900,
    "variants": {"A": {}, "Candy": {}},
    "sockets": {"spinAxis": {"hubCentreStuds": [0, 10, 0], "axis": "Z", "note": "rotate about the hub, not the pivot"}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    c = 20
    CANDY = ctx.params["variant"] == "Candy"
    for k in range(4):
        def put(u, v, z0, z1, role):
            # local blade along +u with panel on +v side
            if k == 0:
                x, y = c + u, c + v
            elif k == 1:
                x, y = c - v - 1, c + u
            elif k == 2:
                x, y = c - u - 1, c - v - 1
            else:
                x, y = c + v, c - u - 1
            g.box(int(x), int(y), z0, int(x) + 1, int(y) + 1, z1, role)
        for u in range(2, 19):
            for v in range(0, 2):
                put(u, v, 1, 3, ("accent" if (u // 2) % 2 else "trim") if CANDY else "wood")                                       # spar
        for u in range(5, 19):
            for v in range(2, 8):
                edge = v in (2, 7) or u in (5, 18) or (u - 5) % 4 == 0
                if edge:
                    put(u, v, 1, 3, ("accent" if (u // 2) % 2 else "trim") if CANDY else ("wood" if (u + v) % 3 else "wood.light"))
                else:
                    put(u, v, 1, 2, ("flower_a" if (u // 4 + k) % 2 else "trim") if CANDY else ("cloth" if (u // 4) % 2 else "cloth.shade"))
        for v in (0, 1):
            put(18, v + 0, 1, 3, "wood.light")
    g.box(c - 3, c - 3, 0, c + 3, c + 3, 4, "bark")
    g.box(c - 2, c - 2, 0, c + 2, c + 2, 1, "gold")
    g.box(c - 1, c - 1, 3, c + 1, c + 1, 4, "gold.light") if False else None
