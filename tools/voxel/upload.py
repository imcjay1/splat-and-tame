#!/usr/bin/env python3
"""Batch upload bookkeeping. The uploads themselves are Studio MCP calls (open_cloud_invoke) that only an agent can
make; this script decides what needs uploading, stages the files, writes the exact request bodies, and records the ids
that come back in assets/kit/uploaded_ids.json (one writer: the upload agent). See tools/voxel/README.md "Upload".

  python3 tools/voxel/upload.py batch [groups|defs|KitIds] [--layouts DIR|FILE ...] [--limit 50] [--stage]
                                     [--out /tmp/batch.json] [--examples]
      Every changed or never-uploaded piece: Models (GLB), the area atlas Image of each palette they use (shared
      pieces) and per-palette Images (unique pieces), with file paths, staged paths, Mac device paths and the request
      body for each. --layouts uploads only what those stage layouts place (plus their palettes' atlases and the
      island's landmark assemblies); --stage copies the files to the staging folder.
  python3 tools/voxel/upload.py record-batch /tmp/results.json
      results: [{"key": "<job key>", "assetId": "...", "operationId": "..."}, ...]  (job keys come from batch)
  python3 tools/voxel/upload.py rbxm-batch /tmp/rbxm/
      For every <KitId>.rbxm in the folder (downloaded Model files): record each part's mesh id (and the importer's
      texture id), then regenerate the manifest.
  python3 tools/voxel/upload.py record <KitId> model <assetId> [--op <operationId>]
  python3 tools/voxel/upload.py record <KitId> image <palette> <assetId> [--op <operationId>]
  python3 tools/voxel/upload.py record <palette> atlas <assetId> [--op <operationId>]
  python3 tools/voxel/upload.py status                  # how many pieces are uploaded, stale or missing
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import sys


# Builds must not depend on Python's per-process string hashing, so every kit tool runs with a fixed hash seed.
if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from voxkit import kit  # noqa: E402

USER_ID = "442654982"
STAGE = "/mnt/user-data/outputs/kit_upload"
MAC_DIR = "/Users/cam77/Documents/Roblox/SplatAndTame/assets/kit_upload"


def body(kid: str, kind: str, pal: str | None, e: dict | None) -> dict:
    if kid is None:
        disp = f"KitAtlas_{pal}"
        desc = f"Splat and Tame voxel kit: shared area atlas, {pal} palette"
    elif kind == "Model":
        disp = f"Kit_{kid}"
        desc = f"Splat and Tame voxel kit: {kid} ({e['tris']} tris, tier {e.get('tier', '?')})"
    else:
        disp = f"Kit_{kid}__{pal}"
        desc = f"Splat and Tame voxel kit: {kid} texture, {pal} palette"
    return {"request": {"assetType": kind, "displayName": disp[:50], "description": desc,
                        "creationContext": {"creator": {"userId": USER_ID}}}}


def layout_selection(paths) -> tuple[set[str], set[str], set[tuple[str, str]]]:
    """KitIds, palettes and (KitId, palette) pairs placed by the layout JSONs under paths (files or folders; stage
    layouts and _island.json), plus the landmark assemblies of those islands (their pieces and far meshes, in the
    assembly's palette)."""
    files = []
    for p in paths:
        if os.path.isdir(p):
            files += [os.path.join(p, f) for f in sorted(os.listdir(p))
                      if f.endswith(".json") and (not f.startswith("_") or f == "_island.json")]
        else:
            files.append(p)
    kids, pals, islands, pairs = set(), set(), set(), set()
    all_ents = kit.all_entries()
    for f in files:
        lay = json.load(open(f))
        island = str(lay.get("island") or lay.get("stageId", "")).split("_")[0]
        pal = str(lay.get("palette") or "").lower()
        if not pal and os.path.basename(f) == "_island.json":
            first = os.path.join(os.path.dirname(f), f"{island}_01.json")
            pal = str(json.load(open(first)).get("palette") or "").lower() if os.path.exists(first) else ""
        placed = {pc["kit"] for pc in lay.get("pieces", []) if isinstance(pc, dict) and pc.get("kit")}
        kids |= placed
        if pal:
            pals.add(pal)
            pairs |= {(k, pal) for k in placed}
        islands.add(island.lower())
        if island:
            far = f"FarLod_{island[0].upper()}{island[1:]}"  # build.py farlod: the island's far LOD and its texture
            kids.add(far)
            fe = all_ents.get(far)
            if fe:
                pairs |= {(far, p) for p in fe.get("palettes", [])}
    adir = os.path.join(kit.KIT, "assemblies")
    for f in sorted(os.listdir(adir)) if os.path.isdir(adir) else []:
        if f.startswith("L_") and f.endswith(".json"):
            a = json.load(open(os.path.join(adir, f)))
            if str(a.get("island", "")).lower() in islands:
                lk = {pc["kit"] for pc in a.get("pieces", [])}
                if (a.get("far") or {}).get("kit"):
                    lk.add(a["far"]["kit"])
                kids |= lk
                pairs |= {(k, str(a.get("palette", "")).lower()) for k in lk}
    return kids, pals, pairs


def pending(names, examples=False, layouts=None) -> list[dict]:
    up = kit.load_uploaded()
    ents = kit.all_entries(include_examples=examples)
    only, lay_pals, pairs = layout_selection(layouts) if layouts else (None, set(), set())
    jobs = []
    atl_pals = set(lay_pals)
    for kid, e in ents.items():
        if examples != bool(e.get("example")):
            continue
        if names and e.get("group") not in names and not any(kid.startswith(n) for n in names):
            continue
        if only is not None and kid not in only:
            continue
        if e.get("texture") == "shared" and only is None:
            atl_pals |= set(e["palettes"])
        ids = kit.ids_for(e, up)
        need_model = not ids["modelId"]
        if need_model and e["files"].get("glb"):
            jobs.append({"key": f"{kid}|model", "kitId": kid, "kind": "Model", "palette": None, "file": e["files"]["glb"]})
        if e.get("texture", "unique") == "unique":
            for i, p in enumerate(e["palettes"]):
                if i == 0 and need_model and kit.CONFIG.get("embedTexture", True):
                    continue  # the Model import uploads the embedded primary texture itself
                if ids["textures"].get(p) or not e["files"].get(f"texture:{p}"):
                    continue
                if only is not None and (kid, p) not in pairs:
                    continue  # per-island batch: only the palettes this kit is placed with
                jobs.append({"key": f"{kid}|image|{p}", "kitId": kid, "kind": "Image", "palette": p,
                             "file": e["files"][f"texture:{p}"]})
    if atl_pals:
        have = kit.atlas_ids(up)
        todo = sorted(p for p in atl_pals if not have.get(p))
        files = kit.write_atlases(todo) if todo else {}
        jobs[:0] = [{"key": f"atlas|{p}", "kitId": None, "kind": "Image", "palette": p, "file": files[p]["file"]}
                    for p in todo]
    for j in jobs:
        base = os.path.basename(j["file"])
        j["staged"] = f"{STAGE}/{base}"
        j["device"] = f"{MAC_DIR}/{base}"
        j["contentType"] = "model/gltf-binary" if base.endswith(".glb") else "image/png"
        j["body"] = body(j["kitId"], j["kind"], j["palette"], ents.get(j["kitId"]))
    return jobs


def cmd_batch(a):
    jobs = pending(a.names, a.examples, a.layouts)
    total = len(jobs)
    jobs = jobs[:a.limit]
    if a.stage:
        os.makedirs(STAGE, exist_ok=True)
        for j in jobs:
            shutil.copy(os.path.join(kit.REPO, j["file"]), j["staged"])
    out = {"count": len(jobs), "remaining_after": total - len(jobs), "studioPlace": "Splat & Tame (placeId: 131029268201094)",
           "endpoint": "/assets/v1/assets", "scopes": ["asset:read", "asset:write"], "jobs": jobs}
    if a.out:
        with open(a.out, "w") as f:
            json.dump(out, f, indent=1)
    models = sum(j["kind"] == "Model" for j in jobs)
    print(f"{len(jobs)} uploads ({models} models, {len(jobs) - models} images); {total - len(jobs)} more after this batch"
          + (f"; staged in {STAGE}" if a.stage else "") + (f"; jobs -> {a.out}" if a.out else ""))
    for j in jobs[: (len(jobs) if a.verbose else 12)]:
        print(f"  {j['key']:44} {j['file']}")
    if not a.verbose and len(jobs) > 12:
        print(f"  ... {len(jobs) - 12} more (--verbose or --out)")


def cmd_record_batch(a):
    res = json.load(open(a.results))
    n = 0
    for r in res:
        parts = r["key"].split("|")
        kid, kind = parts[0], parts[1]
        if kid == "atlas":
            kit.record_atlas(kind, r["assetId"], operation=r.get("operationId"))
        elif kind == "model":
            kit.record_upload(kid, "model", r["assetId"], operation=r.get("operationId"))
        else:
            kit.record_upload(kid, "image", r["assetId"], palette=parts[2], operation=r.get("operationId"))
        n += 1
    kit.manifest()
    print(f"recorded {n} uploads; manifest regenerated")


def cmd_rbxm_batch(a):
    import rbxm_ids
    n = 0
    for f in sorted(os.listdir(a.folder)):
        if not f.endswith(".rbxm"):
            continue
        kid = f[:-5]
        parts = rbxm_ids.parse(os.path.join(a.folder, f))
        clean = [{"name": p["name"], "meshId": (p["meshId"] or "").split("//")[-1] or None,
                  "textureId": (p["textureId"] or "").split("//")[-1] or None} for p in parts]
        kit.record_upload(kid, "parts", parts=clean)
        print(f"  {kid}: " + ", ".join(f"{p['name']} mesh {p['meshId']}" for p in clean))
        n += 1
    kit.manifest()
    print(f"recorded mesh ids for {n} models; manifest regenerated")


def cmd_record(a):
    if a.kind == "model":
        kit.record_upload(a.kid, "model", a.args[0], operation=a.op)
    elif a.kind == "image":
        kit.record_upload(a.kid, "image", a.args[1], palette=a.args[0], operation=a.op)
    elif a.kind == "atlas":
        kit.record_atlas(a.kid, a.args[0], operation=a.op)
    else:
        sys.exit("kind is model, image or atlas")
    kit.manifest()
    print("recorded; manifest regenerated")


def cmd_status(a):
    up = kit.load_uploaded()
    ents = kit.all_entries()
    done = stale = none = 0
    for kid, e in ents.items():
        ids = kit.ids_for(e, up)
        if ids["modelId"]:
            done += 1
        elif ids["stale"]:
            stale += 1
        else:
            none += 1
    jobs = pending([])
    models = sum(j["kind"] == "Model" for j in jobs)
    atl = sum(j["key"].startswith("atlas|") for j in jobs)
    modes = {}
    for e in ents.values():
        modes[e.get("texture", "unique")] = modes.get(e.get("texture", "unique"), 0) + 1
    print(f"{len(ents)} pieces ({', '.join(f'{v} {k}' for k, v in sorted(modes.items()))}): {done} uploaded and current,"
          f" {stale} stale (art changed since upload), {none} never uploaded; {len(jobs)} upload jobs pending"
          f" ({models} models, {atl} area atlases, {len(jobs) - models - atl} per-piece textures)")


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    b = sub.add_parser("batch")
    b.add_argument("names", nargs="*")
    b.add_argument("--limit", type=int, default=50)
    b.add_argument("--stage", action="store_true")
    b.add_argument("--out", default=None)
    b.add_argument("--examples", action="store_true")
    b.add_argument("--layouts", nargs="+", default=None, help="layout JSON files or folders: upload only what they place")
    b.add_argument("--verbose", action="store_true")
    r = sub.add_parser("record-batch")
    r.add_argument("results")
    m = sub.add_parser("rbxm-batch")
    m.add_argument("folder")
    s = sub.add_parser("record")
    s.add_argument("kid")
    s.add_argument("kind")
    s.add_argument("args", nargs="+")
    s.add_argument("--op", default=None)
    sub.add_parser("status")
    a = ap.parse_args()
    {"batch": cmd_batch, "record-batch": cmd_record_batch, "rbxm-batch": cmd_rbxm_batch, "record": cmd_record,
     "status": cmd_status}[a.cmd](a)


if __name__ == "__main__":
    main()
