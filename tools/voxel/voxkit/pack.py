"""Packed uploads: many kit pieces, and many textures, in one Open Cloud Model upload.

One Model upload of a GLB makes one asset id but the importer still creates a mesh asset per mesh node and an image
asset per embedded texture, and the downloaded Model (.rbxm) lists every MeshPart with its MeshContent and
TextureContent. So a pack GLB holds:

  - one parent node per KitId (named KIT__<KitId>: a MeshPart named like its parent Model gets a digit appended by
    the importer) whose children are the piece's own nodes, copied unchanged from
    its built GLB (part names start with the KitId and are unique across the kit; the textured part of a unique
    piece keeps its embedded primary texture);
  - one texture-carrier node per extra image: a 1-stud cube named TX__<KitId>__<palette> (a unique piece's other
    palettes) or TX__atlas__<palette> (an area atlas) whose material embeds that PNG, under a parent "Textures".

The sidecar JSON (<pack>.json) maps every node name back to its KitId or (KitId, palette), so `upload.py record-pack`
can record the ids read from the downloaded .rbxm. Limits per pack (README "Upload"): file size (Open Cloud takes
20 MB per asset), mesh nodes, total triangles, and 20,000 triangles per mesh (the importer decimates above that).
"""
from __future__ import annotations

import json
import os
import struct

import numpy as np

MESH_TRI_CAP = 22000  # Roblox accepted 20,702 (FarLod_Storm, 14 Dec)


# ---- GLB read / write ------------------------------------------------------------------------------------------------

def read_glb(path: str) -> tuple[dict, bytes]:
    data = open(path, "rb").read()
    magic, _ver, _total = struct.unpack("<III", data[:12])
    if magic != 0x46546C67:
        raise ValueError(f"{path}: not a GLB")
    p, js, binary = 12, None, b""
    while p < len(data):
        ln, kind = struct.unpack("<II", data[p:p + 8])
        chunk = data[p + 8:p + 8 + ln]
        if kind == 0x4E4F534A:
            js = json.loads(chunk)
        elif kind == 0x004E4942:
            binary = chunk
        p += 8 + ln
    return js, binary


def write_glb(path: str, gltf: dict, binary: bytes):
    gltf["buffers"] = [{"byteLength": len(binary)}]
    js = json.dumps(gltf, separators=(",", ":")).encode()
    js += b" " * ((-len(js)) % 4)
    binary += b"\x00" * ((-len(binary)) % 4)
    total = 12 + 8 + len(js) + 8 + len(binary)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A))
        f.write(js)
        f.write(struct.pack("<II", len(binary), 0x004E4942))
        f.write(binary)


class PackWriter:
    """Accumulates glTF objects from several source GLBs into one."""

    def __init__(self, name: str):
        self.name = name
        self.g = {"asset": {"version": "2.0", "generator": "voxkit pack (Splat and Tame)",
                            "extras": {"voxkitPack": name}},
                  "scene": 0, "scenes": [{"name": name, "nodes": []}], "nodes": [], "meshes": [], "materials": [],
                  "accessors": [], "bufferViews": [], "images": [], "textures": [], "samplers": []}
        self.bin = bytearray()
        self.tris = 0
        self.meshes = 0
        self._cube = None

    def _view(self, data: bytes, target: int | None = None) -> int:
        self.bin += b"\x00" * ((-len(self.bin)) % 4)
        v = {"buffer": 0, "byteOffset": len(self.bin), "byteLength": len(data)}
        if target:
            v["target"] = target
        self.bin += data
        self.g["bufferViews"].append(v)
        return len(self.g["bufferViews"]) - 1

    def add_glb(self, path: str, parent_name: str, at=(0.0, 0.0, 0.0)) -> list[str]:
        """Copy every node of a piece GLB under a new parent node. Returns the copied node names."""
        src, binary = read_glb(path)
        G = self.g
        vmap = {}
        for i, v in enumerate(src.get("bufferViews", [])):
            off = v.get("byteOffset", 0)
            vmap[i] = self._view(binary[off:off + v["byteLength"]], v.get("target"))
        amap = {}
        for i, a in enumerate(src.get("accessors", [])):
            a = dict(a)
            a["bufferView"] = vmap[a["bufferView"]]
            G["accessors"].append(a)
            amap[i] = len(G["accessors"]) - 1
        smap = {}
        for i, s in enumerate(src.get("samplers", [])):
            G["samplers"].append(dict(s))
            smap[i] = len(G["samplers"]) - 1
        imap = {}
        for i, im in enumerate(src.get("images", [])):
            im = dict(im)
            im["bufferView"] = vmap[im["bufferView"]]
            G["images"].append(im)
            imap[i] = len(G["images"]) - 1
        tmap = {}
        for i, t in enumerate(src.get("textures", [])):
            t = {"source": imap[t["source"]], **({"sampler": smap[t["sampler"]]} if "sampler" in t else {})}
            G["textures"].append(t)
            tmap[i] = len(G["textures"]) - 1
        mmap = {}
        for i, m in enumerate(src.get("materials", [])):
            m = json.loads(json.dumps(m))
            bct = (m.get("pbrMetallicRoughness") or {}).get("baseColorTexture")
            if bct:
                bct["index"] = tmap[bct["index"]]
            G["materials"].append(m)
            mmap[i] = len(G["materials"]) - 1
        memap = {}
        for i, me in enumerate(src.get("meshes", [])):
            prims = []
            for pr in me["primitives"]:
                q = {"attributes": {k: amap[v] for k, v in pr["attributes"].items()}, "indices": amap[pr["indices"]]}
                if "material" in pr:
                    q["material"] = mmap[pr["material"]]
                tri = src["accessors"][pr["indices"]]["count"] // 3
                if tri > MESH_TRI_CAP:
                    raise ValueError(f"{path}: mesh {me.get('name')} has {tri} tris (importer cap {MESH_TRI_CAP})")
                self.tris += tri
                prims.append(q)
            G["meshes"].append({"name": me.get("name"), "primitives": prims})
            memap[i] = len(G["meshes"]) - 1
            self.meshes += 1
        names, kids = [], []
        for n in src.get("nodes", []):
            if "mesh" not in n:
                continue
            G["nodes"].append({"name": n["name"], "mesh": memap[n["mesh"]]})
            kids.append(len(G["nodes"]) - 1)
            names.append(n["name"])
        G["nodes"].append({"name": parent_name, "children": kids, "translation": [float(x) for x in at]})
        G["scenes"][0]["nodes"].append(len(G["nodes"]) - 1)
        return names

    def _cube_accessors(self) -> dict:
        """A 1-stud cube, every face mapped to the whole texture (shared by every carrier)."""
        if self._cube:
            return self._cube
        pos, nrm, uv, idx = [], [], [], []
        for axis in range(3):
            for s in (-1.0, 1.0):
                n = [0.0, 0.0, 0.0]
                n[axis] = s
                u_ax, v_ax = [a for a in range(3) if a != axis]
                base = len(pos)
                for du, dv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    p = [0.0, 0.0, 0.0]
                    p[axis] = 0.5 * s
                    p[u_ax], p[v_ax] = 0.5 * du, 0.5 * dv
                    pos.append(p)
                    nrm.append(n)
                    uv.append([(du + 1) / 2, (1 - dv) / 2])
                tri = [0, 1, 2, 0, 2, 3] if s > 0 else [0, 2, 1, 0, 3, 2]
                if axis == 1:
                    tri = [0, 2, 1, 0, 3, 2] if s > 0 else [0, 1, 2, 0, 2, 3]
                idx += [base + t for t in tri]
        G = self.g

        def acc(arr, comp, typ, target, mm=False):
            v = self._view(arr.tobytes(), target)
            a = {"bufferView": v, "componentType": comp, "count": int(arr.shape[0]), "type": typ}
            if mm:
                a["min"] = [float(x) for x in arr.min(0)]
                a["max"] = [float(x) for x in arr.max(0)]
            G["accessors"].append(a)
            return len(G["accessors"]) - 1
        self._cube = {"POSITION": acc(np.array(pos, np.float32), 5126, "VEC3", 34962, True),
                      "NORMAL": acc(np.array(nrm, np.float32), 5126, "VEC3", 34962),
                      "TEXCOORD_0": acc(np.array(uv, np.float32), 5126, "VEC2", 34962),
                      "_idx": acc(np.array(idx, np.uint16), 5123, "SCALAR", 34963)}
        return self._cube

    def add_carrier(self, name: str, png_path: str, at=(0.0, 0.0, 0.0)) -> int:
        """A cube node whose material embeds png_path: the importer uploads the PNG as an Image and sets the
        MeshPart's texture to it. Returns the node index (parent it with add_group)."""
        G = self.g
        c = self._cube_accessors()
        iv = self._view(open(png_path, "rb").read())
        G["images"].append({"bufferView": iv, "mimeType": "image/png", "name": name})
        if not G["samplers"]:
            G["samplers"].append({"magFilter": 9728, "minFilter": 9986, "wrapS": 33071, "wrapT": 33071})
        G["textures"].append({"source": len(G["images"]) - 1, "sampler": 0})
        G["materials"].append({"name": name, "pbrMetallicRoughness": {
            "baseColorTexture": {"index": len(G["textures"]) - 1}, "baseColorFactor": [1, 1, 1, 1],
            "metallicFactor": 0.0, "roughnessFactor": 1.0}})
        G["meshes"].append({"name": name, "primitives": [{
            "attributes": {k: v for k, v in c.items() if not k.startswith("_")}, "indices": c["_idx"],
            "material": len(G["materials"]) - 1}]})
        self.tris += 12
        self.meshes += 1
        G["nodes"].append({"name": name, "mesh": len(G["meshes"]) - 1, "translation": [float(x) for x in at]})
        return len(G["nodes"]) - 1

    def add_group(self, name: str, children: list[int]):
        if children:
            self.g["nodes"].append({"name": name, "children": children})
            self.g["scenes"][0]["nodes"].append(len(self.g["nodes"]) - 1)

    def save(self, path: str) -> int:
        for k in ("images", "textures", "samplers"):
            if not self.g[k]:
                del self.g[k]
        write_glb(path, self.g, bytes(self.bin))
        return os.path.getsize(path)


# ---- planning ----------------------------------------------------------------------------------------------------------

def carrier_name(kit_id: str | None, palette: str) -> str:
    return f"TX__{kit_id or 'atlas'}__{palette}"


def parse_carrier(name: str) -> tuple[str | None, str] | None:
    if not name.startswith("TX__"):
        return None
    kid, pal = name[4:].rsplit("__", 1)
    return (None if kid == "atlas" else kid), pal


def plan(jobs: list[dict], sizes: dict[str, int], tris: dict[str, int], parts: dict[str, int],
         max_bytes: int, max_meshes: int, max_tris: int) -> list[list[dict]]:
    """Greedy first-fit of upload jobs (upload.pending) into packs. A Model job weighs its GLB bytes, its mesh
    count and triangles; an Image job its PNG bytes plus one 12-tri carrier mesh."""
    packs: list[dict] = []
    for j in sorted(jobs, key=lambda j: (j["kind"] != "Model", -sizes[j["key"]])):
        b = sizes[j["key"]] + 1024
        m = parts.get(j["key"], 1)
        t = tris.get(j["key"], 12)
        if b > max_bytes:
            raise ValueError(f"{j['key']}: {b} bytes alone is over the pack limit {max_bytes}")
        for p in packs:
            if p["bytes"] + b <= max_bytes and p["meshes"] + m <= max_meshes and p["tris"] + t <= max_tris:
                break
        else:
            p = {"bytes": 0, "meshes": 0, "tris": 0, "jobs": []}
            packs.append(p)
        p["bytes"] += b
        p["meshes"] += m
        p["tris"] += t
        p["jobs"].append(j)
    return [p["jobs"] for p in packs]
