"""original.py - builds ORIGINAL voxel creatures from code (no pack files, nothing derived from the pack).
exec after turntable.py and addons.py (uses new_scene, build_stage, render_set, purge_all, to_roblox)."""
import math, os, json, random
import numpy as np
import bpy
from mathutils import Vector

AR = "/Users/cam77/Documents/Roblox/SplatAndTame/assets"
TEX = 4   # texels per voxel in the atlas

def _h2c(h):
    h = h.lstrip("#"); return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])

class Creature:
    def __init__(s, cid, v=0.1, scale=1.5, rarity="Mythic"):
        s.cid, s.v, s.scale, s.rarity = cid, v, scale, rarity
        s.bones, s.parts, s.owner, s.attach, s.meta = {}, {}, {}, [], {}
        s.objs, s.arm, s.tris = [], None, 0

    # ---------------------------------------------------------------- voxel authoring
    def bone(s, name, parent, pivot, length=2):
        s.bones[name] = dict(parent=parent, pivot=tuple(pivot), length=length)

    def part(s, name, bone, glow=False, glass=False):
        s.parts[name] = dict(bone=bone, glow=glow, glass=glass, vox={})

    def move(s, src, dst, cond, col):
        for cell in list(s.parts[src]["vox"].keys()):
            if cond(*cell):
                del s.parts[src]["vox"][cell]; s.parts[dst]["vox"][cell] = col(*cell) if callable(col) else col; s.owner[cell] = dst

    def put(s, part, cell, col, force=False):
        cell = tuple(int(c) for c in cell)
        if cell in s.owner:
            if not force: return False
            del s.parts[s.owner[cell]]["vox"][cell]
        s.owner[cell] = part; s.parts[part]["vox"][cell] = col
        return True

    def box(s, part, x0, x1, y0, y1, z0, z1, col):
        for x in range(x0, x1 + 1):
            for y in range(y0, y1 + 1):
                for z in range(z0, z1 + 1):
                    s.put(part, (x, y, z), col(x, y, z) if callable(col) else col)

    def ell(s, part, c, r, col):
        cx, cy, cz = c; rx, ry, rz = r
        for x in range(int(math.floor(cx - rx)), int(math.ceil(cx + rx)) + 1):
            for y in range(int(math.floor(cy - ry)), int(math.ceil(cy + ry)) + 1):
                for z in range(int(math.floor(cz - rz)), int(math.ceil(cz + rz)) + 1):
                    if ((x + .5 - cx) / rx) ** 2 + ((y + .5 - cy) / ry) ** 2 + ((z + .5 - cz) / rz) ** 2 <= 1.0:
                        s.put(part, (x, y, z), col(x, y, z) if callable(col) else col)

    def paint(s, cell, col):
        p = s.owner.get(tuple(cell))
        if p: s.parts[p]["vox"][tuple(cell)] = col

    def outer(s, axis, sign, a, b, parts=None):
        """Outermost owned cell along `axis` seen from the `sign` side, for the other two coords (a,b) in axis order."""
        o = [i for i in range(3) if i != axis]
        for k in (range(70, -71, -1) if sign > 0 else range(-70, 71)):
            c = [0, 0, 0]; c[axis] = k; c[o[0]] = a; c[o[1]] = b; c = tuple(c)
            if c in s.owner and (parts is None or s.owner[c] in parts): return c
        return None

    def patch(s, axis, sign, ar, br, col, parts=None):
        for a in ar:
            for b in br:
                c = s.outer(axis, sign, a, b, parts)
                if c: s.paint(c, col)

    def line2(s, p0, p1):
        (a0, b0), (a1, b1) = p0, p1; n = max(abs(a1 - a0), abs(b1 - b0), 1)
        return [(round(a0 + (a1 - a0) * i / n), round(b0 + (b1 - b0) * i / n)) for i in range(n + 1)]

    # ---------------------------------------------------------------- mesh + atlas
    def _rects(s, pname):
        vox = s.parts[pname]["vox"]; out = []
        for axis in range(3):
            ua, va = [i for i in range(3) if i != axis]
            for sign in (1, -1):
                planes = {}
                for c in vox:
                    n = list(c); n[axis] += sign
                    if tuple(n) not in vox: planes.setdefault(c[axis], set()).add((c[ua], c[va]))
                for pl, cells in planes.items():
                    done = set()
                    for (u, w_) in sorted(cells):
                        if (u, w_) in done: continue
                        w = 1
                        while (u + w, w_) in cells and (u + w, w_) not in done: w += 1
                        h = 1
                        while all(((u + i, w_ + h) in cells and (u + i, w_ + h) not in done) for i in range(w)): h += 1
                        for i in range(w):
                            for j in range(h): done.add((u + i, w_ + j))
                        out.append(dict(part=pname, axis=axis, ua=ua, va=va, sign=sign, plane=pl, u0=u, v0=w_, w=w, h=h))
        return out

    def _tex(s, r):
        vox = s.parts[r["part"]]["vox"]; T = TEX
        tex = np.zeros((r["h"] * T, r["w"] * T, 3))
        for i in range(r["w"]):
            for j in range(r["h"]):
                c = [0, 0, 0]; c[r["axis"]] = r["plane"]; c[r["ua"]] = r["u0"] + i; c[r["va"]] = r["v0"] + j
                col = _h2c(vox[tuple(c)])
                rnd = random.Random(c[0] * 73856093 ^ c[1] * 19349663 ^ c[2] * 83492791 ^ r["axis"] * 7 ^ (r["sign"] + 2))
                col = np.clip(col * (0.95 + 0.10 * rnd.random()), 0, 1)
                tile = np.tile(col, (T, T, 1))
                tile[T - 1, :] *= 1.07; tile[:, 0] *= 1.07          # lit top and left rim
                tile[0, :] *= 0.80; tile[:, T - 1] *= 0.80          # shaded bottom and right rim
                tex[j * T:(j + 1) * T, i * T:(i + 1) * T] = np.clip(tile, 0, 1)
        return tex

    def build_mesh(s):
        purge_all()
        sc = new_scene("SAT_" + s.cid)
        rects = []
        for pn in s.parts: rects += s._rects(pn)
        for W in (1024, 2048, 4096):
            x = y = rowh = 0
            for r in sorted(rects, key=lambda r: -r["h"]):
                pw, ph = r["w"] * TEX + 2, r["h"] * TEX + 2
                if x + pw > W: x = 0; y += rowh; rowh = 0
                r["ax"], r["ay"] = x, y; x += pw; rowh = max(rowh, ph)
            H = y + rowh
            if H <= W: break
        s.atlas_size = (W, H)
        arr = np.zeros((H, W, 4))
        for r in rects:
            t = np.pad(s._tex(r), ((1, 1), (1, 1), (0, 0)), mode="edge")
            arr[r["ay"]:r["ay"] + t.shape[0], r["ax"]:r["ax"] + t.shape[1], :3] = t; arr[r["ay"]:r["ay"] + t.shape[0], r["ax"]:r["ax"] + t.shape[1], 3] = 1
        out = AR + "/creatures/original/" + s.cid; os.makedirs(out, exist_ok=True)
        img = bpy.data.images.new(s.cid + "_Base", W, H, alpha=True); img.pixels = arr.ravel().tolist()
        img.filepath_raw = out + "/" + s.cid + "_Base.png"; img.file_format = "PNG"; img.save(); s.image = img
        # armature
        ad = bpy.data.armatures.new("Armature"); arm = bpy.data.objects.new("Armature", ad); sc.collection.objects.link(arm)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.mode_set(mode="EDIT")
        eb = {}
        for n, b in s.bones.items():
            e = ad.edit_bones.new(n); p = Vector(b["pivot"]) * s.v
            e.head = p; e.tail = p + Vector((0, 0, b["length"] * s.v)); eb[n] = e
        for n, b in s.bones.items():
            if b["parent"]: eb[n].parent = eb[b["parent"]]
        bpy.ops.object.mode_set(mode="OBJECT")
        s.arm = arm
        mats = {}
        for g in (False, True):
            m = bpy.data.materials.new("%s_%s" % (s.cid, "Neon" if g else "Plastic")); m.use_nodes = True
            nt = m.node_tree; b = nt.nodes["Principled BSDF"]
            tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = img; tn.interpolation = "Closest"
            nt.links.new(tn.outputs["Color"], b.inputs["Base Color"]); b.inputs["Roughness"].default_value = 0.9
            if g:
                nt.links.new(tn.outputs["Color"], b.inputs["Emission Color"]); b.inputs["Emission Strength"].default_value = 0.8
            mats[g] = m
        s.tris = 0
        for pn, P in s.parts.items():
            vs, fs, uvs = [], [], []
            for r in [r for r in rects if r["part"] == pn]:
                ax, ua, va = r["axis"], r["ua"], r["va"]
                p = r["plane"] + (1 if r["sign"] > 0 else 0)
                cs = [(r["u0"], r["v0"]), (r["u0"] + r["w"], r["v0"]), (r["u0"] + r["w"], r["v0"] + r["h"]), (r["u0"], r["v0"] + r["h"])]
                pts = []
                for (u, vv) in cs:
                    q = [0, 0, 0]; q[ax] = p; q[ua] = u; q[va] = vv; pts.append(q)
                nrm = [0, 0, 0]; nrm[ax] = r["sign"]
                e1 = np.subtract(pts[1], pts[0]); e2 = np.subtract(pts[2], pts[0])
                if np.dot(np.cross(e1, e2), nrm) < 0: cs = cs[::-1]; pts = pts[::-1]
                base = len(vs)
                for (u, vv), q in zip(cs, pts):
                    vs.append(tuple(c * s.v for c in q))
                    uvs.append(((r["ax"] + 1 + (u - r["u0"]) * TEX) / W, (r["ay"] + 1 + (vv - r["v0"]) * TEX) / H))
                fs.append((base, base + 1, base + 2, base + 3))
            me = bpy.data.meshes.new(pn); me.from_pydata(vs, [], fs)
            uvl = me.uv_layers.new(name="UV")
            for fi, f in enumerate(me.polygons):
                for k, li in enumerate(f.loop_indices): uvl.data[li].uv = uvs[fi * 4 + k]
            me.materials.append(mats[P["glow"]])
            ob = bpy.data.objects.new(pn, me); sc.collection.objects.link(ob)
            vg = ob.vertex_groups.new(name=P["bone"]); vg.add(list(range(len(vs))), 1.0, "REPLACE")
            md = ob.modifiers.new("Armature", "ARMATURE"); md.object = arm
            ob.parent = arm
            s.objs.append(ob); s.tris += 2 * len(fs)
        s.rect_count = len(rects)
        return s.tris

    # ---------------------------------------------------------------- animation
    def action(s, name, length, fn, step=0.1, fps=30):
        arm, v = s.arm, s.v
        for pb in arm.pose.bones: pb.rotation_mode = "XYZ"
        act = bpy.data.actions.new(name); act.use_fake_user = True
        arm.animation_data_create(); arm.animation_data.action = act
        n = int(round(length / step))
        for k in range(n + 1):
            t = min(length, k * step); data = fn(t); f = 1 + t * fps
            for bn, pb in arm.pose.bones.items():
                d = data.get(bn, {}); lx, ly, lz = d.get("loc", (0, 0, 0)); rx, ry, rz = d.get("rot", (0, 0, 0)); sc = d.get("scale", 1.0)
                pb.location = (lx * v, lz * v, -ly * v)                      # world axes -> bone-local axes
                pb.rotation_euler = (math.radians(rx), math.radians(rz), -math.radians(ry))
                pb.scale = (sc, sc, sc)
                pb.keyframe_insert("location", frame=f); pb.keyframe_insert("rotation_euler", frame=f); pb.keyframe_insert("scale", frame=f)
        for pb in arm.pose.bones:
            pb.location = (0, 0, 0); pb.rotation_euler = (0, 0, 0); pb.scale = (1, 1, 1)
        arm.animation_data.action = None
        bpy.context.scene.frame_end = max(bpy.context.scene.frame_end, int(1 + length * fps))
        return act

    # ---------------------------------------------------------------- stage, render, export, json
    def set_pose(s, pose):
        s.arm.animation_data_create(); s.arm.animation_data.action = None
        for pb in s.arm.pose.bones: pb.rotation_mode = "XYZ"
        for bn, d in pose.items():
            rx, ry, rz = d.get("rot", (0, 0, 0)); pb = s.arm.pose.bones[bn]
            pb.rotation_euler = (math.radians(rx), math.radians(rz), -math.radians(ry))
        bpy.context.view_layer.update()

    def clear_pose(s):
        for pb in s.arm.pose.bones: pb.location = (0, 0, 0); pb.rotation_euler = (0, 0, 0); pb.scale = (1, 1, 1)
        bpy.context.view_layer.update()

    def stage(s, size=1024, samples=48, pose=None, zoom=1.0, shift=0.0):
        if pose: s.set_pose(pose)
        s.pivot = build_stage([s.arm] + s.objs, size, samples, sky="blue")
        if zoom != 1.0:
            cam = bpy.data.objects["Cam"]; foc = bpy.data.objects["Focus"]
            cam.location = foc.location + (cam.location - foc.location) * zoom
        if shift:
            cam = bpy.data.objects["Cam"]; foc = bpy.data.objects["Focus"]; bpy.context.view_layer.update()
            right = cam.matrix_world.to_3x3() @ Vector((1, 0, 0)); d = (cam.location - foc.location).length * shift
            cam.location += right * d; foc.location += right * d
        return s.pivot

    def render(s, hero_yaw=0.0):
        out = AR + "/art-direction/renders/" + s.cid; os.makedirs(out, exist_ok=True)
        sc = bpy.context.scene
        files = render_set(s.pivot, s.cid, out, sc.render.resolution_x)
        return out

    def export(s):
        out = AR + "/creatures/original/" + s.cid
        sc = bpy.context.scene
        for o in sc.objects: o.select_set(False)
        for o in s.objs: o.select_set(True)
        s.arm.select_set(True); bpy.context.view_layer.objects.active = s.arm
        s.arm.animation_data.action = None; sc.render.fps = 30
        bpy.ops.export_scene.fbx(filepath=out + "/" + s.cid + ".fbx", use_selection=True, object_types={"ARMATURE", "MESH"},
                                 axis_forward="Z", axis_up="Y", add_leaf_bones=False, bake_anim=True, bake_anim_use_all_actions=True,
                                 bake_anim_use_nla_strips=False, path_mode="COPY", embed_textures=True, mesh_smooth_type="FACE")
        bpy.ops.wm.save_as_mainfile(filepath=out + "/" + s.cid + ".blend", copy=True)

    def R(s, vec):   # blender voxel-unit vector -> roblox studs
        x, y, z = [c * s.v * s.scale for c in vec]
        return [round(-x, 3), round(z, 3), round(y, 3)]

    def add_attach(s, name, bone, pos, **spec):
        s.attach.append(dict(name=name, bone=bone, pos=pos, spec=spec))

    def json(s, extra=None):
        parts = []
        for pn, P in s.parts.items():
            cs = np.array(list(P["vox"].keys())); lo, hi = cs.min(0), cs.max(0) + 1
            cols = list(P["vox"].values())
            parts.append(dict(name=pn, bone=P["bone"], material="Neon" if P["glow"] else "Glass" if P.get("glass") else "SmoothPlastic", **({"transparency": 0.35} if P.get("glass") else {}), dominantColour=max(set(cols), key=cols.count),
                              centre=s.R((lo + hi) / 2), size=[round(float(hi[0] - lo[0]) * s.v * s.scale, 3), round(float(hi[2] - lo[2]) * s.v * s.scale, 3), round(float(hi[1] - lo[1]) * s.v * s.scale, 3)],
                              voxels=len(P["vox"])))
        bones = [dict(name=n, parent=b["parent"], pivot=s.R(b["pivot"])) for n, b in s.bones.items()]
        att = [dict(name=a["name"], bone=a["bone"], offsetFromBone=s.R(np.subtract(a["pos"], s.bones[a["bone"]]["pivot"])), **a["spec"]) for a in s.attach]
        d = dict(id=s.cid, rarity=s.rarity, original=True, textureFile=s.cid + "_Base.png", scaleVsBlender=s.scale, voxelStuds=round(s.v * s.scale, 4),
                 triangles=s.tris, note="All positions are Roblox studs (-Z forward, +Y up) relative to the Root bone origin unless stated; offsetFromBone is relative to that bone's pivot. Bone names match the FBX armature; one MeshPart per part, skinned to its bone.",
                 bones=bones, parts=parts, attachments=att)
        d.update(s.meta)
        if extra: d.update(extra)
        with open(AR + "/creatures/original/" + s.cid + "/" + s.cid + "_roblox.json", "w") as f: json.dump(d, f, indent=2)
        return d

def sine(t, period, phase=0.0, amp=1.0):
    return amp * math.sin(2 * math.pi * t / period + phase)

def ease(x):
    x = max(0.0, min(1.0, x)); return x * x * (3 - 2 * x)
