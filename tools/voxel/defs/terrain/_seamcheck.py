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
                mod = kit.load_def(d)
                meta = dict(mod.META)
                W, H, D = meta["size"](p, 32) if callable(meta["size"]) else meta["size"]
                seed = kit._seed(asset)
                g = VoxelGrid(W, H, D, seed=seed)
                mod.build(g, kit.Ctx(asset, p, 0.5, 32, np.random.default_rng(seed), seed))
                return g.solid
    raise KeyError(asset)


def check(label, a, b):
    ok = a.shape == b.shape and (a == b).all()
    print(("ok   " if ok else "FAIL ") + label + ("" if ok else f"  mismatch {int((a != b).sum())} of {a.size}"))
    return ok


bad = 0


def families():
    for H in (8, 16, 24):
        yield f"cliff H{H}", f"T_Cliff_Straight_H{H}_", f"T_Cliff_CornerOut_H{H}_", f"T_Cliff_CornerIn_H{H}_", "AB", True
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
print("seam failures:", bad)
sys.exit(1 if bad else 0)
