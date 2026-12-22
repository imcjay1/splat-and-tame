#!/usr/bin/env python3
"""Filmstrips of the machines, posed by the REAL MachineLogic.luau: a small translator turns that file (plain arithmetic,
if and return, nothing else) into Python, so what the strip shows is what the game computes, not a copy of it.

  python3 tools/voxel/defs/machines/_film.py FireRate [--pal hub] [--n 12] [--az 200] [--el 14] [--use] [--near 1]
      [--grow 2] [--on 1] [--out x.png] [--still] [--size 300] [--from 0 --to 8]"""
from __future__ import annotations

import argparse
import math
import os
import re
import sys

if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import _mk  # noqa: E402,F401  (puts voxkit on the path)
import _spec  # noqa: E402
from PIL import Image, ImageDraw, ImageFont  # noqa: E402
from voxkit import kit, mesher, palette as palmod, scene  # noqa: E402

LOGIC = os.path.join(_spec.REPO, "src", "Client", "World", "Machines", "MachineLogic.luau")


# ---- Luau subset -> Python -------------------------------------------------------------------------------------------
def _expr(e: str) -> str:
    e = e.strip()
    m = re.match(r"^if (.+?) then (.+)$", e)
    if m:  # if a then b elseif c then d else f
        cond, rest = m.group(1), m.group(2)
        depth, i = 0, 0
        while i < len(rest):
            if rest.startswith("(", i):
                depth += 1
            elif rest.startswith(")", i):
                depth -= 1
            elif depth == 0 and rest.startswith(" elseif ", i):
                return f"(({_expr(rest[:i])}) if ({_expr(cond)}) else ({_expr('if ' + rest[i + 8:])}))"
            elif depth == 0 and rest.startswith(" else ", i):
                return f"(({_expr(rest[:i])}) if ({_expr(cond)}) else ({_expr(rest[i + 6:])}))"
            i += 1
        raise ValueError("bad if expression: " + e)
    out, i = "", 0  # parenthesised if expressions
    while i < len(e):
        if e.startswith("(if ", i):
            d, j = 1, i + 1
            while d:
                d += {"(": 1, ")": -1}.get(e[j], 0)
                j += 1
            out += "(" + _expr(e[i + 1:j - 1]) + ")"
            i = j
        else:
            out += e[i]
            i += 1
    e = out
    e = e.replace("~=", "!=").replace("^", "**").replace("math.huge", "float('inf')").replace("math.pi", "math.pi")
    e = re.sub(r"\bnil\b", "None", e)
    e = re.sub(r"\btrue\b", "True", e)
    e = re.sub(r"\bfalse\b", "False", e)
    e = re.sub(r"\bmath\.(max|min|abs)\b", r"\1", e)
    e = e.replace("math.clamp", "_clamp").replace("math.floor", "math.floor")
    return e


def _split(s: str) -> list[str]:
    out, d, cur = [], 0, ""
    for ch in s:
        d += {"(": 1, "{": 1, ")": -1, "}": -1}.get(ch, 0)
        if ch == "," and d == 0:
            out.append(cur)
            cur = ""
        else:
            cur += ch
    return out + [cur]


def translate(src: str) -> str:
    out, ind = ["import math", "def _clamp(v, a, b): return max(a, min(b, v))", "class _T: pass"], 0
    src = re.sub(r"\n\s+(\+|-TAU)", r" \1", src)  # continuation lines
    src = re.sub(r",\n\s+(?=\S)", ", ", src)
    for raw in src.splitlines():
        line = re.sub(r"\s*--.*$", "", raw).strip()
        if not line:
            continue
        pad = "    " * ind
        if m := re.match(r"^local (\w+) = \{\}$", line):
            out.append(f"{pad}{m.group(1)} = _T()")
        elif m := re.match(r"^(?:local )?function ([\w.]+)\((.*?)\)(?::.*)?$", line):
            args = ", ".join(a.split(":")[0].strip() for a in m.group(2).split(",") if a.strip())
            name = m.group(1)
            out.append(f"{pad}def {name.replace('.', '__')}({args}):")
            if "." in name:
                pend = f"{name} = {name.replace('.', '__')}"
                out.append("#END " + pend)
            ind += 1
        elif m := re.match(r"^([\w.]+) = \{(.*)\}(?: :: .*)?$", line):  # name -> number tables only
            out.append(f"{pad}{m.group(1)} = dict({_expr(m.group(2))})")
        elif m := re.match(r"^if (.*) then$", line):
            out.append(f"{pad}if {_expr(m.group(1))}:")
            ind += 1
        elif m := re.match(r"^elseif (.*) then$", line):
            out.append(f"{'    ' * (ind - 1)}elif {_expr(m.group(1))}:")
        elif line == "else":
            out.append(f"{'    ' * (ind - 1)}else:")
        elif line == "end":
            ind -= 1
            if ind == 0:
                for i in range(len(out) - 1, -1, -1):
                    if out[i].startswith("#END "):
                        out.append(out[i][5:])
                        out[i] = ""
                        break
                    if out[i].startswith("def "):
                        break
        elif m := re.match(r"^return\b(.*)$", line):
            if ind == 0:
                continue
            out.append(f"{pad}return " + ", ".join(_expr(x) for x in _split(m.group(1))) if m.group(1).strip() else f"{pad}return None")
        elif m := re.match(r"^local ([\w, ]+?)(?:: [\w?]+)? = (.*)$", line):
            out.append(f"{pad}{m.group(1)} = " + ", ".join(_expr(x) for x in _split(m.group(2))))
        elif m := re.match(r"^([\w.]+(?:, [\w.]+)*) ([+\-*]?)= (.*)$", line):
            out.append(f"{pad}{m.group(1)} {m.group(2)}= " + ", ".join(_expr(x) for x in _split(m.group(3))))
        elif line.startswith("export type") or line == "}":
            continue
        else:
            raise ValueError("outside the subset: " + raw)
    return "\n".join(out)


def logic():
    ns: dict = {}
    exec(compile(translate(open(LOGIC).read()), LOGIC, "exec"), ns)
    return ns["Logic"]


# ---- pose ------------------------------------------------------------------------------------------------------------
def M4(x=0, y=0, z=0, rx=0, ry=0, rz=0, k=1):
    cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    Rx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    Ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    Rz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    m = np.eye(4)
    m[:3, :3] = Ry @ Rx @ Rz * k  # CFrame.fromEulerAnglesYXZ
    m[:3, 3] = (x, y, z)
    return m


def pose_all(L, kind, spec, t, near=0.0, use=99.0, grow=1.0, on=0.0, look=0.0):
    out, byname = [], {}
    for p in spec["parts"]:
        v = L.pose(kind, p["name"], p["index"], t, near, use, grow, on, look)
        v = list(v) + [1] * (7 - len(v))
        j, a = p["joint"], p["at"]
        jw = np.array(j) + (0, 0, 0)
        m = M4(*jw) @ M4(*v[:6], v[6] or 1) @ M4(*(-np.array(jw)))
        if p["parent"]:
            m = byname[p["parent"]] @ m
        byname.setdefault(p["name"], m)
        out.append(m @ M4(a[0], a[1], a[2], 0, math.radians(a[3]), 0))
    return out


_cache: dict = {}


def part_mesh(spec, kitid, pal):
    key = (kitid, pal.name if hasattr(pal, "name") else id(pal))
    if key not in _cache:
        ref = os.path.splitext(os.path.basename(spec["def"]))[0]
        asset, params = next((a, p) for a, p in kit.expand(ref) if a == kitid)
        g, meta, tier, vox = kit.build_grid(ref, asset, params)
        res = mesher.mesh(g, pal, vox, mode="shared", name=asset, closed=())
        T, N, UV, C, TX = [], [], [], [], []
        for q in res.parts:
            tri = q.indices.reshape(-1, 3)
            T.append(q.positions[tri])
            N.append(q.normals[tri[:, 0]])
            UV.append(q.uvs[tri] if q.textured else np.zeros((len(tri), 3, 2)))
            C.append(np.ones((len(tri), 3)) if q.textured else np.tile(np.array(pal.rgb(q.role)) * (1.25 if q.material == "Neon" else 1), (len(tri), 1)))
            TX.append(np.full(len(tri), 0 if q.textured else -1))
        _cache[key] = tuple(np.concatenate(x).astype(float) for x in (T, N, UV, C, TX)) + (res.tris,)
    return _cache[key]


def draw(kind, spec, mats, pal, atlas, size=(300, 300), az=200.0, el=14.0, label="", board=None, frame=None, extra=()):
    T, N, UV, C, TX = [], [], [], [], []
    for p, m in zip(spec["parts"], mats):
        t, n, u, c, x, _ = part_mesh(spec, p["kit"], pal)
        T.append(t @ m[:3, :3].T + m[:3, 3])
        nn = n @ m[:3, :3].T
        N.append(nn / np.linalg.norm(nn, axis=1, keepdims=True))
        UV.append(u); C.append(c); TX.append(x)
    w, h, d = spec["size"]
    boxes = [((w / 2 + 2, 2.5, (d / 2 - 0.5) if board else -(d / 2 - 0.5)), (2, 5, 1), (0.42, 0.42, 0.5)),
             ((0, -0.05, 0), (w + 9, 0.1, d + 7), (0.62, 0.80, 0.52))]
    if board:  # where the signs agent's face goes
        boxes.append(((0, 7, d / 2 + 0.05), (7, 4, 0.1), (0.16, 0.14, 0.24)))
        boxes.append(((-1.9, 7, d / 2 + 0.1), (2.2, 2.4, 0.15), board))
        for y, bw in ((8.2, 3.2), (6.6, 2.0)):
            boxes.append(((1.5, y, d / 2 + 0.1), (bw, 0.7, 0.15), (1, 0.95, 0.85)))
    for c, s, col in list(boxes) + list(extra):
        bt, bn = scene._box(c, s)
        T.append(bt); N.append(bn); UV.append(np.zeros((len(bt), 3, 2)))
        C.append(np.tile(col, (len(bt), 1))); TX.append(np.full(len(bt), -1))
    T, N, UV, C, TX = (np.concatenate(x) for x in (T, N, UV, C, TX))
    a, e = math.radians(az), math.radians(el)
    cam = np.array([math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)])
    f = -cam
    right = np.cross(f, [0, 1, 0]); right /= np.linalg.norm(right)
    up = np.cross(right, f)
    sa = a - math.radians(38)  # the sun over the viewer's shoulder, as on most plots at 15:00
    scene.SUN = np.array([math.sin(sa) * 0.62, 0.72, -math.cos(sa) * 0.62]) / math.hypot(0.62, 0.72)
    W, H = size[0] * 2, size[1] * 2
    lo, hi = frame or ((-w / 2 - 1, 0, -d / 2), (w / 2 + 3.2, h + 1, d / 2))
    pts = np.array([[x, y, z] for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (lo[2], hi[2])])
    px, py = pts @ right, pts @ up
    sc = min(W / (px.max() - px.min()), H / (py.max() - py.min())) * 0.98
    cx, cy = (px.max() + px.min()) / 2, (py.max() + py.min()) / 2
    sx, sy = (T @ right - cx) * sc + W / 2, H / 2 - (T @ up - cy) * sc
    img = scene._draw(T, N, UV, C, TX.astype(int), [atlas], sx, sy, T @ f, W, H, (N @ f) < 0.02)
    img = img.resize(size, Image.LANCZOS)
    if label:
        ImageDraw.Draw(img).text((6, 4), label, fill=(20, 24, 60), font=FONT)
    return img


try:
    FONT = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 13)
except OSError:
    FONT = ImageFont.load_default()
STANDS = {"FireRate": (1, .6, .24), "BlasterRange": (.38, .68, .96), "PaintStrength": (1, .43, .61), "PenSpace": (.54, .88, .41),
          "PetPower": (.56, .63, .94), "PetRange": (.8, .16, .31)}


def strip(kind, pal="hub", n=12, az=None, el=14.0, use=False, near=0.0, grow=1.0, on=0.0, t0=0.0, t1=None, size=300, cols=6, look=0.0, frame=None):
    L, spec = logic(), _spec.machines()[kind]
    p = palmod.load(spec["palette"] or pal)
    atlas = p.atlas()
    P = L.PERIOD[kind]
    az = az if az is not None else (195.0 if kind in STANDS or kind.startswith("Portal") else -22.0)
    t1 = t1 if t1 is not None else (2.2 if use else P)
    ims = []
    asp = max(0.6, min(1.25, (spec["size"][1] + 1.5) / (spec["size"][0] + 4)))
    for i in range(n):
        s = t0 + (t1 - t0) * i / n
        mats = pose_all(L, kind, spec, 0.0 if use else s, near, s if use else 99.0, grow, on, look)
        ims.append(draw(kind, spec, mats, p, atlas, (size, int(size * asp)), az, el, f"{'use ' if use else ''}{s:.2f}s", STANDS.get(kind), frame))
    rows = math.ceil(n / cols)
    sheet = Image.new("RGB", (cols * size, rows * ims[0].size[1]), (24, 22, 48))
    for i, im in enumerate(ims):
        sheet.paste(im, ((i % cols) * size, (i // cols) * im.size[1]))
    tris = {q["kit"]: int(part_mesh(spec, q["kit"], p)[5]) for q in spec["parts"]}
    return sheet, tris, sum(int(part_mesh(spec, q["kit"], p)[5]) for q in spec["parts"])


def reach(kind, uses=True):
    """Lowest and highest corner of every part over the whole loop (near 0 and 1, sizes 1 and 3) and the performance."""
    L, spec = logic(), _spec.machines()[kind]
    p = palmod.load(spec["palette"] or "hub")
    box = {}
    for q in spec["parts"]:
        t = part_mesh(spec, q["kit"], p)[0].reshape(-1, 3)
        u = np.unique(t.round(3), axis=0)
        box[q["kit"]] = np.c_[u, np.ones(len(u))]
    lo, hi = np.full(3, 1e9), np.full(3, -1e9)
    top = ""
    shots = [(t, 99.0) for t in np.arange(0, L.PERIOD[kind], 0.04)] + [(1.0, u) for u in np.arange(0, L.USE.get(kind, 0), 0.03)]
    for t, u in shots:
        for near in (0.0, 1.0):
            for grow in ((1.0, 3.0) if kind in STANDS else (1.0,)):
                for q, m in zip(spec["parts"], pose_all(L, kind, spec, t, near, u, grow, 1.0)):
                    c = (box[q["kit"]] @ m.T)[:, :3]
                    if c[:, 1].max() > hi[1]:
                        top = q["name"]
                    lo, hi = np.minimum(lo, c.min(0)), np.maximum(hi, c.max(0))
    return lo, hi, top


def sheet(path):
    """The contact sheet: every machine beside the player block, the four portals with nobody near and somebody near,
    and the stage pieces in all four islands' colours."""
    L, specs = logic(), _spec.machines()
    T = 340
    cells = [(k, None, 0.0) for k in STANDS] + [(k, None, 0.0) for k in ("Forge", "Skill", "Podium123", "Rebirth", "Gift", "Luck", "Index", "Nest", "Showcase", "SpawnPad", "StoreA", "StoreB")]
    cells += [(k, None, n) for k in ("PortalMeadow", "PortalCandy", "PortalCrystal", "PortalStorm") for n in (0.0, 1.0)]
    cells += [(k, p, 0.0) for k in ("Chest", "Waypoint", "Bounce", "FireRate") for p in ("meadow_a", "candy_a", "crystal_a", "storm_a")]
    cols = 6
    rows = math.ceil(len(cells) / cols)
    out = Image.new("RGB", (cols * T, rows * (T + 24)), (24, 22, 48))
    dr = ImageDraw.Draw(out)
    for n, (k, pal, near) in enumerate(cells):
        spec = specs[k]
        p = palmod.load(pal or spec["palette"] or "hub")
        back = k in STANDS or k.startswith("Portal") or k in ("Rebirth", "Luck", "Index")
        flat = spec["size"][1] < 5
        mats = pose_all(L, k, spec, 2.95 if k == "Gift" else 0.0, near, 99.0, 1.0, 1.0 if k == "Gift" else 0.0)
        im = draw(k, spec, mats, p, p.atlas(), (T, T), 200.0 if back else -28.0, 28.0 if flat else 14.0, "", STANDS.get(k))
        x, y = (n % cols) * T, (n // cols) * (T + 24)
        out.paste(im, (x, y))
        tris = sum(int(part_mesh(spec, q["kit"], p)[5]) for q in spec["parts"])
        dr.text((x + 8, y + T + 4), f"{k}{' (near)' if near else ''}{'  ' + pal if pal else ''}  {tris} tris", fill=(235, 232, 255), font=FONT)
    out.save(path, optimize=True)
    print(path, out.size)


def motion(path):
    """The motion sheet: one row per machine, eight moments, then what it does when it is used (marked `use`)."""
    rows = []
    for k in _spec.machines():
        on = 1.0 if k in ("Gift", "Nest") else 0.0
        im, _, _ = strip(k, n=8, cols=8, size=190, on=on, el=22.0 if _spec.machines()[k]["size"][1] < 5 else 14.0,
                         az=195.0 if k in ("Rebirth", "Luck", "Index") else None)
        ImageDraw.Draw(im).text((6, im.size[1] - 18), k, fill=(20, 24, 60), font=FONT)
        row = [im]
        if k in logic().USE:
            row.append(strip(k, n=5, cols=5, size=190, use=True, grow=2.0, t1=logic().USE[k], el=22.0 if im.size[1] < 160 else 14.0,
                             on=on if k != "Chest" else 1.0, az=195.0 if k in ("Rebirth", "Luck") else None)[0])
        rows.append(row)
    W = max(sum(i.size[0] for i in r) for r in rows)
    out = Image.new("RGB", (W, sum(r[0].size[1] + 4 for r in rows)), (24, 22, 48))
    y = 0
    for r in rows:
        x = 0
        for i in r:
            out.paste(i, (x, y))
            x += i.size[0]
        y += r[0].size[1] + 4
    out = out.quantize(192)
    out.save(path, optimize=True)
    print(path, out.size)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("kind", nargs="*")
    ap.add_argument("--sheet", default=None)
    ap.add_argument("--motion", default=None)
    for k, v in (("pal", "hub"), ("out", None)):
        ap.add_argument("--" + k, default=v)
    for k, v in (("n", 12), ("size", 300), ("cols", 6)):
        ap.add_argument("--" + k, type=int, default=v)
    for k, v in (("az", None), ("el", 14.0), ("near", 0.0), ("grow", 1.0), ("on", 0.0), ("t0", 0.0), ("t1", None), ("look", 0.0)):
        ap.add_argument("--" + k, type=float, default=v)
    ap.add_argument("--reach", action="store_true")
    ap.add_argument("--use", action="store_true")
    a = ap.parse_args()
    if a.reach:
        for k in (a.kind or _spec.machines()):
            lo, hi, top = reach(k)
            print(f"{k:15s} x {lo[0]:6.2f} {hi[0]:6.2f}  y {lo[1]:6.2f} {hi[1]:6.2f} ({top})  z {lo[2]:6.2f} {hi[2]:6.2f}")
        sys.exit()
    if a.sheet:
        sheet(a.sheet)
    if a.motion:
        motion(a.motion)
    for k in a.kind:
        sh, tris, tot = strip(k, a.pal, a.n, a.az, a.el, a.use, a.near, a.grow, a.on, a.t0, a.t1, a.size, a.cols, a.look)
        o = a.out or f"/tmp/film_{k}{'_use' if a.use else ''}.png"
        sh.save(o)
        print(o, tot, tris)
