"""Voxel toolkit for the store animals (Dribbles, Rollodillo, Astrotter, Sledgehog, Blendle, Swatchtail).
Our own work from first line to last: nothing here opens or measures any licensed model.

Space: voxel units, +Z up, the animal faces -Y, mirror plane between x = -1 and x = 0 (its left is +X).
Turns are degrees about the world axes at rest: x+ nods down, y+ tips towards its right... z+ turns to its left; applied
x first, then y, then z. Roblox space is (-x, z, y) with -Z forward, the same as set 3, so BuildSet3 reads these rigs.
"""
import math, os, json, random, ctypes, subprocess
import numpy as np

TEX = 4                                   # texels per voxel
NAVY, WHITE, SHINE = "#28213C", "#FFFFFF", "#6D5FB0"
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.dirname(HERE)
RIGS = os.path.abspath(os.path.join(HERE, "../../../../tools/studio/world/Store12"))

# ------------------------------------------------------------------ colour
def h2c(h): h = h.lstrip("#"); return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])
def c2h(c): return "#%02X%02X%02X" % tuple(int(round(max(0, min(1, v)) * 255)) for v in c)
def lerp(a, b, t): a, b = h2c(a), h2c(b); return c2h(a + (b - a) * max(0, min(1, t)))
def dk(h, k=.2): return lerp(h, NAVY, k)
def lt(h, k=.35): return lerp(h, "#FFF8EC", k)
def hsh(*a):
    n = 0
    for v in a: n = (n * 73856093 ^ (int(v) + 991) * 19349663) & 0xFFFFFFF
    return (n >> 5) % 1000 / 1000.0
def mx(x, s): return x if s > 0 else -1 - x
SD = ((1, "L"), (-1, "R"))

# ------------------------------------------------------------------ curves and shapes
def bez(ps, n):
    out = []
    for i in range(n + 1):
        q = [tuple(p) for p in ps]; t = i / n
        while len(q) > 1: q = [tuple(a + (b - a) * t for a, b in zip(u, v)) for u, v in zip(q, q[1:])]
        out.append((t, q[0]))
    return out
def capsule(p, q, r0, r1):
    """Cells of a flat capsule -> (share along it, distance from its middle line)."""
    out = {}; (ax, ay), (bx, by) = p, q; L2 = (bx - ax) ** 2 + (by - ay) ** 2 or 1e-6; m = max(r0, r1) + 1
    for u in range(math.floor(min(ax, bx) - m), math.ceil(max(ax, bx) + m) + 1):
        for w in range(math.floor(min(ay, by) - m), math.ceil(max(ay, by) + m) + 1):
            t = max(0, min(1, ((u + .5 - ax) * (bx - ax) + (w + .5 - ay) * (by - ay)) / L2))
            d = math.hypot(u + .5 - ax - t * (bx - ax), w + .5 - ay - t * (by - ay))
            if d <= r0 + (r1 - r0) * t: out[(u, w)] = (t, d)
    return out

class Creature:
    def __init__(s, cid, stud):
        s.cid, s.stud = cid, stud          # stud: studs per voxel in the template
        s.bones, s.parts, s.owner, s.jig, s.free, s.park, s.rest = {}, {}, {}, {}, set(), {}, {}

    # -------------------------------------------------------------- building
    def bone(s, name, parent, pivot, kind=0, jig=None, free=False):
        """A bone and the part of the same name. kind: 0 plain, 1 neon, 2 glass. jig: see springs().
        free: its cells may overlap other parts (it is parked inside one)."""
        s.bones[name] = dict(parent=parent, pivot=tuple(float(v) for v in pivot)); s.parts[name] = dict(bone=name, kind=kind, vox={})
        if jig: s.jig[name] = jig
        if free: s.free.add(name)
    def stow(s, name, host, at, slack=2.):
        """A loose piece that lives hidden inside `host` (at: where, slack: voxels it may wander in there) until a clip
        sends it out with p.at(). It hangs from the Root, so a piece lying on the floor costs two keys, not eighty."""
        s.bone(name, "Root", at, free=True); s.park[name] = (host, tuple(at), slack)
    def twin(s, name, bone, kind=0): s.parts[name] = dict(bone=bone, kind=kind, vox={})
    def put(s, part, cell, col, force=False):
        if col is None: return False
        cell = tuple(int(c) for c in cell)
        if part in s.free: s.parts[part]["vox"][cell] = col; return True
        if cell in s.owner:
            if not force: return False
            del s.parts[s.owner[cell]]["vox"][cell]
        s.owner[cell] = part; s.parts[part]["vox"][cell] = col; return True
    def cut(s, cell):
        p = s.owner.pop(tuple(cell), None)
        if p: del s.parts[p]["vox"][tuple(cell)]
    def box(s, part, x0, x1, y0, y1, z0, z1, col, force=False):
        for x in range(min(x0, x1), max(x0, x1) + 1):
            for y in range(y0, y1 + 1):
                for z in range(z0, z1 + 1): s.put(part, (x, y, z), col(x, y, z) if callable(col) else col, force)
    def sbox(s, part, sd, x0, x1, *r): s.box(part, mx(x0, sd), mx(x1, sd), *r)
    def ell(s, part, ctr, r, col, p=2.6, force=False):
        """Super-ellipsoid: p 2 is round, 3 and up is boxy."""
        (cx, cy, cz), (rx, ry, rz) = ctr, r
        for x in range(math.floor(cx - rx), math.ceil(cx + rx) + 1):
            for y in range(math.floor(cy - ry), math.ceil(cy + ry) + 1):
                for z in range(math.floor(cz - rz), math.ceil(cz + rz) + 1):
                    if abs((x + .5 - cx) / rx) ** p + abs((y + .5 - cy) / ry) ** p + abs((z + .5 - cz) / rz) ** p <= 1:
                        s.put(part, (x, y, z), col(x, y, z) if callable(col) else col, force)
    def tube(s, part, ps, r0, r1, col, n=26, p=2.0, flat=(1, 1, 1)):
        for t, q in bez(ps, n):
            r = r0 + (r1 - r0) * t; s.ell(part, q, [max(.6, r * f) for f in flat], (lambda x, y, z, t=t: col(x, y, z, t)) if callable(col) else col, p)
    def outer(s, axis, sign, a, b, parts=None):
        """Outermost cell seen along `axis` from the `sign` side at the other two coordinates."""
        o = [i for i in range(3) if i != axis]
        for k in (range(70, -71, -1) if sign > 0 else range(-70, 71)):
            c = [0, 0, 0]; c[axis] = k; c[o[0]] = a; c[o[1]] = b; c = tuple(c)
            if c in s.owner and (parts is None or s.owner[c] in parts): return c
        return None
    def paint(s, cell, col):
        p = s.owner.get(tuple(cell)) if cell else None
        if p: s.parts[p]["vox"][tuple(cell)] = col
    def front(s, part, x, z, col): s.paint(s.outer(1, -1, x, z, [part]), col)
    def dab(s, part, axis, sign, a, b, cols, shape=((0, 0), (1, 0), (2, 0), (0, 1), (1, 1), (2, 1), (1, 2), (1, -1), (1, -2), (3, 1))):
        """The signature paint dab, painted into the texture."""
        for u, w in shape: s.paint(s.outer(axis, sign, a + u, b + w, [part]), cols[(u + w) % len(cols)])
    def eyes(s, part, z, sep=3, w=3, h=4, cheek=None, lid=None, lash=NAVY, cx=0, happy=True, y0=None):
        """The set's eyes: navy blocks, two white highlight voxels at the outer top, a small violet shine, a blush. lid adds
        a Lids part parked two voxels inside the head: p.loc("Lids", y=-2.4) shuts the eyes."""
        for sd in (1, -1):
            X = lambda i: cx + (sep + i if sd > 0 else -1 - sep - i)
            ys = [q[1] for i in range(w) for k in range(h) for q in [s.outer(1, -1, X(i), z + k, [part])] if q]
            for i in range(w):
                for k in range(h):
                    q = s.outer(1, -1, X(i), z + k, [part])
                    if not q: continue
                    s.paint(q, NAVY)
                    if lid:
                        arch = (k == h // 2 if 0 < i < w - 1 else k == h // 2 - 1) if happy else k == 1
                        s.put("Lids", (q[0], q[1] + 2, q[2]), lash if arch else lid)
            g = w - 2 if w > 3 else w - 1
            for i, k, c in ((g, h - 1, WHITE), (g, h - 2, WHITE), (0, 0, SHINE)): s.front(part, X(i), z + k, c)
            if cheek:
                for i in (w - 1, w): s.front(part, X(i), z - 2, cheek)
    def ground(s):
        for k in [k for k, q in s.parts.items() if not q["vox"]]: del s.parts[k]
        lo = min(k[2] for n, q in s.parts.items() if n not in s.free for k in q["vox"])
        if lo:
            for q in s.parts.values(): q["vox"] = {(x, y, z - lo): v for (x, y, z), v in q["vox"].items()}
            s.owner = {k: n for n, q in s.parts.items() if n not in s.free for k in q["vox"]}
            for n, b in s.bones.items():
                if n != "Root": b["pivot"] = (b["pivot"][0], b["pivot"][1], b["pivot"][2] - lo)
        s.top = max(k[2] for n, q in s.parts.items() if n not in s.free for k in q["vox"]) + 1
        s.order = []; left = [b for b in s.bones if b != "Root"]
        while left:
            for b in list(left):
                if s.bones[b]["parent"] in ("Root", *s.order) and (b not in s.park or s.park[b][0] in s.order): s.order.append(b); left.remove(b)
        return s

    # -------------------------------------------------------------- mesh and atlas
    def _rects(s, pname):
        P = s.parts[pname]; vox = P["vox"]; out = []
        solid = {k for q in s.parts.values() if q["bone"] == P["bone"] and q["kind"] != 2 for k in q["vox"]} | set(vox)
        for axis in range(3):
            ua, va = [i for i in range(3) if i != axis]
            for sign in (1, -1):
                planes = {}
                for c in vox:
                    n = list(c); n[axis] += sign
                    if tuple(n) in solid: continue
                    if P["kind"] == 2 and s.inside(pname, tuple(n)): continue       # a bubble shows its outside only
                    planes.setdefault(c[axis], set()).add((c[ua], c[va]))
                for pl, cells in planes.items():
                    done = set()
                    for (u, v) in sorted(cells):
                        if (u, v) in done: continue
                        w = h = 1
                        while (u + w, v) in cells and (u + w, v) not in done: w += 1
                        while all((u + i, v + h) in cells and (u + i, v + h) not in done for i in range(w)): h += 1
                        done |= {(u + i, v + j) for i in range(w) for j in range(h)}
                        out.append(dict(part=pname, axis=axis, ua=ua, va=va, sign=sign, plane=pl, u0=u, v0=v, w=w, h=h))
        return out
    def inside(s, pname, n):
        c = s.parts[pname].get("centre"); return c is not None and sum((a + .5 - b) ** 2 for a, b in zip(n, c)) < s.parts[pname]["radius"] ** 2
    def _tex(s, r):
        vox = s.parts[r["part"]]["vox"]; T = TEX; tex = np.zeros((r["h"] * T, r["w"] * T, 3)); g = (np.arange(T) + .5) / T - .5
        for i in range(r["w"]):
            for j in range(r["h"]):
                c = [0, 0, 0]; c[r["axis"]] = r["plane"]; c[r["ua"]] = r["u0"] + i; c[r["va"]] = r["v0"] + j
                rnd = random.Random(c[0] * 73856093 ^ c[1] * 19349663 ^ c[2] * 83492791 ^ r["axis"] * 7 ^ (r["sign"] + 2))
                tile = np.tile(np.clip(h2c(vox[tuple(c)]) * (.95 + .10 * rnd.random()), 0, 1), (T, T, 1))
                tile[T - 1, :] *= 1.07; tile[:, 0] *= 1.07; tile[0, :] *= .82; tile[:, T - 1] *= .82      # lit and shaded rims
                f = list(c); f[r["axis"]] += r["sign"]; sh = np.zeros((T, T))                           # soft shade in the inner corners
                for du, dv in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    n = list(f); n[r["ua"]] += du; n[r["va"]] += dv
                    if tuple(n) in vox: sh = np.maximum(sh, np.clip((g[None, :] * du if du else g[:, None] * dv) + .5, 0, 1))
                tile *= 1 - .20 * sh[..., None]
                tex[j * T:(j + 1) * T, i * T:(i + 1) * T] = np.clip(tile, 0, 1)
        return tex
    def mesh(s):
        s.rects = [r for pn in s.parts for r in s._rects(pn)]
        area = sum((r["w"] * TEX + 2) * (r["h"] * TEX + 2) for r in s.rects)
        for W, Hm in ((256, 256), (512, 256), (512, 512), (1024, 512), (1024, 1024)):
            if area > W * Hm: continue
            x = y = rh = 0
            for r in sorted(s.rects, key=lambda r: (-r["h"], -r["w"])):
                pw, ph = r["w"] * TEX + 2, r["h"] * TEX + 2
                if x + pw > W: x = 0; y += rh; rh = 0
                r["ax"], r["ay"] = x, y; x += pw; rh = max(rh, ph)
            if y + rh <= Hm: break
        s.W, s.H = W, Hm; s.atlas = s.bake(); names = list(s.parts); s.tris = 2 * len(s.rects)
        s.qv, s.quv, s.qp, s.qk = np.zeros((len(s.rects), 4, 3)), np.zeros((len(s.rects), 4, 2)), np.zeros(len(s.rects), int), np.zeros(len(s.rects))
        for i, r in enumerate(s.rects):
            p = r["plane"] + (1 if r["sign"] > 0 else 0); cs = [(r["u0"], r["v0"]), (r["u0"] + r["w"], r["v0"]), (r["u0"] + r["w"], r["v0"] + r["h"]), (r["u0"], r["v0"] + r["h"])]
            pts = np.zeros((4, 3)); pts[:, r["axis"]] = p; pts[:, r["ua"]] = [c[0] for c in cs]; pts[:, r["va"]] = [c[1] for c in cs]
            nrm = np.zeros(3); nrm[r["axis"]] = r["sign"]
            if np.dot(np.cross(pts[1] - pts[0], pts[2] - pts[0]), nrm) < 0: pts = pts[::-1]; cs = cs[::-1]
            s.qv[i] = pts; s.quv[i] = [((r["ax"] + 1 + (u - r["u0"]) * TEX) / W, (r["ay"] + 1 + (v - r["v0"]) * TEX) / Hm) for u, v in cs]
            s.qp[i] = names.index(r["part"]); s.qk[i] = s.parts[r["part"]]["kind"]
        # neighbours share planes, and shared planes flicker the moment a joint moves: each part grows by its own hair
        for i, n in enumerate(names):
            m = s.qp == i; lo, hi = s.box_of(n); mid = (lo + hi) / 2; s.qv[m] = mid + (s.qv[m] - mid) * (1 + 2 * (.02 + .045 * ((i * 5) % 8) / 8) / (hi - lo))
        return s
    def bake(s, src=None):
        """The atlas (rows from the bottom). src: the same animal built from another palette, for a skin on the same UVs."""
        src = src or s; arr = np.zeros((s.H, s.W, 4))
        for r in s.rects:
            t = np.pad(src._tex(r), ((1, 1), (1, 1), (0, 0)), mode="edge"); arr[r["ay"]:r["ay"] + t.shape[0], r["ax"]:r["ax"] + t.shape[1], :3] = t
            arr[r["ay"]:r["ay"] + t.shape[0], r["ax"]:r["ax"] + t.shape[1], 3] = 1
        return arr
    def box_of(s, pname):
        cs = np.array(list(s.parts[pname]["vox"])); return cs.min(0), cs.max(0) + 1

# ------------------------------------------------------------------ skins
GOLD = [(0., "#5A3A0C"), (.35, "#A8701A"), (.62, "#E6AE2E"), (.85, "#FFD86A"), (1., "#FFF4C4")]
def gold(px):
    """Metal by brightness; the eyes and their highlights stay."""
    rgb = px[..., :3]; l = rgb @ np.array([.2126, .7152, .0722]); mxv, mn = rgb.max(-1), rgb.min(-1)
    keep = (px[..., 3] < .5) | ((rgb[..., 2] > rgb[..., 0] * 1.25) & (mxv < .33)) | ((mxv - mn < .04) & (l > .93)); m = ~keep
    lo, hi = np.percentile(l[m], 3), np.percentile(l[m], 97); t = np.clip((l - lo) / max(hi - lo, 1e-3), 0, 1) ** .85
    g = np.stack([np.interp(t, [a for a, _ in GOLD], [h2c(h)[k] for _, h in GOLD]) for k in range(3)], -1)
    out = px.copy(); out[..., :3] = np.where(keep[..., None], rgb, g); return out
def save_png(px, path):
    from PIL import Image
    a = (np.flipud(np.clip(px, 0, 1)) * 255).round().astype("u1"); Image.fromarray(a, "RGBA").save(path, optimize=True)

# ------------------------------------------------------------------ poses
def ease(x): x = max(0., min(1., x)); return x * x * (3 - 2 * x)
def go(t, a, b): return ease((t - a) / (b - a))
def lin(t, a, b): return max(0., min(1., (t - a) / (b - a)))
def bump(t, a, b): return math.sin(math.pi * lin(t, a, b))
def hold(t, a, b, i=.12, o=.18): return go(t, a, a + i) * (1 - go(t, b - o, b))
def snap(t, a, d=.5, w=7.5):
    """0 to 1 from time a with a springy overshoot."""
    u = max(0, (t - a) / d); return 0 if u <= 0 else 1 - math.exp(-5 * u) * math.cos(w * u)
def ring(t, a, f=3., d=6., amp=1.):
    """What is left of a knock at time a: a dying wobble."""
    u = t - a; return 0 if u <= 0 else amp * math.exp(-d * u) * math.sin(2 * math.pi * f * u)
def keys(t, ks):
    """Eased track through [(time, value or tuple), ...]."""
    if t <= ks[0][0]: return ks[0][1]
    for (a, u), (b, v) in zip(ks, ks[1:]):
        if t <= b: e = go(t, a, b); return tuple(p + (q - p) * e for p, q in zip(u, v)) if isinstance(u, tuple) else u + (v - u) * e
    return ks[-1][1]
class Pose(dict):
    def rot(s, b, x=0., y=0., z=0.): d = s.setdefault(b, {}); v = d.get("rot", (0, 0, 0)); d["rot"] = (v[0] + x, v[1] + y, v[2] + z); return s
    def loc(s, b, x=0., y=0., z=0.): d = s.setdefault(b, {}); v = d.get("loc", (0, 0, 0)); d["loc"] = (v[0] + x, v[1] + y, v[2] + z); return s
    def at(s, b, pos, rot=(0, 0, 0), k=1.):
        """Puts the bone's pivot at a place in the world whatever its parent does; k blends from its parked place (0) to there."""
        s.setdefault(b, {})["at"] = (tuple(pos), tuple(rot), k); return s
def shut(p, k): p.loc("Lids", y=-2.45 * k)
def blink(p, t, *times):
    for a in times: shut(p, hold(t, a, a + .27, .05, .06))

def rotm(rx, ry, rz):
    a, b, c = (math.radians(v) for v in (rx, ry, rz)); ca, sa, cb, sb, cc, sc = math.cos(a), math.sin(a), math.cos(b), math.sin(b), math.cos(c), math.sin(c)
    return np.array([[cc, -sc, 0], [sc, cc, 0], [0, 0, 1]]) @ np.array([[cb, 0, sb], [0, 1, 0], [-sb, 0, cb]]) @ np.array([[1, 0, 0], [0, ca, -sa], [0, sa, ca]])
def T4(v, R=None):
    m = np.eye(4); m[:3, 3] = v
    if R is not None: m[:3, :3] = R
    return m
def slerp_mat(A, B, k): return q2m(slerp(m2q(A), m2q(B), k))
def m2q(R):
    t = np.trace(R)
    if t > 0: s = math.sqrt(t + 1) * 2; q = [(R[2, 1] - R[1, 2]) / s, (R[0, 2] - R[2, 0]) / s, (R[1, 0] - R[0, 1]) / s, s / 4]
    else:
        i = int(np.argmax(np.diag(R))); j, k = (i + 1) % 3, (i + 2) % 3; s = math.sqrt(max(1e-12, 1 + R[i, i] - R[j, j] - R[k, k])) * 2; q = [0, 0, 0, 0]
        q[i] = s / 4; q[j] = (R[j, i] + R[i, j]) / s; q[k] = (R[k, i] + R[i, k]) / s; q[3] = (R[k, j] - R[j, k]) / s
    q = np.array(q); return q / np.linalg.norm(q)
def q2m(q):
    x, y, z, w = q; return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
def slerp(a, b, k):
    d = float(a @ b)
    if d < 0: b, d = -b, -d
    if d > .9999: q = a + (b - a) * k
    else: th = math.acos(min(1, d)); q = (math.sin((1 - k) * th) * a + math.sin(k * th) * b) / math.sin(th)
    return q / np.linalg.norm(q)

def world(c, p, over=None):
    """Bone -> 4x4 world matrix of its part (voxel units) for one pose. over: bone -> matrix that replaces the pose's."""
    W = {}; d = p.get("Root", {}); W["Root"] = T4(d.get("loc", (0, 0, 0)), rotm(*d.get("rot", (0, 0, 0))))
    for b in c.order:
        B = c.bones[b]; pv = np.array(B["pivot"]); d = p.get(b, {}); Wp = W[B["parent"]]
        if b in c.park:
            h, at, _ = c.park[b]; W[b] = T4(W[h][:3, :3] @ np.array(at) + W[h][:3, 3] - np.array(at))
        else: W[b] = Wp @ T4(pv + np.array(d.get("loc", (0, 0, 0))), rotm(*d.get("rot", (0, 0, 0)))) @ T4(-pv)
        if "at" in d:
            pos, r, k = d["at"]
            if k > 0:
                here = W[b][:3, :3] @ pv + W[b][:3, 3]; R = slerp_mat(W[b][:3, :3], rotm(*r), min(1, k)); W[b] = T4(here + (np.array(pos) - here) * k, R) @ T4(-pv)
        if over and b in over: W[b] = over[b](W[b], Wp)
    return W

def frames(c, clip, fps):
    """World matrices of a clip at fps, with the springs run over it at 120 a second. A loop is run until it repeats."""
    fn, L, loop = clip["fn"], clip["len"], clip["loop"]; n = max(1, round(L * fps)); sub = max(1, round(120 * L / n)); N = n * sub; dt = L / N
    wind = np.array(clip.get("wind", (0, 0, 0)), float); st = {}; out = []; turns = 3 if loop and c.jig else 1
    poses = [fn(min(L, i * dt)) for i in range(N + 1)]
    def spring(b):
        tip, f, z, lim = (c.jig[b] + (40,))[:4]; pv = np.array(c.bones[b]["pivot"]); tip = np.array(tip, float); k = (2 * math.pi * f) ** 2; d = 2 * z * 2 * math.pi * f; Ln = np.linalg.norm(tip)
        def run(Wb, Wp):
            o = Wb[:3, :3] @ pv + Wb[:3, 3]; goal = Wb[:3, :3] @ (pv + tip) + Wb[:3, 3]
            if b not in st: st[b] = [goal.copy(), np.zeros(3)]
            q, v = st[b]; v += (k * (goal - q) - d * v + wind) * dt; q += v * dt; u = q - o; u *= Ln / max(np.linalg.norm(u), 1e-6); q[:] = o + u
            a, e = (goal - o) / Ln, u / Ln; ax = np.cross(a, e); s_ = np.linalg.norm(ax); ang = math.atan2(s_, float(a @ e))
            if s_ < 1e-7: return Wb
            ax /= s_
            if ang > math.radians(lim): ang = math.radians(lim); q[:] = o + Ln * (axis(ax, ang) @ a); v *= .5
            return T4(o, axis(ax, ang)) @ T4(-o) @ Wb
        return run
    over = {b: spring(b) for b in c.jig}
    for r in range(turns):
        for i in range(0 if r == 0 else 1, N + 1):
            W = world(c, poses[i], over)
            if r == turns - 1 and i % sub == 0: out.append(W)
        if loop and r == turns - 1 and turns > 1: out.insert(0, out[-1]) if len(out) == n else None
    return out
def axis(ax, a):
    x, y, z = ax; K = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]]); return np.eye(3) + math.sin(a) * K + (1 - math.cos(a)) * K @ K

# ------------------------------------------------------------------ rig json and packed size
M = np.array([[-1., 0, 0], [0, 0, 1], [0, 1, 0]])
def tracks(c, fr):
    """Joint offsets per bone in Roblox axes and studs: rows of x y z qx qy qz qw."""
    out = {}
    for b in c.order:
        B = c.bones[b]; pv = np.array(B["pivot"]); rows = []
        for W in fr:
            Wp = np.eye(4) if B["parent"] == "Root" else W[B["parent"]]; D = T4(-pv) @ np.linalg.inv(Wp) @ W[b] @ T4(pv)
            if b in c.rest: D = T4((0, 0, 0), rotm(*c.rest[b]).T) @ D          # the joint itself holds the rest turn
            q = m2q(M @ D[:3, :3] @ M.T); rows.append(np.r_[M @ D[:3, 3] * c.stud, q])
            if len(rows) > 1 and rows[-1][3:] @ rows[-2][3:] < 0: rows[-1][3:] *= -1
        out[b] = np.array(rows)
    return out
def thin(rows, move, turn):
    """The same greedy pass as ClipPack.thin: indices of the keys that stay. move may differ per frame."""
    n = len(rows); mv = np.broadcast_to(move, n)
    def near(a, b, i=None): return np.linalg.norm(a[:3] - b[:3]) <= (mv.min() if i is None else mv[i]) and 2 * math.acos(min(1, abs(float(a[3:] @ b[3:])))) <= turn
    if all(near(rows[0], r) for r in rows): return [0]
    keep = [0]; a = 0
    while a < n - 1:
        e = a + 1
        while e < n - 1:
            z = e + 1; ok = True
            for k in range(a + 1, z):
                s = (k - a) / (z - a)
                if not near(np.r_[rows[a][:3] + (rows[z][:3] - rows[a][:3]) * s, slerp(rows[a][3:], rows[z][3:], s)], rows[k], k): ok = False; break
            if not ok: break
            e = z
        keep.append(e); a = e
    return keep
PER = {}
def bake_clip(c, name, clip):
    fps = clip.get("fps", 20); fr = frames(c, clip, fps); n = len(fr) - 1; tr = tracks(c, fr); H = c.top * c.stud; out = {}; size = 30
    if clip["loop"]:
        for r in tr.values(): r[-1] = r[0] if r[-1][3:] @ r[0][3:] >= 0 else np.r_[r[0][:3], -r[0][3:]]
    tm, tt = clip.get("tol", (1 / 260, 1.0))
    for b, rows in tr.items():
        tol = H * tm
        if b in c.park:
            out_ = np.array([1. if "at" in clip["fn"](min(clip["len"], i * clip["len"] / n)).get(b, {}) else 0. for i in range(n + 1)])
            out_ = np.maximum(out_, np.maximum(np.r_[out_[1:], 0], np.r_[0, out_[:-1]])); tol = np.where(out_ > 0, tol * 1.5, c.park[b][2] * c.stud)
        ks = thin(rows, tol, math.radians(tt)); new = rows.copy()
        for a, z in zip(ks, ks[1:]):       # lay the frames between two kept keys on the straight line, so ClipPack drops them
            for k in range(a + 1, z): s = (k - a) / (z - a); new[k] = np.r_[rows[a][:3] + (rows[z][:3] - rows[a][:3]) * s, slerp(rows[a][3:], rows[z][3:], s)]
        if len(ks) == 1: new[:] = rows[0]
        if np.abs(new - np.array([0, 0, 0, 0, 0, 0, 1.])).max() < .0006: continue
        new = np.round(new, 5); out[b] = new; k = 22 * len(thin(new, H / 700, math.radians(.2))) + len(b) + 6; size += k; PER[(name, b)] = k
    return dict(len=clip["len"], n=n, loop=int(clip["loop"]), tracks={b: [[round(float(v), 5) + 0. for v in r] for r in rows] for b, rows in out.items()}), size
def rig(c, clips):
    st = c.stud; R = lambda v: [round(float(q) * st, 4) + 0. for q in (-v[0], v[2], v[1])]; parts = []
    for n, P in c.parts.items():
        lo, hi = c.box_of(n); cols = list(P["vox"].values()); d = hi - lo
        parts.append([n, P["bone"], P["kind"], R((lo + hi) / 2), [round(float(q) * st, 4) for q in (d[0], d[2], d[1])], max(set(cols), key=cols.count)])
    out, sizes = {}, {}
    for k, v in clips.items(): out[k], sizes[k] = bake_clip(c, k, v)
    d = dict(parts=parts, bones={n: [b["parent"], R(b["pivot"])] for n, b in c.bones.items()}, clips=out)
    if c.rest: d["rest"] = {b: [round(float(v), 5) for v in m2q(M @ rotm(*r) @ M.T)] for b, r in c.rest.items()}
    return d, sizes

def slim(clips, trick=16):
    """The set's phone budget (about 250 KB of packed text for six animals): fewer frames where the eye does not miss them."""
    cap = dict(Idle=12, Trick=trick, Reveal=16, Celebrate=16, Eat=16)
    return {k: dict(v, fps=min(v["fps"], cap.get(k, 99)), tol=tuple(x * 1.25 for x in v.get("tol", (1 / 260, 1.0)))) for k, v in clips.items()}

# ------------------------------------------------------------------ quick pictures
_L = None
def _lib():
    global _L
    if _L is None:
        so = "/tmp/p12/ras12.so"
        if not os.path.exists(so): os.makedirs("/tmp/p12", exist_ok=True); subprocess.run(["gcc", "-O3", "-march=native", "-ffast-math", "-shared", "-fPIC", "-o", so, HERE + "/ras12.c", "-lm"], check=True)
        _L = ctypes.CDLL(so)
    return _L
def look(eye, tgt):
    f = np.subtract(tgt, eye).astype("f4"); f /= np.linalg.norm(f); r = np.cross(f, [0, 0, 1]); r /= np.linalg.norm(r); u = np.cross(r, f); R = np.stack([r, u, f]); return np.hstack([R, -(R @ np.array(eye, "f4"))[:, None]]).astype("f4").copy()
def shot(c, W=None, yaw=-32, size=300, zoom=1., pitch=12, atlas=None, reach=None, skyc=("#A9C9E8", "#DCECF5"), at=None, disc=None, hide=()):
    import cv2
    L = _lib(); S = 2; w = h = size * S; P = lambda a: a.ctypes.data_as(ctypes.c_void_p); F = ctypes.c_float
    W = W or world(c, Pose()); names = list(c.parts); q = np.zeros((len(c.qv), 14), "f4"); q[:, 0] = c.qk
    for i, n in enumerate(names):
        m = c.qp == i; A = W[c.parts[n]["bone"]]; v = c.qv[m].reshape(-1, 3) @ A[:3, :3].T + A[:3, 3]; q[m, 1:13] = v.reshape(-1, 12)
    if hide: keep = ~np.isin(c.qp, [i for i, n in enumerate(names) if n in hide]); q = q[keep]
    reach = reach or max(c.top * 1.12, 30); tex = np.ascontiguousarray(np.flipud(((c.atlas if atlas is None else atlas) * 255).round().astype("u1")))
    y = np.linspace(0, 1, h)[:, None]; bg = ((1 - y) * h2c(skyc[0]) + y * h2c(skyc[1])) * 255; out = np.repeat(bg[:, None], w, 1).astype("u1").copy()
    cx, cy, cz = at or (0, 1, reach * .43); d = reach * 2.9 / zoom; a, e = math.radians(yaw), math.radians(pitch); cam = look((cx + math.sin(a) * math.cos(e) * d, cy - math.cos(a) * math.cos(e) * d, cz + math.sin(e) * d), (cx, cy, cz))
    sd = np.array([math.sin(a - .55) * .75, -math.cos(a - .55) * .75, .85]); sd /= np.linalg.norm(sd); lt_ = look(sd * 200, (0, 0, reach * .4)); uv = c.quv.astype("f4").reshape(-1, 8)[keep] if hide else c.quv.astype("f4").reshape(-1, 8)
    L.frame12(P(q), P(np.ascontiguousarray(uv)), len(q), P(tex), tex.shape[1], tex.shape[0], P(cam), F(h * 2.35), P(lt_), F(reach * 3.2), w, h, F(disc or reach * .95), F(4.), P(np.array([134, 200, 116], "f4")), P(out), F(1.))
    return cv2.resize(out, (size, size), interpolation=cv2.INTER_AREA)
def sheet(ims, path, cols=6):
    import cv2
    ims = list(ims); ims += [np.full_like(ims[0], 235)] * (-len(ims) % cols); cv2.imwrite(path, cv2.cvtColor(np.vstack([np.hstack(ims[i:i + cols]) for i in range(0, len(ims), cols)]), 4))
def strip(c, clips, name, path, n=12, t0=0., t1=None, cols=6, size=250, label=True, veil=None, skin2=None, **kw):
    import cv2
    cl = clips[name]; fr = frames(c, cl, cl.get("fps", 20)); L = cl["len"]; t1 = L if t1 is None else t1; ims = []
    for i in range(n):
        t = t0 + (t1 - t0) * i / (n if cl["loop"] and t1 == L else max(1, n - 1)); f = fr[min(len(fr) - 1, round(t / L * (len(fr) - 1)))]
        if veil:
            kw["hide"] = [k for k, a in veil(name, t).items() if a > .5]; kw["atlas"] = skin2 if skin2 is not None and name == "Trick" and t > 1.5 else None
        im = shot(c, f, size=size, **kw).copy()
        if label: cv2.putText(im, "%s %.2f" % (name, t), (6, 16), 0, .45, (40, 36, 60), 1, cv2.LINE_AA)
        ims.append(im)
    if path: sheet(ims, path, cols)
    return ims
def check(c, clips):
    """Unknown bones, loop seams, jumps between frames, and parts that dip under the floor."""
    bad = []
    for k, cl in clips.items():
        ps = [cl["fn"](min(cl["len"], i * cl["len"] / 60)) for i in range(61)]
        bad += ["%s: no bone %s" % (k, b) for b in sorted({b for p in ps for b in p} - set(c.bones))]
        fr = frames(c, cl, cl.get("fps", 20)); worst = 0; low = 0
        names = list(c.parts)
        for A, B in zip(fr, fr[1:]):
            for b in c.order:
                if b in c.free: continue
                worst = max(worst, 2 * math.degrees(math.acos(min(1, abs(float(m2q(A[b][:3, :3]) @ m2q(B[b][:3, :3])))))))
        for W in fr[::2]:
            for i, n in enumerate(names):
                v = c.qv[c.qp == i].reshape(-1, 3) @ W[c.parts[n]["bone"]][:3, :3].T + W[c.parts[n]["bone"]][:3, 3]; low = min(low, v[:, 2].min())
        if cl["loop"]:
            for b in c.order:
                g = np.abs(fr[0][b] - fr[-1][b]).max()
                if g > .12: bad.append("%s: seam on %s %.2f" % (k, b, g))
        if worst > 100: bad.append("%s: %.0f degrees in one frame" % (k, worst))
        if low < -1.6 and not cl.get("under"): bad.append("%s: %.1f voxels under the floor" % (k, low))
    return bad
