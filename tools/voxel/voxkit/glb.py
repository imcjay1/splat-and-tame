"""Minimal GLB reader for voxkit's own files: per mesh, positions, normals, uvs (or None), indices and material."""
from __future__ import annotations

import io
import json
import struct

import numpy as np

_DT = {5126: "<f4", 5123: "<u2", 5125: "<u4"}
_NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}


def read(path: str) -> dict:
    b = open(path, "rb").read()
    magic, _, total = struct.unpack("<III", b[:12])
    if magic != 0x46546C67 or total != len(b):
        raise ValueError(f"{path}: not a valid GLB")
    jl = struct.unpack("<I", b[12:16])[0]
    js = json.loads(b[20:20 + jl])
    off = 20 + jl
    bl = struct.unpack("<I", b[off:off + 4])[0]
    binary = b[off + 8:off + 8 + bl]

    def acc(i):
        a = js["accessors"][i]
        v = js["bufferViews"][a["bufferView"]]
        arr = np.frombuffer(binary[v["byteOffset"]:v["byteOffset"] + v["byteLength"]], dtype=_DT[a["componentType"]])
        n = _NC[a["type"]]
        return arr.reshape(-1, n) if n > 1 else arr

    flip = bool(js.get("asset", {}).get("extras", {}).get("voxkitFlipZ"))  # exported with a half turn about Y
    meshes = []
    for m in js["meshes"]:
        pr = m["primitives"][0]
        at = pr["attributes"]
        mat = js["materials"][pr["material"]]
        pbr = mat.get("pbrMetallicRoughness", {})
        pos = acc(at["POSITION"]).astype(np.float64)
        nrm = acc(at["NORMAL"]).astype(np.float64)
        idx = acc(pr["indices"]).astype(np.int64)
        if flip:  # undo the export's half turn about Y
            pos = pos * [-1, 1, -1]
            nrm = nrm * [-1, 1, -1]
        meshes.append({
            "name": m["name"],
            "positions": pos,
            "normals": nrm,
            "uvs": acc(at["TEXCOORD_0"]).astype(np.float64) if "TEXCOORD_0" in at else None,
            "indices": idx,
            "neon": "emissiveFactor" in mat,
            "colour": pbr.get("baseColorFactor"),
            "textured": "TEXCOORD_0" in at,
        })
    image = None
    if js.get("images"):
        from PIL import Image
        v = js["bufferViews"][js["images"][0]["bufferView"]]
        image = np.asarray(Image.open(io.BytesIO(binary[v["byteOffset"]:v["byteOffset"] + v["byteLength"]])).convert("RGB"))
    return {"meshes": meshes, "image": image, "json": js}
