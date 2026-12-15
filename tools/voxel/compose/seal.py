"""Seal the open sides of structural pieces that a player can see through (pass 7, holes7).

Many kit pieces leave sides out of their mesh because the next piece is meant to cover them ("closed" sides in the def
META, `closedSides` in the entry): ground tiles (T_Ground_Flat, C_Ground_*, X_Ground_*, St_Ground_*, St_CloudFloor_*,
wafer tiles) all four, terrace edges their two ends and back, massif quarters (T_Rock_MassifTop_64) all four (the rock
walls do every rise), basalt cliffs their back, canyon walls and cave mouths their ends, paths their ends. Where the
covering piece never comes (a step down whose terrace stops short, a tile over a drop, a massif quarter beside a lower
stage with no wall, a cliff standing proud of the ground behind it) Roblox culls the piece's back faces and the side
reads as a hole straight through the island (Cameron, 14 Dec: "there are multiple holes in the map still").

Which sides: holecheck.py renders the island (or the hub) from its viewpoints and records, for every see-through
pixel, the first open piece side the view ray crossed (opening_sides); and, so that a side no viewpoint happens to
catch is closed too, every ground-tile side and terrace end is probed from the piece boxes (open_rows: open air just
outside the side, under the tile top, and not a closed pocket inside a hill heaped from tiles). Each side found gets:

- ground tiles and paths (4.5 studs thick or less): T_Seal_Bank_W<w>H<h> (a stepped turf bank, 1, 2, 5 or 8 high: the drop to
  the ground outside, rounded up; 8 only over open air), runs merged along the side (across tiles, over covered bits up to BRIDGE studs) and cut into 64, 32, 16, 8 and 4 stud widths, top flush
  with the tile top;
- terrace edge ends: T_Seal_Terrace_H<rise>, the terrace's own end profile, centred one stud past the end;
- everything else (massif quarters, basalt and canyon walls, cave mouths, stairs, terrace backs): T_Seal_Rock courses
  in the island's cliff palette (T_Seal_Rock_W<w>H<h>T at the top, L under it), stacked to the piece's height, runs
  merged into 64, 16 and 8 stud widths. A piece with one closed side (a basalt cliff's back) gets that whole side.

Seals face out (front -Z), back on the side plane, class "border", role "seal", note SEAL_NOTE (solid only for a bank on a
walkable floor, so feet meet its steps), and the
palette the sealed piece is drawn in. They go in the island file's top-level pieces (normalise_island: massif[],
streamed as one Atomic chunk per 128-stud cell, so a seal streams with the ground round it), not in the stage files:
many stages sit at the 50 unique-mesh budget already. The hub's go in hub.json pieces. Idempotent: seals from an
earlier run are taken out first, then holecheck runs on the island as it stands, up to ROUNDS times (a seal can
uncover a second opening further along the same rays). Run after the layouts are written and before zfight.fix_island
(cli.py and meadow_ext.py do).

  python3 tools/voxel/compose/seal.py Meadow [Candy ...] [--dry]
  python3 tools/voxel/compose/seal.py Storm --sides /tmp/sides.json   # use a holecheck --sides dump, do not render
  python3 tools/voxel/compose/seal.py Storm --keep --rounds 1          # add to the seals on disk (views only)

Last, trim_over_terraces cuts a seal standing over a terrace bank's steps to a turf lip, drop_buried takes out any seal whose top lies inside a ground tile's top (it would z-fight it), and plug() stands
a rock course across each slit or see-through spot holecheck still finds. The underside
bodies (T_Rock_Body_, T_Rock_Belly_) are never sealed: they tile the belly edge to edge.
"""
from __future__ import annotations

import json
import os
import re
import sys

if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import numpy as np  # noqa: E402

from voxkit import kit, scene  # noqa: E402
import zfight  # noqa: E402

SEAL_NOTE = "seal (holes7)"
OLD_NOTES = (SEAL_NOTE, "skirt (holes7)")
MIN_PIX = 8          # see-through pixels through one side stretch (all views) before it is sealed
SIDES = {"+x": (0, 1), "-x": (0, -1), "+z": (2, 1), "-z": (2, -1)}
GROUND_W = (64, 32, 16, 8, 4)
ROCK_W = (64, 16, 8)
ROCK_H = (32, 16, 8)
BRIDGE = 8.0         # ground runs on one line this close are one run (the seal passes harmlessly over the covered bit)
TERRACE = re.compile(r"^T_Terrace(\d*)_Edge_Straight_")
ROCK_DEPTH, TERRACE_DEPTH = 2.0, 2.0       # 2 deep: centres on the stud grid
BANK_DEPTH = {1: 2.0, 2: 2.0, 5: 4.0, 8: 6.0}  # T_Seal_Bank depth by height (even: centres on the grid)
GROUND_HS = (1, 2, 5, 8)   # T_Seal_Bank_W<w>H<h>: the drop outside the side rounded up (1: a turf lip over a
                           # terrace's top step; 5: a 4 or 4.5 stud tile). 8 only where nothing stands in the 3 studs
                           # under a 5-stud seal (no dark crack under it over a deep drop); where a terrace bank does
                           # (a hill tile overhanging the steps) an 8-stud seal stood over them as a flat soil wall


def _yaw_facing(o) -> int:
    """Yaw that turns the seal's front (-Z) to the world direction o (x, z)."""
    for y in (0, 90, 180, 270):
        v = scene._rot(y) @ np.array([0.0, 0.0, -1.0])
        if abs(v[0] - o[0]) < 1e-6 and abs(v[2] - o[2]) < 1e-6:
            return y
    raise ValueError(o)


def _cut(length: float, widths) -> list[tuple[float, int]]:
    """Cut a run into widths, largest first: [(start offset, width)]; the last piece is centred over any remainder
    shorter than the smallest width (it overhangs by under half a width each way)."""
    out, a = [], 0.0
    while length - a > 1e-6:
        left = length - a
        w = next((w for w in widths if w <= left + 1e-6), None)
        if w is None:
            w = widths[-1]
            out.append((a - (w - left) / 2, w))
            break
        out.append((a, w))
        a += w
    return out


def rock_courses(h: float) -> list[tuple[float, int, str]]:
    """Courses for a side h studs high, from the top: [(depth of the course top below the side top, height, T or L)].
    One course when the smallest that covers h overshoots by 8 or less, else the largest that fits and again."""
    out, d = [], 0.0
    while h - d > 1e-6:
        left = h - d
        one = next((c for c in reversed(ROCK_H) if c >= left - 1e-6 and c - left <= 8), None)
        c = one if one is not None else next((c for c in ROCK_H if c <= left + 1e-6), ROCK_H[-1])
        out.append((d, c, "T" if not out else "L"))
        d += c
    return out


def family(kid: str, meta: dict, box) -> str:
    lo, hi = box
    if TERRACE.match(kid):
        return "terrace"
    if meta.get("category") in ("tile", "path", "trim") and hi[1] - lo[1] <= 4.5 + 1e-6:
        return "ground"
    return "rock"


def _palette(pc, raws) -> str | None:
    """The palette a piece is drawn in: its own, else its stage file's (None: the island's or the hub's)."""
    if pc.raw.get("palette"):
        return pc.raw["palette"]
    data = raws.get(pc.file) or {}
    return data.get("palette") if "stageId" in data else None


def plan(island: str, rows: list[dict], scene_pcs, index: dict, log=print, raws=None) -> list[tuple]:
    """[(placed piece the seal goes beside, seal raw dict in island coordinates)]; runs are merged per palette."""
    raws = raws or {}
    by_kit: dict = {}
    for pc in scene_pcs:
        if pc.raw is not None:
            by_kit.setdefault(pc.kid, []).append(pc)

    def placed(kid, p):
        best, bd = None, 0.3
        for pc in by_kit.get(kid, ()):
            d = float(np.abs(pc.p - p).max())
            if d < bd:
                best, bd = pc, d
        return best

    runs: dict = {}      # (container key, family, side line, height...) -> [intervals]
    singles = []
    done = set()
    for r in rows:
        side = r["side"]
        p = np.asarray(r["p"], float)
        pc = placed(r["kit"], p)
        if pc is None:
            continue
        lo, hi = (np.asarray(v, float) for v in r["box"])
        fam = family(r["kit"], index.get(r["kit"]) or {}, (lo, hi))
        ax, sg = SIDES[side]
        al = 2 if ax == 0 else 0
        R = scene._rot(pc.yaw)
        o = R @ np.eye(3)[ax] * sg
        o = np.round(o)
        top, bot = p[1] + hi[1], p[1] + lo[1]
        if fam == "terrace":
            if ax != 0:
                fam = "rock"           # a terrace's back: a rock course (its foot is buried)
            else:
                key = (id(pc.raw), side)
                if key in done:
                    continue
                done.add(key)
                rise = int(TERRACE.match(r["kit"]).group(1) or 4)
                local = np.array([(hi[0] if sg > 0 else lo[0]) + sg * TERRACE_DEPTH / 2, lo[1], (lo[2] + hi[2]) / 2])
                w = R @ local + p
                singles.append((pc, {"kit": f"T_Seal_Terrace_H{rise}", "p": w, "yaw": int(pc.yaw) % 360}))
                continue
        # the side line in island coordinates: plane point, along-axis direction, stretch interval along it
        plane_local = np.zeros(3)
        plane_local[ax] = hi[ax] if sg > 0 else lo[ax]
        a0, a1 = r["a"]
        e_al = np.eye(3)[al]
        P0 = R @ (plane_local + e_al * a0) + p
        P1 = R @ (plane_local + e_al * a1) + p
        u = np.round(R @ e_al)
        if u.sum() < 0:          # run along +x or +z
            u, P0, P1 = -u, P1, P0
        axis = 0 if abs(u[0]) > 0.5 else 2
        line = round(float(P0[2 - axis]), 2)
        cont = _palette(pc, raws)
        key = (cont, fam, axis, line, tuple(o.astype(int)), round(float(top), 2),
               int(r.get("deep", GROUND_HS[-1] * 10)) if fam == "ground" else round(float(bot), 2))
        runs.setdefault(key, {"pc": pc, "iv": []})["iv"].append((float(P0[axis]), float(P1[axis])))
    out = list(singles)
    for (pal, fam, axis, line, o, top, bot), v in runs.items():
        cls = int(bot) if fam == "ground" else 0
        gh, solid, short = (cls % 100) // 10, bool(cls % 10), cls // 100   # short: 8 (1) or 16 (2) studs of rock under
        iv = sorted(v["iv"])
        merged = []
        for a, b in iv:
            if merged and a <= merged[-1][1] + (BRIDGE if fam == "ground" else 1e-6):
                merged[-1][1] = max(merged[-1][1], b)
            else:
                merged.append([a, b])
        o = np.array(o, float)
        yaw = _yaw_facing(o)
        for a, b in merged:
            widths = GROUND_W if fam == "ground" else ROCK_W
            if fam == "ground" and short:   # a rough rock course under the bank's back, down to what stands below
                for off, w in _cut(b - a, ROCK_W):
                    q = np.zeros(3)
                    q[axis], q[2 - axis] = a + off + w / 2, line
                    q = q + o * ROCK_DEPTH / 2
                    q[1] = top - gh - 8 * short
                    out.append((v["pc"], {"kit": f"T_Seal_Rock_W{w}H{8 * short}L", "p": q, "yaw": yaw}))
            for off, w in _cut(b - a, widths):
                c = a + off + w / 2
                pt = np.zeros(3)
                pt[axis] = c
                pt[2 - axis] = line
                if fam == "ground":
                    pt = pt + o * BANK_DEPTH[gh] / 2
                    pt[1] = top - gh
                    out.append((v["pc"], {"kit": f"T_Seal_Bank_W{w}H{gh}", "p": pt, "yaw": yaw, "solid": solid}))
                else:
                    pt = pt + o * ROCK_DEPTH / 2
                    for d, h, m in rock_courses(top - bot):
                        q = pt.copy()
                        q[1] = top - d - h
                        out.append((v["pc"], {"kit": f"T_Seal_Rock_W{w}H{h}{m}", "p": q, "yaw": yaw}))
    return out


def _snap(p, yaw) -> list:
    """validate_layout's grid: X and Z on whole studs, Y on half studs. Along the seal's facing a fraction is taken
    back toward the piece (the seal overlaps the piece's hidden inside rather than leaving a slit in front of it)."""
    o = scene._rot(yaw) @ np.array([0.0, 0.0, -1.0])
    out = [0.0, round(float(p[1]) * 2) / 2, 0.0]
    for i in (0, 2):
        v = float(p[i])
        if abs(o[i]) > 0.5 and abs(v - round(v)) > 1e-6:
            v = np.floor(v) if o[i] > 0 else np.ceil(v)
        out[i] = float(round(v))
    return out


def _container(raws, pc):
    """The list holding pc.raw."""
    data = raws[pc.file]
    for lst in [data.get("pieces") or []] + \
               [(data.get("shell") or {}).get("pieces") or [] if isinstance(data.get("shell"), dict) else []] + \
               [ch.get("pieces") or [] for ch in data.get("chunks") or []]:
        if any(x is pc.raw for x in lst):
            return lst
    return None


def strip(raws: dict) -> int:
    """Take every seal (and the WIP skirts) out of the parsed layout files; returns how many."""
    removed = 0
    for f, data in raws.items():
        lists = [data.get("pieces") or []]
        sh = data.get("shell")
        if isinstance(sh, dict):
            lists.append(sh.get("pieces") or [])
        elif isinstance(sh, list):
            lists.append(sh)
        lists += [ch.get("pieces") or [] for ch in data.get("chunks") or []]
        for lst in lists:
            n = len(lst)
            lst[:] = [x for x in lst if x.get("note") not in OLD_NOTES]
            removed += n - len(lst)
    return removed


PROBE = 4.0          # probe step along a side, studs
NO_SEAL = ("T_Seal_", "T_Rock_Body_", "T_Rock_Belly_")   # the underside bodies tile the belly edge to edge; a ray that
# crossed one's box side in the air under the island is not an opening, and a rock course stuck to a body made slits


class Prober:
    """Axis boxes of the island's structural pieces (holecheck.gather), to ask whether the air just outside a piece
    side is open or inside another piece."""

    G = 32.0

    def __init__(self, island: str):
        import holecheck
        items, _spec = holecheck.items_for(island)
        _t, _n, _p, self.table = holecheck.gather(items)
        self.local = list(holecheck.BOXES)
        self.boxes, self.grid = [], {}
        for q, (R, p, lo, hi) in enumerate(self.local):
            c = np.array([[x, y, z] for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (lo[2], hi[2])]) @ R.T + p
            a, b = c.min(0), c.max(0)
            self.boxes.append((a, b))
            for gx in range(int(np.floor(a[0] / self.G)), int(np.floor(b[0] / self.G)) + 1):
                for gz in range(int(np.floor(a[2] / self.G)), int(np.floor(b[2] / self.G)) + 1):
                    self.grid.setdefault((gx, gz), []).append(q)
        self.by_key = {(k, tuple(np.round(p, 1))): q for q, (_s, k, p) in enumerate(self.table)}
        self.index = kit.all_entries(include_examples=True)

    def covered(self, pt, me) -> bool:
        for q in self.grid.get((int(np.floor(pt[0] / self.G)), int(np.floor(pt[2] / self.G))), ()):
            if q == me or self.table[q][1].startswith("T_Seal_"):
                continue
            a, b = self.boxes[q]
            if (a - 1e-3 <= pt).all() and (pt <= b + 1e-3).all():
                return True
        return False

    def below(self, pt, me, with_piece=False):
        """Top of the highest other piece box under the point (x, z of pt, top at or under pt's y); -inf if none.
        with_piece: (top, that piece's index or None)."""
        best, who = -np.inf, None
        for q in self.grid.get((int(np.floor(pt[0] / self.G)), int(np.floor(pt[2] / self.G))), ()):
            if q == me or self.table[q][1].startswith("T_Seal_"):
                continue
            a, b = self.boxes[q]
            if a[0] - 1e-3 <= pt[0] <= b[0] + 1e-3 and a[2] - 1e-3 <= pt[2] <= b[2] + 1e-3 and b[1] <= pt[1] + 1e-3:
                if float(b[1]) > best:
                    best, who = float(b[1]), q
        return (best, who) if with_piece else best

    def walkable(self, q) -> bool:
        return q is not None and "walkable" in ((self.index.get(self.table[q][1]) or {}).get("tags") or [])

    def band(self, pt, y0, y1, me) -> bool:
        """Some other piece box (not a seal) holds the column over (x, z of pt) between y0 and y1."""
        for q in self.grid.get((int(np.floor(pt[0] / self.G)), int(np.floor(pt[2] / self.G))), ()):
            if q == me or self.table[q][1].startswith("T_Seal_"):
                continue
            a, b = self.boxes[q]
            if a[0] - 1e-3 <= pt[0] <= b[0] + 1e-3 and a[2] - 1e-3 <= pt[2] <= b[2] + 1e-3 and a[1] < y1 and b[1] > y0:
                return True
        return False

    def deep_runs(self, q, side, a0, a1) -> list[tuple[float, float, int]]:
        """[a0, a1] cut where the drop outside the side changes class: the seal height (GROUND_HS) that reaches the
        surface under the air just outside, from the piece top. A taller seal stood proud over the terrace steps a
        hill tile sits behind, as a flat soil wall; a shorter one left a dark crack under it."""
        R, P, lo, hi = self.local[q]
        ax, sg = SIDES[side]
        al = 2 if ax == 0 else 0
        plane = hi[ax] if sg > 0 else lo[ax]
        n = max(1, int(round((a1 - a0) / PROBE)))
        step = (a1 - a0) / n
        out = []
        for i in range(n):
            pt = np.zeros(3)
            pt[ax] = plane + sg * 0.5
            pt[1] = hi[1] - 0.25
            pt[al] = a0 + step * (i + 0.5)
            w = R @ pt + P
            top, fq = self.below(w, q, with_piece=True)
            drop = (P[1] + hi[1]) - top
            deep = next((h for h in GROUND_HS if drop <= h + 0.05), GROUND_HS[-1])
            if deep == 8 and self.band(w, P[1] + hi[1] - 8, P[1] + hi[1] - 5, q):
                deep = 5
            # a bank that reaches a floor someone walks on is solid (its steps take feet); over air it is art only.
            # 100: the bank stops short of the surface under it (5 kept because something stands 5 to 8 down): the
            # gap under its foot looked under the tile and out of the island, so a rock course closes it (plan)
            # (and an 8-high bank over a drop of up to 24 more: Candy_10/11, the canyon slit under the bank)
            gap = drop - deep
            short = 0 if gap <= 0.05 or (deep == GROUND_HS[-1] and gap > 24) else (1 if gap <= 8.05 else 2)
            deep = deep * 10 + int(drop <= deep + 0.05 and self.walkable(fq)) + 100 * short
            if out and out[-1][2] == deep:
                out[-1] = (out[-1][0], a0 + step * (i + 1), deep)
            else:
                out.append((a0 + step * i, a0 + step * (i + 1), deep))
        return out

    def open_runs(self, q, side, a0, a1, depth, roof) -> list[tuple[float, float]]:
        """Open stretches of [a0, a1] (piece-local, along the side): the point half a stud outside the side, `depth`
        under the piece top, in no other piece's box (and with roof, nor 2 studs over it: not a closed pocket)."""
        R, P, lo, hi = self.local[q]
        ax, sg = SIDES[side]
        al = 2 if ax == 0 else 0
        plane = hi[ax] if sg > 0 else lo[ax]
        n = max(1, int(round((a1 - a0) / PROBE)))
        step = (a1 - a0) / n
        out, run = [], None
        for i in range(n + 1):
            ok = False
            if i < n:
                pt = np.zeros(3)
                pt[ax] = plane + sg * 0.5
                pt[1] = hi[1] - depth
                pt[al] = a0 + step * (i + 0.5)
                w = R @ pt + P
                ok = not self.covered(w, q) and not (roof and self.covered(w + [0.0, 2.0, 0.0], q))
            if ok and run is None:
                run = i
            elif not ok and run is not None:
                out.append((a0 + step * run, a0 + step * i))
                run = None
        return out

    def end_open(self, q, side) -> bool:
        """A terrace end not carried on by the next bank: its top back corner (the bank's highest step) is not in
        another terrace, corner or stair. Rim lips, cliffs and tiles do not count: their boxes are wider than their
        meshes, and a terrace end run into a rim lip left a slit of sky beside it (Candy_03, pass 7); a cap buried
        in a tile is harmless (drop_buried takes out one whose top lies in the tile's top)."""
        R, P, lo, hi = self.local[q]
        ax, sg = SIDES[side]
        pt = R @ np.array([(hi[ax] if sg > 0 else lo[ax]) + sg * 0.5, hi[1] - 0.5, hi[2] - 0.5]) + P
        for o in self.grid.get((int(np.floor(pt[0] / self.G)), int(np.floor(pt[2] / self.G))), ()):
            if o == q or not self.table[o][1].startswith(("T_Terrace", "O_Stairs", "T_Ramp")):
                continue
            a, b = self.boxes[o]
            if (a - 1e-3 <= pt).all() and (pt <= b + 1e-3).all():
                return False
        return True


def open_rows(island: str, render_rows: list[dict], index: dict, log=print, boxes=True) -> list[dict]:
    """The sides to seal, each checked against the piece boxes, as rows {stage, kit, p, side, box, a: [a0, a1]}
    (a: the open interval along the side, piece-local; terrace ends carry no a):
    - from the views (holecheck side rows, MIN_PIX pixels or more: holecheck.opening_sides, the first closed side
      a see-through ray crossed): that side's 16-stud stretch, or a piece's only closed side whole;
    - from the boxes alone: every ground-tile side and terrace end open to the air and not a pocket under a higher
      tile, so a side no viewpoint happens to catch is closed too."""
    pr = Prober(island)
    rows, skipped = [], {}

    def add(q, side, a0, a1, roof, check=True):
        stage, kid, p = pr.table[q]
        R, P, lo, hi = pr.local[q]
        fam = family(kid, index.get(kid) or {}, (lo, hi))
        base = {"stage": stage, "kit": kid, "p": p, "side": side, "box": [lo.tolist(), hi.tolist()]}
        if fam == "terrace" and SIDES[side][0] == 0:
            if not check or pr.end_open(q, side):
                rows.append(base)
            return
        spans = [(a0, a1)] if not check else \
            pr.open_runs(q, side, a0, a1, 0.25 if fam == "ground" else 0.5, roof)
        for b0, b1 in spans:
            if fam == "ground":
                for c0, c1, deep in pr.deep_runs(q, side, b0, b1):
                    rows.append(dict(base, a=[c0, c1], deep=deep))
            else:
                rows.append(dict(base, a=[b0, b1]))

    for r in render_rows:
        if r["px"] < MIN_PIX or r["kit"].startswith(NO_SEAL):
            continue
        q = pr.by_key.get((r["kit"], tuple(np.round(r["p"], 1))))
        if q is None:
            continue
        meta = index.get(r["kit"]) or {}
        closed = [s for s in meta.get("closedSides") or [] if s in SIDES]
        R, P, lo, hi = pr.local[q]
        if r["side"] in closed:
            side = r["side"]
            al = 2 if SIDES[side][0] == 0 else 0
            a0, a1 = lo[al] + 16 * r["k"], min(hi[al], lo[al] + 16 * (r["k"] + 1))
        elif len(closed) == 1:
            side = closed[0]
            al = 2 if SIDES[side][0] == 0 else 0
            a0, a1 = lo[al], hi[al]
        else:
            key = f"{re.sub(r'_[A-Z][0-9]*$', '', r['kit'])} {r['side']}"
            skipped[key] = skipped.get(key, 0) + r["px"]
            continue
        if a1 - a0 >= 1:
            add(q, side, a0, a1, roof=False, check=False)   # holecheck saw a ray come in by it
    n_view = len(rows)
    for q, (stage, kid, p) in enumerate(pr.table if boxes else ()):
        meta = index.get(kid) or {}
        R, P, lo, hi = pr.local[q]
        fam = family(kid, meta, (lo, hi))
        if kid.startswith("T_Seal_") or fam not in ("ground", "terrace"):
            continue
        if fam == "ground" and meta.get("category") != "tile":
            continue   # paths lie on the ground: an end not against the next path is open air by this test, yet sealed
            # it would stand a turf step on the field; paths over a real drop are left to the views
        for side in [s for s in meta.get("closedSides") or [] if s in SIDES]:
            al = 2 if SIDES[side][0] == 0 else 0
            add(q, side, lo[al], hi[al], roof=True)
    if skipped:
        log("seal: see-through sides left alone (not a closed side): " +
            ", ".join(f"{k} ({v} px)" for k, v in sorted(skipped.items(), key=lambda kv: -kv[1])[:8]))
    log(f"seal {island}: {n_view} open stretches from the views, {len(rows) - n_view} more from the piece boxes")
    return rows


def _scene(island, raws):
    return zfight.hub_scene(raws) if island == "Hub" else zfight.island_scene(island, raws)


def side_rows(island: str, fast=True, log=print) -> list[dict]:
    import holecheck
    a = holecheck.parser().parse_args([island] + (["--fast"] if fast else []))
    holes, items, sc, sides, table = holecheck.run_island(island, a, log=lambda *x: None)
    return holecheck.sides_json(sides, table)


ROUNDS = 3           # seal, look again, seal what the first seals uncovered (a ray stopped by a seal may have been
                     # hiding a second opening further along); stops early when a round finds nothing new


def seal(island: str, dry=False, fast=True, rows=None, rounds=ROUNDS, keep=False, plugs_too=True, log=print) -> int:
    """Take out old seals, then up to `rounds` times: find the see-through sides (holecheck, or `rows` in the first
    round), seal them (plus, in the first round, every open tile side and terrace end from the boxes), write the
    files. Returns the number of seals added."""
    index = kit.all_entries(include_examples=True)
    if "T_Seal_Bank_W16H5" not in index or "T_Seal_Rock_W16H16T" not in index:
        log("seal: the seal kit is not built; run build.py T_Seal_Bank T_Seal_Terrace T_Seal_Rock")
        return 0
    if island != "Hub" and not dry:
        from compose import sealmerge
        sealmerge.unmerge(island, log=log)   # single seals back (the composer merges them again at the end)
    raws: dict = {}
    pcs0 = _scene(island, raws)
    removed = 0 if keep else strip(raws)
    if removed and not dry:
        zfight.write_raws(raws)
    added = 0
    # keep (seal.py --keep): add to the seals on disk, views only (after a hand edit or a drop_buried pass)
    have = {(pc.kid, tuple(np.round(np.asarray(pc.raw["p"], float) - np.asarray(pc.raw.get("nudge") or [0, 0, 0]),
                                    2)), int(pc.yaw) % 360) for pc in pcs0 if keep and pc.kid.startswith("T_Seal_")}
    for rnd in range(1 if dry else rounds):
        view = rows if (rnd == 0 and rows is not None) else side_rows(island, fast=fast, log=log)
        found = open_rows(island, view, index, log=log, boxes=(rnd == 0 and not keep))
        raws = {}
        pcs = _scene(island, raws)
        home = zfight.HUB_FILE if island == "Hub" else zfight.island_files(island)[0]
        target = raws[home].setdefault("pieces", [])
        new = 0
        for pc, sk in plan(island, found, pcs, index, log, raws):
            raw = {"kit": sk["kit"], "p": _snap(sk["p"], sk["yaw"]), "yaw": int(sk["yaw"]) % 360,
                   "solid": bool(sk.get("solid", False)),
                   "class": "border", "role": "seal", "note": SEAL_NOTE}
            key = (raw["kit"], tuple(round(v, 2) for v in raw["p"]), raw["yaw"])
            if key in have:
                continue
            have.add(key)
            pal = _palette(pc, raws)
            if pal:
                raw["palette"] = pal
            target.append(raw)
            new += 1
        added += new
        files = [] if dry else zfight.write_raws(raws)
        log(f"seal {island} round {rnd + 1}: {new} seals in ({len(files)} files)")
        if not new:
            break
    trimmed = 0 if dry else trim_over_terraces(island, index)
    dropped = 0 if dry else drop_buried(island, index)
    plugs = 0
    for _ in range(0 if dry or not plugs_too else PLUG_ROUNDS):   # a plug can leave a smaller crack beside it
        k = plug(island, log=log)
        plugs += k
        if not k:
            break
    log(f"seal {island}: {removed} old seals out, {added - dropped} seals ({trimmed} cut to a lip over a terrace) and "
        f"{plugs} plugs in")
    if not dry:
        bank_collision(island, log=log)
    return added - dropped + plugs


BANK_COL_NOTE = "bank seal"


def bank_collision(island: str, log=print) -> int:
    """Simple collision for the seal banks a player can walk into (pass 7, Cameron: feet must not sink into a bank on
    a walked floor): for every bank seal.plan marked solid, the stage that holds it gets one collider over the bank's
    footprint, from the walked floor behind its back (the stage's own slabs, so the top is flush with the floor: no
    hitch) down to its foot: a wedge rising to the back that starts 1 stud over the lower floor (the bank's bottom
    step) when the drop is over 1.5 studs, else a ledge box. Neighbouring banks on one line with the same floors share
    one collider. The bank itself carries no kit collision (solid turns false here). seal() runs it once after placing
    the seals; colliders noted BANK_COL_NOTE are taken out and rebuilt each time. Returns how many were written."""
    from voxkit import layoutfmt, reach
    isl_path, stage_paths = zfight.island_files(island)
    if not any(pc.get("solid") and str(pc.get("kit", "")).startswith("T_Seal_Bank_")
               for pc in json.load(open(isl_path)).get("pieces") or []):
        return 0     # already done (the banks' solid flags are spent), or none on a walked floor: keep what is there
    isl, _ = layoutfmt.load_island(island)
    origins = isl.get("stageOrigins") or {}
    stages = {}
    for sp in stage_paths:
        raw = json.load(open(sp))
        sid = raw.get("stageId")
        if sid not in origins:
            continue
        raw["collisionSlabs"] = [c for c in raw.get("collisionSlabs") or [] if c.get("note") != BANK_COL_NOTE]
        L = layoutfmt.load(sp)
        cols = [reach.layout_col(c) for c in L.get("collision") or []
                if c.get("note") != BANK_COL_NOTE and c.get("group", "WorldGround") == "WorldGround"
                and c.get("shape", "box") == "box"]
        stages[sid] = {"path": sp, "raw": raw, "O": np.asarray(origins[sid], float), "cols": cols, "runs": {}}

    def floor_top(cols, x, z, ceil):
        best = None
        for c in cols:
            if c.lo[0] - 1e-3 <= x <= c.hi[0] + 1e-3 and c.lo[2] - 1e-3 <= z <= c.hi[2] + 1e-3 and c.hi[1] <= ceil:
                best = float(c.hi[1]) if best is None else max(best, float(c.hi[1]))
        return best

    raw_isl = json.load(open(isl_path))
    n_bank = 0
    for pc in raw_isl.get("pieces") or []:
        m = re.match(r"T_Seal_Bank_W(\d+)H(\d+)$", pc.get("kit", ""))
        if not m or pc.get("note") != SEAL_NOTE:
            continue
        if not pc.get("solid"):
            continue
        pc["solid"] = False
        w, gh = int(m.group(1)), int(m.group(2))
        D = BANK_DEPTH[gh]
        yaw = int(pc.get("yaw", 0)) % 360
        p = np.asarray(pc["p"], float) - np.asarray(pc.get("nudge") or [0, 0, 0], float)
        st = next((v for v in stages.values() if abs(p[0] - v["O"][0]) <= 64 and abs(p[2] - v["O"][2]) <= 64), None)
        if st is None:
            continue
        q = p - st["O"]
        R = scene._rot(yaw)
        back = q + R @ np.array([0.0, 0.0, D / 2 + 0.5])
        front = q + R @ np.array([0.0, 0.0, -D / 2 - 0.5])
        up = floor_top(st["cols"], back[0], back[2], q[1] + gh + 0.6)
        if up is None:
            continue
        lo = floor_top(st["cols"], front[0], front[2], up - 0.6)
        lo = up - gh if lo is None else max(lo, up - gh)
        if up - lo < 0.6:
            continue
        n_bank += 1
        ax = 0 if yaw in (0, 180) else 2                     # the bank's width runs along world x (yaw 0, 180) or z
        centre = q[ax]
        key = (yaw, round(float(q[2 - ax]), 2), round(up, 2), round(lo, 2), D)
        st["runs"].setdefault(key, []).append([centre - w / 2, centre + w / 2])
    import validate_layout as VL
    index = kit.all_entries(include_examples=True)
    n = dropped = 0
    for sid, st in stages.items():
        out = []
        for (yaw, line, up, lo, D), iv in sorted(st["runs"].items()):
            iv.sort()
            merged = []
            for a, b in iv:
                if merged and a <= merged[-1][1] + 1e-3:
                    merged[-1][1] = max(merged[-1][1], b)
                else:
                    merged.append([a, b])
            ax = 0 if yaw in (0, 180) else 2
            for a, b in merged:
                c = np.zeros(3)
                c[ax], c[2 - ax] = (a + b) / 2, line
                wedge = up - lo > 1.5
                y0 = lo + 1.0 if wedge else lo
                c[1] = (y0 + up) / 2
                out.append({"tag": "ground", "shape": "wedge" if wedge else "box",
                            "c": [round(float(v), 3) for v in c], "s": [round(b - a, 3), round(up - y0, 3), D],
                            "yaw": yaw, "note": BANK_COL_NOTE})
        # the stage's 120-collider budget (validate_layout budget-collision): a ledge (a drop of 1.5 or less, the
        # smallest first) gives way before the budget breaks; a wedge never does
        base = st["raw"].get("collisionSlabs", [])
        while True:
            st["raw"]["collisionSlabs"] = base + out
            cnt = VL.collision_count(layoutfmt.normalise(json.loads(json.dumps(st["raw"])), st["path"]), index=index)[0]
            ledges = [c for c in out if c["shape"] == "box"]
            if cnt <= VL.LIMITS["collision"] or not ledges:
                break
            out.remove(min(ledges, key=lambda c: c["s"][0] * c["s"][2]))
            dropped += 1
        n += len(out)
    zfight.write_raws({**{st["path"]: st["raw"] for st in stages.values()}, isl_path: raw_isl})
    log(f"seal {island}: {n} bank colliders (wedges and ledges) for {n_bank} banks on walked floors"
        + (f" ({dropped} ledges left out for the stage collision budget)" if dropped else ""))
    return n


def settle(island: str, index: dict | None = None, log=print) -> int:
    """After zfight.fix_island: a seal it could not separate from a neighbour (every offset it may take lands on
    another face; Meadow_16, Candy_01 in pass 7) steps 1 stud off the shared plane, a plug before a seal, and zfight
    runs again (up to 6 rounds). A plug still in a conflict then goes; a seal never does (taking seals out reopened
    the Candy canyon, pass 7): validate_layout zfight reports it. Returns how many seals moved or went."""
    index = index or kit.all_entries(include_examples=True)
    n = 0
    for _ in range(6):
        raws: dict = {}
        sc = _scene(island, raws)
        bad = {}
        for c in zfight.conflicts(sc, index):
            pair = sorted(((c["a"], c["b"]), (c["b"], c["a"])),
                          key=lambda xy: not (xy[0].raw is not None and xy[0].raw.get("plug")))
            for x, y in pair:
                if x.raw is None or not x.kid.startswith("T_Seal_") or id(x.raw) in bad:
                    continue
                if not x.raw.get("plug") and y.raw is not None and y.raw.get("plug"):
                    continue
                bad[id(x.raw)] = (x, c["axis"], c["plane"] - x.p["XYZ".index(c["axis"])])
                break
        if not bad:
            break
        for x, axis, rel in bad.values():
            raw = x.raw
            i = "XYZ".index(axis)
            nd = raw.pop("nudge", None) or [0.0, 0.0, 0.0]
            raw["p"] = [round(float(v) - float(d), 3) for v, d in zip(raw["p"], nd)]
            raw["p"][i] = float(raw["p"][i] - (np.sign(rel) or 1.0))
            n += 1
        zfight.write_raws(raws)
        zfight.fix_island(island, index, log=lambda *_: None)
    raws = {}
    sc = _scene(island, raws)
    gone = {id(x.raw) for c in zfight.conflicts(sc, index) for x in (c["a"], c["b"])
            if x.raw is not None and x.raw.get("plug")}
    if gone:
        for data in raws.values():
            if isinstance(data.get("pieces"), list):
                data["pieces"] = [q for q in data["pieces"] if id(q) not in gone]
        zfight.write_raws(raws)
        zfight.fix_island(island, index, log=lambda *_: None)
        n += len(gone)
    if n:
        log(f"seal {island}: {n} seals moved or taken out where zfight could not separate them")
    return n


PLUG_ROUNDS = 4
PLUG_W = (8, 16, 64)
PLUG_H = (8, 16)


def plug(island: str, holes: list[dict] | None = None, log=print) -> int:
    """What the seals cannot reach: the slits (a crack between two pieces where a cliff meets its corner cap, a lip, a
    bastion; the sky or the far side of the island showing through) and the few see-through spots left. For each
    holecheck cluster (`holes`, or a fresh holecheck run), a banded rock course (T_Seal_Rock_W<w>H<h>L) stands across
    the view through it: 2 studs behind the crack's lips for a slit (inside the crack, so it reads as the rock beyond),
    1.5 in front of the back face it hit for a see-through spot (inside the hollow it looked into), turned to face the
    view that saw it best, sized to the cluster (8, 16 or 64 wide, 8 or 16 high, its top at the crack's top, so it never
stands above the ground or the rim; a longer crack is left to be fixed at its source). Views from under the island (more than about 50 degrees steep) are left
    alone: the underside's lobes and roots part on purpose. Returns the number of plugs added."""
    if holes is None:
        import holecheck
        a = holecheck.parser().parse_args([island, "--fast", "--player"])
        hs, _items, sc, _sides, table = holecheck.run_island(island, a, log=lambda *x: None)
        holecheck.player_check(island, hs, sc, table, a, log=lambda *x: None)
        holes = [h | {"bestView": [h["best"][1][0], list(map(float, h["best"][1][1])),
                                   list(map(float, h["best"][1][2]))]} for h in hs]
    raws: dict = {}
    pcs = _scene(island, raws)
    home = zfight.HUB_FILE if island == "Hub" else zfight.island_files(island)[0]
    target = raws[home].setdefault("pieces", [])
    index = kit.all_entries(include_examples=True)
    walk = []
    for pc in pcs:
        e = index.get(pc.kid) or {}
        if "walkable" in (e.get("tags") or []):
            sz = np.asarray(e.get("meshSizeStuds") or [0, 0, 0], float)
            hh = np.abs(scene._rot(pc.yaw)) @ (sz / 2)
            walk.append((pc.p - hh, pc.p[1] + sz[1], pc.p + hh))
    mid = (np.mean([(a[0] + b[0]) / 2 for a, _t, b in walk]), np.mean([(a[2] + b[2]) / 2 for a, _t, b in walk])) \
        if walk else (0.0, 0.0)
    n = 0
    for h in holes:
        c = np.asarray(h["centre"], float)
        # across the line a player sees it along when one does (a plug turned to a far detector view missed the
        # player's line of sight, pass 7), else across the detector's best view
        eye = np.asarray(h.get("playerEye") or h["bestView"][1], float)
        d = c - eye
        d /= np.linalg.norm(d)
        if abs(d[1]) > 0.77:
            continue
        ax = 0 if abs(d[0]) >= abs(d[2]) else 2
        o = np.zeros(3)
        o[ax] = -np.sign(d[ax])               # the plug faces back toward the view
        lo, hi = np.asarray(h["lo"], float), np.asarray(h["hi"], float)
        al = 2 - ax
        w = next((x for x in PLUG_W if x >= hi[al] - lo[al] + 2), None)
        ht = next((x for x in PLUG_H if x >= hi[1] - lo[1]), None)
        if w is None or ht is None:
            continue      # a long crack is a seam to fix at its source, not a slab to stand in front of it
        back = 2.0 if "backface" not in h["kinds"] else -1.5
        if "slit-sky" in h["kinds"] and "backface" not in h["kinds"]:
            back = 0.5    # sky behind: in the crack itself, not floating out past the rim
        p = c + d * back
        p[1] = hi[1] - ht     # never above the crack's top: a plug must not stand proud of the ground or the rim
        yaw = _yaw_facing(o)
        half = np.abs(scene._rot(yaw)) @ np.array([w / 2, 0, 1.0])

        # a crack at the rim may take a plug over the outer 3 studs of a floor tile, where the rim lips stand anyway
        # and nobody walks; a see-through spot keeps the old half-stud margin
        edge = 3.0 if "backface" not in h["kinds"] else 0.5

        def floors_at(q):
            return [top for a, top, b in walk if q[0] - half[0] < b[0] - edge and q[0] + half[0] > a[0] + edge and
                    q[2] - half[2] < b[2] - edge and q[2] + half[2] > a[2] + edge and q[1] < top < q[1] + ht - 0.3]
        q = _snap(p, yaw)
        if floors_at(q):
            # on a floor someone walks on: first try it off the floor, outward from the island's middle (a rim crack
            # seen along the rim put the plug across the rim tiles, where it was sunk under the crack: pass 7)
            out = np.array([q[0] - mid[0], 0.0, q[2] - mid[1]])
            out = out / (np.linalg.norm(out) or 1.0)
            for k in range(1, 7):
                q2 = _snap(p + out * k, yaw)
                if not floors_at(q2):
                    q = q2
                    break
        floors = floors_at(q)
        if floors:        # never proud of a floor someone walks on (the Puff Bridge deck, a plaza): sink it flush
            q[1] = float(np.floor((min(floors) - ht) * 2) / 2)
        kid = f"T_Seal_Rock_W{w}H{ht}L"
        if any(x.get("plug") and x["kit"] == kid and np.abs(np.asarray(x["p"], float) - q).max() <= 2.0
               for x in target):
            continue      # a plug stands there already: another round's copy only z-fights it
        target.append({"kit": kid, "p": q, "yaw": yaw, "solid": False,
                       "class": "border", "role": "seal", "note": SEAL_NOTE, "plug": True})
        n += 1
    zfight.write_raws(raws)
    # a plug whose face lands in another piece's face plane (more than a nudge can part) steps 1 stud further back
    for _ in range(3):
        raws = {}
        sc = _scene(island, raws)
        bad = {}
        for c in zfight.conflicts(sc):
            for x, y in ((c["a"], c["b"]), (c["b"], c["a"])):
                if x.raw is not None and x.raw.get("plug") and c["area"] > 1.0:
                    bad[id(x.raw)] = (x.raw, c["axis"], c["plane"] - x.p["XYZ".index(c["axis"])])
        if not bad:
            break
        for raw, axis, rel in bad.values():
            i = "XYZ".index(axis)
            nd = raw.pop("nudge", None) or [0.0, 0.0, 0.0]
            raw["p"] = [round(float(v) - float(d), 3) for v, d in zip(raw["p"], nd)]   # back on the grid
            raw["p"][i] = float(raw["p"][i] - (np.sign(rel) or 1.0)) if i != 1 else float(raw["p"][i] - 1.0)
        zfight.write_raws(raws)
    log(f"seal {island}: {n} plugs across the slits and see-through spots left")
    return n


def trim_over_terraces(island: str, index: dict | None = None) -> int:
    """A raised tile whose edge overhangs a terrace bank (the bank's steps recede under it) got a seal down to the
    ground at the bank's foot: a flat soil wall over the green steps (Meadow_13's hills). Such a seal (its footprint in a
    terrace's box, that terrace's top at the seal's top) becomes a 2-stud turf lip: the steps show again, and the wedge
    of air under the tile edge stays behind them from almost everywhere."""
    index = index or kit.all_entries(include_examples=True)
    raws: dict = {}
    pcs = _scene(island, raws)

    def box(pc):
        e = index.get(pc.kid) or {}
        sz = np.asarray(e.get("meshSizeStuds") or [0, 0, 0], float)
        hh = np.abs(scene._rot(pc.yaw)) @ (sz / 2)
        return pc.p - hh, pc.p[1] + sz[1], pc.p + hh

    banks = [box(pc) for pc in pcs if TERRACE.match(pc.kid + "_") or pc.kid.startswith("T_Terrace")]
    n = 0
    for pc in pcs:
        m = re.match(r"T_Seal_Bank_W(\d+)H(\d+)$", pc.kid)
        if not m or pc.raw is None or int(m.group(2)) <= 2:
            continue
        a, top, b = box(pc)
        c = (a + b) / 2
        if any(ba[0] - 0.01 <= c[0] <= bb[0] + 0.01 and ba[2] - 0.01 <= c[2] <= bb[2] + 0.01 and abs(btop - top) <= 1.0
               for ba, btop, bb in banks):
            nd = np.asarray(pc.raw.pop("nudge", None) or [0, 0, 0], float)
            p = np.asarray(pc.raw["p"], float) - nd
            p[1] += int(m.group(2)) - 2
            p -= (scene._rot(pc.yaw) @ np.array([0.0, 0.0, -1.0])) * (BANK_DEPTH[int(m.group(2))] - 2.0) / 2
            pc.raw["p"] = [float(v) for v in p]
            pc.raw["kit"] = f"T_Seal_Bank_W{m.group(1)}H2"
            pc.raw["solid"] = False
            n += 1
    if n:
        zfight.write_raws(raws)
    return n


def drop_buried(island: str, index: dict | None = None) -> int:
    """Take out seals whose top lies in a ground tile's top, inside its footprint: the seal is buried in the tile (a
    side whose box edge runs through the middle of the next tile), and its top would z-fight the tile's."""
    index = index or kit.all_entries(include_examples=True)
    raws: dict = {}
    pcs = _scene(island, raws)

    def box(pc):
        e = index.get(pc.kid) or {}
        sz = np.asarray(e.get("meshSizeStuds") or [0, 0, 0], float)
        h = np.abs(scene._rot(pc.yaw)) @ (sz / 2)
        return (np.array([pc.p[0] - h[0], pc.p[1], pc.p[2] - h[2]]),
                np.array([pc.p[0] + h[0], pc.p[1] + sz[1], pc.p[2] + h[2]]))

    tiles = [box(pc) for pc in pcs if (index.get(pc.kid) or {}).get("category") == "tile"]
    bad = set()
    for pc in pcs:
        if not pc.kid.startswith("T_Seal_") or pc.raw is None:
            continue
        a, b = box(pc)
        c = (a + b) / 2
        for ta, tb in tiles:
            if abs(tb[1] - b[1]) < 0.15 and ta[0] + 0.5 < c[0] < tb[0] - 0.5 and ta[2] + 0.5 < c[2] < tb[2] - 0.5:
                bad.add(id(pc.raw))
                break
    if not bad:
        return 0
    home = zfight.HUB_FILE if island == "Hub" else zfight.island_files(island)[0]
    lst = raws[home]["pieces"]
    lst[:] = [x for x in lst if id(x) not in bad]
    zfight.write_raws(raws)
    return len(bad)


def main():
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("islands", nargs="+")
    ap.add_argument("--dry", action="store_true")
    ap.add_argument("--full", action="store_true", help="holecheck's full viewpoint set (about 4x slower)")
    ap.add_argument("--sides", default=None, help="a holecheck.py --sides JSON for the first round "
                    "instead of rendering")
    ap.add_argument("--rounds", type=int, default=ROUNDS)
    ap.add_argument("--keep", action="store_true", help="keep the seals on disk and add to them (views only)")
    ap.add_argument("--plug", default=None, help="only plug: the holes of a holecheck --json file (all islands in it)")
    a = ap.parse_args()
    pre = json.load(open(a.sides)) if a.sides else {}
    from compose import sealmerge
    for isl in a.islands:
        if a.plug:
            sealmerge.unmerge(isl)
            plug(isl, json.load(open(a.plug)).get(isl) or [])
        else:
            seal(isl, dry=a.dry, fast=not a.full, rows=pre.get(isl), rounds=a.rounds, keep=a.keep)
        if not a.dry and isl != "Hub":   # as the composer ends: z-fighting settled, then one mesh per cell
            zfight.fix_island(isl)
            settle(isl)
            sealmerge.merge(isl)
    if not a.dry:
        kit.manifest()


if __name__ == "__main__":
    main()
