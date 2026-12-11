#!/usr/bin/env python3
"""Upload bookkeeping for the kit. The upload itself is an MCP call (open_cloud_invoke) that only the agent can make,
so this script prepares the files and request bodies and records the ids that come back. See tools/voxel/README.md.

  python3 tools/voxel/upload.py plan [Names...]        # what still needs uploading, with the exact request bodies
  python3 tools/voxel/upload.py stage [Names...]       # copy those files to /mnt/user-data/outputs/kit_upload/
  python3 tools/voxel/upload.py record Tree model 83388058476686 [--op <operationId>]
  python3 tools/voxel/upload.py record Tree image candy 98801626935585 [--op <operationId>]
  python3 tools/voxel/rbxm_ids.py model.rbxm --record Tree   # mesh id + importer texture id from the Model
"""
from __future__ import annotations

import json
import os
import shutil
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from voxkit import kit  # noqa: E402

USER_ID = "442654982"
STAGE = "/mnt/user-data/outputs/kit_upload"
MAC_DIR = "/Users/cam77/Documents/Roblox/SplatAndTame/assets/kit_upload"


def pending(names):
    out = []
    ed = os.path.join(kit.KIT, "entries")
    for fn in sorted(os.listdir(ed)):
        e = json.load(open(os.path.join(ed, fn)))
        if names and e["name"] not in names:
            continue
        up = e.get("roblox") or {}
        if not up.get("model"):
            out.append((e, "Model", e["files"]["glb"], None))
        for p in e["palettes"][1:] if not up.get("model") else e["palettes"]:
            if p == e["palettes"][0] and not up.get("model"):
                continue  # comes with the model import
            if f"texture:{p}" in e["files"] and p not in (up.get("textures") or {}):
                out.append((e, "Image", e["files"][f"texture:{p}"], p))
    return out


def body(e, kind, pal):
    disp = f"Kit_{e['name']}" + (f"__{pal}" if pal else "")
    desc = (f"Splat and Tame voxel kit: {e['name']} ({e['tris']} tris, voxel {e['voxelSize']} studs)" if kind == "Model"
            else f"Splat and Tame voxel kit: {e['name']} atlas, {pal} palette")
    return {"request": {"assetType": kind, "displayName": disp, "description": desc,
                        "creationContext": {"creator": {"userId": USER_ID}}}}


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    cmd, args = sys.argv[1], sys.argv[2:]
    if cmd in ("plan", "stage"):
        todo = pending(set(args))
        if cmd == "stage":
            os.makedirs(STAGE, exist_ok=True)
        for e, kind, f, pal in todo:
            base = os.path.basename(f)
            print(f"{e['name']:24} {kind:5} {pal or '':12} {f}")
            print(f"    device path: {MAC_DIR}/{base}")
            print(f"    body: {json.dumps(body(e, kind, pal))}")
            if cmd == "stage":
                shutil.copy(os.path.join(kit.REPO, f), os.path.join(STAGE, base))
        if not todo:
            print("nothing to upload")
    elif cmd == "record":
        name, kind = args[0], args[1]
        op = args[args.index("--op") + 1] if "--op" in args else None
        if kind == "model":
            kit.record_upload(name, "model", args[2], operation=op)
        elif kind == "image":
            kit.record_upload(name, "image", args[3], palette=args[2], operation=op)
        else:
            sys.exit("kind is model or image")
        kit.manifest()
        print("recorded; manifest regenerated")
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
