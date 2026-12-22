"""S_Pods_*: the PET PODS sign over the pod shop, on two candy-striped posts of its own: the O of PODS is an egg in a
nest and somebody lives in it. Its striped valance hangs in front of the shop's old plank. Moving: Egg (with the lower
shell), Lid, Pal, Pupils."""
from _sign import art, canvas, disc, finish, grow, lettering, slab

M = {"tags": ["sign", "exempt-span", "floating"], "collision": "none", "palettes": ["hub"]}
META = {"name": "S_Pods", "size": (76, 26, 10), "budget": 2400, **M, "variants": {
    "Sign": {},
    "Post": {"meta": {"size": (6, 40, 6), "budget": 300}},
    "Egg": {"meta": {"size": (14, 11, 12), "budget": 600, "texture": "unique"}},
    "Lid": {"meta": {"size": (14, 10, 12), "budget": 600, "texture": "unique"}},
    "Pal": {"meta": {"size": (12, 11, 8), "budget": 420}},
    "Pupils": {"meta": {"size": (8, 3, 2), "voxel": 0.5, "budget": 40}}}}
EGG_U = 45  # centre of the nest


def sign(g):
    # valance: awning stripes with a scalloped hem
    for u in range(2, 74):
        r = "jelly" if (u // 4) % 2 else "snow"
        hem = 0 if (u % 4) in (1, 2) else 1
        g.box(u, hem, 2, u + 1, 5, 4, r)
    g.box(1, 5, 1, 75, 7, 7, "bark"); g.box(1, 6, 1, 75, 7, 7, "wood.light")
    lettering(g, [("PET", 5, 10), ("P", 32, 10), ("DS", 54, 10)], z=1, fill="trim", lit="snow", low="cloth2.light",
              edge="jelly", edge_lit="jelly.light", depth=(2, 2, 3))
    # behind the egg: the same pink edge, and ink the shape of the egg, so it reads as the letter O
    g.box(36, 7, 6, 56, 22, 8, "jelly"); g.box(36, 21, 6, 56, 22, 8, "jelly.light")
    import numpy as np
    uu, yy = np.meshgrid(np.arange(g.W) + 0.5, np.arange(g.H) + 0.5, indexing="ij")
    egg_ink = ((uu - EGG_U) / 7.6) ** 2 + ((yy - 16) / 9.4) ** 2 <= 1
    slab(g, ((uu - EGG_U) / 9.6) ** 2 + ((yy - 16) / 11.2) ** 2 <= 1, 6, 8, "jelly", only_empty=True)
    slab(g, egg_ink, 5, 7, "ink", only_empty=False)
    # nest
    for i in range(18):
        u = EGG_U - 9 + i
        g.box(u, 6 + (i * 5 % 3 == 0), 0, u + 1, 9 + (i * 7 % 3), 2, "gold" if i % 3 else "wood")
    g.box(EGG_U - 9, 7, 0, EGG_U + 9, 9, 8, "wood")
    g.speckle(g.is_("wood") & (g.Y > 6), "gold.shade", 0.35)


def post(g):
    for y in range(3, 37):
        g.box(1, y, 1, 5, y + 1, 5, "jelly" if (y // 3) % 2 else "snow")
    g.box(0, 0, 0, 6, 3, 6, "stone"); g.box(0, 2, 0, 6, 3, 6, "stone.light")
    g.box(0, 36, 0, 6, 38, 6, "gold"); g.box(1, 38, 1, 5, 40, 5, "gold.light")


def _shell(g, cy):
    g.ellipsoid(7, cy, 6, 6.3, 8.4, 5.4, "trim")
    for u, y, z in ((3, cy - 4, 0), (10, cy - 3, 0), (4, cy + 4, 1), (9, cy + 5, 1), (1, cy, 4), (12, cy + 1, 5)):
        g.paint(((g.X - u) ** 2 + (g.Y - y) ** 2 < 3.2), "jelly_lime")


CRACK = [2, 1, 2, 3, 2, 1, 2, 3, 2, 1, 2, 2, 3, 2]


def egg(g):
    _shell(g, 8)
    for u in range(14):
        g.box(u, 6 + CRACK[u], 0, u + 1, 11, 12, None)
    g.box(3, 4, 3, 11, 11, 9, None)
    g.box(3, 4, 3, 11, 5, 9, "ink")


def lid(g):
    # same egg, upper part; drawn 6 voxels lower so its own base is near y = 0
    _shell(g, 2)
    for u in range(14):
        g.box(u, 0, 0, u + 1, CRACK[u], 12, None)
    g.box(3, 0, 3, 11, 5, 9, None)
    g.box(3, 5, 3, 11, 6, 9, "ink")


def pal(g):
    g.chamfer_box(1, 0, 1, 11, 9, 8, "jelly_blue", corner=2, top=1)
    g.paint((g.Y >= 7) & g.is_("jelly_blue"), "jelly_blue.light")
    for u in (2, 8):  # ears
        g.box(u, 9, 3, u + 2, 11, 5, "jelly_blue"); g.box(u, 9, 2, u + 2, 10, 3, "jelly.light")
    for u in (2, 7):  # eyes: big whites
        g.box(u, 4, 0, u + 3, 7, 1, "snow")
    g.box(5, 2, 0, 7, 3, 1, "ink"); g.box(5, 3, 0, 7, 4, 1, "jelly")
    g.box(1, 3, 0, 2, 4, 1, "jelly"); g.box(10, 3, 0, 11, 4, 1, "jelly")


def pupils(g):
    for u in (1, 6):
        g.box(u, 0, 0, u + 1, 2, 1, "ink")


def build(g, ctx):
    globals()[ctx.params["variant"].lower()](g)
    finish(g)
