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
import re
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
from voxkit import reach, stagecfg  # noqa: E402
import zfight  # noqa: E402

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


def merged_collision(pcs, layout_boxes=()) -> tuple[int, int]:
    """(collision Parts after BuildStages merges face-sharing boxes, boxes before). Same rule as BuildStages: a piece
    placed solid gets its boxes when the kit marks it solid or walkable (walkable includes "stairs"); the layout's
    axis-aligned box colliders join them (13 Dec 2026, layout_boxes: (walkable, lo, hi)); boxes that share a face
    exactly and agree on walkable merge along X, then along Z."""
    boxes = [(w, tuple(np.round(lo, 2)), tuple(np.round(hi, 2))) for w, lo, hi in layout_boxes]
    for p in pcs:
        if not p.takes_boxes:
            continue
        tags = p.meta.get("tags", []) if p.meta else []
        walk = "walkable" in tags or "stairs" in tags  # KitLoader.isWalkable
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


def collision_count(L: dict, budget_pcs=None, index=None) -> tuple[int, int, int]:
    """(colliders BuildStages makes for a normalised stage layout, axis boxes before the merge, wedges, cylinders and
    fall barriers): the budget-collision count. compose/seal.py asks it before adding bank colliders."""
    if budget_pcs is None:
        index = index or kit.all_entries(include_examples=True)
        budget_pcs = [Piece(pc, index.get(pc["kit"])) for pc in L["pieces"]]
    lay_boxes, other = [], 0
    for c in L["collision"]:
        if c.get("shape", "box") == "box" and int(round(c.get("yaw") or 0)) % 90 == 0:
            sz = np.array(c["s"], float)
            if int(round(c.get("yaw") or 0)) % 180:
                sz = sz[[2, 1, 0]]
            lay_boxes.append((c.get("group", "WorldGround") == "WorldGround", np.array(c["c"]) - sz / 2, np.array(c["c"]) + sz / 2))
        else:
            other += 1
    col, col_raw = merged_collision(budget_pcs, lay_boxes)
    slabs = other + len((L.get("functional") or {}).get("fallBarriers") or [])
    return col + slabs, col_raw, slabs


_manifest_cache: dict = {}


def kit_ids_check(kids, check) -> None:
    """kit-uploaded (pass 7, holes7b): every KitId a layout places has a current upload in assets/kit/manifest.json:
    not stale (its built mesh still matches the recorded upload) and with a meshId. A rebuilt piece nobody uploaded
    spawns as a grey placeholder box in Studio (172 T_Rock and St_ rim pieces on main 2116a0ff)."""
    if "m" not in _manifest_cache:
        mp = os.path.join(kit.REPO, "assets", "kit", "manifest.json")
        _manifest_cache["m"] = (json.load(open(mp)).get("assets") or {}) if os.path.exists(mp) else {}
    man = _manifest_cache["m"]
    bad = sorted(k for k in set(kids) if k in man and (man[k].get("stale") or not man[k].get("meshId")))
    check("kit-uploaded", not bad, (f"{len(bad)} placed pieces stale or without a meshId (upload them: tools/voxel/"
                                    f"README Upload): " + ", ".join(bad[:6]) + (" ..." if len(bad) > 6 else ""))
          if bad else f"{len(set(kids))} placed kits uploaded and current")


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
    # a piece's `nudge` (zfight.py: the anti-z-fight offset, already in p, at most 0.1 per axis) is taken out first
    bad = []
    nudged = 0
    for p in pcs:
        step = 0.5 if p.tier == "F" else 1.0
        nd = p.pc.get("nudge") or [0.0, 0.0, 0.0]
        nudged += any(nd)
        q = [p.p[i] - nd[i] for i in range(3)]
        if any(abs(v) > zfight.MAX_NUDGE + 1e-9 for v in nd) or \
                any(abs(v / step - round(v / step)) > 1e-6 for v in (q[0], q[2])) or abs(q[1] / 0.5 - round(q[1] / 0.5)) > 1e-6:
            bad.append(f"{p.kid}@{p.pc['p']}" + (f" nudge {nd}" if any(nd) else ""))
    check("snap", not bad, f"{len(bad)} off-grid: " + ", ".join(bad[:4]) if bad else
          f"all on grid ({nudged} nudged clear of z-fighting)" if nudged else "all on grid")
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
    col, col_raw, slabs = collision_count(L, budget_pcs)
    neon = sum(1 for p in budget_pcs for q in p.parts if q.get("material") == "Neon")
    trans = sum(1 for p in budget_pcs for q in p.parts if q.get("transparency", 0) > 0)
    for k, v in (("tris", tris), ("meshParts", parts), ("uniqueMeshes", uniq), ("collision", col), ("neon", neon),
                 ("transparent", trans)):
        check(f"budget-{k}", v <= LIMITS[k], f"{v} / {LIMITS[k]}"
              + (f" ({slabs} wedges, cylinders and fall barriers + {col - slabs} boxes merged from {col_raw} slabs and "
                 f"piece boxes, as BuildStages builds them)"
                 if k == "collision" else ""))
    world_checks(L, path, index, check)
    if L["landmarkPieces"]:
        res.append(("note", True, f"{len(L['landmarkPieces'])} landmark-assembly pieces left to the island Landmark "
                    f"(not in the stage budgets): {', '.join(sorted({p['kit'] for p in L['landmarkPieces']}))}"))
    kids = [p.kid for p in pcs]
    if str(L.get("stageId", "")).endswith("_01"):   # the island file's pieces (rim, underside, seals) once per island
        try:
            isl, _st = island_ctx(os.path.dirname(os.path.abspath(path)))
            kids += [pc["kit"] for k in ("shell", "massif") for pc in isl.get(k) or []]
            kids += [pc["kit"] for ch in isl.get("chunks") or [] for pc in ch.get("pieces") or []]
        except Exception:
            pass
    kit_ids_check(kids, check)
    est = sorted({p.kid for p in pcs if not p.meta})
    if est:
        res.append(("note", True, f"{len(est)} kit ids not built yet, measured from est sizes: {', '.join(est[:8])}"
                    + (" ..." if len(est) > 8 else "")))
    return res


# ---------------------------------------------------------------- world checks (QA fix pass, 12 Dec 2026)
# entry-clear  no fall barrier or prop collider in a 6-stud corridor through a gate, the Puff Bridge landing, a glider
#              landing or (hub) a portal or bridge end
# gate-steps   the walk through the incoming gate from the previous stage needs no rise over 2 studs (stairs or a
#              ramp wherever the floors differ by more), checked on both stages' colliders in island space
# bridge-walk  (Meadow_01 and the hub) the Puff Bridge walks from the plaza onto Meadow_01 with rises of 2 or less
# bridge-deck  (bridges4, 13 Dec 2026) every bridge (hub functional.puffBridge, stage functional.bridges) has a walk
#              surface with no step over BRIDGE_STEP (0.2 studs) on any lane across its mouth, from 2 studs before
#              one end to 2 studs past the other (so a lip at either end fails too), with head room on every lane, and
#              is at least BRIDGE_MIN wide (hub crossing 16, stage bridges 10) between its rails
# reach        chest, egg altar and every stand reachable from the waypoint by walking (rises up to 6 studs, a jump)
#              or by the stage's bounce pads: a reachable HumanoidRootPart within prompt range (chest and altar 9,
#              stand: its approach, 3 studs in front of the board at the stand's floor; the prompts take 10). The
#              walker is 2 x 2 studs from knee height up, so a slot it cannot fit through is shut
# alpha-spot   every stage with an Alpha in Config.Stages has a functional.alphaSpot standing on the stage floor
# egg-id       the egg altar's eggId equals Config.Stages eggId (and a stage with an eggId has an altar)
# stand-spacing stands at least 16 studs apart (the server buys from the nearest stand within its radius)
# island-portal (pass 11 island11) every island but the last has an island portal on its summit (stage 20) to the next
#              island's stage 1, and every island but the first a way back on its stage 1 to the previous summit; the
#              portal stands on floor a walker reaches from the waypoint, with its arch (PORTAL_HALF either side, 20
#              studs up) clear of solid props, at least 12 studs from the waypoint (arrivals land there)

STAND_GAP = 16.0
ISLAND_ORDER = ["Meadow", "Candy", "Crystal", "Storm"]  # Config.Islands travel order (Home is 0)
PORTAL_HALF = 6.0
CORRIDOR_HALF = 3.0
PROMPT_REACH = {"chest": 9.0, "eggAltar": 9.0, "stand": 8.0}
PROMPT_UP = {"chest": 2.0, "eggAltar": 3.0}
_island_cache: dict = {}


def island_ctx(island_dir: str):
    if island_dir not in _island_cache:
        _island_cache[island_dir] = layoutfmt.load_island(os.path.basename(island_dir))
    return _island_cache[island_dir]


def axis_of(yaw) -> tuple[int, int]:
    v = rot(yaw or 0) @ np.array([0, 0, 1.0])
    return int(round(v[0])), int(round(v[2]))


def stage_entries(L: dict) -> list[tuple[str, np.ndarray, tuple | None, bool]]:
    """(name, p, axis or None, check the outer side): the functional entries of a stage."""
    f = L.get("functional") or {}
    idx = int(str(L.get("stageId", "x_0")).split("_")[-1] or 0)
    out = []
    for key in ("gateIn", "gateOut"):
        g = f.get(key)
        if g:
            # an island's first gate faces the open rim unless the Puff Bridge lands there
            outer = not (key == "gateIn" and idx == 1 and not f.get("bridgeLanding"))
            out.append((key, np.array(g["p"], float), axis_of(g.get("yaw")), outer))
    bl = f.get("bridgeLanding")
    if bl:
        p = np.array(bl["p"], float)
        out.append(("bridgeLanding", p, (0, 1) if abs(p[2]) >= abs(p[0]) else (1, 0), True))
    gl = f.get("gliderLanding")
    gl_pcs = [pc for pc in L["pieces"] if pc.get("role") == "gliderLanding"]
    if gl or gl_pcs:
        out.append(("gliderLanding", np.array((gl or gl_pcs[0])["p"], float), None, True))
    return out


def entry_clear(cols, entries, skip=()) -> list[str]:
    bad = []
    for name, p, axis, outer in entries:
        if axis is None:  # a landing from the air: nothing in a 6 x 6 column up to 40 studs
            hits = reach.corridor_hits(cols, p, None, CORRIDOR_HALF, y1=40, skip=skip)
        else:
            # along the axis both ways; an outer-rim gate only up to the cell edge (its barrier is wanted)
            sgn = 1 if (p[0] * axis[0] + p[2] * axis[1]) >= 0 else -1
            fwd, back = (8.0, 8.0) if outer else ((63.5 - abs(p[0] * axis[0] + p[2] * axis[1])), 8.0)
            ax = (axis[0] * sgn, axis[1] * sgn)
            hits = reach.corridor_hits(cols, p, ax, CORRIDOR_HALF, back=back, front=fwd, skip=skip)
        for h in hits:
            bad.append(f"{h.note or h.group} across {name}@{[float(v) for v in p]}")
    return bad


def surface_start(F, x, z, y):
    return F.surface_near(x, z, y + 1, up=3, down=3, r=2) or F.surface_near(x, z, y, up=8, down=12, r=4)


def pad_launches(f: dict, pieces: list, index: dict) -> list:
    pads = [dict(b) for b in f.get("bouncePads") or []]
    for pc in pieces:  # role pieces without an entry launch straight up (BuildStages)
        if pc.get("role") == "bouncePad" and not any(
                np.hypot(pc["p"][0] - b["p"][0], pc["p"][2] - b["p"][2]) < 1.5 for b in pads):
            pads.append({"p": pc["p"], "kit": pc["kit"], "launch": [0, 70, 0]})
    out = []
    for b in pads:
        e = index.get(b.get("kit") or "O_BouncePad_A") or {}
        top = b["p"][1] + float(e.get("groundY") or 1.0)
        out.append(([b["p"][0], top, b["p"][2]], b.get("launch") or [0, 70, 0]))
    return out


def stand_box(st: dict, index: dict):
    e = index.get(st.get("kit") or "O_UpgradeStand_1") or {}
    w, h, d = (e.get("footprintStuds") or [8, 12, 6])
    R = np.abs(rot(st.get("yaw", 0)))
    s = R @ np.array([w, h, d], float)
    p = np.array(st["p"], float)
    return p - np.array([s[0] / 2, 0, s[2] / 2]), p + np.array([s[0] / 2, s[1], s[2] / 2])


def plate_side(st: dict, index: dict):
    """(stand p, unit xz vector the stand's board faces, half its depth): O_UpgradeStand boards face local +Z
    (socket plateBack), sign boards local -Z (plateFront)."""
    e = index.get(st.get("kit") or "O_UpgradeStand_1") or {}
    sock = e.get("sockets") or {}
    local = np.array([0, 0, -1.0]) if "plateFront" in sock and "plateBack" not in sock else np.array([0, 0, 1.0])
    v = rot(st.get("yaw", 0)) @ local
    d = float((e.get("footprintStuds") or [8, 12, 6])[2])
    return np.array(st["p"], float), v[[0, 2]], d / 2


def reach_targets(F, reached, f: dict, index: dict, stands=None) -> list[str]:
    """Names of the chest, egg altar and stands no reached node can use."""
    bad = []
    for key in ("chest", "eggAltar"):
        t = f.get(key)
        if not t:
            continue
        c = np.array(t["p"], float) + np.array([0, PROMPT_UP[key], 0])
        d = reach.nearest(F, reached, lambda q: float(np.linalg.norm(q - c)), PROMPT_REACH[key])
        if d > PROMPT_REACH[key]:
            bad.append(f"{key}@{t['p']} ({d:.0f} studs from the nearest reachable spot)")
    for st in (f.get("stands") if stands is None else stands) or []:
        p, fwd, half = plate_side(st, index)
        # the approach: a spot 3 studs in front of the board, at the stand's own floor, that the walker reaches
        a = p[[0, 2]] + fwd * (half + 3)
        ok = any(abs(F.xz(i, j)[0] - a[0]) <= 1.5 and abs(F.xz(i, j)[1] - a[1]) <= 1.5 and abs(h - p[1]) <= 1.5
                 for i, j, h in reached)
        if not ok:
            bad.append(f"stand{st.get('slot', '')}@{st['p']} approach {[float(v) for v in a]}")
    return bad


def gate_walk(L: dict, path: str, index: dict):
    """(rise needed, message) for the walk from the previous stage through this stage's gateIn; None if no such gate."""
    sid = str(L.get("stageId"))
    isl_name, n = sid.rsplit("_", 1)
    f = L.get("functional") or {}
    if int(n) <= 1 or not f.get("gateIn"):
        return None
    isl, stages = island_ctx(os.path.dirname(os.path.abspath(path)))
    prev_id = f"{isl_name}_{int(n) - 1:02d}"
    prev = stages.get(prev_id)
    if not prev:
        return None
    O = np.array(isl["stageOrigins"][sid], float)
    Op = np.array(isl["stageOrigins"][prev_id], float)
    g = f["gateIn"]
    gp = O + np.array(g["p"], float)
    ax = np.array(axis_of(g.get("yaw")), float)
    sgn = 1 if float(np.array(g["p"])[[0, 2]] @ ax) >= 0 else -1
    nrm = ax * sgn  # outward from this stage, toward the previous one
    S = gp + np.array([nrm[0], 0, nrm[1]]) * 16
    E = gp - np.array([nrm[0], 0, nrm[1]]) * 12
    lo2 = np.minimum(S[[0, 2]], E[[0, 2]]) - 12
    hi2 = np.maximum(S[[0, 2]], E[[0, 2]]) + 12
    cols = reach.window(reach.colliders(L, index, O) + reach.colliders(prev, index, Op), lo2, hi2)
    F = reach.Field(cols, lo2[0], lo2[1], hi2[0], hi2[1])
    perp = np.array([-nrm[1], nrm[0]])

    def lim(i, j):
        x, z = F.xz(i, j)
        return abs((x - gp[0]) * perp[0] + (z - gp[2]) * perp[1]) <= CORRIDOR_HALF

    # start: the highest floor at S no higher than the gate (the previous stage sits lower)
    cands = []
    c = F.ij(S[0], S[2])
    for di in range(-2, 3):
        for dj in range(-2, 3):
            i, j = c[0] + di, c[1] + dj
            if 0 <= i < F.nx and 0 <= j < F.nz and lim(i, j):
                cands += [(i, j, h) for h in F.surf[i][j] if h <= gp[1] + 1]
    if not cands:
        return (None, f"no floor in {prev_id} before the gate")
    start = max(cands, key=lambda t: t[2])

    def done(nd):
        x, z = F.xz(nd[0], nd[1])
        return np.hypot(x - E[0], z - E[2]) <= 3 and nd[2] >= gp[1] - 3

    need = reach.min_step(F, start, done, limit=lim)
    return (need, f"{prev_id} -> {sid} at {[float(v) for v in g['p']]}: "
            + (f"largest rise {need:g} studs" if need else "no walk through the gate"))


def world_origin(island: str, stage_origin) -> np.ndarray:
    o = stagecfg.island_origins().get(island, (0.0, 0.0, 0.0))
    return np.array(o, float) + np.array(stage_origin, float)


def puff_cols(index: dict, lo2, hi2):
    """Colliders round the Puff Bridge in world space: the hub's (plots too) and its landing stage's; None if the hub
    or the stage is missing."""
    H = layoutfmt.load_hub()
    if not H or not (H.get("functional") or {}).get("puffBridge"):
        return None
    pb = H["functional"]["puffBridge"]
    to_id = pb.get("toStage") or "Meadow_01"
    isl_name = to_id.split("_")[0]
    isl, stages = island_ctx(os.path.join(layoutfmt.LAYOUTS, isl_name))
    st = stages.get(to_id)
    if not st:
        return None
    O = world_origin(isl_name, isl["stageOrigins"][to_id])
    plot_pcs = [pc for pl in (H.get("plots") or {}).values() for pc in pl["pieces"]]
    return reach.window(reach.colliders(dict(H, pieces=H["pieces"] + plot_pcs), index)
                        + reach.colliders(st, index, O), lo2, hi2)


def bridge_walk(index: dict):
    """(rise needed, message) for the walk over the Puff Bridge from the hub plaza onto Meadow_01."""
    H = layoutfmt.load_hub()
    if not H or not (H.get("functional") or {}).get("puffBridge"):
        return None
    pb = H["functional"]["puffBridge"]
    to_id = pb.get("toStage") or "Meadow_01"
    a, b = np.array(pb["from"], float), np.array(pb["to"], float)
    d = (b - a) / (np.linalg.norm(b - a) or 1)
    S, E = a - d * 12, b + d * 12
    lo2 = np.minimum(S[[0, 2]], E[[0, 2]]) - 12
    hi2 = np.maximum(S[[0, 2]], E[[0, 2]]) + 12
    cols = puff_cols(index, lo2, hi2)
    if cols is None:
        return (None, f"{to_id} missing")
    F = reach.Field(cols, lo2[0], lo2[1], hi2[0], hi2[1])
    perp = np.array([-d[2], d[0]])

    def lim(i, j):
        x, z = F.xz(i, j)
        return abs((x - a[0]) * perp[0] + (z - a[2]) * perp[1]) <= CORRIDOR_HALF

    start = surface_start(F, S[0], S[2], S[1])
    if not start:
        return (None, "no plaza floor at the bridge end")

    def done(nd):
        x, z = F.xz(nd[0], nd[1])
        return np.hypot(x - E[0], z - E[2]) <= 3 and abs(nd[2] - E[1]) <= 3

    need = reach.min_step(F, start, done, limit=lim)
    return (need, f"hub {pb['from']} -> {to_id} {pb['to']}: " + (f"largest rise {need:g} studs" if need else "blocked"))


STUTTER = (0.1, 0.6)  # a rise this small is under any stair step but enough to catch the Humanoid's feet


def stutter_steps(F, cols, reached) -> list[str]:
    """Seams on the walked floor where two neighbouring 1-stud columns differ by STUTTER studs: a walk surface that
    is not flush (overlapping slabs or kit boxes at slightly different heights). Wedge ramps are slopes, not steps,
    so columns under one are left out. Returns "x,z dy" per seam, biggest first."""
    wedge = set()
    for c in cols:
        if c.kind == "wedge":
            for i in range(int(math.floor(c.lo[0] - F.x0)) - 1, int(math.ceil(c.hi[0] - F.x0)) + 1):
                for j in range(int(math.floor(c.lo[2] - F.z0)) - 1, int(math.ceil(c.hi[2] - F.z0)) + 1):
                    wedge.add((i, j))
    out = {}
    for i, j, h in reached:
        if (i, j) in wedge:
            continue
        for di, dj in ((1, 0), (0, 1)):
            a, b = i + di, j + dj
            if (a, b) in wedge:
                continue
            for t in (F.surf[a][b] if 0 <= a < F.nx and 0 <= b < F.nz else []):
                d = abs(t - h)
                if STUTTER[0] - 1e-6 <= d <= STUTTER[1] + 1e-6 and (a, b, t) in reached:
                    x, z = F.xz(i, j)
                    out[(round(x + di / 2, 1), round(z + dj / 2, 1))] = d
    return [f"{x:g},{z:g} {d:.2f}" for (x, z), d in sorted(out.items(), key=lambda kv: -kv[1])]


BRIDGE_STEP = 0.2  # largest step a bridge's walk surface may have (bridges4: "you bump over each wood piece")
BRIDGE_MIN = {"hub": 16.0, "stage": 10.0}  # walkable width between the rails (mouth for the hub crossing)
BRIDGE_HEAD = (0.5, 4.5)  # head room kept clear above the deck on every lane (knee to head)


def _floor_tops(cols, x, z):
    out = []
    for c in cols:
        if c.floor and c.lo[0] - 1e-6 <= x <= c.hi[0] + 1e-6 and c.lo[2] - 1e-6 <= z <= c.hi[2] + 1e-6:
            out.append(float(c.top_at(np.array(x), np.array(z))))
    return out


def bridge_deck(cols, a, b, width, mouth=None, min_width=10.0, ext=2.0, dl=0.25):
    """(ok, message) for one bridge from a to b (x, y, z; y the deck top): lanes 1 stud apart across the mouth (or
    the width) are walked at dl steps from ext studs before a to ext past b. On each lane the walked surface is the
    highest floor top within 2.1 over (and 3 under) the last one; a change over BRIDGE_STEP between two samples is a
    step (a wedge ramp changes by under 0.2 per 0.25 stud unless steeper than 38 degrees). Head room: no collider
    across BRIDGE_HEAD above the surface. Past the two ends a lane may stop (no floor) without failing; on the deck
    it may not. Pure: tests/run of validate_layout's selftest pins it."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    d3 = b - a
    n = float(np.hypot(d3[0], d3[2])) or 1.0
    d = np.array([d3[0], d3[2]]) / n
    perp = np.array([-d[1], d[0]])
    wid = float(mouth if mouth else width)
    half = wid / 2 - 0.5
    lanes = [k - half for k in np.arange(0, 2 * half + 1e-6, 1.0)] if half > 0 else [0.0]
    worst, where, blocked, holes = 0.0, None, [], []
    for off in lanes:
        prev = None
        for s in np.arange(-ext, n + ext + 1e-6, dl):
            q = np.array([a[0], a[2]]) + d * s + perp * off
            ref = a[1] if prev is None else prev
            tops = [t for t in _floor_tops(cols, q[0], q[1]) if ref - 3 <= t <= ref + 2.1]
            on_deck = 0 <= s <= n
            if not tops:
                if on_deck:
                    holes.append(f"{q[0]:.1f},{q[1]:.1f}")
                    break
                if prev is not None:
                    break
                continue
            h = max(tops)
            if prev is not None and abs(h - prev) > worst:
                worst, where = abs(h - prev), f"{q[0]:.1f},{q[1]:.1f} {prev:.2f}->{h:.2f}"
            if on_deck:
                for c in cols:
                    if c.kind != "wedge" and c.lo[0] < q[0] < c.hi[0] and c.lo[2] < q[1] < c.hi[2] and \
                            c.lo[1] < h + BRIDGE_HEAD[1] and c.hi[1] > h + BRIDGE_HEAD[0]:
                        blocked.append(f"{q[0]:.1f},{q[1]:.1f} ({c.note})")
                        break
            prev = h
    bad = []
    if worst > BRIDGE_STEP + 1e-6:
        bad.append(f"step {worst:.2f} at {where}")
    if holes:
        bad.append(f"no deck under {len(holes)} lane(s), e.g. {holes[0]}")
    if blocked:
        bad.append(f"{len(blocked)} lane sample(s) without head room, e.g. {blocked[0]}")
    if wid < min_width - 1e-6:
        bad.append(f"{wid:g} studs walkable, under {min_width:g}")
    msg = (f"{len(lanes)} lanes over {n:g} studs, {wid:g} walkable" + (f" (span {width:g})" if mouth else "")
           + f", largest step {worst:.2f}")
    return (not bad, msg + ("" if not bad else ": " + "; ".join(bad)))


def zfight_check(island: str, sid: str | None, index: dict, check) -> None:
    """zfight.py on the whole island (or the hub): coplanar, same-facing, overlapping faces of different pieces."""
    found = zfight.island_conflicts(island, index)
    mine = found if sid is None else zfight.by_stage(island, found).get(sid, [])
    check("zfight", not mine, (f"{len(mine)} coplanar overlaps (python3 tools/voxel/zfight.py {island} --fix): "
                               + "; ".join(zfight.describe(c) for c in mine[:2])) if mine
          else "no coplanar overlapping faces with any other piece")


def far_check(island: str, sid: str, index: dict, check) -> None:
    """zfight.py far mesh: FarLod_<Island> against what is drawn with it from afar (the rim, the underside,
    LandmarkFar): no coplanar faces, no band of sky under its outer edge. Issues go to the stage whose cell holds
    them, else the island's _01 stage. Skipped (passes, with a note) while the far mesh is not built."""
    if not zfight.far_scene(island, index):
        check("far-lod", True, f"FarLod_{island} not built here (python3 tools/voxel/build.py farlod {island}): not checked")
        return
    _, stages = zfight._island_load(island)
    first = sorted(stages)[0] if stages else None
    mine = [f for f in zfight.island_far_issues(island, index)
            if (zfight.stage_of_point(island, stages, f["centre"]) or first) == sid]
    check("far-lod", not mine, (f"{len(mine)} far-mesh issues (rebuild: build.py farlod {island}): "
                                + "; ".join(f["text"] for f in mine[:2])) if mine
          else "far mesh meets the rim with no gap and no coplanar faces here")


def island_solids(path: str, sid: str) -> list[dict]:
    """Solid pieces of the island file (seal banks: compose/seal.py) standing in this stage's cell, stage-local: they
    collide in game, so the entry, gate and reach checks must see them (pass 7)."""
    try:
        isl, _stages = island_ctx(os.path.dirname(os.path.abspath(path)))
    except Exception:
        return []
    O = (isl.get("stageOrigins") or {}).get(sid)
    if O is None:
        return []
    O = np.array(O, float)
    out = []
    for pc in isl.get("massif") or []:
        if pc.get("solid") and pc.get("role") == "seal":
            p = np.array(pc["p"], float) - O
            if abs(p[0]) <= 72 and abs(p[2]) <= 72:
                out.append(dict(pc, p=[float(v) for v in p]))
    return out


def portal_want(sid: str) -> dict | None:
    """The island portal a stage must carry ({to, back}), or None."""
    isl, n = sid.rsplit("_", 1)
    if isl not in ISLAND_ORDER:
        return None
    k = ISLAND_ORDER.index(isl)
    if int(n) == 20 and k + 1 < len(ISLAND_ORDER):
        return {"to": f"{ISLAND_ORDER[k + 1]}_01", "back": False}
    if int(n) == 1 and k > 0:
        return {"to": f"{ISLAND_ORDER[k - 1]}_20", "back": True}
    return None


def portal_check(L: dict, f: dict, cols, F, reached, check) -> None:
    sid = str(L.get("stageId"))
    want = portal_want(sid)
    po = f.get("islandPortal")
    if want is None and not po:
        return
    if want is None:
        check("island-portal", False, f"{sid} carries an island portal but is not an island end")
        return
    if not po:
        check("island-portal", False, f"no functional.islandPortal (to {want['to']})")
        return
    p = np.array(po["p"], float)
    bad = []
    if po.get("to") != want["to"] or bool(po.get("back")) != want["back"]:
        bad.append(f"to {po.get('to')!r} back {bool(po.get('back'))}, want {want['to']!r} back {want['back']}")
    hits = reach.corridor_hits(cols, p, None, PORTAL_HALF, y0=0.5, y1=20)
    if hits:
        bad.append("arch blocked by " + ", ".join(sorted({c.note or c.group for c in hits})[:3]))
    near = [1 for i, j, h in reached if abs(F.xz(i, j)[0] - p[0]) <= 4 and abs(F.xz(i, j)[1] - p[2]) <= 4
            and abs(h - p[1]) <= 2]
    if not near:
        bad.append("no walked floor under it")
    wp = f.get("waypoint")
    if wp and np.hypot(p[0] - wp[0], p[2] - wp[2]) < 12:
        bad.append("within 12 studs of the waypoint")
    check("island-portal", not bad, "; ".join(bad) if bad else
          f"to {po['to']} at {[float(v) for v in po['p']]}: reached on foot, arch clear")


def world_checks(L: dict, path: str, index: dict, check) -> None:
    f = L.get("functional") or {}
    sid = str(L.get("stageId"))
    cfg = stagecfg.stages().get(sid)
    cols = reach.colliders(L, index) + reach.colliders({"pieces": island_solids(path, sid)}, index, barriers=False)

    # entries: barriers and props out of the corridors (gate arches stand beside theirs)
    arch = {pc["kit"] for pc in L["pieces"] if pc.get("role") in ("gateIn", "gateSign")}
    bad = entry_clear(cols, stage_entries(L), skip=arch)
    check("entry-clear", not bad, "; ".join(bad[:3]) if bad else f"{len(stage_entries(L))} entries clear (6-stud corridors)")

    gw = gate_walk(L, path, index)
    if gw is not None:
        need, msg = gw
        check("gate-steps", need is not None and need <= reach.WALK_STEP, msg + " (2 max: stairs or a ramp)")
    if f.get("bridgeLanding"):
        bw = bridge_walk(index)
        if bw is not None:
            check("bridge-walk", bw[0] is not None and bw[0] <= reach.WALK_STEP, bw[1])
    for k, br in enumerate(f.get("bridges") or []):
        ok, msg = bridge_deck(cols, br["from"], br["to"], br.get("width", 0), br.get("mouth"), BRIDGE_MIN["stage"])
        check("bridge-deck", ok, f"{br.get('kit', 'bridge')} {k + 1}: {msg}")

    # reach from the waypoint, over the stage's own colliders (a summit also covers the cell south of it)
    lo2 = np.minimum([-66.0, -66.0], np.min([c.lo[[0, 2]] for c in cols], axis=0) - 1) if cols else np.array([-66.0, -66])
    hi2 = np.maximum([66.0, 66.0], np.max([c.hi[[0, 2]] for c in cols], axis=0) + 1) if cols else np.array([66.0, 66])
    lo2, hi2 = np.floor(np.maximum(lo2, -200)), np.ceil(np.minimum(hi2, 200))
    F = reach.Field(cols, lo2[0], lo2[1], hi2[0], hi2[1])
    wp = f.get("waypoint")
    if wp:
        start = surface_start(F, wp[0], wp[2], wp[1])
        reached = F.flood([start], pads=pad_launches(f, L["pieces"], index)) if start else set()
        steps = stutter_steps(F, cols, reached)
        check("walk-steps", not steps, f"{len(steps)} seams with a {STUTTER[0]:g} to {STUTTER[1]:g} stud step on the "
              f"walked floor (the character hitches): " + "; ".join(steps[:4]) if steps
              else f"no {STUTTER[0]:g} to {STUTTER[1]:g} stud steps on {len(reached)} walked columns")
        bad = reach_targets(F, reached, f, index)
        n = sum(1 for k in ("chest", "eggAltar") if f.get(k)) + len(f.get("stands") or [])
        check("reach", start is not None and not bad, ("unreachable: " + "; ".join(bad[:4])) if bad else
              f"{n} targets reachable from the waypoint" if start else "no floor under the waypoint")
    elif f.get("chest") or f.get("stands") or f.get("eggAltar"):
        check("reach", False, "no waypoint to walk from")

    if cfg:
        if cfg.get("alpha"):
            a = f.get("alphaSpot")
            ok = bool(a) and bool(F.surface_near(a["p"][0], a["p"][2], a["p"][1], up=6, down=6, r=2))
            check("alpha-spot", ok, f"Alpha {cfg['alpha']}: " + (f"spot at {a['p']}" + ("" if ok else " has no floor under it")
                                                                if a else "no functional.alphaSpot"))
        want = cfg.get("eggId")
        alt = f.get("eggAltar")
        have = alt.get("eggId") if alt else None
        if want or alt:
            check("egg-id", bool(alt) and have == want, f"altar eggId {have!r}, Config {want!r}")

    portal_check(L, f, cols, F, reached if wp else set(), check)

    stands = f.get("stands") or []
    close = [(a.get("slot"), b.get("slot")) for k, a in enumerate(stands) for b in stands[k + 1:]
             if np.hypot(a["p"][0] - b["p"][0], a["p"][2] - b["p"][2]) < STAND_GAP - 1e-6]
    if stands:
        check("stand-spacing", not close, f"stands closer than {STAND_GAP:.0f}: {close[:4]}" if close
              else f"{len(stands)} stands {STAND_GAP:.0f}+ apart")
    zfight_check(os.path.basename(os.path.dirname(os.path.abspath(path))), sid, index, check)
    far_check(os.path.basename(os.path.dirname(os.path.abspath(path))), sid, index, check)


HUB_STAND_GAP = 11.0  # isle5: stands line both sides of the plot path, boards facing it


def validate_hub(path: str) -> list[tuple[str, bool, str]]:
    """Hub checks: entry-clear (portals, Puff Bridge ends), bridge-walk, plot stands (O_UpgradeStand of their
    standOrder, 16 apart, standOrder left to right then front to back as seen from the spawn pad facing the plot front,
    out of the spawn pad's first view, approach reachable from the spawn), leaderboard."""
    H = layoutfmt.normalise_hub(json.load(open(path)))
    index = kit.all_entries(include_examples=True)
    res = []

    def check(name, ok, msg=""):
        res.append((name, bool(ok), msg))

    f = H.get("functional") or {}
    plot_pcs = [pc for pl in H["plots"].values() for pc in pl["pieces"]]
    cols = reach.colliders(dict(H, pieces=H["pieces"] + plot_pcs), index)
    entries = [(f"portal {po['islandId']}", np.array(po["p"], float), axis_of(po.get("yaw")), True)
               for po in f.get("portals") or []]
    pb = f.get("puffBridge")
    if pb:
        d = np.array(pb["to"], float) - np.array(pb["from"], float)
        ax = (0, 1) if abs(d[2]) >= abs(d[0]) else (1, 0)
        entries += [("puffBridge from", np.array(pb["from"], float), ax, True),
                    ("puffBridge to", np.array(pb["to"], float), ax, True)]
    skip = {pc["kit"] for pc in H["pieces"] if pc.get("role") in ("portal", "bridge")}
    bad = entry_clear(cols, entries, skip=skip)
    check("entry-clear", not bad, "; ".join(bad[:3]) if bad else f"{len(entries)} entries clear (6-stud corridors)")
    bw = bridge_walk(index)
    if bw is not None:
        check("bridge-walk", bw[0] is not None and bw[0] <= reach.WALK_STEP, bw[1])
    if pb:
        a, b = np.array(pb["from"], float), np.array(pb["to"], float)
        pcols = puff_cols(index, np.minimum(a, b)[[0, 2]] - 20, np.maximum(a, b)[[0, 2]] + 20)
        if pcols is None:
            check("bridge-deck", False, "Puff Bridge landing stage missing")
        else:
            ok, msg = bridge_deck(pcols, a, b, pb.get("width", 0), pb.get("mouth"), BRIDGE_MIN["hub"])
            check("bridge-deck", ok, f"Puff Bridge: {msg}")

    order = stagecfg.stand_order()
    kit_bad, space_bad, order_bad, reach_bad, view_bad = [], [], [], [], []
    F = reach.Field(cols, -146, -146, 146, 146)
    for pid, pl in sorted(H["plots"].items()):
        stands = pl.get("stands") or []
        for st in stands:
            k = str(st.get("kit") or "")
            uid = st.get("upgradeId")
            # O_UpgradeStand_<n> or its cheap O_UpgradeStand_<n>_Lite: n is the standOrder it shows
            mnum = re.match(r"O_UpgradeStand_(\d+)(?:_Lite)?$", k)
            num = mnum.group(1) if mnum else ("?" if k.startswith("O_UpgradeStand_") else None)
            if not (k.startswith("O_UpgradeStand_") or k.startswith("St_UpgradeStand")) or (
                    num and uid in order and order.index(uid) < 4 and num != str(order.index(uid) + 1)):
                kit_bad.append(f"{pid} slot {st.get('slot')} {k} ({uid})")
        for a_i, a in enumerate(stands):
            for b in stands[a_i + 1:]:
                if np.hypot(a["p"][0] - b["p"][0], a["p"][2] - b["p"][2]) < HUB_STAND_GAP - 1e-6:
                    space_bad.append(f"{pid} {a.get('slot')}-{b.get('slot')}")
        fr = np.array(pl.get("front") or [0, 1], float)
        right = np.array([-fr[1], fr[0]])  # facing the front from the spawn pad
        sp = np.array(pl["spawn"]["p"], float)[[0, 2]]
        # left to right, then front to back, as seen from the spawn pad facing the plot front
        seen = [st.get("upgradeId") for st in sorted(stands, key=lambda st: (
            round(float((np.array(st["p"])[[0, 2]] - sp) @ right)), float((np.array(st["p"])[[0, 2]] - sp) @ fr)))]
        # (pet reach) stands 5 and 6 stand beside the pen, off the left-to-right row of the first four
        seen = [u for u in seen if u in order[:4]]
        if seen != order[:len(seen)]:
            order_bad.append(f"{pid} {seen}")
        for st in stands:
            v = np.array(st["p"], float)[[0, 2]] - sp
            if float(v @ fr) > 0 and abs(float(v @ right)) < 16:  # isle5: a 32-stud lane from the pad to the pet stage
                view_bad.append(f"{pid} slot {st.get('slot')}")
        start = surface_start(F, pl["spawn"]["p"][0], pl["spawn"]["p"][2], pl["spawn"]["p"][1])
        reached = F.flood([start], limit=lambda i, j, c=np.array(pl["centre"], float): (
            abs(F.xz(i, j)[0] - c[0]) <= 48 and abs(F.xz(i, j)[1] - c[2]) <= 48)) if start else set()
        reach_bad += [f"{pid} {b}" for b in reach_targets(F, reached, {}, index, stands)]
    check("stand-kit", not kit_bad, f"not an O_UpgradeStand of its standOrder: {kit_bad[:3]}" if kit_bad
          else "every plot stand is the O_UpgradeStand of its upgrade")
    check("stand-spacing", not space_bad, f"closer than {HUB_STAND_GAP:.0f}: {space_bad[:4]}" if space_bad
          else f"plot stands {HUB_STAND_GAP:.0f}+ apart")
    check("stand-order", not order_bad, f"left to right from the spawn: {order_bad[:2]} (want {order})" if order_bad
          else f"left to right, nearest first from the spawn: {order}")
    check("stand-view", not view_bad, f"in the lane ahead of the spawn pad: {view_bad[:4]}" if view_bad
          else "a clear 32-stud lane from every spawn pad to its pet stage")
    check("reach", not reach_bad, f"unreachable from the spawn: {reach_bad[:4]}" if reach_bad
          else "every plot stand reachable from its spawn pad")
    lb = f.get("leaderboard")
    lbp = [pc for pc in H["pieces"] if pc.get("role") == "leaderboard"]
    check("leaderboard", bool(lb) and bool(lbp), f"{lbp[0]['kit']} at {lb['p']}" if lb and lbp else "missing")
    # walk-steps over the plaza and every plot, walked from the spawn pads and the portals
    starts = [surface_start(F, pl["spawn"]["p"][0], pl["spawn"]["p"][2], pl["spawn"]["p"][1]) for pl in H["plots"].values()]
    starts += [surface_start(F, po["p"][0], po["p"][2], po["p"][1]) for po in f.get("portals") or []]
    walked = F.flood([s0 for s0 in starts if s0])
    steps = stutter_steps(F, cols, walked)
    check("walk-steps", not steps, f"{len(steps)} seams with a {STUTTER[0]:g} to {STUTTER[1]:g} stud step: " + "; ".join(steps[:4])
          if steps else f"no {STUTTER[0]:g} to {STUTTER[1]:g} stud steps on {len(walked)} walked columns")
    zfight_check("Hub", None, index, check)
    kit_ids_check([pc["kit"] for pc in H["pieces"] + (H.get("shell") or [])]
                  + [pc["kit"] for pl in H["plots"].values() for pc in pl["pieces"]],
                  check)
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
        res = validate_hub(path) if os.path.basename(path) == "hub.json" else validate(path)
        fails = [r for r in res if not r[1]]
        bad += bool(fails)
        print(f"{'FAIL' if fails else 'PASS'} {os.path.basename(path)}")
        for name, ok, msg in res:
            print(f"   {'ok ' if ok else 'XX '} {name:20} {msg}")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
