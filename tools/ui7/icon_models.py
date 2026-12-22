"""Small voxel props that only exist as icons (coin, splat, bolt, arrows...), for tools/ui7/render_kit_icon.py.

Each function returns (cells, voxel studs): cells = {(x, y, z): "RRGGBB"}, x right, y up, -z front, centred on 0,0,0.
Pure numpy-free Python on purpose: a model is a rule for "which colour is this cell", nothing else.
"""
import math

GOLD, GOLD_L, GOLD_D = "FFC21F", "FFE066", "E58A0A"
PINK, PINK_D = "FF4F9A", "D92C7C"


def _fill(r, d, f):
    """Ask f(x, y, z) for every cell of a box r cells round and d deep; keep what is not None."""
    out = {}
    n = int(math.ceil(r))
    for x in range(-n, n + 1):
        for y in range(-n, n + 1):
            for z in range(d):
                c = f(x, y, z)
                if c:
                    out[(x, y, z - d // 2)] = c
    return out


def in_splat(x, y, r, seed=0.0):
    """The game's splat: a round body, eight arms of uneven length with a bulb on the end."""
    if math.hypot(x, y) <= r * 0.56:
        return True
    for k in range(8):
        a = seed + k * math.pi / 4 + (0.13 if k % 2 else -0.08)
        ln = r * (0.98, 0.72, 0.9, 0.66, 1.0, 0.7, 0.86, 0.76)[k]
        bulb = r * (0.17, 0.13, 0.16, 0.12, 0.17, 0.13, 0.15, 0.13)[k]
        px, py = math.cos(a), math.sin(a)
        t = max(0.0, min(ln - bulb, x * px + y * py))
        if math.hypot(x - t * px, y - t * py) <= bulb * (0.78 if t < ln * 0.75 else 1.0):
            return True
    return False


def splat(colour=PINK, r=13, shine="FFFFFF", d=4):
    r, d = float(r), int(d)

    def f(x, y, z):
        rr = r if z else r * 0.9
        if in_splat(x, y, rr, 0.35):
            if z == 0 and -r * 0.38 < x < -r * 0.1 and r * 0.1 < y < r * 0.34 and math.hypot(x, y) < r * 0.5:
                return shine
            return colour
    return _fill(r + 1, d, f)


def coin(r=13, d=5, mark=PINK):
    r, d = float(r), int(d)

    def f(x, y, z):
        q = math.hypot(x, y)
        if q > r + 0.35 - (0.9 if z in (0, d - 1) else 0):
            return None
        if z == 0 and q <= r - 2.6:                                    # sunk face with the raised emblem
            return mark if in_splat(x, y, r * 0.68, 0.35) else None
        if z == 1 and q <= r - 2.6:
            return GOLD
        return GOLD_L if z == 0 else ("F2A516" if (int(math.degrees(math.atan2(y, x)) // 12) % 2) and q > r - 1 else GOLD)
    return _fill(r + 1, d, f)


def coin_flat(r=13, d=5):
    """The same coin lying down, for stacks."""
    return {(x, -z, y): c for (x, y, z), c in coin(r, d).items()}


def coin_stack(n=4, r=11, d=5):
    out = {}
    for i in range(int(n)):
        dx, dz = ((0, 0), (1, -1), (-1, 0), (1, 1), (0, -1), (-1, 1))[i % 6]
        for (x, y, z), c in coin_flat(r, d).items():
            out[(x + dx, y + i * int(d), z + dz)] = c
    return out


def bolt(colour="FFD21F", light="FFF29A", r=12, d=4):
    poly = [(2, 12), (-7, -1), (-1, -1), (-4, -12), (7, 3), (1, 3), (5, 12)]
    return _poly(poly, colour, light, r, d)


def arrow_up(colour="35C759", light="7BEB8E", r=12, d=5):
    poly = [(0, 12), (-11, 1), (-5, 1), (-5, -11), (5, -11), (5, 1), (11, 1)]
    return _poly(poly, colour, light, r, d)


def plus(colour="35C759", light="7BEB8E", r=9, d=5):
    poly = [(-3, 9), (3, 9), (3, 3), (9, 3), (9, -3), (3, -3), (3, -9), (-3, -9), (-3, -3), (-9, -3), (-9, 3), (-3, 3)]
    return _poly(poly, colour, light, r, d)


def star(colour=GOLD, light=GOLD_L, r=12, d=5):
    poly = [((12 if k % 2 == 0 else 5.6) * math.sin(k * math.pi / 5), (12 if k % 2 == 0 else 5.6) * math.cos(k * math.pi / 5))
            for k in range(10)]
    return _poly(poly, colour, light, r, d)


def _inside(poly, x, y):
    c, j = False, len(poly) - 1
    for i in range(len(poly)):
        (xi, yi), (xj, yj) = poly[i], poly[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            c = not c
        j = i
    return c


def _poly(poly, colour, light, r, d):
    s = float(r) / max(max(abs(a), abs(b)) for a, b in poly)
    poly = [(a * s, b * s) for a, b in poly]

    def f(x, y, z):
        if not _inside(poly, x + 0.01, y + 0.01):
            return None
        # a lit upper left lip on the front layer
        edge = not (_inside(poly, x - 0.99, y + 0.01) and _inside(poly, x + 0.01, y + 1.01))
        return light if z == 0 and edge else colour
    return _fill(r + 1, int(d), f)


def ball(colour=PINK, light="FFB3D6", r=5):
    r = float(r)
    out = {}
    n = int(r + 1)
    for x in range(-n, n + 1):
        for y in range(-n, n + 1):
            for z in range(-n, n + 1):
                if x * x + y * y + z * z <= (r + 0.2) ** 2:
                    out[(x, y, z)] = light if (-x + y - z) > r * 1.25 else colour
    return out


MODELS = {k: v for k, v in list(globals().items()) if callable(v) and not k.startswith("_") and k not in ("in_splat",)}
