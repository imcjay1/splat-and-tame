"""Contact sheets and filmstrips of the pods, posed by the game's own numbers.

It runs src/Client/World/Eggs/EggSpec.luau and EggLogic.luau (through _luau2lua and texlua), puts the voxel meshes where
the runtime would put them, and draws them. What you see here is what EggShow does.

    python3 _film.py sheet  out.png [--podium] [pods...]          every pod at rest, three-quarter and front
    python3 _film.py film   out.png [--frames 12] [--near 0] [--keen 0] [--from s] [--to s] pods...
    python3 _film.py podiums out.png
"""
import argparse
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "..")]
os.environ.setdefault("PYTHONHASHSEED", "0")
import numpy as np  # noqa: E402
from PIL import Image, ImageDraw, ImageFont  # noqa: E402

from voxkit import kit, mesher, palette as palmod, scene  # noqa: E402
import _luau2lua as L  # noqa: E402

ROOT = kit.REPO
EGGS = os.path.join(ROOT, "src", "Client", "World", "Eggs")
PAL = palmod.load("pods")
_mesh = {}


def mesh(kid):
    if kid not in _mesh:
        ref = next((r for r in kit.list_defs() if r.group == "eggs" and (kid == r or kid.startswith(r + "_")) and kid in dict(kit.expand(r))), None)
        g, meta, _, vox = kit.build_grid(ref, kid, dict(kit.expand(ref))[kid])
        res = mesher.mesh(g, PAL, vox, mode="shared", k=4, name=kid)
        out = []
        for p in res.parts:
            t = p.indices.reshape(-1, 3)
            out.append(dict(v=p.positions[t].astype(float), n=p.normals[t[:, 0]].astype(float), uv=p.uvs[t] if p.textured else np.zeros((len(t), 3, 2)),
                            neon=p.material == "Neon", tint=p.material == "Plastic", alpha=1 - p.transparency, textured=p.textured, role=p.role))
        _mesh[kid] = out
    return _mesh[kid]


def lua(body):
    tmp = os.path.join(EGGS, "..", "..", "..", "..", "tests", "_film_tmp.luau")
    open(tmp, "w").write('local Spec = require("../src/Client/World/Eggs/EggSpec")\nlocal Logic = require("../src/Client/World/Eggs/EggLogic")\n' + body + "\nreturn {}\n")
    try:
        r = L.run(tmp, "")
    finally:
        os.unlink(tmp)
    if r.returncode:
        raise SystemExit(1)
    return r.stdout


def spec():
    out = lua('''
local function j(v) if type(v) == "table" then if #v > 0 or next(v) == nil then local o = {} for _, x in v do table.insert(o, j(x)) end return "[" .. table.concat(o, ",") .. "]" end
 local o = {} for k, x in v do table.insert(o, '"' .. tostring(k) .. '":' .. j(x)) end return "{" .. table.concat(o, ",") .. "}" end
 if type(v) == "string" then return '"' .. string.gsub(v, '"', "'") .. '"' end return tostring(v) end
print(j({ pods = Spec.PODS, seat = Spec.SEAT }))''')
    return json.loads(out)


def poses(pid, times, near=0.0, keen=0.0, yaw=0.0):
    out = lua(f'''
local id = "{pid}" local pod = Spec.PODS[id] local rig = Logic.rig(pod)
local function row(name, i, o) print(string.format("%s %d %.5f %.5f %.5f %.5f %.5f %.5f %.5f %.5f %.5f", name, i, o.x, o.y, o.z, o.rx, o.ry, o.rz, o.w, o.h, o.lit)) end
for _, t in {{ {",".join("%.4f" % x for x in times)} }} do
 Logic.pose(id, pod, rig, t, {{ near = {near}, keen = {keen}, yaw = 0 }})
 print("T") row("@root", 1, rig.root) row("@eyes", 1, rig.eyes)
 for _, p in pod.parts do for i, o in rig.parts[p.id] do row(p.id, i, o) end end
end''')
    frames = []
    for ln in out.splitlines():
        if ln == "T":
            frames.append({})
        else:
            f = ln.split()
            frames[-1][(f[0], int(f[1]))] = [float(x) for x in f[2:]]
    return frames


def hatch(pid, times, rarity="Legendary"):
    """The hatch screen's own numbers (HatchModel.plan, HatchEggModel, and the pod's story wound to the burst), as
    UI/HatchEgg.step puts them together."""
    out = lua(f'''
local HM = require("../src/Client/UI/HatchModel") local EM = require("../src/Client/UI/HatchEggModel")
local RANK = {{ Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6, Secret = 7 }}
local plan = HM.plan({{ uid = "a", creatureId = "x", rarity = "{rarity}" }}, function(r) return RANK[r] end, {{}})
local id = "{pid}" local pod = Spec.PODS[id] local rig = Logic.rig(pod)
local function row(name, i, o) print(string.format("%s %d %.5f %.5f %.5f %.5f %.5f %.5f %.5f %.5f %.5f", name, i, o.x, o.y, o.z, o.rx, o.ry, o.rz, o.w or 1, o.h or 1, o.lit or 1)) end
print("PLAN " .. plan.burst .. " " .. plan.total)
for _, f in {{ {",".join("%.4f" % x for x in times)} }} do
 local t = f * (plan.burst + 0.6) local s = EM.at(plan, t, false)
 if pod.open == "tear" then
  Logic.clear(rig) local k = EM.tear(plan, t, false)
  rig.parts.Canvas_L[1].ry, rig.parts.Canvas_R[1].ry = k.left, k.right
  local b = rig.parts.Brush[1] for _, q in {{ "x", "y", "z", "rx", "ry", "rz" }} do b[q] = k.brush[q] end
  if s.out > 0.7 then b.w, b.h = 0.02, 0.02 end
  rig.parts.Frame[1].w, rig.parts.Frame[1].h = 1 + k.frame, 1 + k.frame
 else
  Logic.pose(id, pod, rig, EM.storyTime(pod, plan, math.min(t, plan.burst)), {{ near = 0, keen = 0, yaw = 0 }})
  for _, list in rig.parts do for _, o in list do o.w *= math.max(0.02, s.size) o.h *= math.max(0.02, s.size) end end
 end
 if s.light > 0.12 then rig.eyes.lit = 0 end
 rig.root.w *= s.w rig.root.h *= s.h local st = pod.open == "tear" and 0.22 or 1 rig.root.rz += s.tilt * st rig.root.rx += s.nod * st
 print("T") print(string.format("@s 1 %.4f %.4f %.4f %.4f %.4f %.4f 1 1 1", t, s.y, s.light, s.open, s.out, s.dark))
 row("@root", 1, rig.root) row("@eyes", 1, rig.eyes)
 for _, p in pod.parts do
  for i, o in rig.parts[p.id] do row(p.id, i, o) end
  if pod.open ~= "tear" and not p.on and (s.out > 0 or p.id == "Up") then row("@lift:" .. p.id, 1, EM.shell(p.id, s, p.joint, #p.id * 7 + p.joint[2] * 3, false)) end
 end
 for i = 1, EM.DROPS do local x, y, z, size = EM.drop(i, EM.DROPS, plan, t, pod.open == "tear" and 3 or pod.seam, pod.radius) row("@drop", i, {{ x = x, y = y, z = z, rx = size, ry = 0, rz = 0 }}) end
 if pod.open == "tear" then for i = 1, EM.INK do local x, y = EM.signature((i - 0.5) / EM.INK) if i <= EM.signed(plan, t) * EM.INK then row("@ink", i, {{ x = -x, y = 3 + y, z = -2.05, rx = 0, ry = 0, rz = 0 }}) end end end
 for i = 1, 14 do local f = EM.fleck(pod.burst, i, 14, s.out) row("@fleck", i, {{ x = f.x, y = f.y, z = f.turn, rx = f.size, ry = f.alpha, rz = 0 }}) end
end''')
    frames = []
    for ln in out.splitlines():
        if ln.startswith("PLAN"):
            plan = [float(x) for x in ln.split()[1:]]
        elif ln == "T":
            frames.append({})
        else:
            f = ln.split()
            frames[-1][(f[0], int(f[1]))] = [float(x) for x in f[2:]]
    return plan, frames


def cube(c, s, col, neon=False):
    t, n = scene._box(c, (s, s, s) if np.isscalar(s) else s)
    return (dict(v=np.array(t, float), n=np.array(n, float), uv=np.zeros((len(t), 3, 2)), neon=neon, tint=True, alpha=1, textured=False), M(), col)


def rot(rx, ry, rz):  # Roblox CFrame.Angles: X then Y then Z
    cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    return np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]]) @ np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]) @ np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])


def M(R=np.eye(3), p=(0, 0, 0)):
    m = np.eye(4)
    m[:3, :3] = R
    m[:3, 3] = p
    return m


def hexrgb(n):
    return np.array([(n >> 16) & 255, (n >> 8) & 255, n & 255]) / 255.0


def part_matrix(o, joint):
    j = np.array(joint, float)
    S = np.diag([o[6], o[7], o[6]])
    return M(rot(*o[3:6]) @ S, j + np.array(o[:3])) @ M(p=-j)


def assemble(pod, frame, base=M(), yaw=0.0, podium=None, seat=0.0, skip=()):
    """[(part dict, 4x4, tint)] for one pose."""
    out = []
    if podium:
        out += [(p, base, hexrgb(pod["paint"])) for p in mesh(podium)]
    base = base @ M(p=(0, seat, 0)) @ M(rot(0, yaw, 0))
    r = frame["@root", 1]
    root = M(rot(*r[3:6]) @ np.diag([r[6], r[7], r[6]]), r[:3])
    mats0 = {}
    for p in pod["parts"]:
        copies = p.get("copies") or [{}]
        for i, c in enumerate(copies, 1):
            o = frame[p["id"], i]
            ctr = np.array(p.get("centre") or [0, 0, 0], float)
            C = M(p=ctr) @ M(rot(0, math.radians(c.get("yaw", 0)), math.radians(c.get("roll", 0)))) @ M(p=-ctr)
            m = C @ part_matrix(o, p["joint"])
            for who in (p["id"], p.get("on")):
                if who == p.get("on") and who:
                    m = mats0[who] @ m
                if who and ("@lift:" + who, 1) in frame:
                    q = frame["@lift:" + who, 1]
                    j = np.array(next(x["joint"] for x in pod["parts"] if x["id"] == who), float)
                    m = M(p=j + np.array(q[:3])) @ M(rot(*q[3:6])) @ M(p=-j) @ m
            if i == 1:
                mats0[p["id"]] = C @ part_matrix(o, p["joint"])
            m = (M() if p.get("free") else root) @ m
            if min(o[6], o[7]) < 0.03 or p["id"] in skip:
                continue
            for q in mesh(f"E_Pod_{pod['kit']}_{p['id']}"):
                col = hexrgb(p.get("neon", 0xFFE66E)) * (0.35 + 0.65 * o[8]) if q["neon"] else None
                out.append((q, base @ m, col))
    e = frame["@eyes", 1]
    if pod.get("eyes") and e[8] > 0:
        y, z = pod["eyes"]
        for q in mesh("E_PodEyes"):
            out.append((q, base @ root @ M(rot(*e[3:6]) @ np.diag([e[6], e[7], e[6]]), (e[0], y + e[1], z + e[2])) @ M(p=(0, -0.625, 0)), None))
    return out


ATLAS = PAL.atlas()


def draw(items, size=360, az=32, el=16, span=9.0, mid=3.6, ground=0x7CB85A, lift=0.0, aspect=1.0):
    a, e = math.radians(az), math.radians(el)
    cam = np.array([math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)])
    f = -cam
    right = np.cross(f, [0, 1, 0]); right /= np.linalg.norm(right)
    up = np.cross(right, f)
    S = size * 2
    H = int(S * aspect)
    k = S / span
    T, N, UV, C, TX, AL = [], [], [], [], [], []
    for q, m, tint in items:
        R = m[:3, :3]
        v = q["v"] @ R.T + m[:3, 3]
        n = q["n"] @ np.linalg.inv(R)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        T.append(v); N.append(n); UV.append(q["uv"])
        base = np.ones(3) if tint is None or not (q["tint"] or q["neon"]) else tint
        if q["neon"]:
            base = base * 1.35  # undo the lighting: neon is flat bright
        C.append(np.tile(base, (len(v), 1)))
        TX.append(np.full(len(v), 0 if q["textured"] else -1)); AL.append(np.full(len(v), q["alpha"]))
    if ground is not None:  # a lawn disc
        r = span * 0.62
        ang = np.linspace(0, 2 * math.pi, 25)
        tr = np.array([[[0, -0.01, 0], [r * math.cos(b), -0.01, r * math.sin(b)], [r * math.cos(c), -0.01, r * math.sin(c)]] for b, c in zip(ang[1:], ang[:-1])])
        T.append(tr); N.append(np.tile([0, 1.0, 0], (24, 1))); UV.append(np.zeros((24, 3, 2))); C.append(np.tile(hexrgb(ground), (24, 1))); TX.append(np.full(24, -1)); AL.append(np.ones(24))
    T, N, UV, C, TX, AL = (np.concatenate(x) for x in (T, N, UV, C, TX, AL))
    sx = (T @ right) * k + S / 2
    sy = H / 2 - ((T - [0, mid + lift, 0]) @ up) * k
    dep = T @ f
    keep = (N @ f) < 0.02
    solid = keep & (AL > 0.99)
    img = scene._draw(T, N, UV, C, TX, [ATLAS], sx, sy, dep, S, H, solid)
    if (AL < 0.99).any():
        both = scene._draw(T, N, UV, C, TX, [ATLAS], sx, sy, dep, S, H, keep)
        img = Image.blend(img, both, float(AL[AL < 0.99].min()) * 0.9)
    return img.resize((size, H // 2), Image.LANCZOS)


def font(n):
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", n)
    except OSError:
        return ImageFont.load_default()


LAWN = {"Meadow": 0x7CB85A, "Candy": 0xD4668E, "Crystal": 0xDCE9F4, "Storm": 0x454E5C, "Hub": 0xE4D6B8}


def grid(cells, cols, title):
    w, h = cells[0][1].size
    rows = math.ceil(len(cells) / cols)
    out = Image.new("RGB", (cols * w, rows * (h + 22) + 34), (24, 22, 48))
    d = ImageDraw.Draw(out)
    d.text((10, 7), title, fill=(255, 255, 255), font=font(17))
    for i, (name, im) in enumerate(cells):
        x, y = (i % cols) * w, 34 + (i // cols) * (h + 22)
        out.paste(im, (x, y))
        d.text((x + 6, y + h + 4), name, fill=(235, 232, 255), font=font(12))
    return out


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("mode")
    ap.add_argument("out")
    ap.add_argument("pods", nargs="*")
    ap.add_argument("--podium", action="store_true")
    ap.add_argument("--front", action="store_true")
    ap.add_argument("--size", type=int, default=300)
    ap.add_argument("--cols", type=int, default=0)
    ap.add_argument("--frames", type=int, default=12)
    ap.add_argument("--near", type=float, default=0)
    ap.add_argument("--keen", type=float, default=0)
    ap.add_argument("--start", type=float, default=0)
    ap.add_argument("--stop", type=float, default=-1)
    ap.add_argument("--az", type=float, default=32)
    ap.add_argument("--rarity", default="Legendary")
    a = ap.parse_args()
    S = spec()
    order = {"Meadow": 0, "Candy": 1, "Crystal": 2, "Storm": 3, "Hub": 4}
    ids = a.pods or sorted(S["pods"], key=lambda i: (order[S["pods"][i]["island"]], S["pods"][i]["rank"], S["pods"][i]["seam"] * 0 + (0 if i[:-3] in order else 1)))
    if a.mode == "sheet":
        cells = []
        for i in ids:
            pod = S["pods"][i]
            fr = poses(i, [pod.get("rest", 0.0)])[0]
            fr["@eyes", 1][8] = 0
            seat = S["seat"][pod["podium"]] if a.podium else 0
            tris = sum(len(q["v"]) for p in pod["parts"] for q in mesh(f"E_Pod_{pod['kit']}_{p['id']}") for _ in (p.get("copies") or [0]))
            items = assemble(pod, fr, podium=pod["podium"] if a.podium else None, seat=seat)
            for az in ((a.az, 0) if a.front else (a.az,)):
                cells.append((f"{i}  {tris} tris", draw(items, a.size, az, 14, span=11.5 if a.podium else 10, mid=4.6 if a.podium else 3.4, ground=LAWN[pod["island"]], aspect=1.05)))
        grid(cells, a.cols or (6 if len(cells) > 4 else len(cells)), "Pods" + (" on their podiums" if a.podium else "")).save(a.out)
    elif a.mode == "film":
        strips = []
        for i in ids:
            pod = S["pods"][i]
            stop = pod["period"] if a.stop < 0 else a.stop
            ts = [a.start + (stop - a.start) * n / a.frames for n in range(a.frames)]
            for t, fr in zip(ts, poses(i, ts, a.near, a.keen)):
                items = assemble(pod, fr, podium=pod["podium"], seat=S["seat"][pod["podium"]])
                strips.append((f"{i[:-3]} {t:.1f}s", draw(items, a.size, a.az, 12, span=11.5, mid=5, ground=LAWN[pod["island"]], aspect=1.1)))
        grid(strips, a.cols or a.frames, "EggLogic filmstrip" + (f"  near {a.near} keen {a.keen}" if a.near else "")).save(a.out)
    elif a.mode == "hatch":
        strips = []
        look = {"Common": 0xFFFFFF, "Rare": 0x6CC0FF, "Epic": 0xC98BFF, "Legendary": 0xFFD75E}
        for i in ids:
            pod = S["pods"][i]
            tear = pod.get("open") == "tear"
            for rar in a.rarity.split(","):
                plan, frames = hatch(i, [(n + 0.5) / a.frames for n in range(a.frames)], rar)
                for fr in frames:
                    t, y, light, opened, out, dark = fr["@s", 1][:6]
                    col = hexrgb(look[rar])
                    items = assemble(pod, fr, yaw=0.1 if tear else 0.3)
                    Y = M(rot(0, 0.1 if tear else 0.3, 0))
                    if light > 0.1:
                        items.append(cube((0, 3 if tear else pod["seam"], -0.4 if tear else 0), pod["radius"] * (0.9 + 0.5 * opened), col, True))
                    items += [cube((q[0], q[1], q[2]), q[3], col) for k, q in fr.items() if k[0] == "@drop" and q[3] > 0.03]
                    for k, q in fr.items():
                        if k[0] == "@ink":
                            th = fr["Canvas_L" if q[0] < 0 else "Canvas_R", 1][4]
                            j = np.array([-1.9 if q[0] < 0 else 1.9, 3, -1.9])
                            c = cube((0, 0, 0), (0.14, 0.14, 0.1), hexrgb(0x2B2742))
                            items.append((c[0], Y @ M(p=j) @ M(rot(0, th, 0)) @ M(p=np.array(q[:3]) - j), c[2]))
                    span = pod["height"] / 0.95 * 2.6
                    im = draw(items, a.size, 0, 10, span=span, mid=pod["height"] / 2, ground=None, lift=(y - 0.5) / 2.6 * span)
                    im = Image.blend(im, Image.new("RGB", im.size, (28, 24, 48)), 0.35 + 0.25 * dark) if False else im
                    d = ImageDraw.Draw(im)
                    w = a.size / 2.6
                    for k, q in fr.items():
                        if k[0] == "@fleck" and q[4] > 0.05:
                            cx, cy, r, th = a.size / 2 + q[0] * w, a.size / 2 + q[1] * w, q[3] * w / 2, math.radians(q[2])
                            u, v = (math.cos(th) * r * (0.35 if pod["burst"] in ("shards", "lightning") else 0.8), math.sin(th) * r * (0.35 if pod["burst"] in ("shards", "lightning") else 0.8)), (-math.sin(th) * r, math.cos(th) * r)
                            c = tuple(int(x * 255) for x in (hexrgb(pod["paint"]) if k[1] % 2 else col))
                            d.polygon([(cx + u[0] + v[0], cy + u[1] + v[1]), (cx - u[0] + v[0], cy - u[1] + v[1]), (cx - u[0] - v[0], cy - u[1] - v[1]), (cx + u[0] - v[0], cy + u[1] - v[1])], fill=c)
                    strips.append((f"{i[:-3]} {rar} {t:.2f}s", im))
        grid(strips, a.cols or a.frames, "The hatch, on HatchModel's own plan").save(a.out)
    elif a.mode == "podiums":
        cells = []
        for kid in S["seat"]:
            pod = next((p for p in S["pods"].values() if p["podium"] == kid), S["pods"]["MeadowPod"])
            cells.append((f"{kid}  {sum(len(q['v']) for q in mesh(kid))} tris", draw([(p, M(), hexrgb(pod["paint"])) for p in mesh(kid)], a.size, a.az, 26, span=10.5, mid=1.6, ground=LAWN[kid.split("_")[2]], aspect=0.8)))
        grid(cells, a.cols or 5, "Podiums").save(a.out)
