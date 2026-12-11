#!/usr/bin/env python3
"""Validate built kit pieces (world_spec 2.1, 2.2, 2.4, 2.7, 6.2), per tier. Exit code 1 on any failure.

  python3 tools/voxel/validate_kit.py                  # every piece in assets/kit/entries
  python3 tools/voxel/validate_kit.py nature           # one defs group
  python3 tools/voxel/validate_kit.py N_Tree_Puff_M    # a def or piece (KitId prefix)
  python3 tools/voxel/validate_kit.py --examples       # the reference examples instead
  python3 tools/voxel/validate_kit.py --fast           # skip the rebuild checks (mesher, freshness)

Per piece:
  naming    KitId = <Prefix>_<Name>[_<Size>][_<Variant A-D>], prefix matches its defs group (6.2)
  tier      voxel is 0.25 (F), 0.5 (S) or 1.0 (T); META tier and voxel agree
  span      longest axis: F 8 to 32 voxels, S 16 to 80; T, terrain, landmarks and tileable pieces exempt (2.1)
  grid      footprint whole studs on S and T, multiples of 0.5 on F; every vertex on the tier lattice (2.2)
  pivot     base centre: nothing below y = 0, nothing outside the footprint, the art touches y = 0 (2.2)
  budget    triangles within the piece budget and the hard cap (6.3)
  colour    every role resolves in every palette the piece lists; non-Neon parts carry atlas UVs; shared-atlas
            triangles stay inside one role swatch (2.3, 2.7)
  neon      no Neon face over 16 square studs; Neon at most 2 percent of the surface (2.4)
  collision collision boxes present for solid pieces, at most the limit (6.1)
  mesher    (rebuild) C and Python meshers agree and every visible voxel face is covered exactly once
  fresh     (rebuild) the committed GLB matches the def: otherwise rerun build.py
"""
from __future__ import annotations

import argparse
import json
import os
import sys

import numpy as np


# Builds must not depend on Python's per-process string hashing (a def that used hash(str) once produced different
# textures on every run), so every kit tool re-executes itself with a fixed hash seed.
if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from voxkit import glb, kit, mesher, palette as palmod, roles as R  # noqa: E402

EPS = 1e-3
SPAN = {"F": (8, 32), "S": (16, 80)}


def on_lattice(v: np.ndarray, step: float) -> bool:
    q = v / step
    return bool(np.all(np.abs(q - np.round(q)) < EPS))


def face_set(quads):
    s = set()
    for q in quads:
        d, sl, u0, v0, du, dv = (int(x) for x in q[:6])
        for u in range(u0, u0 + du):
            for v in range(v0, v0 + dv):
                key = (d, sl, u, v)
                if key in s:
                    raise ValueError(f"overlapping quads at {key}")
                s.add(key)
    return s


def expected_faces(mask, occ, closed_bits):
    out = set()
    dims = mask.shape
    for d in range(6):
        a, sg = d // 2, (1 if d % 2 == 0 else -1)
        ua, va = (a + 1) % 3, (a + 2) % 3
        m = np.transpose(mask, (a, ua, va))
        o = np.transpose(occ, (a, ua, va))
        for s, u, v in zip(*np.nonzero(m)):
            t = s + sg
            vis = (not ((closed_bits >> d) & 1)) if (t < 0 or t >= dims[a]) else (not o[t, u, v])
            if vis:
                out.add((d, int(s), int(u), int(v)))
    return out


def find_def(e):
    path = os.path.join(kit.REPO, e["def"])
    for ref in kit.list_defs(include_examples=True):
        if os.path.abspath(ref.path) == os.path.abspath(path):
            return ref
    return None


def check_piece(e: dict, deep: bool = True) -> tuple[list[str], list[str]]:
    fails, warns = [], []
    kid, voxel = e["kitId"], float(e["voxelSize"])
    tier = kit.TIER_OF.get(voxel)
    ref = find_def(e)
    meta = kit.load_def(ref).META if ref else {}
    assembly = (ref is not None and "size" not in meta) or "landmark_piece" in e.get("tags", [])
    if assembly:
        # landmark pieces: built by their group driver with vertices relative to the landmark's anchor, so the
        # def rebuild, tier and per-piece pivot rules do not apply; the driver validates the assembly
        ref = None
    group = e.get("group") or (ref.group if ref else None)

    m = kit.KITID.match(kid)
    if not m:
        fails.append("KitId must be <Prefix>_<Name>[_<Size>][_<Variant>] with a world_spec 6.2 prefix")
    elif not e.get("example") and group and kit.PREFIXES[m.group(1)] != group:
        fails.append(f"prefix {m.group(1)}_ belongs in defs/{kit.PREFIXES[m.group(1)]}/, not defs/{group}/")
    if e.get("variant") and kid.rsplit("_", 1)[-1] not in ("A", "B", "C", "D"):
        warns.append(f"variant {e['variant']!r}: spec 6.2 suffixes are A to D (island names fine for G_GateArch_<Island>)")
    if tier is None:
        if assembly:
            warns.append(f"assembly piece at voxel {voxel} (landmark far/LOD meshes may use coarser voxels)")
            return fails, warns
        fails.append(f"voxel {voxel} is not a tier size (0.25, 0.5, 1.0)")
        return fails, warns
    if meta.get("tier") and meta["tier"] != tier:
        fails.append(f"META tier {meta['tier']} but voxel {voxel} is tier {tier}")

    W, H, D = e["voxels"]
    span = max(W, H, D)
    exempt = tier == "T" or group in ("terrain", "landmarks") or any(str(t).startswith("tileable") for t in e.get("tags", [])) \
        or "exempt-span" in e.get("tags", [])
    if not exempt:
        lo, hi = SPAN[tier]
        if not lo <= span <= hi:
            fails.append(f"span {span} voxels outside {lo} to {hi} for tier {tier} (2.1): change tier or size")
    unit = 0.5 if tier == "F" else 1.0
    for n, v in (("W", W), ("D", D)):
        if not on_lattice(np.array([v * voxel]), unit):
            fails.append(f"footprint {n} = {v * voxel:g} studs is not a multiple of {unit:g} (make it even)")
    if e["tris"] > e["budget"]:
        fails.append(f"{e['tris']} tris > budget {e['budget']}")
    if e["tris"] > kit.CONFIG["budgets"]["hardCap"]:
        fails.append(f"{e['tris']} tris > hard cap {kit.CONFIG['budgets']['hardCap']}")

    # colour roles resolve in every palette the piece lists
    roles = e.get("roles")
    if roles is None and ref is not None:
        g, *_ = kit.build_grid(ref, kid, dict(kit.expand(ref)).get(kid, {}))
        roles = g.roles[1:]
    for pal in e["palettes"]:
        try:
            p = palmod.load(pal)
        except FileNotFoundError:
            fails.append(f"palette {pal} not found")
            continue
        missing = [r for r in roles or [] if not _resolves(p, r)]
        if missing:
            fails.append(f"roles missing from palette {pal}: {missing}")
    if e.get("texture") == "shared":
        bad = [r for r in roles or [] if not R.is_known(r)]
        if bad:
            fails.append(f"shared-atlas piece uses roles with no atlas slot: {bad}")

    files = e.get("files", {})
    gpath = os.path.join(kit.REPO, files.get("glb", ""))
    if not files.get("glb") or not os.path.exists(gpath):
        fails.append("missing GLB: run build.py")
        return fails, warns
    cols = e.get("collision")
    if cols is None:
        warns.append("no collision boxes in the entry (built by an older build.py)")
    elif e.get("collisionMode", "kit") != "kit":
        if cols:
            fails.append(f"collisionMode {e['collisionMode']} but the entry has {len(cols)} boxes: rebuild")
    elif e.get("solid") and not cols:
        fails.append("solid piece has no collision boxes")
    elif len(cols) > e.get("collisionLimit", kit.CONFIG["maxCollisionBoxes"]) and "walkable" not in e.get("tags", []):
        fails.append(f"{len(cols)} collision boxes > {e.get('collisionLimit', kit.CONFIG['maxCollisionBoxes'])} "
                     "(META max_col_boxes, or collision 'layout' / 'none')")

    g = glb.read(gpath)
    allpos = np.concatenate([mm["positions"] for mm in g["meshes"]])
    if not on_lattice(allpos, voxel):
        badv = allpos[np.any(np.abs(allpos / voxel - np.round(allpos / voxel)) > EPS, axis=1)][:2]
        fails.append(f"vertices off the {voxel:g}-stud lattice, e.g. {badv.tolist()}")
    fx, fz = W * voxel, D * voxel
    if not assembly:
        if allpos[:, 1].min() < -EPS:
            fails.append(f"geometry below the pivot (min y {allpos[:, 1].min():g})")
        elif allpos[:, 1].min() > EPS and "floating" not in e.get("tags", []):
            warns.append(f"art does not touch the ground (min y {allpos[:, 1].min():g}); tag 'floating' if intended")
        if np.abs(allpos[:, 0]).max() > fx / 2 + EPS or np.abs(allpos[:, 2]).max() > fz / 2 + EPS:
            fails.append("geometry outside the footprint")
    surface = neon_area = 0.0
    for mm in g["meshes"]:
        tri = mm["indices"].reshape(-1, 3)
        p = mm["positions"]
        a = np.linalg.norm(np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]]), axis=1) / 2
        surface += a.sum()
        if mm["neon"]:
            neon_area += a.sum()
            quads = a.reshape(-1, 2).sum(1)  # the mesher emits 2 triangles per quad, in order
            if len(quads) and quads.max() > 16 + EPS:
                fails.append(f"{mm['name']}: Neon face of {quads.max():g} sq studs > 16")
            continue
        if not mm["textured"]:
            (fails if e.get("texture") == "shared" else warns).append(
                f"{mm['name']}: flat colour (no atlas UVs) on a non-Neon part")
            continue
        if e.get("texture") == "shared":
            px = mm["uvs"][tri] * R.ATLAS
            sw = np.floor(px / R.SWATCH)
            same = np.all(sw == sw[:, :1, :], axis=(1, 2))
            if not same.all():
                fails.append(f"{mm['name']}: {int((~same).sum())} triangles span two atlas swatches")
    if surface and neon_area / surface > 0.02:
        warns.append(f"Neon is {100 * neon_area / surface:.1f}% of the surface (2.4 budget is 2% per stage)")

    if deep and ref is not None:
        params = dict(kit.expand(ref)).get(kid)
        if params is None:
            fails.append("variant no longer in the def")
        else:
            grid, gmeta, _, gv = kit.build_grid(ref, kid, params)
            mask = grid.solid
            bits = sum(mesher.CLOSED_BITS[c] for c in gmeta.get("closed", ()))
            try:
                fc = face_set(mesher.greedy(mask, mask, bits))
                fp = face_set(mesher._greedy_py(mask, mask, bits))
                if not (fc == fp == expected_faces(mask, mask, bits)):
                    fails.append("mesher: C and Python disagree or faces missing")
            except ValueError as ex:
                fails.append(f"mesher: {ex}")
            again = kit.build_asset(ref, kid, params, write=False)
            if again["geometryHash"] != e["geometryHash"]:
                fails.append("mesh is out of date with the def: rerun build.py")
            elif e.get("texture", "unique") == "unique" and again["textureHash"] != e.get("textureHash"):
                stale = sorted(p for p in again["textureHash"] if again["textureHash"][p] != (e.get("textureHash") or {}).get(p))
                fails.append(f"textures out of date with the def ({', '.join(stale)}): rerun build.py")
    return fails, warns


def _resolves(p, role) -> bool:
    try:
        p.rgb(role)
        return True
    except KeyError:
        return False


def run(names=None, examples: bool = False, deep: bool = True, quiet: bool = False) -> int:
    ents = kit.all_entries(include_examples=examples)
    if examples:
        ents = {k: e for k, e in ents.items() if e.get("example")}
    def group(e):
        if e.get("group"):
            return e["group"]
        parts = e.get("def", "").split("/")
        return parts[3] if len(parts) > 4 and parts[2] == "defs" else "misc"

    for e in ents.values():
        e.setdefault("group", group(e))
    sel = [e for k, e in ents.items() if not names or e.get("group") in names or any(k.startswith(n) for n in names)]
    # island far LODs (build.py farlod) are generated from layouts, not kit pieces: checked by budget only
    far_fail = 0
    for e in [e for e in sel if e.get("group") == "farlod"]:
        sel.remove(e)
        if e.get("overBudget"):
            print(f"FAIL {e['name']:28} far LOD {e['tris']} tris > target {e['budget']}")
            far_fail += 1
        elif not quiet:
            print(f"PASS {e['name']:28} far LOD {e['tris']} tris")
    if not sel:
        print("nothing built matches; run build.py first")
        return 1
    nfail = far_fail
    for e in sel:
        fails, warns = check_piece(e, deep)
        nfail += bool(fails)
        tag = "FAIL" if fails else ("WARN" if warns else "PASS")
        if fails or not quiet:
            print(f"{tag} {e['kitId']:28} {kit.TIER_OF.get(e['voxelSize'], '?')} {e['tris']:>5}/{e['budget']:<5}")
            for f in fails:
                print(f"     x {f}")
            if not quiet:
                for w in warns:
                    print(f"     ! {w}")
    print(f"{len(sel)} pieces, {nfail} failed")
    return nfail


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*")
    ap.add_argument("--examples", action="store_true")
    ap.add_argument("--fast", action="store_true")
    ap.add_argument("--quiet", action="store_true", help="only print failures")
    a = ap.parse_args()
    sys.exit(1 if run(a.names, a.examples, not a.fast, a.quiet) else 0)


if __name__ == "__main__":
    main()
