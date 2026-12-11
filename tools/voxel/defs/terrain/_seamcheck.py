#!/usr/bin/env python3
"""Check that corner and straight pieces carry identical profiles where they meet (cliffs, terraces, rim).
  python3 tools/voxel/defs/terrain/_seamcheck.py
Slices are compared as solid-voxel masks on the shared boundary plane, after applying the piece's yaw."""
import os, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import _scene  # noqa: E402
from voxkit import kit, mesher  # noqa: E402
from voxkit.grid import VoxelGrid  # noqa: E402


def grid(asset):
    for d in kit.list_defs():
        for a, p in kit.expand(d):
            if a == asset:
                return kit.build_grid(d, asset, p)[0].solid
    raise KeyError(asset)


def check(label, a, b):
    ok = a.shape == b.shape and (a == b).all()
    print(("ok   " if ok else "FAIL ") + label + ("" if ok else f"  mismatch {int((a != b).sum())} of {a.size}"))
    return ok


bad = 0


def families():
    for H in (8, 16, 24):
        yield f"cliff H{H}", f"T_Cliff_Straight_H{H}_", f"T_Cliff_CornerOut_H{H}_", f"T_Cliff_CornerIn_H{H}_", "AB", True
    for H in (32, 48):
        yield f"cliff H{H}", f"T_Cliff_Straight_H{H}_", f"T_Cliff_CornerOut_H{H}_", f"T_Cliff_CornerIn_H{H}_", "AB", True
    for H in (8, 12):
        yield f"terrace +{H}", f"T_Terrace{H}_Edge_Straight_", f"T_Terrace{H}_CornerOut_", f"T_Terrace{H}_CornerIn_", "AB", True
    yield "terrace", "T_Terrace_Edge_Straight_", "T_Terrace_CornerOut_", "T_Terrace_CornerIn_", "AB", True
    yield "rim", "T_Ground_Edge_Straight_", "T_Ground_Edge_CornerOut_", "T_Ground_Edge_CornerIn_", "ABC", False


for name, sp, op, ip, vs, wall in families():
    for sv in vs:
        S = grid(sp + sv)
        bad += not check(f"{name} straight{sv}: both ends equal", S[0], S[-1])
        D = S.shape[2]
        for ov in ("AB"):
            O = grid(op + ov)
            bad += not check(f"{name} outer{ov} +x | straight{sv}", O[-1, :, :], S[0, :, :O.shape[2]])
            bad += not check(f"{name} outer{ov} +z | straight{sv} turned", O[:, :, -1], S[0, :, :O.shape[0]].T)
        for iv in ("AB"):
            I = grid(ip + iv)
            if wall:
                bad += not check(f"{name} inner{iv} +x | straight{sv}", I[-1, :, I.shape[2] - D:], S[0])
                bad += not check(f"{name} inner{iv} +x void", I[-1, :, :I.shape[2] - D], np.zeros_like(I[-1, :, :I.shape[2] - D]))
                bad += not check(f"{name} inner{iv} -z | straight{sv} turned", I[:D, :, 0], S[0, :, ::-1].T)
                bad += not check(f"{name} inner{iv} -z void", I[D:, :, 0], np.zeros_like(I[D:, :, 0]))
            else:
                bad += not check(f"{name} inner{iv} +x | straight{sv}", I[-1], S[0])
                bad += not check(f"{name} inner{iv} -z | straight{sv} turned", I[:, :, 0], S[0, :, ::-1].T)
# 64-wide cliffs: each end slice must equal the 16-wide straight's end slice (stud level; the 0.5-stud H24 is pooled 2x2)
def stud(a):
    if a.shape[0] % 2 == 0 and a.shape[1] % 2 == 0 and a.shape[0] > 40:
        return a.reshape(a.shape[0] // 2, 2, a.shape[1] // 2, 2).mean(axis=(1, 3)) >= 0.5
    return a


for H in (24, 48):
    ref = grid(f"T_Cliff_Straight_H{H}_A")[0]
    ref = stud(ref) if H == 24 else ref
    for v in "ABCD":
        L = grid(f"T_Cliff_Straight_64_H{H}_{v}")
        r = ref
        if r.shape != L[0].shape:  # fine-grid H24 reference: compare the stud-level (rows, depth) footprint
            r = ref[:L[0].shape[0], :L[0].shape[1]]
        bad += not check(f"cliff 64 H{H} {v}: -x end | 16-wide", L[0], r)
        bad += not check(f"cliff 64 H{H} {v}: +x end | 16-wide", L[-1], r)
print("seam failures:", bad)
sys.exit(1 if bad else 0)
