#!/usr/bin/env python3
"""Build, validate and sheet the nature kit. Run from anywhere:

  python3 tools/voxel/defs/nature/_nature_build.py                 # build every nature def (meshes, textures, previews, entries)
  python3 tools/voxel/defs/nature/_nature_build.py N_Tree_Puff_M   # some defs (or asset names such as N_Rock_M_B)
  python3 tools/voxel/defs/nature/_nature_build.py --check         # in memory only, print tris
  python3 tools/voxel/defs/nature/_nature_build.py --validate      # selftest-grade checks on every nature asset
  python3 tools/voxel/defs/nature/_nature_build.py --sheets        # contact_nature_v1.png and grove

The shared build.py only scans tools/voxel/defs/*.py and uses one global voxel size, so this driver points voxkit at
this folder and honours META["voxel"] (0.25 for the F tier, 1.0 for the T tier, default 0.5).
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, TOOLS)
sys.path.insert(0, HERE)

import numpy as np  # noqa: E402
from voxkit import kit, mesher, palette as palmod  # noqa: E402

kit.DEFS = HERE
REL_DEF = "tools/voxel/defs/nature/"


def defs():
    return kit.list_defs()


def jobs(names):
    out = []
    for d in defs():
        meta = kit.load_def(d).META
        for asset, params in kit.expand(d):
            if not names or d in names or asset in names:
                out.append((d, asset, params, meta))
    return out


def build_all(names, write=True, palettes=None):
    res = []
    for d, asset, params, meta in jobs(names):
        t = time.perf_counter()
        r = kit.build_asset(d, asset, params, voxel=meta.get("voxel", 0.5), palettes=palettes, write=write)
        if write:  # the shared writer records the path as defs/<name>.py
            p = kit._entry_path(asset)
            e = json.load(open(p))
            e["def"] = f"{REL_DEF}{d}.py"
            e["spec"] = meta.get("spec", {})
            if meta.get("pivot") == "top":   # hanging pieces: the anchor is the rim attachment (top centre), not the floor
                H = e["voxels"][1]
                e["pivotOffset"][1] = round(e["pivotOffset"][1] + H * e["voxelSize"], 4)
                e["pivot"] = "top"
            json.dump(e, open(p, "w"), indent=2)
            open(p, "a").write("\n")
        res.append(r)
        flag = "  OVER" if r["overBudget"] else ""
        fs = r["footprintStuds"]
        print(f"{asset:22} {'x'.join(map(str, r['voxels'])):>10} vox {fs[0]:g}x{fs[2]:g}x{fs[1]:g} studs "
              f"{r['tris']:>5}/{r['budget']:<5} {time.perf_counter() - t:5.1f}s{flag}", flush=True)
    return res


def validate(names):
    """selftest checks (C and Python mesher agree, every visible face covered once, GLB header, pivot) plus
    the spec checks: lattice, 16 to 80 voxels on the longest axis for S/F pieces, smallest edge, pivot bottom centre,
    triangle budget. T tier pieces are exempt from the span rule."""
    import selftest as st
    from voxkit import export
    import struct, tempfile
    from voxkit.grid import VoxelGrid
    fails = 0
    for d, asset, params, meta in jobs(names):
        voxel = meta.get("voxel", 0.5)
        W, H, D = meta["size"](params, kit.CONFIG["tileVoxels"]) if callable(meta["size"]) else meta["size"]
        seed = kit._seed(asset) + int(params.get("seed", 0))
        g = VoxelGrid(W, H, D, seed=seed)
        mod = kit.load_def(d)
        mod.build(g, kit.Ctx(asset, params, voxel, kit.CONFIG["tileVoxels"], np.random.default_rng(seed), seed))
        mask = g.solid
        ok, why = True, []
        if not mask.any():
            fails += 1
            print(f"FAIL {asset}: empty")
            continue
        q_c = mesher.greedy(mask, mask, 0)
        q_py = mesher._greedy_py(mask, mask, 0)
        exp = st.expected_faces(mask, mask, 0)
        if not (st.face_set(q_c) == st.face_set(q_py) == exp):
            ok = False; why.append("mesher mismatch")
        pal = palmod.load((meta.get("islands") or ["meadow"])[0])
        res = mesher.mesh(g, pal.materials, voxel, closed=(), name=asset)
        atl = mesher.bake(g, res, pal)
        with tempfile.NamedTemporaryFile(suffix=".glb") as f:
            export.write_glb(f.name, res, pal, atl, asset)
            b = open(f.name, "rb").read()
        magic, ver, total = struct.unpack("<III", b[:12])
        if not (magic == 0x46546C67 and total == len(b)):
            ok = False; why.append("glb")
        lo, hi = g.bounds()
        # pivot: footprint bottom centre -> mesh bottom is grid floor, mesh x/z within the footprint
        if abs(res.bounds_min[1] - lo[1] * voxel) > 1e-6:
            ok = False; why.append("floor")
        if lo[1] != 0:
            ok = False; why.append("not grounded (y0 != 0)")
        if res.bounds_min[0] < -W * voxel / 2 - 1e-6 or res.bounds_max[0] > W * voxel / 2 + 1e-6:
            ok = False; why.append("outside footprint")
        # lattice: every vertex is a whole multiple of the voxel (positions are built from integers)
        pos = np.concatenate([p.positions for p in res.parts])
        lat = np.abs(pos / voxel - np.round(pos / voxel)) # footprint centre may sit on a half voxel when W is odd
        lat = np.minimum(lat, np.abs(lat - 0.5))
        if lat.max() > 1e-4:
            ok = False; why.append("lattice")
        span = max(hi - lo)
        tier = meta.get("tier", "S")
        lo_s, hi_s = (8, 32) if tier == "F" else (16, 80)   # spec 2.1 / 6.3: F is 8 to 32 voxels, S is 16 to 80, T exempt
        if tier != "T" and not (lo_s <= max(W, H, D) <= hi_s):
            ok = False; why.append(f"span {max(W,H,D)} vox")
        unit = 0.5 if tier == "F" else 1.0          # footprints: whole studs on S and T, multiples of 0.5 on F
        for n_, v_ in (("W", W), ("D", D)):
            if abs(v_ * voxel / unit - round(v_ * voxel / unit)) > 1e-9:
                ok = False; why.append(f"footprint {n_} {v_ * voxel:g} studs")
        if meta.get("voxel", 0.5) != {"F": 0.25, "S": 0.5, "T": 1.0}[tier]:
            ok = False; why.append("tier/voxel mismatch")
        budget = meta.get("budget") or kit.CONFIG["budgets"].get(meta.get("category", ""), 3000)
        if res.tris > budget:
            ok = False; why.append(f"tris {res.tris}>{budget}")
        # smallest feature: any thin part of 1 voxel is fine at 0.25; at 0.5 a lone 1-voxel stalk is fine (0.5 stud)
        if voxel * 1 < 0.25 - 1e-9:
            ok = False; why.append("voxel < 0.25")
        print(f"{'PASS' if ok else 'FAIL'} {asset:22} {W}x{H}x{D} @{voxel:g}  tris {res.tris:5}/{budget} "
              f"{' '.join(why)}")
        fails += not ok
    print("all passed" if not fails else f"{fails} failed")
    return fails


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--validate", action="store_true")
    ap.add_argument("--sheets", action="store_true")
    ap.add_argument("--palettes", nargs="*", default=None)
    a = ap.parse_args()
    if a.validate:
        sys.exit(1 if validate(a.names) else 0)
    if a.sheets:
        import _sheets_nature
        _sheets_nature.make(a.names)
        return
    build_all(a.names, write=not a.check, palettes=a.palettes)


if __name__ == "__main__":
    main()
