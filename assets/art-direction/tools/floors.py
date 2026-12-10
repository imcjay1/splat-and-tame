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

def y_crack(rnd, x, z):
    """Dark frost crack: a zigzag of thin flat slivers, so the pale ground gets some dark contrast."""
    out = []; cx, cz = x, z; along = rnd.random() < 0.5
    for i in range(3):
        L = rnd.uniform(1.2, 2.2)
        if along: out.append(B(cx + L / 2, 0, cz, L, 0.05, 0.25, "#5878A8")); cx += L; cz += rnd.choice((-0.25, 0.25))
        else: out.append(B(cx, 0, cz + L / 2, 0.25, 0.05, L, "#5878A8")); cz += L; cx += rnd.choice((-0.25, 0.25))
        along = not along
    return out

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
    Crystal=(37, [(patch(("#C9B8F5", "#B09CF0")), 2), (patch(("#8FE0E0", "#6CCFD6")), 2), (y_crack, 2), (y_frost, 1), (y_crystals, 3), (y_snow, 1)], 5.8, 8, 13),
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

# ------------------------------------------------------------------ props that dress grey-box Parts
from world import Grid

def _disc(g, r, y0, y1, col, mat=SM, lobes=None, seed=0, cx=0.0, cz=0.0):
    """Fill a disc of radius r (optionally with splat lobes) on the grid between y0 and y1."""
    rnd = random.Random(seed); ph = rnd.uniform(0, 6.28); ux, _, uz = g.u
    n = int(math.ceil((r * 1.4) / ux)) + 1
    for i in range(-n, n):
        for k in range(-n, n):
            x, z = (i + 0.5) * ux, (k + 0.5) * uz; a = math.atan2(z, x)
            rr = r * (1 + (0.28 * max(0, math.cos(a * lobes + ph)) ** 3 if lobes else 0))
            if math.hypot(x, z) <= rr: g.box(cx + i * ux, cx + (i + 1) * ux, y0, y1, cz + k * uz, cz + (k + 1) * uz, col, mat)

def spawn_pad():
    """Round paint-splat spawn pad dressing the 6x6x1 Spawn part. Anchor = pad top centre. Max height 0.5 (flat)."""
    g = Grid((0.5, 0.1, 0.5))
    _disc(g, 2.45, 0, 0.2, "#FF2BD6", lobes=5, seed=3)                      # magenta splat, lobes stay on the 6x6 pad
    _disc(g, 1.7, 0.2, 0.3, "#18E0FF")                                        # cyan inner disc
    _disc(g, 0.8, 0.3, 0.4, "#FFFFFF")                                        # white centre
    out = g.boxes()
    for (x, z, c) in ((2.3, 0, "#6CCB4A"), (-2.3, 0, "#FF8FC7"), (0, 2.3, "#9AD8FF"), (0, -2.3, "#FFE14D")):   # island-accent rim studs
        out.append(B(x, 0.2, z, 0.5, 0.3, 0.5, c))
    return out

def pen_floor():
    """Cosy pen floor for the 26x26 Pen top. Anchor = pen top centre (y=0). Middle 20x20 stays flat (straw tiles only, 0.2 or less);
    troughs and bowls sit in the 3-stud edge band, away from the 8-stud gate gap in the front (-Z) side. Nothing over 1 stud."""
    rnd = random.Random(21); out = [B(0, 0, 0, 26, 0.1, 26, "#F0C060")]
    for i in range(-6, 7, 2):                                                  # hay tiles, checker
        for k in range(-6, 7, 2):
            if (i // 2 + k // 2) % 2 == 0 and rnd.random() < 0.6: out.append(B(i * 2.0, 0.1, k * 2.0, 3.6, 0.06, 3.6, rnd.choice(("#E8A93A", "#F7D070"))))
    for _ in range(22):                                                        # loose straw strands
        along = rnd.random() < 0.5; L = rnd.uniform(1.2, 2.2)
        out.append(B(rnd.uniform(-11.5, 11.5), 0.16, rnd.uniform(-11.5, 11.5), L if along else 0.2, 0.05, 0.2 if along else L, rnd.choice(("#FFE08A", "#D99A2A"))))
    def trough(x, z, alongx):
        sx, sz = (3.6, 1.4) if alongx else (1.4, 3.6); w = "#9A6A3E"
        o = [B(x, 0.1, z, sx, 0.2, sz, w), B(x, 0.3, z, sx - 0.4, 0.45, sz - 0.4, "#4FB8FF")]
        if alongx: o += [B(x, 0.3, z - sz / 2 + 0.1, sx, 0.6, 0.2, w), B(x, 0.3, z + sz / 2 - 0.1, sx, 0.6, 0.2, w), B(x - sx / 2 + 0.1, 0.3, z, 0.2, 0.6, sz - 0.4, w), B(x + sx / 2 - 0.1, 0.3, z, 0.2, 0.6, sz - 0.4, w)]
        else: o += [B(x - sx / 2 + 0.1, 0.3, z, 0.2, 0.6, sz, w), B(x + sx / 2 - 0.1, 0.3, z, 0.2, 0.6, sz, w), B(x, 0.3, z - sz / 2 + 0.1, sx - 0.4, 0.6, 0.2, w), B(x, 0.3, z + sz / 2 - 0.1, sx - 0.4, 0.6, 0.2, w)]
        return o
    def bowl(x, z, feed):
        return [B(x, 0.1, z, 1.6, 0.25, 1.6, "#FF8FC7"), B(x, 0.35, z, 1.6, 0.3, 0.3, "#FF8FC7"), B(x, 0.35, z, 0.3, 0.3, 1.6, "#FF8FC7"), B(x, 0.35, z, 1.1, 0.25, 1.1, feed)]
    out += trough(-8.5, 11.0, True) + trough(8.5, 11.0, True) + trough(-11.0, 0, False) + trough(11.0, 2, False)   # inner fence face is at 12
    out += bowl(-11.0, -9, "#C98A3A") + bowl(11.0, -9, "#7CD04A") + bowl(-3.5, 11.0, "#FFD166") + bowl(11.0, 8.0, "#C98A3A")
    return out

GATE_ACCENT = dict(Meadow="#3FE06A", Candy="#FF8FC7", Crystal="#9AD8FF", Storm="#FFE14D")

def gate_pad(accent):
    """Glowing rune circle dressing the 10x10 gate pad. Anchor = pad top centre. Stone disc, Neon ring (octagon), four rune marks, centre gem."""
    out = [B(0, 0, 0, 9.0, 0.08, 9.0, "#4A4560"), B(0, 0, 0, 7.6, 0.1, 3.6, "#3A3550"), B(0, 0, 0, 3.6, 0.1, 7.6, "#3A3550")]
    r, t, N = 0.12, 0.3, "Neon"
    for s in (-1, 1):                                                          # octagon ring: 4 straight sides + 4 diagonals (2 steps each)
        out += [B(s * 3.55, 0.1, 0, t, r, 3.0, accent, N), B(0, 0.1, s * 3.55, 3.0, r, t, accent, N)]
    for sx in (-1, 1):
        for sz in (-1, 1):                                                     # diagonal steps joining side ends (3.55, 1.5) and (1.5, 3.55)
            out += [B(sx * px, 0.1, sz * pz, 0.55, r, 0.55, accent, N) for (px, pz) in ((3.2, 2.0), (2.6, 2.6), (2.0, 3.2))]
    for s in (-1, 1):                                                          # rune marks on the axes inside the ring
        out += [B(s * 2.2, 0.1, 0, 0.25, r, 1.2, accent, N), B(s * 2.2, 0.1, 0, 0.9, r, 0.25, accent, N), B(0, 0.1, s * 2.2, 1.2, r, 0.25, accent, N), B(0, 0.1, s * 2.2, 0.25, r, 0.9, accent, N)]
    out += [B(0, 0.1, 0, 1.0, 0.15, 1.0, accent, N), B(0, 0.25, 0, 0.5, 0.15, 0.5, "#FFFFFF", N)]
    return out

if __name__ == "__main__":
    for name in ISLANDS:
        boxes, used, avail = scatter(name)
        save(name + "Floor", boxes, [0, 0, 0], os.path.join(OUT, name + "Floor.json"),
             note="sparse walk-through floor scatter across the spawn zone; anchor = island centre at ground level (y=0); no box taller than %.1f studs or topping out above it; clear of the centre and the axis corridors near the edge" % MAXH)
        print(name, len(boxes), "boxes,", used, "clusters of", avail, "slots")
    ch = gift_chest(); save("GiftChest", ch, [0, 0, 0], os.path.join(OUT, "GiftChest.json"), note="dresses 6x6x3 base; base centre; front -Z; treasure chest with domed lid, gold bands and lock")
    print("GiftChest", len(ch), "boxes")
    sp = spawn_pad(); assert len(sp) <= 40 and max(b["offset"][1] + b["size"][1] / 2 for b in sp) < 0.6
    save("SpawnPad", sp, [0, 0, 0], os.path.join(OUT, "SpawnPad.json"), note="dresses the 6x6x1 Spawn part; anchor = pad top centre; round paint-splat pad, flat (top 0.5 or less above the pad)")
    print("SpawnPad", len(sp), "boxes")
    pf = pen_floor(); assert len(pf) <= 120 and max(b["offset"][1] + b["size"][1] / 2 for b in pf) <= 1.0
    for b in pf:
        x, z = b["offset"][0], b["offset"][2]; top = b["offset"][1] + b["size"][1] / 2
        if abs(x) < 10 and abs(z) < 10: assert top <= 0.25, b                 # middle 20x20 flat
    save("PenFloor", pf, [0, 0, 0], os.path.join(OUT, "PenFloor.json"), note="covers the 26x26 Pen top; anchor = pen top centre; middle 20x20 flat (0.25 or less), troughs and bowls in the edge band clear of the front gate gap; walk-through, nothing over 1 stud")
    print("PenFloor", len(pf), "boxes")
    for isl, acc in GATE_ACCENT.items():
        gp = gate_pad(acc); assert len(gp) <= 30
        save("GatePad_" + isl, gp, [0, 0, 0], os.path.join(OUT, "GatePad_%s.json" % isl), note="dresses the 10x10 gate pad under the arch; anchor = pad top centre; glowing rune circle, flat")
        print("GatePad_" + isl, len(gp), "boxes")
