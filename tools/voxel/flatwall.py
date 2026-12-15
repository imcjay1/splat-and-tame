#!/usr/bin/env python3
"""Flat-wall check (pass 7): seal faces a player sees as a plain wall.

compose/seal.py closes open piece sides with seals. A seal that stands where the island should show a stepped bank or a
dressed cliff reads as a flat slab (Meadow_13, pass 7: the blossom hill's terrace steps behind a long soil wall). From
player eyes (5 studs over walkable tops, as holecheck --player, plus the Puff Bridge deck) the structural scene is drawn
with ids, front faces only, in four directions; every seal face facing sideways adds up the area it shows. A seal is a
hit when one eye sees more than --max-area square studs of its flat panels: side-facing faces of one material (the mesher
merges same-material faces, so one quad is one plane of one material), at least 3 studs high and over 24 square studs
(a stepped bank's 1-stud risers are steps, not walls; flat_kits lists the seal kits that have such panels). Exit 1 on any hit.

  python3 tools/voxel/flatwall.py                    # every island and the hub
  python3 tools/voxel/flatwall.py Meadow --json /tmp/fw.json
"""
from __future__ import annotations

import argparse
import json
import math
import os
import re
import sys

if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np  # noqa: E402

import holecheck  # noqa: E402
from voxkit import scene  # noqa: E402

PANEL = 24.0     # studs2: a side-facing face of one material larger than this, at least PANEL_H high, is a flat panel
PANEL_H = 3.0    # (a bank's 1-stud risers and a lip's strip are steps, not walls)


def flat_kits(index) -> dict:
    """{KitId: largest flat panel (studs2)} for every seal kit (T_Seal_*) that has one: a side-facing mesh face at
    least PANEL_H high and over PANEL studs2 (the mesher merges same-material faces, so one face is one plane of one
    material; a stepped bank or a ledged rock course has none)."""
    from voxkit import glb, kit
    out = {}
    for k, e in index.items():
        if not k.startswith("T_Seal_") or not (e.get("files") or {}).get("glb"):
            continue
        g = glb.read(os.path.join(kit.REPO, e["files"]["glb"]))
        best = 0.0
        for m in g["meshes"]:
            tri = m["positions"][m["indices"].reshape(-1, 3)]
            n = m["normals"][m["indices"].reshape(-1, 3)[:, 0]]
            side = np.abs(n[:, 1]) < 0.5
            t = tri[side]
            if not len(t):
                continue
            hgt = t[:, :, 1].max(1) - t[:, :, 1].min(1)
            wid = np.maximum(np.ptp(t[:, :, 0], axis=1), np.ptp(t[:, :, 2], axis=1))
            area = np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1)   # a quad: 2 halves
            ok = (hgt >= PANEL_H - 1e-6) & (wid >= PANEL_H - 1e-6) & (n[side][:, 2] < -0.5) & (area > PANEL + 0.01)   # the front (-Z): what faces out
            if ok.any():
                best = max(best, float(area[ok].max()))
        if best > PANEL:
            out[k] = round(best, 1)
    return out


def eyes_for(island, table, step=1):
    index = scene.piece_index()
    out = []
    for q, (stage, kid, p) in enumerate(table):
        m = index.get(kid) or {}
        if "walkable" not in (m.get("tags") or []):
            continue
        R, P, lo, hi = holecheck.BOXES[q]
        c = R @ np.array([(lo[0] + hi[0]) / 2, hi[1], (lo[2] + hi[2]) / 2]) + P
        out.append(c + [0, holecheck.PLAYER_EYE, 0])
    out = out[::step] + holecheck.bridge_eyes(island)
    return out


def run(island, a, log=print):
    items, _spec = holecheck.items_for(island)
    tris, nrm, pid, table = holecheck.gather(items)
    seal = np.array([k.startswith("T_Seal_") for _, k, _ in table])
    hgt = tris[:, :, 1].max(1) - tris[:, :, 1].min(1)
    tarea = np.linalg.norm(np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0]), axis=1)  # its quad's area
    wid = np.maximum(np.ptp(tris[:, :, 0], axis=1), np.ptp(tris[:, :, 2], axis=1))
    flat_tri = seal[pid] & (np.abs(nrm[:, 1]) < 0.5) & (hgt >= PANEL_H - 1e-6) & (wid >= PANEL_H - 1e-6) & (tarea > PANEL + 0.01)   # exactly 24 (an 8 x 3 rock block) is not over it, float32 or not
    eyes = eyes_for(island, table, a.step)
    W = H = a.size
    best = {}
    for eye in eyes:
        eye = np.asarray(eye, float)
        facing = ((tris.mean(1) - eye) * nrm).sum(1) < 0
        for ang in range(0, 360, 90):
            v = np.array([math.cos(math.radians(ang)), 0, math.sin(math.radians(ang))])
            f, right, up, foc = holecheck.camera(eye, eye + v, W, H, 90.0)
            tid, D = holecheck.raster_ids(tris, eye, f, right, up, foc, W, H, front=facing)
            ok = tid >= 0
            if not ok.any():
                continue
            t = tid[ok]
            q = pid[t]
            m = flat_tri[t]
            if not m.any():
                continue
            d = D[ok][m]
            area = (d / foc) ** 2      # studs2 each pixel covers across the view (the area as seen)
            for qq in np.unique(q[m]):
                s = float(area[q[m] == qq].sum())
                if s > best.get(int(qq), (0, None))[0]:
                    best[int(qq)] = (s, [round(float(x), 1) for x in eye], ang)
    hits = []
    for qq, (s, eye, ang) in sorted(best.items(), key=lambda kv: -kv[1][0]):
        if s > a.max_area:
            stage, kid, p = table[qq]
            hits.append({"kit": kid, "p": p, "area": round(s, 1), "eye": eye, "dir": ang})
    log(f"{island}: {len(hits)} flat seal walls over {a.max_area} studs2 seen from {len(eyes)} player eyes")
    for h in hits[:a.list]:
        log(f"  {h['kit']} at {h['p']}: {h['area']} studs2 from {h['eye']} looking {h['dir']}")
    return hits


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("islands", nargs="*", default=list(holecheck.ISLANDS))
    ap.add_argument("--max-area", type=float, default=24.0)
    ap.add_argument("--size", type=int, default=128)
    ap.add_argument("--step", type=int, default=2, help="use every n-th walkable top as an eye")
    ap.add_argument("--list", type=int, default=10)
    ap.add_argument("--json", default=None)
    a = ap.parse_args()
    out, total = {}, 0
    for isl in a.islands:
        out[isl] = run(isl, a)
        total += len(out[isl])
    if a.json:
        json.dump(out, open(a.json, "w"), indent=1)
    print(f"flatwall: {total} flat seal walls in {', '.join(a.islands)}")
    sys.exit(1 if total else 0)


if __name__ == "__main__":
    main()
