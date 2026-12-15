"""Seal meshes merged per island cell (pass 7, holes7: phone cost).

compose/seal.py closes the open sides with hundreds of small seal pieces (banks, terrace ends, rock courses, plugs):
Crystal had 980, +37% MeshParts over main. Every seal is a shared-atlas piece without collision, streamed with its
128-stud massif cell, so nothing is lost by drawing all the seals of one cell and one palette as a single mesh:
merge() bakes them, as placed (yaw and zfight nudge included), into T_Seal_Cell_<Island>_<cx>_<cz>_<palette>_<k>
(one kit entry and GLB each, the palette's area atlas as its texture, at most CAP triangles a mesh), puts one piece per
mesh in _island.json and keeps the single seals under "sealPieces" (not spawned: layoutfmt reads only pieces, shell
and chunks). unmerge() puts them back; seal.seal() unmerges first, and the composer merges again after zfight and
seal.settle, so every tool that edits single seals (plug, settle, bank_collision) still sees them.

  python3 tools/voxel/compose/sealmerge.py Crystal          # merge (after a hand edit of the single seals)
  python3 tools/voxel/compose/sealmerge.py Crystal --undo   # single seals back
"""
from __future__ import annotations

import glob
import hashlib
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if __name__ == "__main__":
    sys.path.insert(0, os.path.dirname(HERE))

import numpy as np  # noqa: E402

from voxkit import export, glb, kit, palette as palmod, scene  # noqa: E402
from voxkit.mesher import MeshResult, Part  # noqa: E402
import zfight  # noqa: E402

CELL = 128
CAP = 19000          # triangles a mesh (the Roblox importer decimates over 20,000)
MERGED_NOTE = "seal cell (holes7)"
SEAL_NOTES = ("seal (holes7)",)
PREFIX = "T_Seal_Cell_"


def _pal_key(raw_pal: str | None, island_pal: str) -> str:
    return str(raw_pal or island_pal).lower()


def _entries_of(island: str) -> list[str]:
    return sorted(glob.glob(os.path.join(kit.KIT, "entries", f"{PREFIX}{island}_*.json")))


def unmerge(island: str, log=print) -> int:
    """Single seals back into the island file's pieces, merged pieces and their entries and meshes out."""
    path = zfight.island_files(island)[0]
    raw = json.load(open(path))
    keep = [pc for pc in raw.get("pieces") or [] if pc.get("note") != MERGED_NOTE]
    back = raw.pop("sealPieces", None) or []
    n_merged = len(raw.get("pieces") or []) - len(keep)
    raw["pieces"] = keep + back
    zfight.write_raws({path: raw})
    for e in _entries_of(island):
        name = os.path.basename(e)[:-5]
        for f in (e, os.path.join(kit.KIT, "meshes", f"{name}.glb")):
            if os.path.exists(f):
                os.remove(f)
    if n_merged or back:
        log(f"sealmerge {island}: {len(back)} single seals back from {n_merged} cell meshes")
    return len(back)


def merge(island: str, log=print) -> int:
    """Bake the island's seals into one mesh per (128-stud cell, palette, CAP triangles). Returns meshes written."""
    unmerge(island, log=lambda *_: None)
    index = kit.all_entries(include_examples=True)
    path = zfight.island_files(island)[0]
    raw = json.load(open(path))
    isl_pal = str(raw.get("palette") or f"{island}_A")
    seals = [pc for pc in raw.get("pieces") or [] if pc.get("note") in SEAL_NOTES]
    if not seals:
        return 0
    rest = [pc for pc in raw["pieces"] if pc.get("note") not in SEAL_NOTES]
    groups: dict = {}
    for pc in seals:
        cx, cz = int(np.floor(pc["p"][0] / CELL)), int(np.floor(pc["p"][2] / CELL))
        groups.setdefault((cx, cz, _pal_key(pc.get("palette"), isl_pal)), []).append(pc)
    meshes = {}
    atlas = None
    out_pieces = []
    for (cx, cz, pal), pcs in sorted(groups.items()):
        raw_pal = next((pc["palette"] for pc in pcs if pc.get("palette")), None)   # None: the island's palette
        anchor = np.array([cx * CELL + CELL / 2, 0.0, cz * CELL + CELL / 2])
        chunks, cur, cur_t = [], [], 0
        for pc in pcs:
            e = index.get(pc["kit"])
            if e is None or not (e.get("files") or {}).get("glb"):
                raise RuntimeError(f"sealmerge: {pc['kit']} is not built")
            atlas = atlas or e.get("atlas")
            t = int(e["tris"])
            if cur and cur_t + t > CAP:
                chunks.append(cur)
                cur, cur_t = [], 0
            cur.append(pc)
            cur_t += t
        if cur:
            chunks.append(cur)
        for k, chunk in enumerate(chunks):
            P, N, UV, I = [], [], [], []
            base = 0
            for pc in chunk:
                kid = pc["kit"]
                if kid not in meshes:
                    g = glb.read(os.path.join(kit.REPO, index[kid]["files"]["glb"]))
                    meshes[kid] = g["meshes"]
                R = scene._rot(pc.get("yaw", 0))
                p = np.asarray(pc["p"], float) - anchor
                for m in meshes[kid]:
                    P.append(m["positions"] @ R.T + p)
                    N.append(m["normals"] @ R.T)
                    UV.append(m["uvs"])
                    I.append(m["indices"].astype(np.int64) + base)
                    base += len(m["positions"])
            P = np.concatenate(P).astype(np.float32)
            N = np.concatenate(N).astype(np.float32)
            UV = np.concatenate(UV).astype(np.float32)
            I = np.concatenate(I).astype(np.uint32)
            ntri = len(I) // 3
            sx = f"{'m' if cx < 0 else ''}{abs(cx)}"
            sz = f"{'m' if cz < 0 else ''}{abs(cz)}"
            name = f"{PREFIX}{island}_{sx}_{sz}_{pal}_{k}"
            part = Part(name, "SmoothPlastic", True, None, np.zeros((ntri // 2, 7), np.int32))
            part.positions, part.normals, part.uvs, part.indices = P, N, UV, I
            lo, hi = P.min(0), P.max(0)
            res = MeshResult([part], 4, (1024, 1024), 1.0, (0, 0, 0), lo, hi, mode="shared")
            gpath = os.path.join(kit.KIT, "meshes", f"{name}.glb")
            os.makedirs(os.path.dirname(gpath), exist_ok=True)
            export.write_glb(gpath, res, palmod.load(pal), None, name, embed=False)
            size = [round(float(v), 4) for v in (hi - lo)]
            centre = [round(float(v), 4) for v in (lo + hi) / 2]
            entry = {
                "name": name, "kitId": name, "def": "tools/voxel/compose/sealmerge.py", "variant": None,
                "group": "terrain", "category": "trim", "example": False, "tier": "T", "texture": "shared",
                "textureReason": "merged seals (shared area atlas)", "tags": ["terrain", "seal", "merged"],
                "solid": False, "island": island, "palettes": [pal], "voxelSize": 1.0,
                "voxels": [int(np.ceil(v)) for v in (hi - lo)], "span": int(np.ceil((hi - lo).max())),
                "footprintStuds": size, "meshSizeStuds": size,
                # authored anchor-local (the anchor is the piece's p, the cell centre at y 0)
                "pivotOffset": [round(-c, 4) for c in centre], "groundY": None, "closedSides": [],
                "tris": ntri, "budget": CAP, "overBudget": ntri > CAP, "voxelCount": 0, "roles": [],
                "atlas": atlas or {"width": 1024, "height": 1024, "texelsPerVoxel": 4},
                "parts": [{"name": name, "material": "SmoothPlastic", "textured": True, "tris": ntri,
                           "transparency": 0.0, "role": None, "size": size, "centre": centre, "colour": None}],
                "collision": [], "collisionMode": "none", "collisionLimit": 0, "sockets": None,
                "seals": len(chunk),
                "files": {"glb": os.path.relpath(gpath, kit.REPO)},
                "glbHash": hashlib.sha1(open(gpath, "rb").read()).hexdigest()[:16],
                "geometryHash": hashlib.sha1(P.tobytes() + UV.tobytes()).hexdigest()[:16],
            }
            with open(os.path.join(kit.KIT, "entries", f"{name}.json"), "w") as f:
                json.dump(entry, f, indent=1)
                f.write("\n")
            q = {"kit": name, "p": [float(v) for v in anchor], "yaw": 0, "solid": False, "class": "border",
                 "role": "seal", "note": MERGED_NOTE}
            if raw_pal:
                q["palette"] = raw_pal
            out_pieces.append(q)
    raw["pieces"] = rest + out_pieces
    raw["sealPieces"] = seals
    zfight.write_raws({path: raw})
    log(f"sealmerge {island}: {len(seals)} seals into {len(out_pieces)} cell meshes "
        f"({len(groups)} cells and palettes)")
    return len(out_pieces)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    for isl in args:
        if "--undo" in sys.argv:
            unmerge(isl)
        else:
            merge(isl)
    m = kit.manifest()
    kit.write_layout_modules()
    print(f"manifest: {len(m['assets'])} pieces")


if __name__ == "__main__":
    main()
