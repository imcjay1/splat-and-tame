"""Island and prop generator for Splat and Tame (ORIGINAL, not pack-derived). Pure Python, no Blender needed for JSON.
Studio axes: x right, y UP, -z forward. A Grid stores cells of unit (ux,uy,uz) studs; boxes() greedy-merges equal (colour, material) cells.
Output box = {offset:[x,y,z] centre relative to anchor, size:[x,y,z], colour:'#RRGGBB', material}. Anchor convention: see assets/world/README.md."""
import math, json, random, os

class Grid:
    def __init__(s, unit=(1, 1, 1)):
        s.u = unit; s.c = {}
    def set(s, i, j, k, col, mat="SmoothPlastic"):
        s.c[(i, j, k)] = (col, mat)
    def box(s, x0, x1, y0, y1, z0, z1, col, mat="SmoothPlastic"):
        """Fill a box given in STUDS (snapped to the grid unit)."""
        ux, uy, uz = s.u
        for i in range(int(round(x0 / ux)), int(round(x1 / ux))):
            for j in range(int(round(y0 / uy)), int(round(y1 / uy))):
                for k in range(int(round(z0 / uz)), int(round(z1 / uz))):
                    s.c[(i, j, k)] = (col(i, j, k) if callable(col) else col, mat)
    def boxes(s):
        out = []; ux, uy, uz = s.u
        keys = {}
        for cell, km in s.c.items(): keys.setdefault(km, set()).add(cell)
        for (col, mat), cells in keys.items():
            cells = set(cells)
            for c in sorted(cells, key=lambda t: (t[1], t[0], t[2])):
                if c not in cells: continue
                x1 = c[0]
                while (x1 + 1, c[1], c[2]) in cells: x1 += 1
                z1 = c[2]
                while all((x, c[1], z1 + 1) in cells for x in range(c[0], x1 + 1)): z1 += 1
                y1 = c[1]
                while all((x, y1 + 1, z) in cells for x in range(c[0], x1 + 1) for z in range(c[2], z1 + 1)): y1 += 1
                for x in range(c[0], x1 + 1):
                    for y in range(c[1], y1 + 1):
                        for z in range(c[2], z1 + 1): cells.discard((x, y, z))
                lo = (c[0] * ux, c[1] * uy, c[2] * uz); hi = ((x1 + 1) * ux, (y1 + 1) * uy, (z1 + 1) * uz)
                out.append(dict(offset=[round((lo[i] + hi[i]) / 2, 3) for i in range(3)], size=[round(hi[i] - lo[i], 3) for i in range(3)], colour=col, material=mat))
        return out

def merge(*lists):
    r = []
    for l in lists: r += l
    return r

def place(boxes, dx=0, dy=0, dz=0, yaw=0):
    """Translate and rotate by multiples of 90 degrees about Y."""
    out = []
    for b in boxes:
        x, y, z = b["offset"]; sx, sy, sz = b["size"]
        for _ in range((yaw // 90) % 4):
            x, z = -z, x; sx, sz = sz, sx
        out.append(dict(offset=[round(x + dx, 3), round(y + dy, 3), round(z + dz, 3)], size=[sx, sy, sz], colour=b["colour"], material=b["material"]))
    return out

def hexmix(a, b, t):
    A = [int(a[i:i + 2], 16) for i in (1, 3, 5)]; B = [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return "#%02X%02X%02X" % tuple(int(A[i] + (B[i] - A[i]) * t) for i in range(3))

def jit(col, i, j, k, amt=0.06):
    r = random.Random(i * 73856093 ^ j * 19349663 ^ k * 83492791).random()
    return hexmix(col, "#FFFFFF" if r > 0.5 else "#000000", amt * abs(r - 0.5) * 2)

def save(name, boxes, anchor, path, note=""):
    d = dict(name=name, anchor=anchor, unit="studs", axes="Roblox: +X right, +Y up, -Z forward; offset is the box CENTRE relative to the anchor", note=note, count=len(boxes), boxes=boxes)
    os.makedirs(os.path.dirname(path), exist_ok=True); json.dump(d, open(path, "w"), indent=1)

# ------------------------------------------------------------------ island body
THEMES = dict(
    meadow=dict(rock=("#A8703F", "#8F5A30", "#7E6A5A", "#665A50"), lip="#6CCB4A", lip2="#4FA83A", vines=("#3FB83A", "#6CCB4A"), root="#8A5A32"),
    candy=dict(rock=("#FFB0D8", "#FFF1A8", "#C98A5A", "#8E5A3A"), lip="#FF8FC7", lip2="#FFC2E2", vines=("#8FF0D0", "#5FE0B8"), root="#FF5FA8"),
    crystal=dict(rock=("#BFE6FF", "#8FCBF5", "#9A8FE0", "#6F66C0"), lip="#F2FAFF", lip2="#C9ECFF", vines=("#E8F8FF", "#9AD8FF"), root="#B6A4FF"),
    storm=dict(rock=("#56687F", "#3C4A5C", "#2F3B4B", "#242E3B"), lip="#6B7F98", lip2="#3FE0D0", vines=("#A9B6C8", "#D5DDE8"), root="#2B3646"),
    plot=dict(rock=("#A8703F", "#8F5A30", "#7E6A5A", "#665A50"), lip="#6CCB4A", lip2="#4FA83A", vines=("#3FB83A", "#6CCB4A"), root="#8A5A32"),
)

def ground_square(half, col="#6CCB4A", thick=6):
    """RENDER-ONLY stand-in for the existing Ground Block (top at y=0, 6 thick). Not exported."""
    return [dict(offset=[0, -thick / 2, 0], size=[half * 2, thick, half * 2], colour=col, material="SmoothPlastic")]

def island_body(half=75, theme="meadow", depth=12, cell=6, top=-6, seed=3, seed_vines=24, vine_len=(10, 22)):
    """Floating-island underside for a SQUARE Ground of side 2*half (top at y=0, 6 thick). Rounded-square footprint (corners round off with depth),
    layered rock tapering to ~12%, grass skirt round the block edge with drips, hanging vines/roots. Anchor = Ground top centre. Body starts below y=top (-6); the Ground itself is NOT included."""
    T = THEMES[theme]; rock = T["rock"]; rnd = random.Random(seed); g = Grid((cell, cell, cell)); n = int(half / cell) + 3
    for L in range(depth):
        s = 1 - (L / depth) ** 0.85 * 0.88; hh = half * s; p = 6 - 4 * (L / depth)
        j = int(round((top - (L + 1) * cell) / cell)); tier = min(3, L * 4 // depth)
        band = rock[tier]; band2 = rock[min(3, tier + 1)] if L % 2 else rock[tier]
        for i in range(-n, n):
            for k in range(-n, n):
                x, z = (i + 0.5) * cell, (k + 0.5) * cell
                ang = math.atan2(z, x); wob = 1 + 0.06 * math.sin(ang * 5 + L) + 0.04 * math.sin(ang * 11 + L * 2) + 0.03 * math.sin(ang * 3 - L)
                if (abs(x) / (hh * wob)) ** p + (abs(z) / (hh * wob)) ** p <= 1:
                    g.set(i, j, k, band if ((i // 2) + (k // 2) + L) % 3 else band2)
    for q in range(10):                                           # stalactite chunks under the core
        a = rnd.random() * 2 * math.pi; rr = half * 0.12 * rnd.random() * 3; i, k = int(rr * math.cos(a) / cell), int(rr * math.sin(a) / cell)
        for m in range(rnd.randint(1, 3)): g.set(i, int(round((top - (depth + m) * cell) / cell)), k, rock[3])
    lgl = []
    def lgb(x0, x1, y0, y1, z0, z1, col): lgl.append(dict(offset=[round((x0 + x1) / 2, 3), round((y0 + y1) / 2, 3), round((z0 + z1) / 2, 3)], size=[round(x1 - x0, 3), round(y1 - y0, 3), round(z1 - z0, 3)], colour=col, material="SmoothPlastic"))
    seg = 6
    for side in range(4):                                         # skirt ring: 2 studs thick, hugging the block edge, alternating tones, with drips
        for t0 in range(0, int(2 * half), seg):
            t = -half + t0; t1 = min(t + seg, half)
            col = T["lip"] if (t0 // seg) % 2 == 0 else T["lip2"]
            if side == 0: lgb(t, t1, top, 0, -half - 2, -half, col)
            if side == 1: lgb(t, t1, top, 0, half, half + 2, col)
            if side == 2: lgb(-half - 2, -half, top, 0, t, t1, col)
            if side == 3: lgb(half, half + 2, top, 0, t, t1, col)
    for t in range(-int(half) + 6, int(half) - 6, 14):  # noqa            # drips below the skirt
        d = 3 + (t // 14) % 3 * 2
        lgb(t, t + 4, top - d, top, -half - 2, -half, T["lip2"]); lgb(t, t + 4, top - d, top, half, half + 2, T["lip2"])
        lgb(-half - 2, -half, top - d, top, t, t + 4, T["lip2"]); lgb(half, half + 2, top - d, top, t, t + 4, T["lip2"])
    vg = Grid((1, 1, 1)); vn = T["vines"]
    for q in range(seed_vines):                                   # thin vines and roots hanging from just under the skirt
        side = q % 4; u = rnd.uniform(-half * 0.85, half * 0.85); off = half * rnd.uniform(0.82, 0.96)
        x, z = {0: (u, -off), 1: (u, off), 2: (-off, u), 3: (off, u)}[side]; x = int(round(x)); z = int(round(z))
        ys = int(top - 6); L = rnd.randint(*vine_len)
        for t in range(L):
            vg.set(x, ys - t, z, vn[(t // 2) % 2] if q % 3 else T["root"])
            if t % 5 == 3 and q % 3: vg.set(x + 1, ys - t, z, vn[1]); vg.set(x - 1, ys - t, z, vn[0])
        if q % 3: vg.box(x - 1, x + 2, ys - L, ys - L + 1, z, z + 1, vn[1])
    return merge(g.boxes(), lgl, vg.boxes())

# ------------------------------------------------------------------ meadow dressing (each prop anchor = base centre on the ground)
def tree(trunk="#8A5A32", leaf=("#3FB83A", "#6CCB4A", "#9BE35A")):
    g = Grid()
    g.box(-1, 1, 0, 9, -1, 1, trunk)
    for (x0, x1, y0, y1, z0, z1, c) in ((-5, 5, 8, 12, -5, 5, leaf[0]), (-4, 4, 12, 16, -4, 4, leaf[1]), (-2, 2, 16, 19, -2, 2, leaf[2]), (-7, -5, 8, 11, -2, 2, leaf[1]), (5, 7, 8, 11, -2, 2, leaf[1]), (-2, 2, 8, 11, 5, 7, leaf[1])):
        g.box(x0, x1, y0, y1, z0, z1, c)
    g.box(-3, 3, 0, 1, -3, 3, "#6A4A2E"); return g.boxes()

def flower_patch(cols=("#FF6B8B", "#FFD166", "#FFFFFF", "#C9B6FF")):
    g = Grid(); rnd = random.Random(5)
    for q in range(12):
        x, z = rnd.randint(-8, 8), rnd.randint(-8, 8); c = cols[q % 4]; h = rnd.randint(2, 4)
        g.box(x, x + 1, 0, h, z, z + 1, "#2FA83A"); g.box(x - 1, x + 2, h, h + 1, z, z + 1, c); g.box(x, x + 1, h, h + 1, z - 1, z + 2, c); g.box(x, x + 1, h, h + 1, z, z + 1, "#FFD166")
    return g.boxes()

def rock_cluster(cols=("#9A958C", "#7F7A72", "#B5B0A6")):
    g = Grid()
    for (x0, x1, y0, y1, z0, z1, c) in ((-4, 3, 0, 3, -3, 3, cols[0]), (-2, 2, 3, 5, -2, 2, cols[2]), (3, 7, 0, 2, -1, 3, cols[1]), (-7, -4, 0, 2, 0, 3, cols[1])):
        g.box(x0, x1, y0, y1, z0, z1, c)
    return g.boxes()

def mushroom(cap="#FF6B5E", stem="#FFF1D6"):
    g = Grid(); g.box(-1, 1, 0, 3, -1, 1, stem); g.box(-3, 3, 3, 5, -3, 3, cap); g.box(-2, 2, 5, 6, -2, 2, cap)
    for (x, z) in ((-2, -1), (1, 1), (0, -2), (-1, 2)): g.box(x, x + 1, 5, 6, z, z + 1, "#FFFFFF")
    return g.boxes()


# ------------------------------------------------------------------ plot set (anchor = base centre on the ground, front faces -Z)
def fence(size=26, wood="#D9A066", wood2="#B07A44", cap="#F2CF98", gap=8):
    """Fence round the edge of the Pen floor (26x26). Posts every ~4-5 studs, two rails, a gate gap in the FRONT (-Z) side. Anchor = pen centre, ground level."""
    g = Grid(); h = size // 2; pos = [-h, -8, -4, 0, 4, 8, h]
    for t in pos:
        for (x, z) in ((t, -h), (t, h), (-h, t), (h, t)):
            if z == -h and abs(t) < gap // 2: continue
            g.box(x - 1, x + 1, 0, 6, z - 1, z + 1, wood2); g.box(x - 1, x + 1, 6, 7, z - 1, z + 1, cap)
    for y0 in (2, 4):
        g.box(-h, h, y0, y0 + 1, h, h + 1, wood)
        g.box(-h, -gap // 2, y0, y0 + 1, -h, -h + 1, wood); g.box(gap // 2, h, y0, y0 + 1, -h, -h + 1, wood)
        g.box(-h, -h + 1, y0, y0 + 1, -h, h, wood); g.box(h - 1, h, y0, y0 + 1, -h, h, wood)
    return g.boxes()

def upgrade_stand(accent="#FFD166", base="#8A6A4A", stone="#F0EADC", dark="#5A4634"):
    """Dresses the 6x6x3 stand base; a 6x4 sign frame stands behind the gem (z=+2). Gem and cap are Neon."""
    g = Grid()
    g.box(-3, 3, 0, 1, -3, 3, dark); g.box(-3, 3, 1, 3, -3, 3, stone)
    g.box(-3, 3, 2, 3, -3, -2, accent)
    g.box(-2, 2, 3, 4, -2, 2, base); g.box(-1, 1, 4, 5, -1, 1, accent)
    g.box(-1, 1, 5, 8, -1, 1, accent, "Neon"); g.box(-2, 2, 8, 9, -2, 2, accent, "Neon"); g.box(-1, 1, 9, 10, -1, 1, "#FFFFFF", "Neon")
    g.box(-3, 3, 3, 4, 2, 3, dark); g.box(-3, -2, 4, 8, 2, 3, dark); g.box(2, 3, 4, 8, 2, 3, dark); g.box(-3, 3, 7, 8, 2, 3, dark)
    g.box(-2, 2, 4, 7, 2, 3, "#FFF6E4")
    return g.boxes()

def gift_chest(wood="#B8733F", wood2="#E89A00", gold="#FFC93C", gold2="#E89A00", lid="#D9783A"):
    """6x6x3 base then a treasure chest on top (front -Z): wooden body, barrel-domed lid hinged at the back, two gold bands over body and lid,
    a gold plinth and rim, a gold lock plate with a keyhole on the front, and a few coins on the base. Half-stud grid."""
    g = Grid((0.5, 0.5, 0.5))
    g.box(-3, 3, 0, 1, -3, 3, "#5A4634"); g.box(-3, 3, 1, 3, -3, 3, "#F0EADC"); g.box(-3, 3, 2, 3, -3, -2.5, "#FFE9A8", "Neon")
    # body and plinth
    g.box(-2.5, 2.5, 3, 3.5, -2, 2, wood2); g.box(-2.5, 2.5, 3.5, 6, -2, 2, wood)
    # domed lid: stepped barrel profile in Y-Z, running along X
    for (y0, y1, zh) in ((6, 6.5, 2.0), (6.5, 7.5, 2.0), (7.5, 8.0, 1.5), (8.0, 8.5, 1.0)):
        g.box(-2.5, 2.5, y0, y1, -zh, zh, lid if y0 > 6 else gold)               # y 6..6.5 is the gold rim where lid meets body
    # gold bands: wrap the body and the dome, standing half a stud proud
    for x0 in (-2.0, 1.5):
        g.box(x0, x0 + 0.5, 3.5, 6, -2.5, -2, gold); g.box(x0, x0 + 0.5, 3.5, 6, 2, 2.5, gold)
        for (y0, y1, zh) in ((6, 7.5, 2.5), (7.5, 8.0, 2.0), (8.0, 8.5, 1.5), (8.5, 9.0, 1.0)):
            g.box(x0, x0 + 0.5, y0, y1, -zh, -zh + 0.5, gold); g.box(x0, x0 + 0.5, y0, y1, zh - 0.5, zh, gold)
        g.box(x0, x0 + 0.5, 8.5, 9.0, -1.0, 1.0, gold)
    # lock: plate on the front of the body and lid edge, keyhole, small hasp
    g.box(-0.5, 0.5, 5, 7, -2.5, -2, gold)
    g.box(-1.0, 1.0, 5.5, 6.5, -3.0, -2.5, gold2); g.box(-0.5, 0.0, 5.5, 6.0, -3.0, -2.5, "#2A1A10")
    # coins on the base
    for (x, z) in ((-3.0, -3.0), (2.0, -3.0), (2.0, 2.0)): g.box(x, x + 1.0, 3, 3.5, z, z + 1.0, gold)
    g.box(-1, 1, 8.5, 9, -0.5, 0.5, "#FFF6D0", "Neon")                         # glint along the top of the dome
    return g.boxes()

def rebirth_shrine(stone="#E4DFF5", dark="#6B5E9A", glow="#C9B6FF"):
    """6x6x3 base, then a twin-pillar arch 6 wide with a glowing ring."""
    g = Grid()
    g.box(-3, 3, 0, 1, -3, 3, dark); g.box(-3, 3, 1, 3, -3, 3, stone); g.box(-3, 3, 2, 3, -3, -2, glow, "Neon")
    for x in (-3, 2): g.box(x, x + 1, 3, 15, -1, 1, stone)
    g.box(-3, 3, 15, 17, -1, 1, stone); g.box(-2, 2, 17, 18, -1, 1, dark); g.box(-1, 1, 18, 19, -1, 1, glow, "Neon")
    for (x, y) in ((-1, 7), (0, 6), (1, 7), (-2, 9), (1, 9), (-2, 11), (1, 11), (-1, 13), (0, 14), (1, 13)): g.box(x, x + 1, y, y + 1, 0, 1, glow, "Neon")
    g.box(-1, 1, 3, 4, -1, 1, "#FFFFFF", "Neon")
    return g.boxes()

def index_board(wood="#9A6F45", frame="#5A4634", page="#FFF6E4"):
    """6x6x3 base then a notice board 8 wide on two posts."""
    g = Grid(); cols = ["#FF5E5E", "#FFC93C", "#4FD14A", "#4FB8FF", "#B58BFF", "#FF7AC0"]
    g.box(-3, 3, 0, 1, -3, 3, frame); g.box(-3, 3, 1, 3, -3, 3, "#F0EADC")
    for x in (-3, 2): g.box(x, x + 1, 3, 8, -1, 1, frame)
    g.box(-4, 4, 8, 15, -1, 0, frame); g.box(-3, 3, 9, 14, 0, 1, page)
    for r in range(2):
        for c in range(3): g.box(-3 + c * 2, -1 + c * 2, 10 + r * 2, 11 + r * 2, 0, 1, cols[(r * 3 + c) % 6])
    g.box(-5, 5, 15, 16, -2, 2, frame); g.box(-3, 3, 16, 17, -2, 2, wood); g.box(-1, 1, 17, 18, -1, 1, "#FFD166", "Neon")
    return g.boxes()

def sky_ladder(accent="#4FB8FF", stone="#F0EADC", height=34):
    """Dresses the 8x8 SkyLadder pad; stays within 8x8. Glowing ladder rises from the pad centre."""
    g = Grid()
    g.box(-4, 4, 0, 1, -4, 4, "#8A8CA0"); g.box(-3, 3, 1, 2, -3, 3, stone)
    g.box(-4, 4, 1, 2, -4, -3, accent, "Neon"); g.box(-4, 4, 1, 2, 3, 4, accent, "Neon"); g.box(-4, -3, 1, 2, -3, 3, accent, "Neon"); g.box(3, 4, 1, 2, -3, 3, accent, "Neon")
    for sgn in (-2, 1): g.box(sgn, sgn + 1, 2, height, -1, 1, accent, "Neon")
    for y in range(4, height, 4): g.box(-2, 2, y, y + 1, -1, 1, "#FFFFFF", "Neon")
    g.box(-3, 3, height, height + 1, -2, 2, accent, "Neon")
    return g.boxes()

def egg_pedestal(shell="#FFF6E4", spot="#FF8FC7", base="#F0EADC", accent="#FFD166"):
    g = Grid()
    g.box(-4, 4, 0, 1, -4, 4, "#5A4634"); g.box(-3, 3, 1, 4, -3, 3, base); g.box(-4, 4, 4, 5, -4, 4, accent)
    for (x0, x1, y0, y1) in ((-2, 2, 5, 6), (-3, 3, 6, 9), (-3, 3, 9, 11), (-2, 2, 11, 13), (-1, 1, 13, 14)): g.box(x0, x1, y0, y1, x0, x1, shell)
    for (x, y, z) in ((-3, 7, -3), (1, 9, -3), (-1, 11, -2), (2, 6, -2)): g.box(x, x + 1, y, y + 1, z, z + 1, spot)
    return g.boxes()
