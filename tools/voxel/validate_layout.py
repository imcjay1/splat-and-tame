#!/usr/bin/env python3
"""Validate a stage layout JSON (world_spec 2.2, 2.7, 3.1, 3.4, 7.3). Exit code 1 on any failure.

  python3 tools/voxel/validate_layout.py assets/world/layouts/Meadow/Meadow_07.json [more.json ...]
  python3 tools/voxel/validate_layout.py --fix-corners <layout.json ...>   # rewrites path-corner yaws in place

Checks: X/Z snap 1 stud (0.5 for F-tier pieces) and Y snap 0.5; yaw in {0, 90, 180, 270} and no pitch or roll;
at least 60% of the pad walkable within 1 stud of floorY; an 8-stud path corridor from the entry gate to the exit
gate with no solid piece in it, every T_Path_Corner turned so both arms join (the mesh opens north and east at
yaw 0), and a length at most 1.6 x the straight distance; a set-piece of 24 studs or more
inside the entry gate's 60-degree view cone with a clear sightline from 5 studs up; a vista opening of 32 studs or
more on the rim with nothing taller than 3 studs; 12 studs clear of solid props round the gates and waypoint; open
floor (at most 20% of the walkable pad more than 12 studs from a prop 2 studs or taller); per-stage budgets
(triangles 40k, visual MeshParts 350, unique meshes 50, collision parts 120, Neon 20, transparent 30).
Pieces that are not built yet are measured from their "est" size and an estimated triangle count.
"""
from __future__ import annotations

import json
import math
import os
import sys

import numpy as np


# Builds must not depend on Python's per-process string hashing (a def that used hash(str) once produced different
# textures on every run), so every kit tool re-executes itself with a fixed hash seed.
if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from voxkit import kit, layoutfmt  # noqa: E402
from voxkit import palette as palmod  # noqa: E402

LIMITS = {"tris": 40000, "meshParts": 350, "uniqueMeshes": 50, "collision": 120, "neon": 20, "transparent": 30}
PAD = 112
CELL = 128
NONPROP = {"ground", "border", "path", "gate", "func"}


def est_tris(kid: str, cls: str | None) -> int:
    best = max((k for k in kit.CONFIG["kitBudgets"] if kid.startswith(k)), key=len, default=None)
    if best:
        return int(kit.CONFIG["kitBudgets"][best] * 0.8)
    return {"XL": 3000, "L": 1500, "M": 500, "S": 150}.get(cls, 500)


def rot(yaw):
    a = math.radians(yaw)
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


class Piece:
    def __init__(self, pc: dict, meta: dict | None):
        self.pc, self.meta = pc, meta
        self.kid, self.cls = pc["kit"], pc.get("class")
        self.p = np.array(pc["p"], float)
        self.yaw = pc.get("yaw", 0)
        if meta:
            self.size = np.array(meta["footprintStuds"], float)[[0, 1, 2]]
            self.height = float(meta["meshSizeStuds"][1])
            self.tier = meta.get("tier") or kit.TIER_OF.get(meta["voxelSize"], "S")
            self.tris = meta["tris"]
            self.parts = meta["parts"]
            self.col = meta.get("collision") or []
            self.ground_y = meta.get("groundY")
        else:
            w, h, d = pc.get("est", [4, 4, 4])
            self.size = np.array([w, h, d], float)
            self.height = float(h)
            self.tier = "F" if self.kid.startswith(("N_GrassTuft", "N_Flowers", "C_Sprinkles", "O_PaintChest")) else "S"
            self.tris = est_tris(self.kid, self.cls)
            self.parts = [{"name": self.kid, "material": "SmoothPlastic", "transparency": 0}]
            self.col = [{"c": [0, h / 2, 0], "s": [w, h, d]}] if pc.get("solid") else []
            self.ground_y = h if self.cls == "ground" else None
        # blocks the player: its own boxes, or a collider in the layout's collision list (colliderInLayout)
        self.solid = bool(pc.get("solid")) or bool(pc.get("colliderInLayout"))
        self.takes_boxes = bool(pc.get("boxes", pc.get("solid")))  # takes its manifest boxes in BuildStages

    def boxes(self):
        """World-space AABBs (min, max) of the collision boxes (or the footprint box if none)."""
        R = rot(self.yaw)
        src = self.col or [{"c": [0, self.height / 2, 0], "s": list(self.size)}]
        out = []
        for b in src:
            c = R @ np.array(b["c"], float) + self.p
            s = np.abs(R) @ np.array(b["s"], float)
            out.append((c - s / 2, c + s / 2))
        return out

    def footprint_xz(self):
        R = rot(self.yaw)
        s = np.abs(R) @ self.size
        return self.p[[0, 2]] - s[[0, 2]] / 2, self.p[[0, 2]] + s[[0, 2]] / 2


CORNER_YAW = {frozenset({(0, -1), (1, 0)}): 0, frozenset({(-1, 0), (0, -1)}): 90,
               frozenset({(0, 1), (-1, 0)}): 180, frozenset({(1, 0), (0, 1)}): 270}  # same as layoutgen


def corner_problems(L: dict) -> list[tuple[int, int | None]]:
    """(piece index, the yaw that would join it) for every T_Path_Corner whose two arms (the mesh's north and east
    at yaw 0) do not both meet a path piece, a gate or the cell edge. The suggested yaw is None when no two
    neighbours are found."""
    pieces = L["pieces"]
    paths = [np.array([p["p"][0], p["p"][2]]) for p in pieces if p["kit"].startswith("T_Path")]
    f = L.get("functional") or {}
    gates = [np.array([g["p"][0], g["p"][2]]) for g in (f.get("gateIn"), f.get("gateOut")) if g]

    def joins(c, d):
        tgt = c + 16 * np.array(d, float)
        return (any(np.linalg.norm(q - tgt) < 6 for q in paths) or any(np.linalg.norm(g - (c + 8 * np.array(d))) < 12
                                                                         for g in gates) or np.abs(tgt).max() > 60)
    out = []
    for i, p in enumerate(pieces):
        if not (p["kit"].startswith("T_Path") and "Corner" in p["kit"]):
            continue
        c = np.array([p["p"][0], p["p"][2]], float)
        R = rot(p.get("yaw", 0))
        arms = [tuple(np.round((R @ np.array([d[0], 0, d[1]], float))[[0, 2]]).astype(int)) for d in ((0, -1), (1, 0))]
        if all(joins(c, a) for a in arms):
            continue
        dirs = [d for d in ((0, -1), (1, 0), (0, 1), (-1, 0)) if joins(c, d)]
        fix = next((CORNER_YAW[frozenset({a, b})] for a in dirs for b in dirs if frozenset({a, b}) in CORNER_YAW), None)
        out.append((i, fix))
    return out


def merged_collision(pcs) -> tuple[int, int]:
    """(collision Parts after BuildStages merges face-sharing boxes, boxes before). Same rule as BuildStages: a piece
    placed solid gets its boxes when the kit marks it solid or walkable; boxes that share a face exactly and agree on
    walkable merge along X, then along Z."""
    boxes = []
    for p in pcs:
        if not p.takes_boxes:
            continue
        walk = bool(p.meta and "walkable" in p.meta.get("tags", []))
        if p.meta and not (p.meta.get("solid") or walk):
            continue
        for lo, hi in (p.boxes() if p.col else []):
            boxes.append((walk, tuple(np.round(lo, 2)), tuple(np.round(hi, 2))))
    before = len(boxes)
    for axis in (0, 2):
        others = [i for i in range(3) if i != axis]
        groups = {}
        for w, lo, hi in boxes:
            groups.setdefault((w,) + tuple(lo[i] for i in others) + tuple(hi[i] for i in others), []).append([w, lo, hi])
        out = []
        for g in groups.values():
            g.sort(key=lambda b: b[1][axis])
            cur = None
            for b in g:
                if cur and abs(cur[2][axis] - b[1][axis]) < 0.01:
                    hi = list(cur[2])
                    hi[axis] = b[2][axis]
                    cur[2] = tuple(hi)
                else:
                    if cur:
                        out.append(tuple(cur))
                    cur = list(b)
            if cur:
                out.append(tuple(cur))
        boxes = out
    return len(boxes), before


def seg_hits_box(a, b, lo, hi) -> bool:
    d = b - a
    t0, t1 = 0.0, 1.0
    for i in range(3):
        if abs(d[i]) < 1e-9:
            if a[i] < lo[i] or a[i] > hi[i]:
                return False
        else:
            u0, u1 = (lo[i] - a[i]) / d[i], (hi[i] - a[i]) / d[i]
            if u0 > u1:
                u0, u1 = u1, u0
            t0, t1 = max(t0, u0), min(t1, u1)
            if t0 > t1:
                return False
    return True


def validate(path: str) -> list[tuple[str, bool, str]]:
    L = layoutfmt.load(path)  # slabs to top level, landmark-assembly pieces set aside (README "Layout format")
    index = kit.all_entries(include_examples=True)
    # landmark-assembly pieces still count for placement and sightline checks, never for the stage budgets
    pcs = [Piece(pc, index.get(pc["kit"])) for pc in L["pieces"] + L["landmarkPieces"]]
    budget_pcs = pcs[:len(L["pieces"])]
    res = []

    def check(name, ok, msg=""):
        res.append((name, bool(ok), msg))

    # snapping and rotation
    bad = []
    for p in pcs:
        step = 0.5 if p.tier == "F" else 1.0
        if any(abs(v / step - round(v / step)) > 1e-6 for v in (p.p[0], p.p[2])) or abs(p.p[1] / 0.5 - round(p.p[1] / 0.5)) > 1e-6:
            bad.append(f"{p.kid}@{p.pc['p']}")
    check("snap", not bad, f"{len(bad)} off-grid: " + ", ".join(bad[:4]) if bad else "all on grid")
    badyaw = [p.kid for p in pcs if p.yaw not in (0, 90, 180, 270) or any(k in p.pc for k in ("pitch", "roll", "rot"))]
    check("yaw", not badyaw, f"bad rotation: {badyaw[:4]}" if badyaw else "0/90/180/270 only")

    # palettes: each piece's own palette (else the stage's) must exist, and its entry must have that texture baked
    known = set(palmod.available())
    unknown, unbaked = set(), set()
    for pc in L["pieces"]:
        pal = str(pc.get("palette") or L.get("palette") or "").lower()
        e = index.get(pc["kit"])
        if pal and pal not in known:
            unknown.add(f"{pc['kit']}:{pal}")
        elif pal and e and e.get("group") != "farlod" and pal not in (e.get("palettes") or []):
            unbaked.add(f"{pc['kit']}:{pal}")
    own = sum(1 for pc in L["pieces"] if pc.get("palette"))
    msg = (f"unknown {sorted(unknown)[:4]}" if unknown else "") + (
        f" not baked ({len(unbaked)}; build.py bakes layout palettes): {sorted(unbaked)[:4]}" if unbaked else "")
    check("palettes", not unknown and not unbaked,
          msg.strip() or f"all baked ({own} pieces carry their own palette)")

    # walkable floor
    tops = []
    for p in pcs:
        if p.cls == "ground":
            gy = p.ground_y if p.ground_y is not None else p.height
            lo, hi = p.footprint_xz()
            tops.append((lo, hi, p.p[1] + gy))
    xs = np.arange(-PAD / 2 + 1, PAD / 2, 2.0)
    pts = np.array([(x, z) for x in xs for z in xs])
    top = np.full(len(pts), -1e9)
    for lo, hi, t in tops:
        inside = np.all((pts >= lo - 1e-6) & (pts <= hi + 1e-6), axis=1)
        top[inside] = np.maximum(top[inside], t)
    walk = np.abs(top) <= 1.0
    check("walkable", walk.mean() >= 0.6, f"{100 * walk.mean():.0f}% of pad within 1 stud of floorY (need 60%)")

    f = L.get("functional") or {}
    gin = np.array(f["gateIn"]["p"], float) if f.get("gateIn") else None
    gout = np.array(f["gateOut"]["p"], float) if f.get("gateOut") else None

    # path corridor
    paths = [p for p in pcs if p.cls == "path"]
    strips = []
    for p in paths:
        corner = "Corner" in p.kid
        R = rot(p.yaw)
        # straight: along Z; corner: the mesh's north (-Z) and east (+X) arms at yaw 0
        local = [((-4, -8), (4, 8))] if not corner else [((-4, -8), (4, 4)), ((-4, -4), (8, 4))]
        for (x0, z0), (x1, z1) in local:
            cs = np.array([[x0, 0, z0], [x1, 0, z1]]) @ R.T + p.p
            strips.append((np.minimum(cs[0], cs[1])[[0, 2]], np.maximum(cs[0], cs[1])[[0, 2]]))
    blockers = []
    for p in pcs:
        if not p.solid or p.cls in NONPROP:
            continue
        for lo, hi in p.boxes():
            if hi[1] <= p.p[1] + 0.6:
                continue
            for slo, shi in strips:
                if np.all(lo[[0, 2]] < shi - 0.01) and np.all(hi[[0, 2]] > slo + 0.01):
                    blockers.append(p.kid)
                    break
    bad_corners = corner_problems(L)
    check("path-corners", not bad_corners, f"{len(bad_corners)} T_Path_Corner arms do not join the path "
          "(the mesh opens north and east at yaw 0; validate_layout.py --fix-corners)" if bad_corners
          else "every corner joins its path")
    check("path-clear", strips and not blockers, f"{len(paths)} path pieces; blocked by {sorted(set(blockers))[:5]}"
          if blockers else f"{len(paths)} path pieces, corridor clear" if strips else "no path pieces")
    if gin is not None and gout is not None and paths:
        length = (len(paths) - 1) * 16 + 24  # node to node, plus 12 studs from each end node to its gate
        straight = np.linalg.norm((gin - gout)[[0, 2]])
        check("path-length", length <= 1.6 * straight + 1e-6, f"{length:.0f} studs vs straight {straight:.0f} (max 1.6x)")

    # set-piece and sightline
    sps = [p for p in pcs if p.pc.get("role") == "setPiece"]
    if not sps or gin is None:
        check("set-piece", False, "no piece with role setPiece (or no gateIn)")
    else:
        sp = sps[0]
        inward = -gin[[0, 2]] / (np.linalg.norm(gin[[0, 2]]) or 1)
        v = sp.p[[0, 2]] - gin[[0, 2]]
        ang = math.degrees(math.acos(np.clip(v @ inward / (np.linalg.norm(v) or 1), -1, 1)))
        eye = gin + np.array([0, 5, 0])
        visible = False
        for frac in (0.5, 0.8, 1.0):
            tgt = sp.p + np.array([0, sp.height * frac - 0.5, 0])
            hit = any(seg_hits_box(eye, tgt, lo, hi) for q in pcs if q is not sp and q.solid and q.cls not in ("ground", "path")
                      and q.pc.get("role") != "gateIn" for lo, hi in q.boxes())
            if not hit:
                visible = True
                break
        check("set-piece", sp.height >= 24 and ang <= 30 and visible,
              f"{sp.kid}: {sp.height:.0f} studs tall (24+), {ang:.0f} deg off the gate axis (30 max), "
              f"{'visible' if visible else 'blocked'} from the gate at 5 studs")

    # vista
    vz = f.get("vista")
    if vz:
        c, s = np.array(vz["c"], float)[[0, 2]], np.array(vz["size"], float)[[0, 2]]
        tall = [p.kid for p in pcs if p.cls not in NONPROP and p.height > vz.get("maxHeight", 3)
                and np.all(p.footprint_xz()[0] < c + s / 2) and np.all(p.footprint_xz()[1] > c - s / 2)]
        check("vista", max(s) >= 32 and not tall, f"{max(s):.0f}-stud opening on {vz.get('edge')}; "
              + (f"blocked by {tall[:4]}" if tall else "nothing over 3 studs"))
    else:
        check("vista", False, "no functional.vista zone")

    # clearances
    clear_pts = [("gateIn", gin), ("gateOut", gout), ("waypoint", np.array(f["waypoint"], float) if f.get("waypoint") else None)]
    near = []
    for name, cp in clear_pts:
        if cp is None:
            continue
        for p in pcs:
            if p.solid and p.cls not in NONPROP and np.linalg.norm((p.p - cp)[[0, 2]]) < 12 + max(p.size[0], p.size[2]) / 2 - 1:
                near.append(f"{p.kid} near {name}")
    check("clearance", not near, "; ".join(near[:4]) if near else "12 studs clear round gates and waypoint")

    # open floor
    props = [p for p in pcs if p.cls not in NONPROP and p.height >= 2]
    if props:
        pp = np.array([p.p[[0, 2]] for p in props])
        rad = np.array([max(p.size[0], p.size[2]) / 2 for p in props])
        wp = pts[walk]
        d = np.min(np.linalg.norm(wp[:, None, :] - pp[None, :, :], axis=2) - rad[None, :], axis=1)
        frac = float((d > 12).mean()) if len(wp) else 0
        check("open-floor", frac <= 0.2, f"{100 * frac:.0f}% of walkable pad more than 12 studs from a 2-stud prop (max 20%)")
    else:
        check("open-floor", False, "no props")

    # budgets
    tris = sum(p.tris for p in budget_pcs)
    parts = sum(len(p.parts) for p in budget_pcs)
    uniq = len({(p.kid, q["name"]) for p in budget_pcs for q in p.parts})
    col, col_raw = merged_collision(budget_pcs)
    slabs = len(L["collision"]) + len((L.get("functional") or {}).get("fallBarriers") or [])
    col += slabs
    neon = sum(1 for p in budget_pcs for q in p.parts if q.get("material") == "Neon")
    trans = sum(1 for p in budget_pcs for q in p.parts if q.get("transparency", 0) > 0)
    for k, v in (("tris", tris), ("meshParts", parts), ("uniqueMeshes", uniq), ("collision", col), ("neon", neon),
                 ("transparent", trans)):
        check(f"budget-{k}", v <= LIMITS[k], f"{v} / {LIMITS[k]}"
              + (f" ({slabs} layout colliders + {col - slabs} piece boxes merged from {col_raw}, as BuildStages builds them)"
                 if k == "collision" else ""))
    if L["landmarkPieces"]:
        res.append(("note", True, f"{len(L['landmarkPieces'])} landmark-assembly pieces left to the island Landmark "
                    f"(not in the stage budgets): {', '.join(sorted({p['kit'] for p in L['landmarkPieces']}))}"))
    est = sorted({p.kid for p in pcs if not p.meta})
    if est:
        res.append(("note", True, f"{len(est)} kit ids not built yet, measured from est sizes: {', '.join(est[:8])}"
                    + (" ..." if len(est) > 8 else "")))
    return res


def fix_corners(path: str, out: str) -> int:
    """Rewrite the yaw of every path corner whose arms do not join (layout owners run this on their own files)."""
    raw = json.load(open(path))
    norm = layoutfmt.normalise(raw, path)
    probs = corner_problems(norm)
    # normalised pieces keep the raw order minus landmark pieces; match by kit and position
    n = 0
    for i, fix in probs:
        pc = norm["pieces"][i]
        for q in raw["pieces"]:
            if q["kit"] == pc["kit"] and q["p"] == pc["p"] and fix is not None and q.get("yaw", 0) != fix:
                q["yaw"] = fix
                n += 1
                break
    with open(out, "w") as f:
        json.dump(raw, f, indent=2)
        f.write("\n")
    return n


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    if sys.argv[1] == "--fix-corners":
        for path in sys.argv[2:]:
            print(f"{path}: {fix_corners(path, path)} corner yaws fixed")
        return
    bad = 0
    for path in sys.argv[1:]:
        res = validate(path)
        fails = [r for r in res if not r[1]]
        bad += bool(fails)
        print(f"{'FAIL' if fails else 'PASS'} {os.path.basename(path)}")
        for name, ok, msg in res:
            print(f"   {'ok ' if ok else 'XX '} {name:20} {msg}")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
