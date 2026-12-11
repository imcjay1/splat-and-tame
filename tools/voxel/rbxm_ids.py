#!/usr/bin/env python3
"""Read the mesh and texture ids out of an uploaded kit Model (binary .rbxm), with no Roblox libraries.

Open Cloud's Model upload imports the GLB into a Model of MeshParts and creates the mesh assets (and an image for
the embedded texture) itself, but only returns the Model's id. The MeshPart's MeshContent id is what
AssetService:CreateMeshPartAsync needs, so after a Model upload:

  1. open_cloud_invoke GET /asset-delivery-api/v1/assetId/<modelId>   -> {"location": "https://...rbxcdn.com/..."}
  2. curl the location WITHOUT its "encoding=zstd&" query parameter (the CDN then serves the plain .rbxm)
  3. python3 tools/voxel/rbxm_ids.py model.rbxm [--record <AssetName>]

Prints one line per MeshPart: name, mesh id, texture id, size. --record writes the textured part's mesh id into the
asset's kit entry (roblox.model.meshId) plus every part's ids (roblox.model.parts).
"""
from __future__ import annotations

import json
import os
import re
import struct
import sys


def lz4_block(src: bytes, size: int) -> bytes:
    dst = bytearray()
    i = 0
    n = len(src)
    while i < n:
        tok = src[i]
        i += 1
        lit = tok >> 4
        if lit == 15:
            while True:
                b = src[i]
                i += 1
                lit += b
                if b != 255:
                    break
        dst += src[i:i + lit]
        i += lit
        if i >= n:
            break
        off = src[i] | (src[i + 1] << 8)
        i += 2
        ml = tok & 15
        if ml == 15:
            while True:
                b = src[i]
                i += 1
                ml += b
                if b != 255:
                    break
        ml += 4
        start = len(dst) - off
        for k in range(ml):  # byte by byte: matches may overlap their own output
            dst.append(dst[start + k])
    return bytes(dst[:size])


def chunks(data: bytes):
    if not data.startswith(b"<roblox!"):
        raise SystemExit("not a binary rbxm (did you keep encoding=zstd in the CDN url?)")
    p = 32
    while p < len(data):
        name = data[p:p + 4]
        clen, ulen = struct.unpack("<II", data[p + 4:p + 12])
        p += 16
        raw = data[p:p + (clen or ulen)]
        p += clen or ulen
        if clen:
            if raw[:4] == b"\x28\xb5\x2f\xfd":
                import zstandard  # only needed if Roblox ever zstd-compresses chunks
                body = zstandard.ZstdDecompressor().decompress(raw, max_output_size=ulen)
            else:
                body = lz4_block(raw, ulen)
        else:
            body = raw
        yield name, body
        if name == b"END\x00":
            break


def parse(path: str):
    data = open(path, "rb").read()
    classes, props = {}, {}
    for name, body in chunks(data):
        if name == b"INST":
            cid, nl = struct.unpack("<iI", body[:8])
            cname = body[8:8 + nl].decode()
            count = struct.unpack("<I", body[9 + nl:13 + nl])[0]
            classes[cid] = (cname, count)
        elif name == b"PROP":
            cid, nl = struct.unpack("<iI", body[:8])
            pname = body[8:8 + nl].decode()
            props[(cid, pname)] = (body[8 + nl], body[9 + nl:])
    parts = []
    for cid, (cname, count) in classes.items():
        if cname != "MeshPart":
            continue

        def ids(prop):
            """Per-instance ids. Content (type 0x22): interleaved zigzag int32 source types (1 = Uri) for every
            instance, then a count and the Uri strings for the instances that have one. Legacy string props
            (type 0x01) are one length-prefixed string per instance."""
            v = props.get((cid, prop))
            if not v:
                return []
            t, b = v
            if t == 0x22:
                n = count
                raw = [(b[k] << 24) | (b[n + k] << 16) | (b[2 * n + k] << 8) | b[3 * n + k] for k in range(n)]
                kinds = [(x >> 1) ^ -(x & 1) for x in raw]
                i = 4 * n
                m = struct.unpack("<I", b[i:i + 4])[0]
                i += 4
                uris = []
                for _ in range(m):
                    ln = struct.unpack("<I", b[i:i + 4])[0]
                    uris.append(b[i + 4:i + 4 + ln].decode())
                    i += 4 + ln
                it = iter(uris)
                return [next(it, None) if kd == 1 else None for kd in kinds]
            if t == 0x01:
                out, i = [], 0
                for _ in range(count):
                    ln = struct.unpack("<I", b[i:i + 4])[0]
                    out.append(b[i + 4:i + 4 + ln].decode() or None)
                    i += 4 + ln
                return out
            return [m.decode() for m in re.findall(rb"rbxassetid://\d+", b)]

        names = []
        v = props.get((cid, "Name"))
        if v and v[0] == 1:
            b, i = v[1], 0
            for _ in range(count):
                ln = struct.unpack("<I", b[i:i + 4])[0]
                names.append(b[i + 4:i + 4 + ln].decode())
                i += 4 + ln
        mesh = ids("MeshContent") or ids("MeshId")
        tex = ids("TextureContent") or ids("TextureID")
        for k in range(count):
            parts.append({
                "name": names[k] if k < len(names) else f"MeshPart{k}",
                "meshId": mesh[k] if k < len(mesh) else None,
                "textureId": tex[k] if k < len(tex) else None,
            })
    return parts


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    parts = parse(sys.argv[1])
    for p in parts:
        print(f"{p['name']:32} mesh {p['meshId']}  texture {p['textureId']}")
    if "--record" in sys.argv:
        name = sys.argv[sys.argv.index("--record") + 1]
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        from voxkit import kit
        path = os.path.join(kit.KIT, "entries", f"{name}.json")
        e = json.load(open(path))
        model = (e.get("roblox") or {}).get("model")
        if not model:
            sys.exit("record the model upload first (upload.py record ... model ...)")
        textured = next((p for p in parts if p["textureId"]), parts[0] if parts else None)
        model["meshId"] = textured["meshId"].split("//")[-1] if textured and textured["meshId"] else None
        model["parts"] = [{k: (v.split("//")[-1] if isinstance(v, str) and k != "name" else v) for k, v in p.items()}
                          for p in parts]
        # the importer uploads the GLB's embedded atlas (primary palette) itself: record it as that palette's image
        if textured and textured["textureId"]:
            prim = e["palettes"][0]
            e["roblox"].setdefault("textures", {})[prim] = {
                "imageId": textured["textureId"].split("//")[-1], "textureHash": e["textureHash"].get(prim),
                "operation": None, "uploaded": model.get("uploaded"), "file": e["files"]["glb"],
                "source": "model-import"}
        json.dump(e, open(path, "w"), indent=2)
        open(path, "a").write("\n")
        kit.manifest()
        print(f"recorded in {os.path.relpath(path, kit.REPO)}; manifest regenerated")


if __name__ == "__main__":
    main()
