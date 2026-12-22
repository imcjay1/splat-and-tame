#!/usr/bin/env python3
"""Render our own kit pieces as icon masters: transparent PNG, three-quarter camera, key light from the upper left.

  python3 tools/voxel/build.py W_SplatPistol                       # the mesh and texture must be built first
  python3 tools/ui7/render_kit_icon.py out.png W_SplatPistol@hub glow=FF4F6D az=-125 el=22 size=768
  python3 tools/ui7/render_kit_icon.py out.png G_GateArch_Meadow@meadow G_GateBarrier_A@meadow:0,0,0

  python3 tools/ui7/render_kit_icon.py out.png V/coin                               # an icon-only prop (icon_models.py)
  python3 tools/ui7/render_kit_icon.py out.png "V/ball,colour=FF4F9A,r=5:3,2,-6:0:0.2"

A piece is KitId@palette[:x,y,z[:turn degrees[:scale]]] in studs, front = -Z as in the kit. Several pieces make one scene.
More per piece: KitId@palette#FFD23E sets that piece's Neon colour; a fifth field roll,cx,cy,cz turns it about the front
axis through a point. KIT_ROOT=/path reads the meshes of another checkout.
Settings: az, el (camera, degrees; az 0 looks at the front, positive swings to the piece's right), size, samples,
sat (saturation, 1.25 matches the painted icons), fit=<piece> (frame that piece, to line two renders up as layers), glow (hex colour of Neon parts, e.g. the paint tank).
Run it through tools/ui7/cut_icons.py afterwards for the padding and the ink outline.
"""
import json
import math
import os
import struct
import sys

import bpy
import numpy as np
from mathutils import Vector

ROOT = os.environ.get("KIT_ROOT") or os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CT = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read_glb(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    blob = b[20 + n + 8:]

    def acc(i):
        a = j["accessors"][i]
        v = j["bufferViews"][a["bufferView"]]
        off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        c = NC[a["type"]]
        return np.frombuffer(blob, CT[a["componentType"]], a["count"] * c, off).reshape(-1, c)

    for m in j["meshes"]:
        for p in m["primitives"]:
            at = p["attributes"]
            mat = j["materials"][p["material"]]
            yield (m["name"], acc(at["POSITION"]), acc(at["TEXCOORD_0"]) if "TEXCOORD_0" in at else None,
                   acc(p["indices"]).reshape(-1, 3), mat)


def lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hexrgb(h):
    return [lin(int(h[i:i + 2], 16) / 255) for i in (0, 2, 4)]


def material(name, tex=None, rgb=None, glow=False, sat=1.25):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.45
    hsv = nt.nodes.new("ShaderNodeHueSaturation")
    hsv.inputs["Saturation"].default_value = 1.0 if rgb else sat
    hsv.inputs["Value"].default_value = 1.0 if rgb else 1.12
    if tex:
        im = nt.nodes.new("ShaderNodeTexImage")
        im.image = bpy.data.images.load(tex)
        im.interpolation = "Closest"
        nt.links.new(im.outputs["Color"], hsv.inputs["Color"])
    else:
        hsv.inputs["Color"].default_value = (*rgb, 1)
    nt.links.new(hsv.outputs["Color"], bsdf.inputs["Base Color"])
    if glow:
        nt.links.new(hsv.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 0.35
    return m


FACES = [((-1, 0, 0), [(0, 0, 0), (0, 0, 1), (0, 1, 1), (0, 1, 0)]), ((1, 0, 0), [(1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1)]),
         ((0, -1, 0), [(0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1)]), ((0, 1, 0), [(0, 1, 0), (0, 1, 1), (1, 1, 1), (1, 1, 0)]),
         ((0, 0, -1), [(0, 0, 0), (0, 1, 0), (1, 1, 0), (1, 0, 0)]), ((0, 0, 1), [(0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)])]


def add_cells(name, cells, pos, turn, scale):
    """Cells {(x, y, z): hex} as one mesh of the visible faces, one material per colour, with a little block-to-block
    variation so big flat areas still read as voxels."""
    vs, fs, mi, mats = [], [], [], {}
    c, s = math.cos(turn), math.sin(turn)
    for (x, y, z), col in sorted(cells.items()):
        shade = (x * 73856093 ^ y * 19349663 ^ z * 83492791) % 3
        k = mats.setdefault((col, shade), len(mats))
        for n, quad in FACES:
            if (x + n[0], y + n[1], z + n[2]) in cells:
                continue
            b = len(vs)
            for qx, qy, qz in quad:
                X, Y, Z = (x + qx - 0.5) * scale, (y + qy - 0.5) * scale, (z + qz - 0.5) * scale
                vs.append((X * c - Z * s + pos[0], X * s + Z * c + pos[2], Y + pos[1]))
            fs.append((b, b + 1, b + 2, b + 3))
            mi.append(k)
    me = bpy.data.meshes.new(name)
    me.from_pydata(vs, [], fs)
    for (col, shade), _ in mats.items():
        me.materials.append(material(col, rgb=[q * (1.0, 0.93, 1.06)[shade] for q in hexrgb(col)]))
    me.polygons.foreach_set("material_index", mi)
    bpy.context.scene.collection.objects.link(bpy.data.objects.new(name, me))
    return np.array(vs)


def add_prop(spec):
    parts = spec[2:].split(":")
    name, *kw = parts[0].split(",")
    args = {}
    for a in kw:
        k, v = a.split("=")
        args[k] = v if k in ("colour", "light", "dark", "shine", "mark", "paint", "label") else float(v)
    pos = [float(v) for v in parts[1].split(",")] if len(parts) > 1 and parts[1] else [0, 0, 0]
    turn = math.radians(float(parts[2])) if len(parts) > 2 and parts[2] else 0
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import icon_models
    return add_cells(name, icon_models.MODELS[name](**args), pos, turn, float(parts[3]) if len(parts) > 3 else 1)


def add_piece(spec, glow, sat):
    if spec.startswith("V/"):
        return add_prop(spec)
    parts = spec.split(":")
    kid, pal = parts[0].split("@")
    if "#" in pal:
        pal, glow = pal.split("#")
    roll = [float(v) for v in parts[4].split(",")] if len(parts) > 4 and parts[4] else None
    pos = [float(v) for v in parts[1].split(",")] if len(parts) > 1 and parts[1] else [0, 0, 0]
    turn = math.radians(float(parts[2])) if len(parts) > 2 and parts[2] else 0
    scale = float(parts[3]) if len(parts) > 3 else 1
    entry = json.load(open(f"{ROOT}/assets/kit/entries/{kid}.json"))
    tex = f"{ROOT}/assets/kit/textures/{kid}__{pal}.png"
    if not os.path.exists(tex):  # shared-texture pieces read the area atlas of the palette
        tex = f"{ROOT}/assets/kit/textures/atlas__{pal}.png"
        if not os.path.exists(tex):
            sys.path.insert(0, f"{ROOT}/tools/voxel")
            from voxkit import kit
            kit.write_atlases([pal])
    pts = []
    for name, v, uv, tri, mat in read_glb(f"{ROOT}/{entry['files']['glb']}"):
        # the exporter mirrors Z in the GLB (voxkitFlipZ): undo it, so -Z is the front again
        x, y, z = v[:, 0] * scale, v[:, 1] * scale, -v[:, 2] * scale
        if roll:
            c, s = math.cos(math.radians(roll[0])), math.sin(math.radians(roll[0]))
            x, y = (x - roll[1]) * c - (y - roll[2]) * s + roll[1], (x - roll[1]) * s + (y - roll[2]) * c + roll[2]
        c, s = math.cos(turn), math.sin(turn)
        X, Z = x * c - z * s + pos[0], x * s + z * c + pos[2]
        # studs (X right, Y up, -Z front) -> Blender (X right, Z up, -Y front)
        co = np.stack([X, Z, y + pos[1]], 1)
        me = bpy.data.meshes.new(name)
        me.from_pydata(co.tolist(), [], tri.tolist())
        neon = "emissiveFactor" in mat
        if uv is not None:
            lay = me.uv_layers.new(name="uv")
            for i, l in enumerate(me.loops):
                u = uv[l.vertex_index]
                lay.data[i].uv = (float(u[0]), 1 - float(u[1]))
            me.materials.append(material(name, tex=tex, sat=sat))
        else:
            rgb = hexrgb(glow) if (neon and glow) else [float(q) for q in mat["pbrMetallicRoughness"]["baseColorFactor"][:3]]
            if not (neon and glow):
                rgb = [lin(q) for q in rgb]
            me.materials.append(material(name, rgb=rgb, glow=neon))
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        pts.append(co)
    return np.concatenate(pts)


def main():
    argv = sys.argv[1:]
    out, rest = argv[0], argv[1:]
    opt = dict(az="-40", el="22", size="768", samples="40", sat="1.25", glow="")
    pieces = []
    for a in rest:
        if a.startswith("fit=") or ("=" in a and "/" not in a and "@" not in a):
            k, v = a.split("=", 1)
            opt[k] = v
        else:
            pieces.append(a)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    pts = np.concatenate([add_piece(p, opt["glow"], float(opt["sat"])) for p in pieces])
    if opt.get("fit"):  # frame another piece instead, so two renders line up as layers
        have = set(bpy.data.objects)
        pts = add_piece(opt["fit"], opt["glow"], 1.0)
        for ob in set(bpy.data.objects) - have:
            bpy.data.objects.remove(ob)
    az, el = math.radians(float(opt["az"])), math.radians(float(opt["el"]))
    d = Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    q = (-d).to_track_quat("-Z", "Y")
    cam.rotation_euler = q.to_euler()
    R = np.array(q.to_matrix())
    loc = pts @ R  # camera-space coordinates, to fit the frame round the true silhouette
    lo, hi = loc.min(0), loc.max(0)
    mid = (lo + hi) / 2
    span = float(max(hi[0] - lo[0], hi[1] - lo[1]))
    cam.data.type = "PERSP"
    cam.data.lens = 85
    dist = span * 85 / 36 * 1.12 + float(hi[2] - lo[2]) / 2
    cam.location = Vector(R @ mid) + d * dist
    cam.data.clip_end = dist * 4
    # key from the upper left of the picture, soft fill from the right, a cool rim: the same for every icon
    right = Vector(R[:, 0]); up = Vector(R[:, 1])
    for vec, e, col, ang in ((d * 1.0 - right * 0.6 + up * 0.85, 4.6, (1, 0.96, 0.9), 12),
                             (d * 0.8 + right * 1.0 + up * 0.1, 1.1, (0.85, 0.9, 1), 40),
                             (-d * 0.8 + right * 0.5 + up * 0.8, 1.5, (0.8, 0.9, 1), 20)):
        li = bpy.data.lights.new("sun", "SUN")
        li.energy, li.color, li.angle = e, col, math.radians(ang)
        ob = bpy.data.objects.new("sun", li)
        ob.rotation_euler = vec.to_track_quat("Z", "Y").to_euler()
        sc.collection.objects.link(ob)
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.82, 1, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.55
    sc.world = w
    sc.render.engine = "CYCLES"
    sc.cycles.samples = int(opt["samples"])
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 4
    sc.view_settings.view_transform = "Standard"
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = int(opt["size"])
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.filepath = os.path.abspath(out)
    bpy.ops.render.render(write_still=True)


main()
