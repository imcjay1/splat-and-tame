"""S_Crystal_*: the GLASSREACH sign: ten letters on glass axles in an ice frame, a bar of light that walks behind
them, a prism at the end that throws a fan of colour. Moving: Letter pieces, Beam, Prism, three Rays, two Shards."""
import numpy as np

from _sign import art, canvas, finish, grow, mask, put, slab

M = {"tags": ["sign", "exempt-span", "floating"], "collision": "none", "palettes": ["crystal_a"]}
_L = {"meta": {"size": (10, 14, 6), "budget": 300}}
META = {"name": "S_Crystal", "size": (60, 50, 14), "budget": 2000, **M, "variants": {
    "Sign": {}, **{f"Letter{c}": dict(_L, ch=c) for c in "GLASRECH"},
    "Beam": {"meta": {"size": (2, 28, 2), "budget": 40}},
    "Prism": {"meta": {"size": (10, 22, 10), "budget": 420}},
    "RayA": {"ray": "jelly", "meta": {"size": (16, 2, 2), "budget": 40}},
    "RayB": {"ray": "gold", "meta": {"size": (16, 2, 2), "budget": 40}},
    "RayC": {"ray": "leaf", "meta": {"size": (16, 2, 2), "budget": 40}},
    "Shard": {"meta": {"size": (4, 12, 4), "budget": 160}}}}


def spike(g, u, z, y0, h, w, a="ice", b="ice.light", lean=0):
    """A crystal: square shaft, stepped point, one bright edge."""
    for y in range(h):
        t = max(0, y - h * 0.45) / (h * 0.55)
        k = max(1, int(round(w * (1 - t))))
        o = (w - k) // 2 + int(round(lean * y / h))
        q = (w - k) // 2
        g.box(u + o, y0 + y, z + q, u + o + k, y0 + y + 1, z + q + k, a)
        g.box(u + o, y0 + y, z + q, u + o + max(1, k // 2), y0 + y + 1, z + q + max(1, k // 2), b)


def sign(g):
    for u in (12, 44):
        g.box(u, 6, 10, u + 4, 10, 14, "roof"); g.box(u, 9, 10, u + 4, 10, 14, "roof.light")
    # deep backing so pale letters stand out, cut in facets
    g.box(3, 2, 11, 57, 31, 13, "window")
    g.paint((((g.X + g.Y) // 9) % 3 == 0) & (g.Z == 11) & g.is_("window"), "window.shade")
    # the frame: two ice posts, three rails the axles run in
    for u in (0, 56):
        g.box(u, 0, 2, u + 4, 33, 13, "ice"); g.box(u, 0, 1, u + 4, 33, 2, "ice.light")
        g.box(u + (0 if u else 3), 0, 1, u + (1 if u else 4), 33, 13, "roof")
        g.box(u, 0, 0, u + 4, 3, 13, "roof"); g.box(u, 15, 0, u + 4, 18, 13, "roof"); g.box(u, 30, 0, u + 4, 33, 13, "roof")
    for y in (0, 15, 30):
        g.box(4, y + 1, 3, 56, y + 2, 7, "ice.light"); g.box(4, y, 3, 56, y + 1, 7, "roof")
        g.box(4, y + 2, 4, 56, y + 3, 6, "ice")
    # crown of crystal on the top rail
    for u, h, w, c, ln in ((0, 9, 4, 0, -1), (5, 6, 3, 1, 0), (13, 8, 4, 0, 1), (20, 12, 5, 1, -1), (26, 17, 7, 0, 0), (35, 12, 5, 1, 1), (43, 8, 4, 0, -1), (51, 6, 3, 1, 0),
                           (56, 9, 4, 0, 1)):
        spike(g, u, 6 - w // 3, 32, h, w, *(("cloth", "cloth.light") if c else ("glass", "snow")), lean=ln)


def letter(g, ch):
    m = put(canvas(g), mask(ch), 2, 2)
    hi, lo = m.copy(), m.copy()
    hi[:, :9] = False; lo[:, 4:] = False
    for a, b in ((0, 2), (4, 6)):
        slab(g, hi, a, b, "snow"); slab(g, lo, a, b, "ice"); slab(g, m, a, b, "trim")
    slab(g, grow(m, 1, round_=False), 1, 5, "ink")
    g.box(4, 0, 2, 6, 1, 4, "ice"); g.box(4, 12, 2, 6, 14, 4, "ice")


def beam(g):
    g.box(0, 0, 0, 2, 28, 2, "glow")


def prism(g):
    # a long cut gem: each side its own colour, so a turn is a run of flashes
    for y in range(22):
        k = min(10, 2 * (1 + min(y, 21 - y) // 1))
        o = (10 - k) // 2
        g.box(o, y, o, 10 - o, y + 1, 10 - o, "glass")
        g.box(o, y, o, 10 - o, y + 1, o + 1, "snow" if y > 10 else "cloth"); g.box(o, y, 9 - o, 10 - o, y + 1, 10 - o, "jelly.light")
        g.box(o, y, o + 1, o + 1, y + 1, 9 - o, "jelly_blue"); g.box(9 - o, y, o + 1, 10 - o, y + 1, 9 - o, "gold.light")


def ray(g, role):
    g.box(0, 0, 0, 16, 2, 2, role); g.box(0, 0, 0, 16, 1, 1, role + ".light")


def shard(g):
    spike(g, 0, 0, 6, 6, 4, "glass", "snow")
    for y in range(6):
        k = max(1, int(round(4 * (y + 1) / 6)))
        a = (4 - k) // 2
        g.box(a, y, a, a + k, y + 1, a + k, "cloth")


def build(g, ctx):
    p = ctx.params
    if "ch" in p:
        letter(g, p["ch"])
    elif "ray" in p:
        ray(g, p["ray"])
    else:
        globals()[p["variant"].lower()](g)
    finish(g)
