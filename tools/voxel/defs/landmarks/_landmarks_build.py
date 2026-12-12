#!/usr/bin/env python3
"""Build the island landmarks: pieces, far silhouette, assembly JSON, entries and distance previews.

  python3 tools/voxel/defs/landmarks/_landmarks_build.py                      # every landmark
  python3 tools/voxel/defs/landmarks/_landmarks_build.py L_GreatPuffTree      # one
  python3 tools/voxel/defs/landmarks/_landmarks_build.py --check              # in memory: tris, budgets, no files
  python3 tools/voxel/defs/landmarks/_landmarks_build.py --sheet              # also assets/kit/previews/landmarks_v2.png
  python3 tools/voxel/defs/landmarks/_landmarks_build.py --sheet-only         # rebuild the sheet from existing builds

Writes, per landmark L (all names are kit names, so build.py --manifest-only picks them up):
  assets/kit/meshes/L_<Piece>.glb, assets/kit/textures/L_<Piece>__<pal>.png, assets/kit/entries/L_<Piece>.json
  assets/kit/assemblies/L.json         pieces with offsets, far version, collision, walkable notes, streaming plan
  assets/kit/previews/L__<pal>.png     close / mid / far views with a 2 x 5 player block

Every piece's vertices are relative to the landmark anchor, so KitLoader.spawn(manifest, piece, palette, anchor)
with the same anchor CFrame for every piece assembles the landmark (each part lands at anchor * part.centre).
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
import pickle
import sys
import time
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, TOOLS)
sys.path.insert(0, HERE)

import numpy as np  # noqa: E402
from PIL import Image, ImageDraw  # noqa: E402

from voxkit import export, kit, mesher, palette as palmod  # noqa: E402
import _lmkit as lk  # noqa: E402
import _lmrender as lr  # noqa: E402

REPO = kit.REPO
KIT = kit.KIT
REL_DEF = "tools/voxel/defs/landmarks/"
ORDER = ["L_GreatPuffTree", "L_SugarloafSpire", "L_GlassCrown", "L_ThunderAnvil"]
PIECE_CAP = 10000       # kit hard cap per asset (Roblox decimates Open Cloud uploads over 20,000)
LANDMARK_TRIS = 30000   # world_spec 3.4: at most 30,000 triangles in at most 8 meshes
LANDMARK_MESHES = 8
FAR_TARGET = 900        # "a few hundred" triangles: the Persistent silhouette
CACHE = os.path.join(TOOLS, "build", "landmark_cache")   # per checkout (git-ignored), so two checkouts never mix caches


class Ctx:
    def __init__(self, name):
        self.name = name
        self.seed = zlib.crc32(name.encode()) & 0x7FFFFFFF


def load(name):
    spec = importlib.util.spec_from_file_location(f"lmdefs.{name}", os.path.join(HERE, f"{name}.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def load_palette(name, meta):
    """A kit palette with this landmark's material overrides (META["materials"], e.g. a Neon bolt role), so
    the override never leaks into the shared palette files."""
    import copy
    p = copy.copy(palmod.load(name))
    p.materials = {**p.materials, **meta.get("materials", {})}
    return p


def available():
    return [n for n in ORDER if os.path.exists(os.path.join(HERE, f"{n}.py"))]


def _entry(name, landmark, res, atlases, pals_l, g, mask, tags, files, extra):
    pal = pals_l[0]
    atlas = atlases[pal.name]
    pals = [p.name for p in pals_l]
    size = res.bounds_max - res.bounds_min
    centre = (res.bounds_max + res.bounds_min) / 2
    ghash = hashlib.sha1(np.ascontiguousarray(mask).tobytes() + repr((g.shape, g.voxel, tuple(g.lo))).encode()).hexdigest()[:16]
    thash = {n: hashlib.sha1(a.tobytes()).hexdigest()[:16] for n, a in atlases.items() if a is not None}
    vox = [int(round(s / g.voxel)) for s in size]
    return {
        "name": name,
        "def": f"{REL_DEF}{landmark}.py",
        "variant": None,
        "category": "landmark",
        "tags": tags,
        "island": pal.name,
        "palettes": pals,
        "voxelSize": g.voxel,
        "voxels": vox,
        "footprintStuds": [round(float(x), 4) for x in size],
        "meshSizeStuds": [round(float(x), 4) for x in size],
        # MeshPart centre -> landmark anchor (shared by every piece of the landmark)
        "pivotOffset": [round(float(-c), 4) for c in centre],
        "groundY": None,
        "closedSides": [],
        "tris": res.tris,
        "budget": PIECE_CAP,
        "overBudget": bool(res.tris > PIECE_CAP),
        "voxelCount": int(mask.sum()),
        "atlas": {"width": res.atlas_size[0], "height": res.atlas_size[1], "texelsPerVoxel": res.k},
        "parts": [{
            "name": p.name, "material": p.material, "textured": p.textured, "tris": p.tris,
            "size": [round(float(x), 4) for x in (p.positions.max(0) - p.positions.min(0))],
            "centre": [round(float(x), 4) for x in (p.positions.max(0) + p.positions.min(0)) / 2],
            "transparency": p.transparency,
            "colour": None if p.textured else {q.name: q.hex(p.role) for q in pals_l},
        } for p in res.parts],
        "geometryHash": ghash,
        "textureHash": thash,
        "files": files,
        "landmark": landmark,
        **extra,
    }


def _write_piece(name, landmark, res, atlases, pals_l, g, mask, tags, extra, write):
    """atlases: palette name -> atlas; pals_l: palettes, the first is primary (embedded in the GLB)."""
    pal = pals_l[0]
    atlas = atlases[pal.name]
    files = {}
    if write:
        for sub in ("meshes", "textures", "entries"):
            os.makedirs(os.path.join(KIT, sub), exist_ok=True)
        glb = os.path.join(KIT, "meshes", f"{name}.glb")
        export.write_glb(glb, res, pal, atlas, name)
        files["glb"] = os.path.relpath(glb, REPO)
        for q in pals_l:
            if atlases.get(q.name) is not None:
                tp = os.path.join(KIT, "textures", f"{name}__{q.name}.png")
                Image.fromarray(atlases[q.name], "RGB").save(tp, optimize=True)
                files[f"texture:{q.name}"] = os.path.relpath(tp, REPO)
            files[f"preview:{q.name}"] = f"assets/kit/previews/{landmark}__{q.name}.png"
    e = _entry(name, landmark, res, atlases, pals_l, g, mask, tags, files, extra)
    if write:
        kit._merge_entry(e)
    return e


def build(name, write=True, verbose=True):
    t0 = time.perf_counter()
    mod = load(name)
    meta = mod.META
    ctx = Ctx(name)
    out = mod.build(ctx)
    pals_l = [load_palette(n, meta) for n in meta.get("palettes", [meta.get("palette")])]
    pal = pals_l[0]
    g: lk.LGrid = out["mass"]
    filled = lk.fill_cavities(g)
    t_build = time.perf_counter() - t0
    pieces, meshes = [], []  # meshes: (res, atlas) for previews
    problems = []

    def do(grid, pname, mask, tags, occ=None, k=4):
        res = lk.mesh_piece(grid, mask, pal.materials, f"{name}_{pname}", k=k, occ_extra=occ)
        problems.extend(validate_piece(grid, mask, res, f"{name}_{pname}", pal, occ))
        atl = {q.name: mesher.bake(grid, res, q, ao=True) for q in pals_l}
        atlas = atl[pal.name]
        e = _write_piece(f"{name}_{pname}", name, res, atl, pals_l, grid, mask, tags,
                         {"piece": pname, "assembly": f"assets/kit/assemblies/{name}.json"}, write)
        meshes.append((res, atl))
        return e, res

    for pname in g.pieces[1:]:
        m = g.piece_mask(pname)
        if not m.any():
            continue
        e, res = do(g, pname, m, ["landmark", "landmark_piece"])
        pieces.append(e)
    for d in out.get("detail", []):
        occ = lk.upsample_occ(g, d)
        lk.fill_cavities(d)
        for pname in d.pieces[1:]:
            m = d.piece_mask(pname)
            if not m.any():
                continue
            e, res = do(d, pname, m, ["landmark", "landmark_piece", "detail"], occ=occ)
            pieces.append(e)

    # far silhouette: coarse blocks, one textured part, no Neon
    fcfg = out.get("far", {})
    fg = lk.far_grid(g, fcfg.get("block", 4), threshold=fcfg.get("threshold", 0.3), min_y=fcfg.get("min_y"),
                     skip_roles=tuple(fcfg.get("skip", ("glow",))))
    for fn in fcfg.get("post", []):
        fn(fg)
    lk.fill_cavities(fg)
    fres = lk.mesh_piece(fg, fg.solid, {}, f"{name}_Far", k=fcfg.get("k", 2))
    fatl = {q.name: mesher.bake(fg, fres, q, ao=True) for q in pals_l}
    fatlas = fatl[pal.name]
    problems.extend(validate_piece(fg, fg.solid, fres, f"{name}_Far", pal, None))
    far = _write_piece(f"{name}_Far", name, fres, fatl, pals_l, fg, fg.solid, ["landmark", "landmark_far"],
                       {"piece": "Far", "assembly": f"assets/kit/assemblies/{name}.json"}, write)

    lod_tris = sum(p["tris"] for p in pieces)
    lod_meshes = sum(len(p["parts"]) for p in pieces)
    bb_lo = np.min([np.array(p["parts"][0]["centre"]) - np.array(p["parts"][0]["size"]) / 2 for p in pieces], 0)
    bb_hi = np.max([np.array(q["centre"]) + np.array(q["size"]) / 2 for p in pieces for q in p["parts"]], 0)
    bb_lo = np.min([np.array(q["centre"]) - np.array(q["size"]) / 2 for p in pieces for q in p["parts"]], 0)
    assembly = {
        "landmark": name,
        "island": meta["island"],
        "palette": pal.name,
        "spec": meta.get("spec"),
        "anchor": "landmark base centre at the summit floor (stage 20 floorY). +Y up, -Z north. Every piece's "
                  "parts are positioned relative to this anchor: spawn each piece with KitLoader at the same anchor "
                  "CFrame (part CFrame = anchor * CFrame.new(part.centre)).",
        "placement": meta.get("placement"),
        "dimensions": {"heightAboveAnchor": round(float(bb_hi[1]), 2), "depthBelowAnchor": round(float(-bb_lo[1]), 2),
                       "boundsMin": [round(float(v), 2) for v in bb_lo],
                       "boundsMax": [round(float(v), 2) for v in bb_hi],
                       "size": [round(float(v), 2) for v in (bb_hi - bb_lo)]},
        "budget": {"lod0Tris": lod_tris, "lod0TrisMax": LANDMARK_TRIS, "lod0Meshes": lod_meshes,
                   "farTris": far["tris"], "meshesIncludingFar": lod_meshes + len(far["parts"]),
                   "meshesMax": LANDMARK_MESHES, "neonParts": sum(1 for p in pieces for q in p["parts"]
                                                                   if q["material"] == "Neon"),
                   "transparentParts": sum(1 for p in pieces for q in p["parts"] if q["transparency"] > 0),
                   "ok": bool(not problems and lod_tris <= LANDMARK_TRIS and lod_meshes + len(far["parts"]) <= LANDMARK_MESHES
                              and all(p["tris"] <= PIECE_CAP for p in pieces))},
        "pieces": [{"kit": p["name"], "piece": p["piece"], "voxel": p["voxelSize"], "tris": p["tris"],
                    "atlas": p["atlas"], "offset": [-v for v in p["pivotOffset"]], "size": p["meshSizeStuds"],
                    "parts": [{"name": q["name"], "material": q["material"], "textured": q["textured"],
                               "tris": q["tris"], "offset": q["centre"], "size": q["size"],
                               "colour": q["colour"]} for q in p["parts"]],
                    "glb": p["files"].get("glb")} for p in pieces],
        "far": {"kit": far["name"], "tris": far["tris"], "block": fg.voxel, "offset": [-v for v in far["pivotOffset"]],
                "size": far["meshSizeStuds"], "glb": far["files"].get("glb")},
        "loading": loading_plan(name, meta, pieces, far, out.get("collision", [])),
        "collision": out.get("collision", []),
        "walkable": out.get("walkable", []),
        "build": {"cavityCellsFilled": filled, "seconds": round(time.perf_counter() - t0, 1)},
        "validation": problems or "pass: every visible voxel face meshed exactly once, every vertex on its tier's "
                                  "lattice, atlases at most 1024 px, every piece under 10,000 tris",
    }
    if write:
        # drop files of pieces this landmark no longer has (a renamed or merged piece would otherwise linger)
        keep = {p["name"] for p in pieces} | {far["name"]}
        for sub, pat in (("entries", ".json"), ("meshes", ".glb"), ("textures", "__")):
            d = os.path.join(KIT, sub)
            for fn in os.listdir(d):
                if fn.startswith(name + "_"):
                    stem = fn.split("__")[0] if pat == "__" else fn[: -len(pat)]
                    if stem not in keep:
                        os.remove(os.path.join(d, fn))
        os.makedirs(os.path.join(KIT, "assemblies"), exist_ok=True)
        apath = os.path.join(KIT, "assemblies", f"{name}.json")
        try:  # keep the old build seconds when nothing else changed, so rebuilds give clean diffs
            prev = json.load(open(apath))
            if prev.get("build", {}).get("cavityCellsFilled") == filled and \
                    {k: v for k, v in prev.items() if k != "build"} == \
                    json.loads(json.dumps({k: v for k, v in assembly.items() if k != "build"})):
                assembly["build"] = prev["build"]
        except (OSError, ValueError):
            pass
        with open(apath, "w") as f:
            json.dump(assembly, f, indent=2)
            f.write("\n")
    if verbose:
        print(f"{name}: built in {t_build:.1f} s")
        for p in pieces:
            print(f"  {p['name']:34} {p['voxelSize']:>4} {p['tris']:>6} tris  atlas "
                  f"{p['atlas']['width']}x{p['atlas']['height']}/{p['atlas']['texelsPerVoxel']}  "
                  f"parts {[q['material'][0] for q in p['parts']]}  size {p['meshSizeStuds']}")
        print(f"  {far['name']:34} {fg.voxel:>4} {far['tris']:>6} tris")
        for pr in problems:
            print(f"  PROBLEM {pr}")
        b = assembly["budget"]
        print(f"  LOD0 {b['lod0Tris']} tris, {b['lod0Meshes']} meshes (+{len(far['parts'])} far), neon "
              f"{b['neonParts']}, ok={b['ok']}  dims {assembly['dimensions']['size']}  "
              f"({time.perf_counter() - t0:.1f} s)")
    os.makedirs(CACHE, exist_ok=True)
    with open(os.path.join(CACHE, f"{name}.pkl"), "wb") as f:
        pickle.dump({"meshes": meshes, "far": (fres, fatl), "pal": pal.name, "pals": [q.name for q in pals_l], "preview": out.get("preview", {}),
                     "assembly": assembly}, f)
    return assembly


def validate_piece(grid, mask, res, name, pal, occ):
    """selftest-grade checks for one piece: the greedy quads cover every visible face of the piece exactly once
    (against the whole landmark's occupancy), vertices sit on the tier lattice, the atlas fits, tris under the cap."""
    import selftest as st
    out = []
    data = grid.data
    trans = np.zeros(256, bool)
    for i, r in enumerate(grid.roles[1:], 1):
        trans[i] = pal.material(r).get("transparency", 0) > 0
    opaque = (data > 0) & ~trans[data]
    if occ is not None:
        opaque = opaque | occ
    base_ids = [i for i, r in enumerate(grid.roles[1:], 1) if pal.material(r).get("material", "SmoothPlastic") == "SmoothPlastic"]
    for p in res.parts:
        if p.textured:
            m = np.isin(data, base_ids) & mask
            o = opaque
        else:
            m = (data == grid.roles.index(p.role)) & mask
            o = opaque | m
        try:
            got = st.face_set(p.quads)
        except AssertionError as e:
            out.append(f"{name}/{p.name}: {e}")
            continue
        want = st.expected_faces(m, o, 0)
        if got != want:
            out.append(f"{name}/{p.name}: {len(want - got)} faces missing, {len(got - want)} extra")
        lat = grid.voxel if grid.voxel <= 1 else 1.0   # far blocks only need the 1-stud world lattice
        q = p.positions / lat
        if np.abs(q - np.round(q)).max() > 1e-4:
            out.append(f"{name}/{p.name}: vertices off the {lat}-stud lattice")
    if res.atlas_size[0] > 1024 or res.atlas_size[1] > 1024:
        out.append(f"{name}: atlas {res.atlas_size} over 1024")
    if res.tris > PIECE_CAP:
        out.append(f"{name}: {res.tris} tris over the {PIECE_CAP} cap")
    return out


def loading_plan(name, meta, pieces, far, coll):
    """The far-to-LOD0 swap, written for World systems (src/Client/World) and the orchestrator (BuildStages)."""
    isl = meta["island"]
    lod_parts = [q["name"] for p in pieces for q in p["parts"]]
    return {
        "summary": "LOD0 (the detailed pieces and the collision parts) streams like any other nearby content, as one "
                   "Atomic model. The Far mesh is Persistent, so every island's landmark is on screen from anywhere "
                   "in the world. Clients hide Far while LOD0 is present and show it when LOD0 streams out. "
                   "The hub is about 560 to 1,000 studs from the landmarks; StreamingTargetRadius is 448.",
        "models": [
            {"path": f"Workspace.Islands.{isl}.Landmark", "class": "Model", "ModelStreamingMode": "Atomic",
             "tags": ["Landmark"], "attributes": {"IslandId": isl, "LandmarkId": name, "PartCount": len(lod_parts) + len(coll)},
             "pivot": "WorldPivot = the landmark anchor CFrame (base centre at the summit floor, yaw from placement)",
             "children": {
                 "meshParts": lod_parts,
                 "meshPartProperties": "spawn each piece with KitLoader at the anchor (part CFrame = anchor * "
                                       "CFrame.new(part.centre)); Anchored true; CanCollide, CanQuery and CanTouch "
                                       "false; CollisionFidelity Box; RenderFidelity Automatic; CastShadow true "
                                       "except Neon parts; textured parts take the palette's TextureID, flat parts "
                                       "Material and Color from the manifest",
                 "collisionParts": [f"Col_{c['name']}" for c in coll],
                 "collisionPartProperties": "Part (Shape Block or Cylinder) or WedgePart, Size and CFrame = anchor * "
                                            "CFrame.new(position) * CFrame.fromOrientation(rad(orientation)); "
                                            "Transparency 1, Anchored, CanCollide true, CanQuery false, CanTouch "
                                            "false; CollisionGroup WorldGround if walkable else WorldProp",
             }},
            {"path": f"Workspace.Islands.{isl}.LandmarkFar", "class": "Model", "ModelStreamingMode": "Persistent",
             "tags": ["LandmarkFar"], "attributes": {"IslandId": isl, "LandmarkId": name},
             "children": {"meshParts": [q["name"] for q in far["parts"]],
                          "meshPartProperties": "same anchor; Anchored; CanCollide, CanQuery and CanTouch false; "
                                                "CastShadow false; RenderFidelity Automatic; textured with the "
                                                "same palette as LOD0"}},
        ],
        "clientSwap": {
            "owner": "World systems, src/Client/World (suggested module LandmarkLod.luau, started from World.client)",
            "steps": [
                "1. For each island id in Config.Islands: island = workspace.Islands:WaitForChild(id); "
                "farModel = island:WaitForChild(\"LandmarkFar\"); far = farModel:WaitForChild(\"" + far["parts"][0]["name"] + "\").",
                "2. update(): local lod = island:FindFirstChild(\"Landmark\"); local ready = lod ~= nil and "
                "#lod:GetChildren() >= lod:GetAttribute(\"PartCount\") (its MeshParts plus collision parts); "
                "far.LocalTransparencyModifier = ready and 1 or 0. Use LocalTransparencyModifier, never "
                "Transparency, so the server copy is untouched.",
                "3. island.ChildAdded: if child.Name == \"Landmark\" then preload its MeshParts with "
                "ContentProvider:PreloadAsync(child:GetChildren()) on a task (cap it at 3 s), then update(). "
                "Hiding Far only after the meshes are loaded avoids a frame with neither version visible.",
                "4. island.ChildRemoved: if child.Name == \"Landmark\" then update() at once (Far reappears).",
                "5. Call update() once at start, and again after any teleport or travel (TravelToStage, glider "
                "landing), when streaming may swap the island's LOD0 in or out.",
            ],
            "notes": [
                "An Atomic model arrives and leaves whole, so there is no half-loaded state to handle.",
                "Far overlaps LOD0 in places (it is a coarse silhouette, not nested inside LOD0); never show both.",
                "Server: nothing to do. The server always has both models.",
                "The island Model itself must stay on the client. A Persistent descendant (LandmarkFar) "
                "replicates its ancestors, so it does; if World systems ever make Islands.<Id> Atomic, move "
                "LandmarkFar under a Persistent island-level model instead.",
            ],
        },
        "contractRequest": "World.IslandParts.Landmark is listed as 'Model (Persistent)'. Change it to 'Model "
                           "(Atomic): LOD0 pieces and collision parts', and add World.IslandParts.LandmarkFar = "
                           "'LandmarkFar' (Model, Persistent) and World.Tags.LandmarkFar = 'LandmarkFar' "
                           "(attribute IslandId).",
    }


# ---- previews -------------------------------------------------------------------------------------------------
def _scene(data, which, palname=None):
    palname = palname or data["pal"]
    pal = palmod.load(palname)
    s = lr.Scene()
    pv = data["preview"]
    for x0, z0, x1, z1, y, role in pv.get("ground", []):
        if which != "far":
            s.add_ground(x0, z0, x1, z1, y, pal.rgb(role))
    if which == "far":
        res, atl = data["far"]
        s.add_mesh(res, pal, atl[palname])
    else:
        for res, atl in data["meshes"]:
            s.add_mesh(res, pal, atl[palname])
    px, py, pz = pv.get("player", [12, 0, 30])
    s.add_box((px - 1, py, pz - 0.5), (px + 1, py + 5, pz + 0.5), lr.FIGURE)
    return s


def views(name, size=(560, 420)):
    with open(os.path.join(CACHE, f"{name}.pkl"), "rb") as f:
        data = pickle.load(f)
    pv = data["preview"]
    a = data["assembly"]
    out = []
    for which, title in (("close", "close"), ("mid", "mid"), ("far", "far")):
        cam = pv[which]
        d = float(np.linalg.norm(np.array(cam["eye"]) - np.array(cam["target"])))
        haze = pv.get("haze") if which != "close" else None
        sc = _scene(data, which)
        tris = a["far"]["tris"] if which == "far" else a["budget"]["lod0Tris"]
        lab = f"{name}  {title}: {d:.0f} studs  ({'Far mesh' if which == 'far' else 'LOD0'}, {tris} tris)"
        out.append(lr.render(sc, cam["eye"], cam["target"], size=size, sky=pv.get("sky"), haze=haze, label=lab))
    return out, data


def hero(name, size=(560, 700), palname=None):
    with open(os.path.join(CACHE, f"{name}.pkl"), "rb") as f:
        data = pickle.load(f)
    pv = data["preview"]
    cam = pv["hero"]
    pn = palname or data["pal"]
    return lr.render(_scene(data, "hero", pn), cam["eye"], cam["target"], size=size, sky=pv.get("sky"),
                     label=f"{name}  3/4 view, LOD0  [{pn}]")


def alt_previews(name):
    """3/4 view per extra palette (same meshes, other texture): assets/kit/previews/<name>__<palette>.png."""
    with open(os.path.join(CACHE, f"{name}.pkl"), "rb") as f:
        data = pickle.load(f)
    out = []
    for pn in data.get("pals", [])[1:]:
        p = os.path.join(KIT, "previews", f"{name}__{pn}.png")
        hero(name, size=(420, 525), palname=pn).save(p, optimize=True)
        out.append(p)
    return out


def landmark_preview(name):
    vs, data = views(name)
    w, h = vs[0].size
    img = Image.new("RGB", (w * 3, h), (20, 22, 44))
    for i, v in enumerate(vs):
        img.paste(v, (i * w, 0))
    out = os.path.join(KIT, "previews", f"{name}__{data['pal']}.png")
    img.save(out, optimize=True)
    return vs, out


def silhouette(name, px=40, dist=980):
    """The spec test: the landmark must read as a unique shape at 40 px from the hub."""
    with open(os.path.join(CACHE, f"{name}.pkl"), "rb") as f:
        data = pickle.load(f)
    pv = data["preview"]
    cam = pv["far"]
    big = lr.render(_scene(data, "far"), cam["eye"], cam["target"], size=(320, 320), fov=22, sky=pv.get("sky"),
                    haze=pv.get("haze"), ssaa=1)
    return big.resize((px, px), Image.LANCZOS).resize((px * 3, px * 3), Image.NEAREST)


def sheet(names, out_path):
    rows = []
    for n in names:
        vs, _ = landmark_preview(n)
        rows.append((n, vs, hero(n, size=(420, vs[0].size[1]))))
    w, h = rows[0][1][0].size
    hw = rows[0][2].size[0]
    head = 54
    foot = 215
    W = w * 3 + hw
    img = Image.new("RGB", (W, head + len(rows) * h + foot), (20, 22, 44))
    dr = ImageDraw.Draw(img)
    dr.text((14, 12), "Splat and Tame island landmarks v2: close / mid / far (Far mesh, hazed) / 3/4.  "
                      "Red block = 2 x 5 stud player.", fill=(255, 255, 255), font=lr._font(22, True))
    for i, (n, vs, hv) in enumerate(rows):
        for j, v in enumerate(vs):
            img.paste(v, (j * w, head + i * h))
        img.paste(hv, (3 * w, head + i * h))
    y = head + len(rows) * h + 10
    dr.text((14, y), "Spec check (world_spec 2.5): each landmark at 40 px from the hub, shown 3x enlarged:",
            fill=(235, 235, 255), font=lr._font(16, True))
    for i, n in enumerate(names):
        s = silhouette(n)
        img.paste(s, (14 + i * (s.size[0] + 40), y + 30))
        dr.text((14 + i * (s.size[0] + 40), y + 34 + s.size[1]), n, fill=(235, 235, 255), font=lr._font(13))
    # alternate skins (same meshes, other area palette's texture), to the right of the silhouettes
    x0 = 860
    dr.text((x0, y), "Alternate skins (same meshes, swap TextureID):", fill=(235, 235, 255), font=lr._font(16, True))
    xi = x0
    for n in names:
        with open(os.path.join(CACHE, f"{n}.pkl"), "rb") as f:
            pals = pickle.load(f).get("pals", [])
        for pn in pals[1:]:
            t = hero(n, size=(120, 150), palname=pn)
            t = t.crop((0, 0, 120, 150))
            img.paste(t, (xi, y + 30))
            dr.text((xi, y + 34 + 150 - 2), pn, fill=(235, 235, 255), font=lr._font(12))
            xi += 130
    img.save(out_path, optimize=True)
    return out_path


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--sheet", action="store_true")
    ap.add_argument("--sheet-only", action="store_true")
    ap.add_argument("--no-preview", action="store_true")
    a = ap.parse_args()
    names = a.names or available()
    bad = 0
    if not a.sheet_only:
        for n in names:
            asm = build(n, write=not a.check)
            bad += not asm["budget"]["ok"]
            if not a.check and not a.no_preview:
                _, p = landmark_preview(n)
                print(f"  preview -> {os.path.relpath(p, REPO)}")
                for p in alt_previews(n):
                    print(f"  alt palette preview -> {os.path.relpath(p, REPO)}")
    if a.sheet or a.sheet_only:
        p = sheet(available(), os.path.join(KIT, "previews", "landmarks_v2.png"))
        print(f"sheet -> {os.path.relpath(p, REPO)}")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
