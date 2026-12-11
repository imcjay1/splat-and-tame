"""Kit pipeline: builder module -> voxel grid -> mesh -> textures per palette -> GLB/PNG/preview -> kit entry.

Every asset writes its own entry file (assets/kit/entries/<Name>.json) so many agents can build in parallel without
touching the same file; `manifest()` merges the entries into assets/kit/manifest.json.
"""
from __future__ import annotations

import hashlib
import importlib.util
import json
import os
import time
import zlib
from dataclasses import dataclass

import numpy as np
from PIL import Image

from . import export, mesher, palette as palmod, render
from .grid import VoxelGrid

TOOLS = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # tools/voxel
REPO = os.path.dirname(os.path.dirname(TOOLS))
DEFS = os.path.join(TOOLS, "defs")
KIT = os.path.join(REPO, "assets", "kit")
CONFIG = json.load(open(os.path.join(TOOLS, "kit_config.json")))


@dataclass
class Ctx:
    """What a builder gets besides the grid."""
    name: str
    params: dict
    voxel: float
    tile: int
    rng: np.random.Generator
    seed: int

    def studs(self, n: float) -> int:
        """Studs -> whole voxels at the current voxel size (for builders that must keep a stud size)."""
        return max(1, int(round(n / self.voxel)))


def load_def(name: str):
    path = os.path.join(DEFS, f"{name}.py")
    spec = importlib.util.spec_from_file_location(f"voxdefs.{name}", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)  # type: ignore[union-attr]
    return mod


def list_defs() -> list[str]:
    return sorted(f[:-3] for f in os.listdir(DEFS) if f.endswith(".py") and not f.startswith("_"))


def expand(def_name: str) -> list[tuple[str, dict]]:
    """A def with META['variants'] becomes one asset per variant (Name_A, Name_B ...), each its own mesh."""
    mod = load_def(def_name)
    meta = mod.META
    variants = meta.get("variants")
    if not variants:
        return [(meta.get("name", def_name), {})]
    return [(f"{meta.get('name', def_name)}_{k}", dict(v, variant=k)) for k, v in variants.items()]


def _seed(name: str) -> int:
    return zlib.crc32(name.encode()) & 0x7FFFFFFF


def build_asset(def_name: str, asset_name: str, params: dict, voxel: float | None = None,
                palettes: list[str] | None = None, obj: bool = False, preview_size: int | None = None,
                write: bool = True) -> dict:
    t0 = time.perf_counter()
    mod = load_def(def_name)
    meta = dict(mod.META)
    meta.update(params.get("meta", {}))
    voxel = voxel or CONFIG["voxelSize"]
    tile = CONFIG["tileVoxels"]
    W, H, D = meta["size"](params, tile) if callable(meta["size"]) else meta["size"]
    seed = _seed(asset_name) + int(params.get("seed", 0))
    g = VoxelGrid(W, H, D, seed=seed)
    ctx = Ctx(asset_name, params, voxel, tile, np.random.default_rng(seed), seed)
    mod.build(g, ctx)
    t_build = time.perf_counter() - t0

    pals = palettes or meta.get("islands") or ["meadow"]
    primary = palmod.load(pals[0])
    t1 = time.perf_counter()
    res = mesher.mesh(g, primary.materials, voxel, closed=tuple(meta.get("closed", ())),
                      k=CONFIG.get("texelsPerVoxel", 4), name=asset_name)
    t_mesh = time.perf_counter() - t1

    t2 = time.perf_counter()
    atlases = {p: mesher.bake(g, res, palmod.load(p), ao=CONFIG.get("ao", True)) for p in pals}
    t_bake = time.perf_counter() - t2

    budget = meta.get("budget") or CONFIG["budgets"].get(meta.get("category", ""), CONFIG["budgets"]["default"])
    over = res.tris > budget or res.tris > CONFIG["budgets"]["hardCap"]

    files = {}
    t_render = 0.0
    if write:
        for sub in ("meshes", "textures", "previews", "entries"):
            os.makedirs(os.path.join(KIT, sub), exist_ok=True)
        glb = os.path.join(KIT, "meshes", f"{asset_name}.glb")
        export.write_glb(glb, res, primary, atlases[pals[0]], asset_name)
        files["glb"] = os.path.relpath(glb, REPO)
        if obj:
            od = os.path.join(TOOLS, "build", asset_name)
            os.makedirs(od, exist_ok=True)
            Image.fromarray(atlases[pals[0]]).save(os.path.join(od, f"{asset_name}.png"))
            export.write_obj(os.path.join(od, f"{asset_name}.obj"), res, primary, f"{asset_name}.png")
        tr = time.perf_counter()
        # tileable pieces preview as a small tiled patch, meshed with every side open so the outer ends look solid;
        # the label still reports the real exported mesh's triangles
        pres, patl, offs = res, atlases, None
        if meta.get("preview_tile"):
            nx, nz = meta["preview_tile"]
            pres = mesher.mesh(g, primary.materials, voxel, closed=(), k=CONFIG.get("texelsPerVoxel", 4),
                               name=asset_name)
            patl = {p: mesher.bake(g, pres, palmod.load(p), ao=CONFIG.get("ao", True)) for p in pals}
            offs = [((i - (nx - 1) / 2) * W * voxel, 0, (j - (nz - 1) / 2) * D * voxel)
                    for i in range(nx) for j in range(nz)]
        for p, atl in atlases.items():
            if atl is not None:
                tp = os.path.join(KIT, "textures", f"{asset_name}__{p}.png")
                Image.fromarray(atl, "RGB").save(tp, optimize=True)
                files[f"texture:{p}"] = os.path.relpath(tp, REPO)
            img = render.render(pres, palmod.load(p), patl[p], size=preview_size or CONFIG["previewSize"],
                                label=f"{asset_name}  [{p}]  {res.tris} tris" + (f"  (tiled {nx}x{nz})" if offs else ""),
                                offsets=offs)
            pp = os.path.join(KIT, "previews", f"{asset_name}__{p}.png")
            img.save(pp, optimize=True)
            files[f"preview:{p}"] = os.path.relpath(pp, REPO)
        t_render = time.perf_counter() - tr

    # geometry hash: if it changes, the uploaded model/mesh id is stale; texture hash per palette likewise
    ghash = hashlib.sha1(np.ascontiguousarray(g.solid).tobytes() + repr((W, H, D, voxel, meta.get("closed"))).encode()).hexdigest()[:16]
    thash = {p: hashlib.sha1(a.tobytes()).hexdigest()[:16] for p, a in atlases.items() if a is not None}

    size_mesh = (res.bounds_max - res.bounds_min)
    centre = (res.bounds_max + res.bounds_min) / 2
    entry = {
        "name": asset_name,
        "def": f"tools/voxel/defs/{def_name}.py",
        "variant": params.get("variant"),
        "category": meta.get("category", "prop"),
        "tags": meta.get("tags", []),
        "island": meta.get("island", pals[0]),
        "palettes": pals,
        "voxelSize": voxel,
        "voxels": [W, H, D],
        "footprintStuds": [round(W * voxel, 4), round(H * voxel, 4), round(D * voxel, 4)],
        "meshSizeStuds": [round(float(x), 4) for x in size_mesh],
        # vector from the MeshPart's centre (Roblox puts it at the mesh bounds centre) to the asset's anchor, the
        # bottom centre of the full grid footprint. Set MeshPart.PivotOffset = CFrame.new(pivotOffset).
        "pivotOffset": [round(float(-centre[0]), 4), round(float(-centre[1]), 4), round(float(-centre[2]), 4)],
        "groundY": None if meta.get("ground_y") is None else round(meta["ground_y"] * voxel, 4),
        "closedSides": meta.get("closed", []),
        "tris": res.tris,
        "budget": budget,
        "overBudget": bool(over),
        "voxelCount": g.count(),
        "atlas": {"width": res.atlas_size[0], "height": res.atlas_size[1], "texelsPerVoxel": res.k},
        "parts": [{
            "name": p.name, "material": p.material, "textured": p.textured, "tris": p.tris,
            # MeshPart.Size and the part centre relative to the asset anchor (bottom centre of the footprint)
            "size": [round(float(x), 4) for x in (p.positions.max(0) - p.positions.min(0))],
            "centre": [round(float(x), 4) for x in (p.positions.max(0) + p.positions.min(0)) / 2],
            "transparency": p.transparency,
            "colour": None if p.textured else {pl: palmod.load(pl).hex(p.role) for pl in pals},
        } for p in res.parts],
        "geometryHash": ghash,
        "textureHash": thash,
        "files": files,
        "timings": {"build": round(t_build, 3), "mesh": round(t_mesh, 3), "bake": round(t_bake, 3),
                    "render": round(t_render, 3)},
    }
    if write:
        _merge_entry(entry)
    return entry


def _entry_path(name: str) -> str:
    return os.path.join(KIT, "entries", f"{name}.json")


def _merge_entry(entry: dict):
    """Keep upload ids from the previous entry while the hashes still match; drop them when the art changed."""
    path = _entry_path(entry["name"])
    old = json.load(open(path)) if os.path.exists(path) else {}
    up = old.get("roblox", {"model": None, "textures": {}})
    if up.get("model") and up["model"].get("geometryHash") != entry["geometryHash"]:
        up["model"] = None
    for p, t in list(up.get("textures", {}).items()):
        if t.get("textureHash") != entry["textureHash"].get(p):
            del up["textures"][p]
    entry["roblox"] = up
    with open(path, "w") as f:
        json.dump(entry, f, indent=2)
        f.write("\n")


def record_upload(name: str, kind: str, asset_id: str, palette: str | None = None, mesh_id: str | None = None,
                  operation: str | None = None):
    path = _entry_path(name)
    e = json.load(open(path))
    up = e.setdefault("roblox", {"model": None, "textures": {}})
    stamp = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    if kind == "model":
        up["model"] = {"assetId": str(asset_id), "meshId": mesh_id, "geometryHash": e["geometryHash"],
                       "operation": operation, "uploaded": stamp,
                       "file": e["files"]["glb"]}
    elif kind == "mesh":
        if not up.get("model"):
            raise SystemExit("record the model upload first")
        up["model"]["meshId"] = str(asset_id)
    elif kind == "image":
        up.setdefault("textures", {})[palette] = {"imageId": str(asset_id), "textureHash": e["textureHash"][palette],
                                                  "operation": operation, "uploaded": stamp,
                                                  "file": e["files"][f"texture:{palette}"]}
    else:
        raise SystemExit(f"unknown kind {kind}")
    with open(path, "w") as f:
        json.dump(e, f, indent=2)
        f.write("\n")


def manifest() -> dict:
    """Merge every entry into assets/kit/manifest.json: the one file Studio build scripts read."""
    ents = {}
    ed = os.path.join(KIT, "entries")
    for fn in sorted(os.listdir(ed)):
        if fn.endswith(".json"):
            e = json.load(open(os.path.join(ed, fn)))
            up = e.get("roblox") or {}
            model = up.get("model") or {}
            ents[e["name"]] = {
                "category": e["category"], "tags": e["tags"], "island": e["island"],
                "modelAssetId": model.get("assetId"), "meshId": model.get("meshId"),
                "textures": {p: (up.get("textures", {}).get(p) or {}).get("imageId") for p in e["palettes"]},
                "variants": e["palettes"],
                "voxelSize": e["voxelSize"], "voxels": e["voxels"],
                "sizeStuds": e["meshSizeStuds"], "footprintStuds": e["footprintStuds"],
                "pivotOffset": e["pivotOffset"], "groundY": e["groundY"],
                "tris": e["tris"],
                "parts": [dict({k: p[k] for k in ("name", "material", "textured", "transparency", "colour", "size", "centre")},
                               meshId=next((q.get("meshId") for q in (model.get("parts") or []) if q["name"] == p["name"]), None))
                          for p in e["parts"]],
                "glb": e["files"].get("glb"),
            }
    data = {
        "version": 1,
        "voxelSize": CONFIG["voxelSize"],
        "tileVoxels": CONFIG["tileVoxels"],
        "note": "Generated by tools/voxel/build.py from assets/kit/entries/*.json. Do not edit by hand. "
                "Axes: +Y up, front -Z. sizeStuds is the mesh bounds (MeshPart.Size); pivotOffset moves the pivot "
                "to the bottom centre of the footprint.",
        "assets": ents,
    }
    with open(os.path.join(KIT, "manifest.json"), "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    return data
