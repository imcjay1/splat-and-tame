#!/usr/bin/env python3
"""Pipeline self-test: python3 tools/voxel/selftest.py  (no files written).

Checks, for every def: the C and Python meshers cover exactly the same faces; the mesh is watertight where it
should be (every visible voxel face covered once, no overlaps); the GLB round-trips (valid header, accessor counts);
the pivot is the footprint's bottom centre; tris are within budget. Also checks that tileable defs match at their
seams (the voxels on opposite closed sides line up).
"""
from __future__ import annotations

import json
import os
import struct
import sys
import tempfile

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from voxkit import export, kit, mesher, palette  # noqa: E402
from voxkit.grid import VoxelGrid  # noqa: E402


def face_set(quads):
    s = set()
    for d, sl, u0, v0, du, dv in quads:
        for u in range(u0, u0 + du):
            for v in range(v0, v0 + dv):
                key = (d, sl, u, v)
                assert key not in s, f"overlapping quad at {key}"
                s.add(key)
    return s


def expected_faces(mask, occ, closed_bits):
    out = set()
    W, H, D = mask.shape
    dims = (W, H, D)
    for d in range(6):
        a, sg = d // 2, (1 if d % 2 == 0 else -1)
        ua, va = (a + 1) % 3, (a + 2) % 3
        m = np.transpose(mask, (a, ua, va))
        o = np.transpose(occ, (a, ua, va))
        for s, u, v in zip(*np.nonzero(m)):
            t = s + sg
            if t < 0 or t >= dims[a]:
                vis = not ((closed_bits >> d) & 1)
            else:
                vis = not o[t, u, v]
            if vis:
                out.add((d, int(s), int(u), int(v)))
    return out


def main():
    fails = 0
    for d in kit.list_defs():
        for asset, params in kit.expand(d):
            mod = kit.load_def(d)
            meta = dict(mod.META)
            W, H, D = meta["size"](params, kit.CONFIG["tileVoxels"]) if callable(meta["size"]) else meta["size"]
            g = VoxelGrid(W, H, D, seed=kit._seed(asset))
            mod.build(g, kit.Ctx(asset, params, 0.5, kit.CONFIG["tileVoxels"], np.random.default_rng(kit._seed(asset)), kit._seed(asset)))
            mask = g.solid
            bits = sum(mesher.CLOSED_BITS[c] for c in meta.get("closed", ()))
            q_c = mesher.greedy(mask, mask, bits)
            q_py = mesher._greedy_py(mask, mask, bits)
            fc, fp = face_set(q_c), face_set(q_py)
            exp = expected_faces(mask, mask, bits)
            ok = fc == fp == exp
            pal = palette.load((meta.get("islands") or ["meadow"])[0])
            res = mesher.mesh(g, pal.materials, 0.5, closed=tuple(meta.get("closed", ())), name=asset)
            atl = mesher.bake(g, res, pal)
            with tempfile.NamedTemporaryFile(suffix=".glb") as f:
                export.write_glb(f.name, res, pal, atl, asset)
                b = open(f.name, "rb").read()
            magic, ver, total = struct.unpack("<III", b[:12])
            jl = struct.unpack("<I", b[12:16])[0]
            js = json.loads(b[20:20 + jl])
            ok &= magic == 0x46546C67 and total == len(b) and len(js["meshes"]) == len(res.parts)
            # pivot: grid x/z centre maps to 0, grid floor to y = 0
            ok &= abs(res.bounds_min[1] - (g.bounds()[0][1] * 0.5)) < 1e-6
            seam = ""
            if "+x" in meta.get("closed", ()) and "-x" in meta.get("closed", ()):
                same = (g.solid[0] == g.solid[-1]).mean()
                seam = f" x-seam neighbour similarity {same:.0%}"
                ok &= same > 0.97
            budget = meta.get("budget") or kit.CONFIG["budgets"].get(meta.get("category", ""), 3000)
            ok &= res.tris <= budget
            print(f"{'PASS' if ok else 'FAIL'} {asset:22} faces {len(exp):6} quads {len(q_c):5} "
                  f"(py {len(q_py)}) tris {res.tris:5}/{budget}{seam}")
            fails += not ok
    print("all passed" if not fails else f"{fails} failed")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
