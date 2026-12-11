"""Writers: GLB (what Open Cloud's Model upload accepts) and OBJ/MTL (Blender, Studio's 3D Importer, debugging).

Units: 1 file unit = 1 stud. Y up, front is -Z, pivot at the bottom centre of the grid footprint.
"""
from __future__ import annotations

import io
import json
import struct

import numpy as np
from PIL import Image

from .mesher import MeshResult
from .palette import Palette


def png_bytes(rgb: np.ndarray) -> bytes:
    buf = io.BytesIO()
    Image.fromarray(rgb, "RGB").save(buf, "PNG", optimize=True)
    return buf.getvalue()


GLB_FLIP_Z = True  # Roblox's importer turns glTF 180 degrees about Y (glTF faces +Z, Roblox -Z); pre-turn to cancel it


def write_glb(path: str, res: MeshResult, palette: Palette, atlas_rgb: np.ndarray | None, name: str,
              embed: bool = True, flip_z: bool | None = None):
    """One node and mesh per Part. The textured part embeds the atlas; flat parts carry a colour factor (and an
    emissive factor for Neon) so the importer shows something sensible; the kit build script sets the real
    Material/Color in Studio anyway."""
    bin_chunks: list[bytes] = []
    views, accessors, meshes, nodes, materials = [], [], [], [], []
    offset = 0

    def add_view(data: bytes, target: int | None = None):
        nonlocal offset
        pad = (-len(data)) % 4
        bin_chunks.append(data + b"\x00" * pad)
        v = {"buffer": 0, "byteOffset": offset, "byteLength": len(data)}
        if target:
            v["target"] = target
        views.append(v)
        offset += len(data) + pad
        return len(views) - 1

    def add_acc(arr: np.ndarray, comp: int, typ: str, target: int, minmax: bool = False):
        view = add_view(arr.tobytes(), target)
        acc = {"bufferView": view, "componentType": comp, "count": int(arr.shape[0]), "type": typ}
        if minmax:
            acc["min"] = [float(x) for x in arr.min(0)]
            acc["max"] = [float(x) for x in arr.max(0)]
        accessors.append(acc)
        return len(accessors) - 1

    images, textures, samplers = [], [], []
    for p in res.parts:
        if p.textured and embed:
            if not textures:
                iv = add_view(png_bytes(atlas_rgb))
                images.append({"bufferView": iv, "mimeType": "image/png", "name": f"{name}_atlas"})
                samplers.append({"magFilter": 9728, "minFilter": 9986, "wrapS": 33071, "wrapT": 33071})
                textures.append({"source": 0, "sampler": 0})
            mat = {"name": p.name, "pbrMetallicRoughness": {"baseColorTexture": {"index": 0},
                                                             "baseColorFactor": [1, 1, 1, 1.0 - p.transparency],
                                                             "metallicFactor": 0.0, "roughnessFactor": 1.0}}
            if p.transparency > 0:
                mat["alphaMode"] = "BLEND"
        elif p.textured:
            # no embedded image: UVs still go up; BuildStages/KitLoader set TextureID to the area atlas
            mat = {"name": p.name, "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1.0 - p.transparency],
                                                             "metallicFactor": 0.0, "roughnessFactor": 1.0}}
        else:
            r, g, b = palette.rgb(p.role)
            mat = {"name": p.name, "pbrMetallicRoughness": {"baseColorFactor": [r, g, b, 1.0 - p.transparency],
                                                             "metallicFactor": 0.0, "roughnessFactor": 1.0}}
            if p.material == "Neon":
                mat["emissiveFactor"] = [r, g, b]
            if p.transparency > 0:
                mat["alphaMode"] = "BLEND"
        materials.append(mat)
        pos, nrm, idx = p.positions.astype(np.float32), p.normals.astype(np.float32), p.indices
        if (GLB_FLIP_Z if flip_z is None else flip_z):
            # measured 11 Dec 2026 with EditableMesh on an imported glyph: the importer maps (x, y, z) to (-x, y, -z),
            # a half turn about Y (no mirror). Pre-turn the same way; a rotation keeps the triangle winding.
            pos = pos * np.array([-1, 1, -1], np.float32)
            nrm = nrm * np.array([-1, 1, -1], np.float32)
        pa = add_acc(pos, 5126, "VEC3", 34962, minmax=True)
        na = add_acc(nrm, 5126, "VEC3", 34962)
        attrs = {"POSITION": pa, "NORMAL": na}
        if p.textured:
            attrs["TEXCOORD_0"] = add_acc(p.uvs.astype(np.float32), 5126, "VEC2", 34962)
        if idx.max() < 65536:
            ia = add_acc(idx.astype(np.uint16), 5123, "SCALAR", 34963)
        else:
            ia = add_acc(idx.astype(np.uint32), 5125, "SCALAR", 34963)
        meshes.append({"name": p.name, "primitives": [{"attributes": attrs, "indices": ia,
                                                       "material": len(materials) - 1}]})
        nodes.append({"name": p.name, "mesh": len(meshes) - 1})

    gltf = {
        "asset": {"version": "2.0", "generator": "voxkit (Splat and Tame)",
                  "extras": {"voxkitFlipZ": bool(GLB_FLIP_Z if flip_z is None else flip_z)}},
        "scene": 0,
        "scenes": [{"name": name, "nodes": list(range(len(nodes)))}],
        "nodes": nodes, "meshes": meshes, "materials": materials,
        "accessors": accessors, "bufferViews": views,
        "buffers": [{"byteLength": offset}],
    }
    if images:
        gltf.update(images=images, textures=textures, samplers=samplers)
    js = json.dumps(gltf, separators=(",", ":")).encode()
    js += b" " * ((-len(js)) % 4)
    binary = b"".join(bin_chunks)
    total = 12 + 8 + len(js) + 8 + len(binary)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A))
        f.write(js)
        f.write(struct.pack("<II", len(binary), 0x004E4942))
        f.write(binary)


def write_obj(path: str, res: MeshResult, palette: Palette, texture_file: str | None):
    mtl_path = path[:-4] + ".mtl"
    lines = [f"mtllib {mtl_path.rsplit('/', 1)[-1]}"]
    mtl = []
    vbase = 1
    for p in res.parts:
        lines.append(f"o {p.name}")
        lines.append(f"usemtl {p.name}")
        lines += [f"v {x:.4f} {y:.4f} {z:.4f}" for x, y, z in p.positions]
        lines += [f"vn {x:.0f} {y:.0f} {z:.0f}" for x, y, z in p.normals]
        if p.textured:
            lines += [f"vt {u:.6f} {1 - v:.6f}" for u, v in p.uvs]
        tri = p.indices.reshape(-1, 3) + vbase
        if p.textured:
            lines += [f"f {a}/{a}/{a} {b}/{b}/{b} {c}/{c}/{c}" for a, b, c in tri]
        else:
            lines += [f"f {a}//{a} {b}//{b} {c}//{c}" for a, b, c in tri]
        vbase += len(p.positions)
        if p.textured:
            mtl += [f"newmtl {p.name}", "Kd 1 1 1", f"map_Kd {texture_file}", ""]
        else:
            r, g, b = palette.rgb(p.role)
            mtl += [f"newmtl {p.name}", f"Kd {r:.4f} {g:.4f} {b:.4f}", ""]
    with open(path, "w") as f:
        f.write("\n".join(lines) + "\n")
    with open(mtl_path, "w") as f:
        f.write("\n".join(mtl) + "\n")
