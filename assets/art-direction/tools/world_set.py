"""Themed dressing, gates, bridge, egg shop and clouds for Splat and Tame (ORIGINAL work). Pure Python. Same conventions as world.py:
Studio axes (+X right, +Y up, -Z forward), anchor = base centre on the ground unless stated, front faces -Z."""
import math, random
try:
    from world import Grid, merge, place, save
except ImportError:
    pass   # exec'd in one namespace inside Blender

def _ring(g, cx, cy, r, f):
    for i in range(-int(r) - 1, int(r) + 1):
        for j in range(-int(r) - 1, int(r) + 1):
            d = math.hypot(i + .5, j + .5)
            if d <= r: g.set(cx + i, cy + j, 0, f(i, j, d), "SmoothPlastic")

# ---------------------------------------------------------------- candy
def lollipop(c1="#FF4FA3", c2="#FFFFFF", c3="#FFD166"):
    g = Grid((2, 2, 2)); g.box(-2, 2, 0, 16, -2, 2, "#FFFFFF")                        # 2-stud stick (one cell wide x2)
    h = Grid((2, 2, 2))
    for i in range(-3, 3):
        for j in range(-3, 3):
            d = math.hypot(i + .5, j + .5)
            if d <= 3.1: h.set(i, 8 + 2 + j + 3, 0, (c1, c2, c3)[int(d) % 3] if d > 0.9 else c3)
    hb = h.boxes()
    for b in hb: b["size"][2] = 4; b["offset"][2] = 0
    return merge(g.boxes(), [dict(b, offset=[b["offset"][0], b["offset"][1] + 2, 0]) for b in hb])

def candy_cane(a="#FF4FA3", b="#FFFFFF"):
    g = Grid()
    for y in range(0, 16, 2): g.box(-1, 1, y, y + 2, -1, 1, a if (y // 2) % 2 == 0 else b)
    g.box(-1, 3, 16, 18, -1, 1, a); g.box(3, 5, 16, 18, -1, 1, b); g.box(5, 7, 14, 18, -1, 1, a); g.box(5, 7, 12, 14, -1, 1, b)
    return g.boxes()

def gumdrop_cluster(cols=("#8FF0D0", "#FF8FC7", "#FFF1A8")):
    g = Grid()
    for n, (x, z, w, c) in enumerate(((-5, 0, 4, cols[0]), (3, -2, 3, cols[1]), (1, 5, 3, cols[2]))):
        g.box(x - w, x + w, 0, 3, z - w, z + w, c); g.box(x - w + 1, x + w - 1, 3, 5, z - w + 1, z + w - 1, c); g.box(x - 1, x + 1, 5, 6, z - 1, z + 1, c)
        g.box(x - 1, x, 5, 6, z - 1, z, "#FFFFFF")
    return g.boxes()

def cupcake(wrap="#FF5FA8", wrap2="#FFFFFF", icing="#FFF1A8", cherry="#FF3B3B"):
    g = Grid()
    for x in range(-4, 4, 2): g.box(x, x + 2, 0, 4, -3, 3, wrap if (x // 2) % 2 == 0 else wrap2)
    g.box(-5, 5, 4, 7, -4, 4, icing); g.box(-4, 4, 7, 9, -3, 3, "#FFC2E2"); g.box(-2, 2, 9, 11, -2, 2, icing); g.box(-1, 1, 11, 13, -1, 1, cherry)
    return g.boxes()

# ---------------------------------------------------------------- crystal
def crystal_cluster(cols=("#7FD4FF", "#B79CFF", "#E8F8FF")):
    g = Grid()
    for (x, z, w, h, c, n) in ((0, 0, 4, 18, cols[0], True), (-6, 2, 3, 11, cols[1], False), (5, -2, 3, 13, cols[2], False), (-2, -6, 2, 8, cols[1], False)):
        g.box(x - w, x + w, 0, h, z - w, z + w, c); g.box(x - w + 1, x + w - 1, h, h + 3, z - w + 1, z + w - 1, c); g.box(x - 1, x + 1, h + 3, h + 5, z - 1, z + 1, c, "Neon" if n else "SmoothPlastic")
    g.box(-8, 8, 0, 1, -7, 7, "#C9ECFF")
    return g.boxes()

def ice_boulder():
    g = Grid(); g.box(-6, 6, 0, 5, -5, 5, "#BFE6FF"); g.box(-4, 4, 5, 8, -3, 3, "#E8F8FF"); g.box(-2, 2, 8, 9, -2, 2, "#FFFFFF"); g.box(6, 10, 0, 3, -2, 3, "#9AD8FF")
    return g.boxes()

def frost_tree():
    g = Grid(); g.box(-1, 1, 0, 6, -1, 1, "#6A5A8A")
    for (w, y0, y1, c) in ((6, 5, 8, "#7FD4FF"), (5, 8, 11, "#9AD8FF"), (3, 11, 14, "#BFE6FF"), (1, 14, 17, "#E8F8FF")): g.box(-w, w, y0, y1, -w, w, c); g.box(-w, w, y1 - 1, y1, -w, w, "#FFFFFF")
    return g.boxes()

def crystal_spire():
    g = Grid(); g.box(-3, 3, 0, 2, -3, 3, "#6F66C0")
    for (w, y0, y1) in ((3, 2, 12), (2, 12, 18), (1, 18, 22)): g.box(-w, w, y0, y1, -w, w, "#B79CFF")
    g.box(-1, 1, 4, 20, -1, 1, "#E8D8FF", "Neon"); g.box(-1, 1, 22, 24, -1, 1, "#FFFFFF", "Neon")
    return g.boxes()

# ---------------------------------------------------------------- storm
def lightning_rod():
    g = Grid(); g.box(-3, 3, 0, 2, -3, 3, "#2F3B4B"); g.box(-2, 2, 2, 4, -2, 2, "#56687F"); g.box(-1, 1, 4, 26, -1, 1, "#A9B6C8")
    for y in (8, 14, 20): g.box(-3, 3, y, y + 1, -1, 1, "#3FE0D0", "Neon")
    g.box(-1, 1, 26, 30, -1, 1, "#FFE14D", "Neon"); g.box(-2, 2, 30, 31, -2, 2, "#FFFFFF", "Neon")
    return g.boxes()

def slate_spire():
    g = Grid(); g.box(-5, 5, 0, 4, -4, 4, "#3C4A5C"); g.box(-4, 3, 4, 9, -3, 3, "#56687F"); g.box(-3, 2, 9, 14, -2, 2, "#3C4A5C"); g.box(-2, 1, 14, 18, -1, 1, "#56687F")
    g.box(-5, -4, 1, 3, -4, -3, "#3FE0D0", "Neon")
    return g.boxes()

def storm_cloud_puff():
    g = Grid(); g.box(-7, 7, 0, 3, -4, 4, "#8E9BB0"); g.box(-5, 5, 3, 6, -3, 3, "#AEB9CA"); g.box(-3, 3, 6, 8, -2, 2, "#CBD3DF"); g.box(-9, -7, 0, 2, -2, 2, "#76849A")
    return g.boxes()

def bolt_stone():
    g = Grid(); g.box(-5, 5, 0, 14, -2, 2, "#3C4A5C"); g.box(-4, 4, 14, 16, -2, 2, "#56687F")
    for (x, y) in ((1, 12), (0, 10), (1, 8), (-1, 6), (0, 4)): g.box(x, x + 2, y, y + 2, -3, -2, "#FFE14D", "Neon")
    return g.boxes()

# ---------------------------------------------------------------- gates (anchor = centre of the 10x10 pad at ground level, passage runs along Z, front faces -Z; rotate 90 for X-axis gates)
def gate_arch(theme):
    T = dict(
        meadow=dict(p=("#8A5A32", "#A8703F"), lintel="#6CCB4A", acc="#FF9F6B", glow=False),
        candy=dict(p=("#FF5FA8", "#FFFFFF"), lintel="#FF8FC7", acc="#FFF1A8", glow=False),
        crystal=dict(p=("#8FCBF5", "#BFE6FF"), lintel="#E8F8FF", acc="#FFFFFF", glow=True),
        storm=dict(p=("#3C4A5C", "#56687F"), lintel="#2F3B4B", acc="#FFE14D", glow=True))[theme]
    g = Grid(); a = T["acc"]
    for sgn in (-1, 1):
        x0 = 4 if sgn > 0 else -7
        g.box(x0 - 1 if sgn < 0 else x0, x0 + 3 + (1 if sgn > 0 else 0), 0, 2, -3, 3, T["p"][0])                    # foot
        for y in range(2, 18, 2): g.box(x0, x0 + 3, y, y + 2, -2, 2, T["p"][(y // 2) % 2])
        g.box(4 if sgn > 0 else -5, 5 if sgn > 0 else -4, 2, 18, -2, 2, a, "Neon") if T["glow"] else None
    g.box(-8, 8, 18, 22, -3, 3, T["lintel"]); g.box(-8, 8, 22, 23, -2, 2, a, "Neon" if T["glow"] else "SmoothPlastic")
    g.box(-4, 4, 17, 18, -1, 1, a, "Neon")
    if theme == "meadow":
        for x in (-6, -2, 2, 6): g.box(x - 1, x + 1, 23, 25, -1, 1, "#3FB83A"); g.box(x, x + 1, 25, 26, 0, 1, "#FF6B8B")
    if theme == "candy":
        for (x, c) in ((-6, "#8FF0D0"), (-2, "#FFF1A8"), (2, "#8FF0D0"), (6, "#FFF1A8")): g.box(x - 2, x + 2, 23, 26, -2, 2, c); g.box(x - 1, x + 1, 26, 27, -1, 1, "#FFFFFF")
    if theme == "crystal":
        for (x, h) in ((-6, 5), (-3, 8), (0, 11), (3, 8), (6, 5)): g.box(x - 1, x + 1, 23, 23 + h, -1, 1, "#9AD8FF"); g.box(x - 1, x + 1, 23 + h - 1, 23 + h, -1, 1, "#FFFFFF", "Neon")
    if theme == "storm":
        for (x, y, w) in ((1, 23, 2), (-1, 25, 2), (1, 27, 2), (-1, 29, 2)): g.box(x, x + w, y, y + 2, -1, 1, "#FFE14D", "Neon")
        g.box(-8, -6, 23, 26, -2, 2, "#56687F"); g.box(6, 8, 23, 26, -2, 2, "#56687F")
    return g.boxes()

# ---------------------------------------------------------------- bridge (anchor = centre of the deck top, y=0; runs along Z, 10 wide x 70 long)
def bridge(length=70, width=10):
    g = Grid((1, 1, 1)); h = length // 2; w = width // 2
    wood, wood2, rope = "#C98A52", "#A8703F", "#E8CFA0"
    for z in range(-h, h, 2): g.box(-w, w, 0, 1, z, z + 1, wood if (z // 2) % 2 == 0 else wood2)           # planks, laid ON the 2-thick deck (top at y=1)
    g.box(-w, -w + 1, -1, 0, -h, h, "#7A5230"); g.box(w - 1, w, -1, 0, -h, h, "#7A5230")                  # edge beams
    for sgn in (-1, 1):
        x = sgn * (w - 1) if sgn > 0 else -w
        for z in range(-h, h + 1, 10):
            zz = min(z, h - 1); g.box(x, x + 1, 0, 6, zz, zz + 1, "#7A5230"); g.box(x, x + 1, 6, 7, zz, zz + 1, "#F2CF98")
        for z in range(-h, h, 10):
            g.box(x, x + 1, 5, 6, z + 1, z + 5, rope); g.box(x, x + 1, 4, 5, z + 5, z + 9, rope)            # rope top rail with a dip mid-span
            g.box(x, x + 1, 2, 3, z + 1, z + 9, rope)                                                       # lower rope
    return g.boxes()

# ---------------------------------------------------------------- egg shop (front faces -Z; stands sit in front of it)
def egg_shop(width=26):
    g = Grid(); w = width // 2
    g.box(-w, w, 0, 14, 4, 6, "#C98A52"); g.box(-w, w, 14, 16, 3, 7, "#8A5A32")
    for x in range(-w, w, 4): g.box(x, x + 4, 5, 9, 3, 4, "#F0EADC" if (x // 4) % 2 else "#FFD166")    # shelf front slats
    for x in (-w, w - 2): g.box(x, x + 2, 0, 12, -6, -4, "#8A5A32")                                    # front posts
    for k, y in enumerate((12, 13, 14)):
        for x in range(-w, w, 3): g.box(x, x + 3, y, y + 1, -7 + k * 2, 5 + 0, "#FF5E5E" if (x // 3) % 2 else "#FFFFFF")  # striped awning, 3 steps
    for (x0, x1, y0, y1) in ((-3, 3, 17, 19), (-4, 4, 19, 22), (-4, 4, 22, 24), (-3, 3, 24, 26), (-1, 1, 26, 27)): g.box(x0, x1, y0, y1, 3, 5, "#FFF6E4")   # egg sign
    for k, x in enumerate((-8, 0, 8)):                                                                  # shelf windows with eggs
        g.box(x - 3, x + 3, 6, 12, 3, 4, "#5A4634"); g.box(x - 3, x + 3, 5, 6, 2, 4, "#F2CF98")
        for e, c in enumerate(("#FFF6E4", "#FF8FC7", "#FFD166")): g.box(x - 3 + e * 2, x - 1 + e * 2, 6, 9, 2, 3, c)
    g.box(-3, 1, 20, 21, 2, 3, "#FF8FC7"); g.box(0, 3, 23, 24, 2, 3, "#FF8FC7"); g.box(-1, 1, 27, 28, 3, 5, "#FFD166", "Neon")
    return g.boxes()

# ---------------------------------------------------------------- clouds (anchor = base centre, flat underside at y=0)
CLOUDS = {  # name: (blobs, spread_x, spread_z, rmin, rmax, seed)
    "Cloud1": (5, 14, 6, 6, 10, 1), "Cloud2": (4, 10, 5, 5, 8, 2), "Cloud3": (6, 18, 8, 5, 9, 3),
    "Cloud4": (3, 6, 4, 6, 9, 4), "Cloud5": (5, 12, 10, 5, 9, 5), "Cloud6": (7, 22, 7, 4, 8, 6)}
def cloud(name):
    n, sx, sz, r0, r1, seed = CLOUDS[name]; rnd = random.Random(seed); u = 3; g = Grid((u, u, u))
    blobs = [(rnd.uniform(-sx, sx), rnd.uniform(-sz, sz), rnd.uniform(r0, r1)) for _ in range(n)]
    for i in range(-14, 14):
        for k in range(-8, 8):
            x, z = (i + .5) * u, (k + .5) * u
            top = 0
            for (bx, bz, r) in blobs:
                d = math.hypot(x - bx, (z - bz) * 1.3)
                if d < r: top = max(top, int(math.sqrt(max(r * r - d * d, 0)) / u * 1.1) + 1)
            for j in range(min(top, 4)): g.set(i, j, k, "#FFFFFF" if j >= 2 else ("#F2F8FF" if j == 1 else "#DCEAF8"))
    return g.boxes()
