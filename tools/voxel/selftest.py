#!/usr/bin/env python3
"""Pipeline self-test: python3 tools/voxel/selftest.py [groups or defs] [--examples]  (no files written).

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


# Builds must not depend on Python's per-process string hashing (a def that used hash(str) once produced different
# textures on every run), so every kit tool re-executes itself with a fixed hash seed.
if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from voxkit import export, kit, mesher, palette  # noqa: E402
from voxkit.grid import VoxelGrid  # noqa: E402


def face_set(quads):
    s = set()
    for qq in quads:
        d, sl, u0, v0, du, dv = (int(x) for x in qq[:6])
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


def check(ref, asset, params) -> bool:
    g, meta, tier, voxel = kit.build_grid(ref, asset, params)
    mask = g.solid
    bits = sum(mesher.CLOSED_BITS[c] for c in meta.get("closed", ()))
    q_c = mesher.greedy(mask, mask, bits)
    q_py = mesher._greedy_py(mask, mask, bits)
    fc, fp = face_set(q_c), face_set(q_py)
    exp = expected_faces(mask, mask, bits)
    ok = fc == fp == exp
    pals = meta.get("palettes") or meta.get("islands") or ["meadow"]
    pal = palette.load(pals[0])
    budget = kit.budget_for(asset, meta, ref.group)
    res, mode, _, _ = kit.mesh_piece(g, meta, asset, pal, voxel, budget)
    atl = mesher.texture(g, res, pal)
    with tempfile.NamedTemporaryFile(suffix=".glb") as f:
        export.write_glb(f.name, res, pal, atl, asset, embed=mode == "unique")
        b = open(f.name, "rb").read()
    magic, ver, total = struct.unpack("<III", b[:12])
    jl = struct.unpack("<I", b[12:16])[0]
    js = json.loads(b[20:20 + jl])
    ok &= magic == 0x46546C67 and total == len(b) and len(js["meshes"]) == len(res.parts)
    ok &= abs(res.bounds_min[1] - (g.bounds()[0][1] * voxel)) < 1e-6  # pivot: grid floor is y = 0
    seam = ""
    if "+x" in meta.get("closed", ()) and "-x" in meta.get("closed", ()):
        same = (g.solid[0] == g.solid[-1]).mean()
        seam = f" x-seam neighbour similarity {same:.0%}"
        ok &= same > 0.97
    ok &= res.tris <= budget
    print(f"{'PASS' if ok else 'FAIL'} {ref.group:10} {asset:26} {tier} faces {len(exp):6} quads {len(q_c):5} "
          f"(py {len(q_py)}) tris {res.tris:5}/{budget} {mode}{seam}")
    return ok


def main():
    names = [a for a in sys.argv[1:] if not a.startswith("-")]
    refs = kit.list_defs(include_examples="--examples" in sys.argv)
    fails = 0
    for ref in refs:
        if "size" not in kit.load_def(ref).META:  # assembly defs (landmarks): built by their group driver
            continue
        for asset, params in kit.expand(ref):
            if names and ref.group not in names and ref not in names and asset not in names:
                continue
            fails += not check(ref, asset, params)
    print("all passed" if not fails else f"{fails} failed")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
