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


# The emblem on the coin, drawn by hand: at 15 cells across, a rule cannot make an uneven, wet splat.
EMBLEM = """
.........XX....
..XX.....XXX...
.XXXX...XXX....
..XXXXXXXXX..X.
...XXXXXXXXXXXX
...XXXXXXXXXXX.
..XXXXXXXXXXX..
XXXXXXXXXXXX...
XXXXXXXXXXXXX..
X..XXXXXXXXXXX.
...XXXXXXX..XXX
...XXXXXX....X.
..XXX..XX......
..XX...XXX.....
........X......
""".strip().splitlines()


def in_emblem(x, y):
    row, col = 7 - y, x + 7
    return 0 <= row < 15 and 0 <= col < 15 and EMBLEM[row][col] == "X"


def splat(colour=PINK, r=13, shine="FFFFFF", d=4):
    r, d = float(r), int(d)

    def f(x, y, z):
        rr = r if z else r * 0.9
        if in_splat(x, y, rr, 0.35):
            if z == 0 and -r * 0.38 < x < -r * 0.1 and r * 0.1 < y < r * 0.34 and math.hypot(x, y) < r * 0.5:
                return shine
            return colour
    return _fill(r + 1, d, f)


# Wet paint on a wall: a round body, arms thrown out at uneven angles and lengths (degrees, length, bulb), and runs that
# drip straight down (x, how far, bulb). Uneven on purpose: even knobs read as a germ, not as paint.
BODY = 10.2
ARMS = ((58, 17.5, 3.0), (98, 13.0, 1.9), (142, 17.0, 2.7), (184, 11.8, 1.7), (20, 13.0, 1.7), (-14, 16.0, 2.3), (212, 14.5, 1.9))
RUNS = ((-4.2, -17.5, 3.1), (3.6, -13.0, 2.1), (8.6, -15.0, 1.9))
DROPS = ((17.0, 7.6, 1.6), (-9.0, 16.4, 1.5), (16.5, 17.0, 1.3))


def paint(colour="FF3F92", light="FF86BC", dark="D4246F", shine="FFFFFF"):
    def reach(x, y):
        """How deep inside the paint a point lies (below 0: outside)."""
        q = math.hypot(x, y)
        best = BODY - q
        for deg, ln, bulb in ARMS:
            px, py = math.cos(math.radians(deg)), math.sin(math.radians(deg))
            along, off = x * px + y * py, abs(-x * py + y * px)
            if 0 < along <= ln:
                t = min(1.0, max(0.0, (along - BODY * 0.72) / (ln - BODY * 0.72)))
                best = max(best, 1.05 + 3.6 * (1 - t) ** 2.2 - off)               # wide where it leaves the body
            best = max(best, bulb - math.hypot(x - ln * px, y - ln * py))
        for a, end, bulb in RUNS:
            if end <= y <= 0:
                t = min(1.0, max(0.0, (-4 - y) / 6.0))
                best = max(best, 1.3 + 1.6 * (1 - t) ** 2 - abs(x - a))
            best = max(best, bulb - math.hypot(x - a, (y - end) * 0.85))
        for a, b, rr in DROPS:
            best = max(best, rr - math.hypot(x - a, y - b))
        return best

    out = {}
    for x in range(-21, 22):
        for y in range(-24, 21):
            d = reach(x, y)
            if d < 0:
                continue
            n = 3 + (1 if d > 1.0 else 0) + (1 if d > 2.6 else 0) + (1 if d > 5.0 else 0)
            for z in range(n):
                c = colour
                if z == n - 1:
                    if reach(x - 0.8, y + 0.8) < 0:
                        c = light
                    elif reach(x + 0.8, y - 0.8) < 0:
                        c = dark
                    elif (x + 3.4) ** 2 / 4.6 + (y - 4.6) ** 2 / 2.2 <= 1 or (x + 6) ** 2 + (y - 1.6) ** 2 <= 1.1:
                        c = shine
                out[(x, y, -z)] = c
    return out


def coin(r=13, d=5, mark=PINK):
    r, d = float(r), int(d)

    def f(x, y, z):
        q = math.hypot(x, y)
        if q > r + 0.35 - (0.9 if z in (0, d - 1) else 0):
            return None
        if z == 0 and q <= r - 2.6:                                    # sunk face with the raised emblem
            return mark if in_emblem(round(x * 13 / r), round(y * 13 / r)) else None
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


def tin(paint=PINK, label="7E55E0", front=0, r=13, h=17):
    """An open paint tin, brim full, paint running down its front. front=1: only the half towards the viewer, to be laid
    over whatever climbs out of it."""
    r, h, out = float(r), int(h), {}
    drip = {-9: 5, -8: 6, -7: 3, -3: 8, -2: 10, -1: 9, 0: 4, 4: 5, 5: 7, 6: 5, 9: 3, 10: 4}
    n = int(r + 2)
    for x in range(-n, n + 1):
        for z in range(-n, n + 1):
            q = math.hypot(x, z)
            if front and z > -3:
                continue
            for y in range(h):
                rim = y >= h - 2
                if q > r + (1.0 if rim or y < 1 else 0):
                    continue
                if q < r - 1.6:
                    if y == h - 2 and not front:
                        out[(x, y, z)] = paint
                    elif y < h - 2 and not front:
                        out[(x, y, z)] = paint
                    continue
                c = "C3CEE4" if rim or y < 1 else "93A1C2"
                if 3 <= y <= h - 6:
                    c = label
                    if abs(x) <= 4 and in_splat(x, y - (h - 3) / 2.0 + 0.5, 4.6, 0.35):
                        c = "FFF4D6"
                if z < 0 and q > r - 1.2 and x in drip and y >= h - drip[x]:
                    c = paint
                out[(x, y, z)] = c
    return out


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


def arrow_down(colour="FFB81C", light="FFE066", r=12, d=6):
    """The guide arrow: a wide head and a thick shaft, so it is an arrow at 16 px."""
    poly = [(0, -12), (-12, 0), (-5.6, 0), (-5.6, 12), (5.6, 12), (5.6, 0), (12, 0)]
    return _poly(poly, colour, light, r, d)


def tick(colour="35C759", light="86F09A", r=11, d=6):
    poly = [(-11, 0.5), (-6.8, 4.7), (-3.4, 1.3), (6.8, 11.5), (11, 7.3), (-3.4, -7.1)]
    return _poly(poly, colour, light, r, d)


def cross(colour="F0353F", light="FF8A86", r=11, d=6):
    a, b = 10.5, 5.6
    poly = [(-a, b), (-b, a), (0, a - b), (b, a), (a, b), (a - b, 0), (a, -b), (b, -a), (0, b - a), (-b, -a), (-a, -b), (b - a, 0)]
    return _poly(poly, colour, light, r, d)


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


MODELS = {k: v for k, v in list(globals().items()) if callable(v) and not k.startswith("_") and k not in ("in_splat", "in_emblem")}
