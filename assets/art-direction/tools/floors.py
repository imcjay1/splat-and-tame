"""Island floor scatter for Splat and Tame (ORIGINAL). Pure Python: python3 floors.py writes assets/world/<Island>Floor.json and GiftChest.json.
Low, walk-through ground detail for each island's spawn zone: no box taller than 1.5 studs and no box top above 1.5 studs, so creatures and players
walk straight through it. Budget 400 boxes per island. Anchor = island centre at ground level (y=0), same format as the Dressing files.
Placement: jittered sampling inside the spawn square, keeping clear of the island centre (arrival) and the four axis corridors (gates and bridges)."""
import math, random, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from world import save, gift_chest

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "world")
MAXH = 1.5
SM = "SmoothPlastic"

def B(x, y0, z, sx, sy, sz, col, mat=SM):
    """Box from its base: centre x/z, bottom y0, size. Rounded to 0.05 studs."""
    r = lambda v: round(v, 3)
    return dict(offset=[r(x), r(y0 + sy / 2), r(z)], size=[r(sx), r(sy), r(sz)], colour=col, material=mat)

# ------------------------------------------------------------------ clusters (each returns a list of boxes around (x, z))
def m_tuft(rnd, x, z):
    g = ("#3FB83A", "#4FC43A", "#2FA83A", "#7AD84A"); out = []
    for i in range(3):
        h = rnd.uniform(0.8, 1.4); out.append(B(x + rnd.uniform(-0.8, 0.8), 0, z + rnd.uniform(-0.8, 0.8), 0.5, h, 0.5, rnd.choice(g)))
    return out

def m_flowers(rnd, x, z):
    heads = ("#FF6B8B", "#FFD166", "#FFFFFF", "#C9B6FF", "#FF9F45"); col = rnd.choice(heads); out = []
    for i in range(rnd.randint(2, 3)):
        fx, fz = x + rnd.uniform(-1.2, 1.2), z + rnd.uniform(-1.2, 1.2); h = rnd.uniform(0.7, 0.95)
        out += [B(fx, 0, fz, 0.3, h, 0.3, "#3FA83A"), B(fx, h, fz, 1.0, 0.4, 1.0, col)]
    out.append(B(x, 0, z, 0.9, 0.2, 0.5, "#4FC43A"))                       # leaf at the foot
    return out

def m_clover(rnd, x, z):
    return [B(x, 0, z, rnd.uniform(2, 3.5), 0.12, rnd.uniform(1.5, 2.5), "#58B83E"), B(x + 0.6, 0.12, z - 0.3, 0.6, 0.12, 0.6, "#FFFFFF")]

def m_pebbles(rnd, x, z):
    return [B(x, 0, z, 0.9, 0.45, 0.7, "#9A8F86"), B(x + 0.8, 0, z + 0.5, 0.5, 0.3, 0.5, "#B5ABA2")]

def c_sprinkles(rnd, x, z):
    cols = ("#FF5E5E", "#FFD166", "#4FD1FF", "#7CF07C", "#B58BFF", "#FFFFFF"); out = []
    for i in range(rnd.randint(4, 6)):
        L = rnd.uniform(1.0, 1.6); along = rnd.random() < 0.5
        out.append(B(x + rnd.uniform(-1.8, 1.8), 0, z + rnd.uniform(-1.8, 1.8), L if along else 0.4, 0.25, 0.4 if along else L, rnd.choice(cols)))
    return out

def c_tile(rnd, x, z):
    a, b = rnd.choice((("#FFE4A8", "#E8B870"), ("#FFC2E2", "#FF8FC7"), ("#C8F5E8", "#8FE0C8")))
    return [B(x, 0, z, 3, 0.18, 3, b), B(x - 0.75, 0.18, z - 0.75, 1.5, 0.1, 1.5, a), B(x + 0.75, 0.18, z + 0.75, 1.5, 0.1, 1.5, a)]   # wafer-style checker

def c_gumdrops(rnd, x, z):
    cols = ("#FF4F7A", "#FFB020", "#4FD14A", "#4FB8FF", "#B58BFF"); out = []
    for i in range(rnd.randint(1, 3)):
        gx, gz = x + rnd.uniform(-1.4, 1.4), z + rnd.uniform(-1.4, 1.4); c = rnd.choice(cols)
        out += [B(gx, 0, gz, 1.8, 0.8, 1.8, c), B(gx, 0.8, gz, 1.2, 0.6, 1.2, c), B(gx - 0.3, 1.0, gz - 0.65, 0.3, 0.3, 0.1, "#FFFFFF")]
    return out

def c_dots(rnd, x, z):
    return [B(x + rnd.uniform(-1, 1), 0, z + rnd.uniform(-1, 1), 0.6, 0.15, 0.6, "#FFFFFF") for _ in range(3)]

def y_frost(rnd, x, z):
    out = [B(x, 0, z, rnd.uniform(3, 5), 0.1, rnd.uniform(2.5, 4), "#A8DAF5")]
    for i in range(2): out.append(B(x + rnd.uniform(-1.5, 1.5), 0, z + rnd.uniform(-1.2, 1.2), rnd.uniform(1, 2), 0.14, rnd.uniform(0.8, 1.5), rnd.choice(("#FFFFFF", "#C9C0F5"))))
    return out

def y_crystals(rnd, x, z):
    cols = ("#5FB8F0", "#9A84F0", "#40D0F0"); out = [B(x, 0, z, 1.4, 0.3, 1.2, "#8FB8D8")]
    for i in range(rnd.randint(2, 3)):
        cx, cz = x + rnd.uniform(-0.5, 0.5), z + rnd.uniform(-0.4, 0.4); h = rnd.uniform(0.6, 1.0); c = rnd.choice(cols)
        out.append(B(cx, 0.3, cz, 0.45, h, 0.45, c))
        if rnd.random() < 0.5: out.append(B(cx, 0.3 + h, cz, 0.2, 0.15, 0.2, "#E8FAFF", "Neon"))
    return out

def y_snow(rnd, x, z):
    return [B(x, 0, z, 1.3, 0.45, 1.0, "#FFFFFF"), B(x + 0.6, 0, z + 0.4, 0.7, 0.3, 0.6, "#EAF6FF")]

def s_puddle(rnd, x, z):
    w, d = rnd.uniform(2.5, 4), rnd.uniform(1.8, 2.8)
    return [B(x, 0, z, w, 0.08, d, "#2E3A4E"), B(x - w * 0.2, 0.08, z - d * 0.15, w * 0.35, 0.04, 0.3, "#7FA6C9")]

def s_slate(rnd, x, z):
    cols = ("#3C4A5C", "#56687F", "#46566C"); out = []
    for i in range(rnd.randint(2, 3)):
        out.append(B(x + rnd.uniform(-1.5, 1.5), 0, z + rnd.uniform(-1.5, 1.5), rnd.choice((1.5, 2, 2.5)), rnd.uniform(0.15, 0.3), rnd.choice((1.5, 2)), rnd.choice(cols)))
    return out

def s_rod(rnd, x, z):
    return [B(x, 0, z, 0.8, 0.3, 0.8, "#2F3B4B"), B(x, 0.3, z, 0.25, 0.95, 0.25, "#A9B6C8"), B(x, 1.25, z, 0.4, 0.25, 0.4, "#3FE0D0", "Neon")]

def s_crack(rnd, x, z):
    along = rnd.random() < 0.5; L = rnd.uniform(1.5, 2.5)
    return [B(x, 0, z, L if along else 0.2, 0.06, 0.2 if along else L, "#3FE0D0", "Neon"), B(x + (L / 2 if along else 0), 0, z + (0 if along else L / 2), 0.2 if along else 0.9, 0.06, 0.9 if along else 0.2, "#3FE0D0", "Neon")]

def patch(cols):
    """Big flat tonal patch (two overlapping slabs): breaks up the plain ground from far away for 2 boxes."""
    def f(rnd, x, z):
        a, b = cols
        w, d = rnd.uniform(6, 11), rnd.uniform(5, 9)
        return [B(x, 0, z, w, 0.04, d, a), B(x + rnd.uniform(-2, 2), 0, z + rnd.uniform(-2, 2), w * 0.6, 0.07, d * 1.25, b)]   # heights chosen not to match other flat pieces (no z-fighting)
    return f

# island: (half of scatter square, cluster table with weights, spacing, centre clear radius, seed)
ISLANDS = dict(
    Meadow=(62, [(patch(("#5CBF3E", "#7AD650")), 2), (m_tuft, 5), (m_flowers, 3), (m_clover, 1), (m_pebbles, 1)], 6.4, 10, 11),
    Candy=(44, [(patch(("#FFB0DA", "#FF7FBF")), 2), (c_sprinkles, 3), (c_tile, 2), (c_gumdrops, 2), (c_dots, 1)], 5.6, 8, 12),
    Crystal=(37, [(patch(("#B4E0F8", "#E6F7FF")), 2), (y_frost, 2), (y_crystals, 3), (y_snow, 1)], 5.8, 8, 13),
    Storm=(32, [(patch(("#3E4D62", "#56677D")), 2), (s_puddle, 2), (s_slate, 2), (s_rod, 2), (s_crack, 1)], 6.4, 7, 14),
)
BUDGET = 400

def scatter(name):
    half, table, step, clear, seed = ISLANDS[name]; rnd = random.Random(seed)
    pts = []
    n = int(2 * half / step)
    for i in range(n):
        for j in range(n):
            x = -half + (i + 0.5) * step + rnd.uniform(-0.4, 0.4) * step; z = -half + (j + 0.5) * step + rnd.uniform(-0.4, 0.4) * step
            if math.hypot(x, z) < clear: continue                                   # arrival spot stays clear
            if (abs(x) < 4 or abs(z) < 4) and max(abs(x), abs(z)) > half - 14: continue   # gate and bridge corridors near the edge
            pts.append((x, z))
    rnd.shuffle(pts)
    fns = [f for f, w in table for _ in range(w)]; out = []; used = 0
    for (x, z) in pts:
        bx = rnd.choice(fns)(rnd, x, z)
        if len(out) + len(bx) > BUDGET: break
        out += bx; used += 1
    for b in out:
        assert b["size"][1] <= MAXH + 1e-6 and b["offset"][1] + b["size"][1] / 2 <= MAXH + 1e-6, b
    return out, used, len(pts)

if __name__ == "__main__":
    for name in ISLANDS:
        boxes, used, avail = scatter(name)
        save(name + "Floor", boxes, [0, 0, 0], os.path.join(OUT, name + "Floor.json"),
             note="sparse walk-through floor scatter across the spawn zone; anchor = island centre at ground level (y=0); no box taller than %.1f studs or topping out above it; clear of the centre and the axis corridors near the edge" % MAXH)
        print(name, len(boxes), "boxes,", used, "clusters of", avail, "slots")
    ch = gift_chest(); save("GiftChest", ch, [0, 0, 0], os.path.join(OUT, "GiftChest.json"), note="dresses 6x6x3 base; base centre; front -Z; treasure chest with domed lid, gold bands and lock")
    print("GiftChest", len(ch), "boxes")
