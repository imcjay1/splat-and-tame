#!/usr/bin/env python3
"""Z-fighting audit: coplanar, same-facing, overlapping faces between different placed pieces.

  python3 tools/voxel/zfight.py                      # every island and the hub, counts per island and stage
  python3 tools/voxel/zfight.py Meadow --list 20     # one island, the first 20 conflicts in full
  python3 tools/voxel/zfight.py Hub --json out.json  # machine-readable

Two pieces z-fight where a face of one lies in the same plane as a face of the other (within TOL), both face the
same way, and the two overlap by more than MIN_AREA square studs: the depth buffer cannot order them, so the textures
shimmer as the camera moves. The real meshes are used (assets/kit/meshes/<KitId>.glb, which `build.py --all`
produces locally), placed exactly as BuildStages places them: every stage of an island, the island's massif, chunks
and shell (undersides, keel, clouds) and its landmark assembly, in island space, so a shell bluff on a stage rim or
a piece that pokes into the next cell is caught; the hub with its plots and shell. Faces of one piece never count
against each other. Pieces without a mesh (layout ahead of the kit) are skipped.

voxkit meshes are axis-aligned quads, each two triangles over one rectangle, so faces are compared as rectangles
(a lone triangle counts as half its rectangle).

validate_layout.py check `zfight` uses conflicts(): a stage fails on any conflict that involves one of its pieces,
or (shell, massif, chunk and landmark against each other) that lies in its cell; anything outside every cell goes
to the island's _01 stage. The hub fails on any.
"""
from __future__ import annotations

import json
import re
import math
import os
import sys
from collections import defaultdict

import numpy as np

if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from voxkit import glb, kit, layoutfmt  # noqa: E402

TOL = 0.02        # studs: planes closer than this are the same plane to the depth buffer at play distances
MIN_AREA = 0.05   # square studs of overlap before it counts (edge touches have none)
CELL = 128
AXES = "XYZ"

_rect_cache: dict[tuple[str, int], np.ndarray] = {}


def _rot(yaw: float) -> np.ndarray:
    a = math.radians(yaw)
    c, s = round(math.cos(a)), round(math.sin(a))
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]], float)  # CFrame.Angles(0, yaw, 0), quarter turns


def kit_rects(kid: str, yaw: float, index: dict) -> np.ndarray | None:
    """Piece-local face rectangles after the yaw: rows (axis, sign, plane, u0, v0, u1, v1, weight), where u, v are
    the other two axes in order. None when the kit has no mesh."""
    key = (kid, int(round(yaw)) % 360)
    if key in _rect_cache:
        return _rect_cache[key]
    e = index.get(kid)
    f = e and (e.get("files") or {}).get("glb")
    path = f and os.path.join(kit.REPO, f)
    if not path or not os.path.exists(path):
        _rect_cache[key] = None
        return None
    R = _rot(key[1])
    rows = []
    for m in glb.read(path)["meshes"]:
        tri = (m["positions"] @ R.T)[m["indices"].reshape(-1, 3)]
        n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
        ln = np.linalg.norm(n, axis=1)
        ok = ln > 1e-9
        tri, n = tri[ok], n[ok] / ln[ok, None]
        ax = np.abs(n).argmax(1)
        aligned = np.abs(n).max(1) > 0.999
        tri, n, ax = tri[aligned], n[aligned], ax[aligned]
        for a in range(3):
            sel = ax == a
            if not sel.any():
                continue
            t = tri[sel]
            sg = np.sign(n[sel, a])
            o = [i for i in range(3) if i != a]
            plane = np.round(t[:, :, a].mean(1), 4)
            u0, u1 = t[:, :, o[0]].min(1), t[:, :, o[0]].max(1)
            v0, v1 = t[:, :, o[1]].min(1), t[:, :, o[1]].max(1)
            k = np.round(np.stack([sg, plane, u0, v0, u1, v1], 1), 4)
            uniq, cnt = np.unique(k, axis=0, return_counts=True)
            w = np.minimum(cnt, 2) / 2.0  # two triangles = the whole rectangle
            rows.append(np.column_stack([np.full(len(uniq), a), uniq, w]))
    out = np.concatenate(rows) if rows else np.zeros((0, 8))
    _rect_cache[key] = out
    return out


class Placed:
    """One spawned piece: world (island-local or hub) bottom centre p. raw is the layout dict it came from (None for
    landmark assembly pieces, which no layout edit can move), file the JSON it lives in."""
    __slots__ = ("kid", "p", "yaw", "owner", "where", "i", "raw", "file", "cls")

    def __init__(self, kid, p, yaw, owner, where, i, raw=None, file=None):
        self.kid, self.p, self.yaw, self.owner, self.where, self.i = kid, np.asarray(p, float), yaw or 0, owner, where, i
        self.raw, self.file = raw, file
        self.cls = (raw or {}).get("class") or (raw or {}).get("cls")

    def label(self) -> str:
        return f"{self.owner}:{self.where}#{self.i} {self.kid}@{[round(float(x), 2) for x in self.p]}"


def _origin(L: dict, isl_raw: dict) -> np.ndarray:
    so = (isl_raw.get("stageOrigins") or {}).get(L.get("stageId"))
    if so:
        return np.asarray(so, float)
    return np.array([L["cell"][0] * CELL + CELL / 2, L.get("floorY", 0), L["cell"][1] * CELL + CELL / 2], float)


def island_files(island: str) -> tuple[str, list[str]]:
    d = os.path.join(layoutfmt.LAYOUTS, island)
    stages = [os.path.join(d, f) for f in sorted(os.listdir(d))
              if f.endswith(".json") and not f.startswith("_") and "stageId" in json.load(open(os.path.join(d, f)))]
    return os.path.join(d, "_island.json"), stages


def island_scene(island: str, raws: dict | None = None) -> list[Placed]:
    """Every piece BuildStages spawns for an island, island-local, read from the raw layout files the way
    voxkit/layoutfmt.py normalises them (stage pieces minus landmark-assembly pieces at the stage origin; the island
    file's pieces, its shell {origin, pieces} and chunks at their origins), plus the landmark assembly.
    raws: {path: parsed JSON} to read (and later edit) instead of the files."""
    raws = raws if raws is not None else {}
    ip, sps = island_files(island)
    for f in [ip] + sps:
        if f not in raws and os.path.exists(f):
            raws[f] = json.load(open(f))
    isl_raw = raws.get(ip) or {}
    kits = layoutfmt.landmark_kits(island)
    out: list[Placed] = []
    for f in sps:
        L = raws[f]
        org = _origin(L, isl_raw)
        n = 0
        for pc in L.get("pieces") or []:
            if layoutfmt.is_landmark_piece(pc, kits):
                continue
            out.append(Placed(pc["kit"], org + pc["p"], pc.get("yaw"), L["stageId"], "pieces", n, pc, f))
            n += 1
    for n, pc in enumerate(isl_raw.get("pieces") or []):
        role = "shell" if pc.get("role") in layoutfmt.SHELL_ROLES else "massif"
        out.append(Placed(pc["kit"], pc["p"], pc.get("yaw"), role, "pieces", n, pc, ip))
    sh = isl_raw.get("shell")
    if isinstance(sh, dict):
        org = np.asarray(sh.get("origin") or [0, 0, 0], float)
        for n, pc in enumerate(sh.get("pieces") or []):
            out.append(Placed(pc["kit"], org + pc["p"], pc.get("yaw"), "shell", "shell", n, pc, ip))
    for ch in isl_raw.get("chunks") or []:
        org = np.asarray(ch.get("origin") or [0, 0, 0], float)
        for n, pc in enumerate(ch.get("pieces") or []):
            out.append(Placed(pc["kit"], org + pc["p"], pc.get("yaw"), f"chunk:{ch.get('id')}", "pieces", n, pc, ip))
    a = _assembly(island)
    if a:
        pl = a.get("placement") or {}
        anchor = np.asarray(pl.get("islandLocal") or [0, 0, 0], float)
        for n, pc in enumerate(a.get("pieces") or []):
            out.append(Placed(pc["kit"], anchor, pl.get("yaw", 0), "landmark", "assembly", n))
    return out


def _assembly(island: str) -> dict | None:
    d = layoutfmt.ASSEMBLIES
    for f in sorted(os.listdir(d)) if os.path.isdir(d) else []:
        if f.startswith("L_") and f.endswith(".json"):
            a = json.load(open(os.path.join(d, f)))
            if str(a.get("island") or (a.get("placement") or {}).get("island") or "").lower() == island.lower():
                return a
    return None


HUB_FILE = os.path.join(layoutfmt.LAYOUTS, "Hub", "hub.json")


def hub_scene(raws: dict | None = None) -> list[Placed]:
    """The hub: plaza and plot pieces and the shell, hub-local = world (layoutfmt.normalise_hub)."""
    raws = raws if raws is not None else {}
    if HUB_FILE not in raws:
        if not os.path.exists(HUB_FILE):
            return []
        raws[HUB_FILE] = json.load(open(HUB_FILE))
    H = raws[HUB_FILE]
    out = []
    for n, pc in enumerate(H.get("pieces") or []):
        out.append(Placed(pc["kit"], pc["p"], pc.get("yaw"), pc.get("plot") or "hub", "pieces", n, pc, HUB_FILE))
    sh = H.get("shell")
    for n, pc in enumerate((sh.get("pieces") if isinstance(sh, dict) else sh) or []):
        out.append(Placed(pc["kit"], pc["p"], pc.get("yaw"), "shell", "shell", n, pc, HUB_FILE))
    return out


def conflicts(scene: list[Placed], index: dict | None = None) -> list[dict]:
    """Every pair of different pieces with coplanar, same-facing, overlapping faces: {a, b (Placed), axis, sign,
    plane, area, centre (world point of the largest overlap)}, largest area first."""
    index = index or kit.all_entries(include_examples=True)
    rows, owner = [], []
    for k, pc in enumerate(scene):
        r = kit_rects(pc.kid, pc.yaw, index)
        if r is None or not len(r):
            continue
        r = r.copy()
        a = r[:, 0].astype(int)
        off = pc.p
        # translate: plane by p[axis], u by p[first other], v by p[second other]
        oth = np.array([[1, 2], [0, 2], [0, 1]])[a]
        r[:, 2] += off[a]
        r[:, 3] += off[oth[:, 0]]
        r[:, 5] += off[oth[:, 0]]
        r[:, 4] += off[oth[:, 1]]
        r[:, 6] += off[oth[:, 1]]
        rows.append(r)
        owner.append(np.full(len(r), k))
    if not rows:
        return []
    R = np.concatenate(rows)
    P = np.concatenate(owner)
    # the landmark's pieces are one model, built and checked by the landmark pipeline: never against each other
    G = np.array([scene[k].owner == "landmark" for k in P], bool)
    found: dict[tuple, list] = {}
    for a in range(3):
        for sg in (-1.0, 1.0):
            sel = (R[:, 0] == a) & (R[:, 1] == sg)
            if sel.sum() < 2:
                continue
            Rs, Ps, Gs = R[sel], P[sel], G[sel]
            order = np.argsort(Rs[:, 2], kind="stable")
            Rs, Ps, Gs = Rs[order], Ps[order], Gs[order]
            planes = Rs[:, 2]
            # clusters of planes within TOL of their neighbour
            brk = np.concatenate([[0], np.nonzero(np.diff(planes) > TOL)[0] + 1, [len(planes)]])
            for s0, s1 in zip(brk[:-1], brk[1:]):
                if s1 - s0 < 2 or len(set(Ps[s0:s1].tolist())) < 2:
                    continue
                _pairs(Rs[s0:s1], Ps[s0:s1], Gs[s0:s1], a, sg, found)
    out = []
    for (i, j, a, sg, pl), (area, cu, cv, best) in found.items():
        if area <= MIN_AREA + 1e-3:   # "more than": a 0.05 overlap from a nudge, read from float32 meshes (merged
            continue                    # seals, compose/sealmerge.py), must not flip between runs
        c = [0.0, 0.0, 0.0]
        oth = [x for x in range(3) if x != a]
        c[a], c[oth[0]], c[oth[1]] = pl, cu, cv
        out.append({"a": scene[i], "b": scene[j], "axis": AXES[a], "sign": int(sg), "plane": pl, "area": round(area, 3),
                    "centre": [round(x, 2) for x in c]})
    out.sort(key=lambda d: -d["area"])
    return out


def _pairs(R: np.ndarray, P: np.ndarray, G: np.ndarray, a: int, sg: float, found: dict) -> None:
    """Overlap of every rectangle pair from different pieces in one plane cluster (sweep on u)."""
    order = np.argsort(R[:, 3], kind="stable")
    R, P, G = R[order], P[order], G[order]
    n = len(R)
    u0, v0, u1, v1, w = R[:, 3], R[:, 4], R[:, 5], R[:, 6], R[:, 7]
    # each rectangle against the ones that start before it ends on u
    ends = np.searchsorted(u0, u1, side="left")
    for i in range(n):
        j0, j1 = i + 1, ends[i]
        if j1 <= j0:
            continue
        js = np.arange(j0, j1)
        js = js[(P[js] != P[i]) & ~(G[js] & G[i])]
        if not len(js):
            continue
        du = np.minimum(u1[i], u1[js]) - np.maximum(u0[i], u0[js])
        dv = np.minimum(v1[i], v1[js]) - np.maximum(v0[i], v0[js])
        ok = (du > 1e-4) & (dv > 1e-4)
        if not ok.any():
            continue
        js, du, dv = js[ok], du[ok], dv[ok]
        area = du * dv * np.minimum(w[i], w[js])
        for j, ar, d_u, d_v in zip(js.tolist(), area.tolist(), du.tolist(), dv.tolist()):
            pi, pj = int(P[i]), int(P[j])
            key = (min(pi, pj), max(pi, pj), a, sg, round(float(min(R[i, 2], R[j, 2])), 2))
            cu = max(u0[i], u0[j]) + d_u / 2
            cv = max(v0[i], v0[j]) + d_v / 2
            cur = found.get(key)
            if cur is None:
                found[key] = [ar, cu, cv, ar]
            else:
                cur[0] += ar
                if ar > cur[3]:
                    cur[1], cur[2], cur[3] = cu, cv, ar


# ---------------------------------------------------------------- fixing at placement (--fix)
# Every face of every kit mesh lies on the 0.25-stud lattice (voxel tiers 0.25, 0.5, 1; layout positions on 0.5 or 1
# studs), so two faces can only coincide if they started on the same lattice plane. Moving a piece by a small offset
# (|o| <= 0.1 per axis, levels of EPS) therefore can never land one of its faces on another lattice plane, only
# separate it from the faces it shared. Fixing is then a colouring per axis: pieces that share a plane on that axis
# take different offsets, recorded on the piece as `nudge` [dx, dy, dz] (README "Layout format": p includes it;
# validate_layout snaps p - nudge). The rules, in this order:
#   - exact duplicates (same kit, position and yaw) lose the later copy;
#   - fixed at 0: ground tiles, the landmark (not in a layout), and on Y every piece whose walkable kit boxes carry
#     players (walk surfaces stay flush);
#   - then by priority (gate and functional art, cliffs and terraces with corner caps over straights, props,
#     massif, bluffs, undersides last; ties: the earlier piece first), each piece takes the offset nearest 0 that
#     puts its shared faces behind the faces of the pieces already placed (a top sinks, a bottom rises, a side
#     steps back), except an overlay (path tile, decal, scatter) on a top, which rises above what it lies on.

EPS = 0.05
TERRACE_KIT = re.compile(r"T_Terrace(\d*)_(Edge|Corner)")
LEVELS = (0.0, -0.05, 0.05, -0.1, 0.1)
MAX_NUDGE = 0.1  # validate_layout snap: p - nudge must be on the grid, |nudge| at most this per axis


def _tags(kid: str, index: dict) -> set:
    e = index.get(kid) or {}
    return set(e.get("tags") or [])


def is_overlay(pc: Placed, index: dict) -> bool:
    e = index.get(pc.kid) or {}
    t = set(e.get("tags") or [])
    h = float((e.get("meshSizeStuds") or e.get("footprintStuds") or [0, 99, 0])[1])
    return bool(t & {"path", "decal"}) or pc.cls == "path" or (h <= 1.5 and "walkable" not in t)


def _walk_boxes(pc: Placed, index: dict) -> bool:
    """BuildStages gives the piece its own walkable kit boxes (solid in the layout, not colliderInLayout, and the
    kit is walkable or stairs): moving it up or down would move a floor."""
    if pc.raw is None:
        return True
    if pc.raw.get("solid", True) is False or pc.raw.get("colliderInLayout"):
        return False
    return bool(_tags(pc.kid, index) & {"walkable", "stairs"})


def priority(pc: Placed, index: dict) -> int:
    if pc.raw is None:
        return 100  # landmark assembly: not in any layout
    t = _tags(pc.kid, index)
    k = pc.kid
    if pc.owner == "shell":
        return 10 if (pc.raw.get("role") in ("underside", "keel", "skyCloud", "cloud") or "Underside" in k) else 20
    if pc.owner == "massif":
        return 30
    if pc.cls == "ground" or ("walkable" in t and ("ground" in t or "tileable" in t)):
        return 90
    if pc.cls in ("gate", "func") or pc.raw.get("role"):
        return 80
    if pc.cls == "border" or t & {"cliff", "terrace", "cliff-corner"} or k.startswith(("T_Cliff", "T_Terrace", "T_Rim")):
        return 65 if "Corner" in k else 60
    return 40


def _key(pc: Placed):
    return (pc.file or "", pc.where, pc.i)


def _reset(scene: list[Placed]) -> None:
    """Take any earlier nudge out, so a re-run starts from the lattice and gives the same answer."""
    for pc in scene:
        if pc.raw is not None and pc.raw.get("nudge"):
            nd = pc.raw.pop("nudge")
            for a in range(3):
                pc.raw["p"][a] = round(pc.raw["p"][a] - nd[a], 3)
                pc.p[a] -= nd[a]


def plan(scene: list[Placed], found: list[dict], index: dict) -> tuple[dict, set]:
    """(offsets {id(raw): [ox, oy, oz]}, ids of duplicate raws to drop) for one scene's conflicts."""
    drop = set()
    edges = [defaultdict(list) for _ in range(3)]
    seen = set()
    for c in found:
        k = (id(c["a"]), id(c["b"]), c["axis"])
        if k in seen:
            continue
        seen.add(k)
        a, b = c["a"], c["b"]
        if a.raw is not None and b.raw is not None and a.kid == b.kid and a.yaw == b.yaw and np.allclose(a.p, b.p, atol=0.01):
            drop.add(id(max(a, b, key=_key).raw))
            continue
        ax = AXES.index(c["axis"])
        edges[ax][id(a)].append((b, c["sign"]))
        edges[ax][id(b)].append((a, c["sign"]))
    byid = {id(pc): pc for pc in scene}
    off: dict = {}
    for ax in range(3):
        level: dict = {}
        nodes = [byid[i] for i in edges[ax]]
        def pinned(n):
            # a walked-on piece keeps its height, unless it overlaps an earlier walked-on piece (two stair runs
            # crossing): then the later one takes a level like any other piece (EPS is far below a step)
            if n.raw is None:
                return True
            if ax != 1 or not _walk_boxes(n, index):
                return False
            return not any(o.raw is not None and _walk_boxes(o, index) and _key(o) < _key(n) for o, _ in edges[ax][id(n)])
        fixed = [n for n in nodes if pinned(n)]
        for n in fixed:
            level[id(n)] = 0.0
        rest = sorted((n for n in nodes if id(n) not in level), key=lambda n: (-priority(n, index), _key(n)))
        for n in rest:
            if id(n.raw) in drop:
                continue
            want, taken = 0.0, set()
            for o, sg in edges[ax][id(n)]:
                if id(o) not in level or id(o.raw) in drop:
                    continue
                taken.add(level[id(o)])
                want += 1.0 if (ax == 1 and sg > 0 and is_overlay(n, index)) else -float(sg)
            # no lean either way: stay put if free, else (on Y) sink first, since a sunk face hides under what it
            # met while a raised one shows as a lip
            lean = want if want else (-1.0 if ax == 1 else 0.0)
            order = sorted(LEVELS, key=lambda v: (v != 0 if not want else 0, 0 if (lean == 0 or v * lean > 0) else 1, abs(v)))
            if ax == 1 and TERRACE_KIT.match(n.kid):
                # a terrace's back is a closed side: raised over the tile it runs under, it shows as a see-through
                # line along the tile edge (the corner bank on Meadow_02 and Storm_02, pass 7); it only ever sinks
                order = [v for v in order if v <= 0] + [v for v in order if v > 0]   # rise only if no sink is free
            pick = next((v for v in order if all(abs(v - t) > 1e-9 for t in taken)), None)
            level[id(n)] = 0.0 if pick is None else pick
        for i, v in level.items():
            pc = byid[i]
            if pc.raw is not None and v:
                off.setdefault(id(pc.raw), [0.0, 0.0, 0.0])[ax] = v
    return off, drop


def fix_scene(scene_fn, index: dict, log=print, rounds: int = 10) -> tuple[int, int, dict]:
    """Settle every conflict in a scene. scene_fn(raws) builds the scene from (and into) raws. A nudge can open a
    sliver where two pieces only touched before (a side steps 0.05 into its abutting neighbour), so each round
    plans again from the lattice with every conflict seen so far, until a plan leaves none. Returns (conflicts
    before, conflicts left, raws)."""
    raws: dict = {}
    scene = scene_fn(raws)
    _reset(scene)
    base = {id(pc.raw): list(pc.raw["p"]) for pc in scene if pc.raw is not None}
    found = conflicts(scene, index)
    first = len(found)
    known: dict = {}  # (raw a, raw b, axis) -> a conflict record, across rounds

    def remember(cs, sc):
        for c in cs:
            if c["a"].raw is None and c["b"].raw is None:
                continue
            k = tuple(sorted([_key(c["a"]), _key(c["b"])])) + (c["axis"],)
            known.setdefault(k, c)
    remember(found, scene)
    left = found
    for r in range(rounds):
        # map every remembered conflict onto this round's (fresh, un-nudged) scene by piece identity
        for pc in scene:
            if pc.raw is not None:
                pc.raw.pop("nudge", None)
                pc.raw["p"] = list(base[id(pc.raw)])
        scene = scene_fn(raws)
        byk = {_key(pc): pc for pc in scene}
        cs = []
        for (ka, kb, ax), c in known.items():
            a, b = byk.get(ka), byk.get(kb)
            if a is None or b is None:
                continue
            cs.append({**c, "a": a, "b": b})
        off, drop = plan(scene, cs, index)
        for pc in scene:
            if pc.raw is None:
                continue
            if id(pc.raw) in drop:
                pc.raw["_drop"] = True
                continue
            o = off.get(id(pc.raw))
            if o and any(o):
                for a in range(3):
                    pc.raw["p"][a] = round(pc.raw["p"][a] + o[a], 3)
                pc.raw["nudge"] = [round(v, 3) for v in o]
        for data in raws.values():
            _drop_marked(data)
        scene = scene_fn(raws)
        left = conflicts(scene, index)
        log(f"   round {r + 1}: {len(cs)} known conflicts: {len(off)} pieces nudged, {len(drop)} duplicates dropped; "
            f"{len(left)} left")
        new = len(known)
        remember(left, scene)
        if not left or len(known) == new:
            break
    return first, len(left), raws


def _drop_marked(data: dict) -> None:
    def clean(lst):
        return [pc for pc in lst if not (isinstance(pc, dict) and pc.get("_drop"))]
    if isinstance(data.get("pieces"), list):
        data["pieces"] = clean(data["pieces"])
    sh = data.get("shell")
    if isinstance(sh, dict) and isinstance(sh.get("pieces"), list):
        sh["pieces"] = clean(sh["pieces"])
    elif isinstance(sh, list):
        data["shell"] = clean(sh)
    for ch in data.get("chunks") or []:
        ch["pieces"] = clean(ch.get("pieces") or [])


def write_raws(raws: dict) -> list[str]:
    """Write edited layout files the way the composer does (indent 1, trailing newline); only files that changed."""
    out = []
    for f, data in raws.items():
        new = json.dumps(data, indent=1) + "\n"
        old = open(f).read() if os.path.exists(f) else None
        if new != old:
            with open(f, "w") as fh:
                fh.write(new)
            out.append(f)
    return out


def fix_island(island: str, index: dict | None = None, log=print) -> tuple[int, int]:
    """Settle an island's (or "Hub"'s) conflicts in its layout files, in place. Returns (before, after)."""
    index = index or kit.all_entries(include_examples=True)
    fn = hub_scene if island == "Hub" else (lambda raws: island_scene(island, raws))
    before, left, raws = fix_scene(fn, index, log=log)
    files = write_raws(raws)
    _conf_cache.pop(island, None)
    _isl_cache.pop(island, None)
    log(f"{island}: {before} conflicts before, {left} after; {len(files)} files written")
    return before, left


# ---------------------------------------------------------------- attribution and reports

def stage_of_point(island: str, stages: dict, p) -> str | None:
    """StageId whose 128-stud cell (around its origin) holds the island-local point."""
    best = None
    for sid, L in stages.items():
        org = L.get("origin") or [L["cell"][0] * CELL + CELL / 2, L.get("floorY", 0), L["cell"][1] * CELL + CELL / 2]
        if abs(p[0] - org[0]) <= CELL / 2 and abs(p[2] - org[2]) <= CELL / 2:
            best = sid
    return best


def by_stage(island: str, found: list[dict]) -> dict[str, list[dict]]:
    """Conflicts per StageId: every conflict involving a stage's piece goes to that stage (both stages when two
    meet); the rest (shell, massif, chunks, landmark) to the stage whose cell holds it, else the _01 stage."""
    _, stages = _island_load(island)
    first = sorted(stages)[0] if stages else None
    out: dict[str, list[dict]] = defaultdict(list)
    for c in found:
        owners = {c["a"].owner, c["b"].owner} & set(stages)
        if not owners:
            sid = stage_of_point(island, stages, c["centre"]) or first
            owners = {sid} if sid else set()
        for sid in owners:
            out[sid].append(c)
    return out


_isl_cache: dict = {}


def _island_load(island: str):
    if island not in _isl_cache:
        _isl_cache[island] = layoutfmt.load_island(island)
    return _isl_cache[island]


_conf_cache: dict = {}


def island_conflicts(island: str, index: dict | None = None) -> list[dict]:
    if island not in _conf_cache:
        _conf_cache[island] = conflicts(hub_scene() if island == "Hub" else island_scene(island), index)
    return _conf_cache[island]


def kind(c: dict) -> str:
    """Rough class of a conflict, for the report."""
    ks = sorted([c["a"].kid, c["b"].kid])
    owners = {c["a"].owner, c["b"].owner}
    if c["a"].kid == c["b"].kid and np.allclose(c["a"].p, c["b"].p) and c["a"].yaw == c["b"].yaw:
        return "duplicate"
    if "shell" in owners or "massif" in owners or any(o.startswith("chunk:") for o in owners):
        return "shell/stage" if len(owners) > 1 else "shell"
    if c["axis"] == "Y":
        return "flat top" if c["sign"] > 0 else "underside"
    return "side"


def describe(c: dict) -> str:
    return (f"{c['axis']}{'+' if c['sign'] > 0 else '-'} plane {c['plane']:g}, {c['area']:g} sq studs at {c['centre']}: "
            f"{c['a'].label()} vs {c['b'].label()}")


# ---------------------------------------------------------------- the far mesh against what stays drawn
# From afar FarLodSwap shows FarLod_<Island> and hides the stages, the massif cells and the Landmark; the rim (role
# "bluff"), the rest of the shell and LandmarkFar stay drawn. Two ways that goes wrong:
#   overlap  a far-mesh face coplanar with one of those (z-fighting from the hub);
#   gap      an outer edge of the far mesh with no rim under it, or a rim whose top is below the bottom of the far
#            mesh's skirt there: a band of sky between the far mesh and the island's side (13 Dec 2026, H32 and H48
#            rims with a 24-stud skirt).

FAR_GAP_STEP = 4  # studs between samples along the far mesh's outer edge


def far_scene(island: str, index: dict) -> list[Placed]:
    """The far mesh plus every piece drawn with it, island-local; [] when FarLod_<Island> is not built."""
    kid = f"FarLod_{island}"
    e = index.get(kid)
    if not e or not os.path.exists(os.path.join(kit.REPO, (e.get("files") or {}).get("glb") or "-")):
        return []
    out = [Placed(kid, [0, 0, 0], 0, "farlod", "farlod", 0)]
    for pc in island_scene(island):
        if pc.owner == "shell" or (pc.owner == "massif" and (pc.raw or {}).get("role") in RIM_ROLES):
            out.append(pc)
    a = _assembly(island)
    if a and (a.get("far") or {}).get("kit"):
        pl = a.get("placement") or {}
        out.append(Placed(a["far"]["kit"], pl.get("islandLocal") or [0, 0, 0], pl.get("yaw", 0), "landmarkFar", "far", 0))
    return out


RIM_ROLES = {"bluff"}


def _aabb(pc: Placed, index: dict):
    e = index.get(pc.kid) or {}
    parts = e.get("parts") or []
    if not parts:
        return None
    lo = np.min([np.array(q["centre"]) - np.array(q["size"]) / 2 for q in parts], axis=0)
    hi = np.max([np.array(q["centre"]) + np.array(q["size"]) / 2 for q in parts], axis=0)
    c = np.array([[lo[0], lo[2]], [hi[0], lo[2]], [lo[0], hi[2]], [hi[0], hi[2]]])
    R = _rot(pc.yaw)
    xz = c @ np.array([[R[0, 0], R[2, 0]], [R[0, 2], R[2, 2]]])
    return (np.array([xz[:, 0].min(), lo[1], xz[:, 1].min()]) + pc.p, np.array([xz[:, 0].max(), hi[1], xz[:, 1].max()]) + pc.p)


def far_issues(island: str, index: dict | None = None) -> list[dict]:
    """Overlaps and gaps between the far mesh and what is drawn with it: [{kind, centre, text}]."""
    index = index or kit.all_entries(include_examples=True)
    sc = far_scene(island, index)
    if not sc:
        return []
    out = []
    for c in conflicts(sc, index):
        if "farlod" in (c["a"].owner, c["b"].owner):
            out.append({"kind": "overlap", "centre": c["centre"], "text": describe(c)})
    # gap: sample the far mesh's outer edges (top quads, from the GLB) just outside, against the rim boxes
    e = index[f"FarLod_{island}"]
    g = glb.read(os.path.join(kit.REPO, e["files"]["glb"]))
    m = g["meshes"][0]
    tri = m["positions"][m["indices"].reshape(-1, 3)]
    up = m["normals"][m["indices"].reshape(-1, 3)[:, 0], 1] > 0.9
    tops = tri[up]
    side = tri[~up]
    sn = m["normals"][m["indices"].reshape(-1, 3)[~up, 0]]
    walls = []  # (axis 0 or 2, plane, along lo, along hi, bottom y)
    for t, n in zip(side, sn):
        ax = 0 if abs(n[0]) > 0.9 else 2
        o = 2 - ax
        walls.append((ax, float(t[:, ax].mean()), float(t[:, o].min()), float(t[:, o].max()), float(t[:, 1].min())))
    W = np.array(walls) if walls else np.zeros((0, 5))

    def skirt_bottom(ax, plane, along, top):
        sel = (W[:, 0] == ax) & (np.abs(W[:, 1] - plane) < 0.01) & (W[:, 2] <= along + 1e-6) & (along <= W[:, 3] + 1e-6)
        return float(W[sel, 4].min()) if sel.any() else top
    rects = {}
    for t in tops:
        k = (round(float(t[:, 0].min()), 3), round(float(t[:, 2].min()), 3), round(float(t[:, 0].max()), 3),
             round(float(t[:, 2].max()), 3), round(float(t[0, 1]), 3))
        rects[k] = True
    rim = [b for b in (_aabb(pc, index) for pc in sc if pc.owner == "massif") if b is not None]
    rlo = np.array([b[0] for b in rim]) if rim else np.zeros((0, 3))
    rhi = np.array([b[1] for b in rim]) if rim else np.zeros((0, 3))
    cover = [(x0, z0, x1, z1) for (x0, z0, x1, z1, _) in rects]

    def covered(x, z):
        return any(a - 1e-6 <= x <= c + 1e-6 and b - 1e-6 <= z <= d + 1e-6 for a, b, c, d in cover)
    for (x0, z0, x1, z1, y) in rects:
        for side in ("W", "E", "N", "S"):
            if side in "WE":
                xs = x0 if side == "W" else x1
                pts = [(xs, z) for z in np.arange(z0 + FAR_GAP_STEP / 2, z1, FAR_GAP_STEP)]
                d = (-1, 0) if side == "W" else (1, 0)
            else:
                zs = z0 if side == "N" else z1
                pts = [(x, zs) for x in np.arange(x0 + FAR_GAP_STEP / 2, x1, FAR_GAP_STEP)]
                d = (0, -1) if side == "N" else (0, 1)
            for (px, pz) in pts:
                if covered(px + d[0] * 0.5, pz + d[1] * 0.5):
                    continue  # another top quad continues there: not an outer edge
                qx, qz = px + d[0] * 1.0, pz + d[1] * 1.0
                inside = (rlo[:, 0] <= qx) & (qx <= rhi[:, 0]) & (rlo[:, 2] <= qz) & (qz <= rhi[:, 2])
                top = float(rhi[inside, 1].max()) if inside.any() else None
                bottom = skirt_bottom(0, px, pz, y) if side in "WE" else skirt_bottom(2, pz, px, y)
                if top is None or top < bottom - 0.01:
                    out.append({"kind": "gap", "centre": [round(qx, 2), round(y, 2), round(qz, 2)],
                                "text": f"far mesh edge at {[round(qx, 1), round(y, 2), round(qz, 1)]}: "
                                        + ("no rim under it" if top is None else
                                           f"rim top {top:g} below the skirt bottom {bottom:g}")})
    return out


_far_cache: dict = {}


def island_far_issues(island: str, index: dict | None = None) -> list[dict]:
    if island not in _far_cache:
        _far_cache[island] = far_issues(island, index)
    return _far_cache[island]


def piece_overlay_conflicts(kids=None) -> dict[str, int]:
    """Overlay parts against base parts inside one piece (the pairs `conflicts` skips because faces of one piece never
    count against each other): a translucent (Glass water) or Neon (glow) part whose face lies in the plane of a
    same-facing face of an opaque part of the same piece, overlapping by more than MIN_AREA. Roblox spawns each part of
    a piece at the same CFrame, so the part pairs look coincident in Studio, but only these faces can z-fight.
    {KitId: pairs}; empty when every overlay face is clear of its base (the case for the whole kit on 14 Dec 2026)."""
    out: dict[str, int] = {}
    mesh_dir = os.path.join(kit.REPO, "assets", "kit", "meshes")
    names = kids if kids is not None else sorted(f[:-4] for f in os.listdir(mesh_dir) if f.endswith(".glb"))
    for kid in names:
        path = os.path.join(mesh_dir, kid + ".glb")
        if not os.path.exists(path):
            continue
        ms = glb.read(path)["meshes"]
        if len(ms) < 2:
            continue
        R = [_mesh_rects(m) for m in ms]
        over = [bool(m["neon"] or m["colour"][3] < 1) for m in ms]
        n = 0
        for i in (i for i, o in enumerate(over) if o):
            for j in (j for j, o in enumerate(over) if not o):
                for a, s1, p1, u0, v0, u1, v1 in R[i]:
                    for b, s2, p2, x0, y0, x1, y1 in R[j]:
                        if a == b and s1 == s2 and abs(p1 - p2) < TOL and min(u1, x1) - max(u0, x0) > MIN_AREA \
                                and min(v1, y1) - max(v0, y0) > MIN_AREA:
                            n += 1
        if n:
            out[kid] = n
    return out


def _mesh_rects(m: dict) -> list[tuple]:
    tri = m["positions"][m["indices"].reshape(-1, 3)]
    n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    ln = np.linalg.norm(n, axis=1)
    ok = ln > 1e-9
    tri, n = tri[ok], n[ok] / ln[ok, None]
    ax = np.abs(n).argmax(1)
    out = []
    for a in range(3):
        sel = ax == a
        if not sel.any():
            continue
        t = tri[sel]
        sg = np.sign(n[sel, a])
        o = [i for i in range(3) if i != a]
        pl = np.round(t[:, :, a].mean(1), 4)
        for row in zip(sg, pl, t[:, :, o[0]].min(1), t[:, :, o[1]].min(1), t[:, :, o[0]].max(1), t[:, :, o[1]].max(1)):
            out.append((a,) + tuple(float(v) for v in row))
    return out


def main():
    import argparse
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("islands", nargs="*", help="islands (and Hub); default every island and the hub")
    ap.add_argument("--overlays", action="store_true", help="audit water/glow overlay parts against the base parts of the same piece")
    ap.add_argument("--list", type=int, default=0, help="print the first N conflicts in full")
    ap.add_argument("--json", default=None, help="write every conflict to this file")
    ap.add_argument("--fix", action="store_true", help="settle the conflicts in the layout files (see fix_scene)")
    a = ap.parse_args()
    if a.overlays:
        bad = piece_overlay_conflicts()
        print(f"overlay/base coplanar same-facing pairs inside pieces: {sum(bad.values())} in {len(bad)} kit pieces")
        for k, v in sorted(bad.items(), key=lambda kv: -kv[1])[:20]:
            print(f"  {k}: {v}")
        return
    names = a.islands or (layoutfmt.islands() + ["Hub"])
    index = kit.all_entries(include_examples=True)
    if a.fix:
        for isl in names:
            fix_island(isl, index)
    total, dump = 0, {}
    for isl in names:
        found = island_conflicts(isl, index)
        total += len(found)
        kinds = defaultdict(int)
        for c in found:
            kinds[kind(c)] += 1
        ks = ", ".join(f"{k} {v}" for k, v in sorted(kinds.items()))
        print(f"{isl:8} {len(found):5} conflicts  ({ks or 'none'})")
        if isl != "Hub":
            far = island_far_issues(isl, index)
            nk = defaultdict(int)
            for f in far:
                nk[f["kind"]] += 1
            print(f"         far mesh: {nk['overlap']} overlaps, {nk['gap']} gaps"
                  + ("" if far_scene(isl, index) else " (FarLod not built: build.py farlod)"))
            for f in far[:a.list]:
                print("    " + f["text"])
        if isl != "Hub" and found:
            per = by_stage(isl, found)
            print("         " + ", ".join(f"{s.split('_')[-1]}:{len(v)}" for s, v in sorted(per.items())))
        for c in found[:a.list]:
            print("    " + describe(c))
        dump[isl] = [{**{k: v for k, v in c.items() if k not in ("a", "b")}, "a": c["a"].label(), "b": c["b"].label(),
                      "kind": kind(c)} for c in found]
    print(f"TOTAL {total}")
    if a.json:
        json.dump(dump, open(a.json, "w"), indent=1)


if __name__ == "__main__":
    main()
