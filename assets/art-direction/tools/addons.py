"""Add-on helpers for Splat and Tame recolours (Blender, via MCP). Mac-only use; output is git-ignored.

Needs turntable.py to be exec'd first (uses its helpers). Everything here works in Blender coordinates
(+Z up, creature faces -Y) and converts to Roblox axes only when writing <Id>_roblox.json.
"""
import json, math, os, random
import numpy as np
import bpy, bmesh
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

# ------------------------------------------------------------------ housekeeping

def purge_all():
    """Remove every SAT_ scene and all orphan data so each creature starts clean (keeps the user's own scene)."""
    keep = bpy.data.scenes.get("Scene")
    if keep:
        bpy.context.window.scene = keep
    for s in [s for s in bpy.data.scenes if s.name.startswith("SAT_") or s.name.startswith("TMP")]:
        for o in list(s.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.scenes.remove(s)
    user_objs = {"Camera", "Cube", "Light"}
    for o in [o for o in bpy.data.objects if o.name not in user_objs]:
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.actions, bpy.data.meshes, bpy.data.armatures, bpy.data.materials, bpy.data.cameras, bpy.data.lights, bpy.data.worlds, bpy.data.images):
        for d in list(coll):
            if d.users == 0 or d.name.split(".")[0] in {"SkyGradient", "GrassDisc", "Cam", "Key", "Rim"} or d.name.endswith("_Atlas") or d.name.endswith("_Base") or "_Base." in d.name:
                try:
                    coll.remove(d)
                except Exception:
                    pass
    for a in list(bpy.data.actions):
        try:
            bpy.data.actions.remove(a)
        except Exception:
            pass

# ------------------------------------------------------------------ geometry queries

def dominant_groups(mesh):
    names = {g.index: g.name for g in mesh.vertex_groups}
    out = []
    for vt in mesh.data.vertices:
        out.append(names[max(vt.groups, key=lambda g: g.weight).group] if vt.groups else None)
    return out

def grid_origin(mesh, v):
    co = np.array([vt.co[:] for vt in mesh.data.vertices])
    o = []
    for k in range(3):
        r = np.mod(co[:, k], v)
        r[r > v - 1e-3] = 0.0
        o.append(float(np.median(r)))
    return np.array(o)

def part_info(mesh):
    """{group: (lo, hi, centre)} in Blender units, from the original mesh (call before adding anything)."""
    dg = dominant_groups(mesh); co = np.array([vt.co[:] for vt in mesh.data.vertices]); out = {}
    for g in set(dg):
        m = np.array([x == g for x in dg]); lo, hi = co[m].min(0), co[m].max(0)
        out[g] = (lo, hi, (lo + hi) / 2)
    return out

def describe(mesh):
    v = voxel_size(mesh); o = grid_origin(mesh, v); info = part_info(mesh)
    img = atlas_of(mesh)
    print("voxel", v, "origin", np.round(o, 4), "atlas", img.size[:], "tris", sum(len(p.vertices) - 2 for p in mesh.data.polygons))
    for g, (lo, hi, c) in info.items():
        print("  %-8s lo(vox) %s hi(vox) %s" % (g, np.round((lo - o) / v, 1).tolist(), np.round((hi - o) / v, 1).tolist()))
    return v, o

def group_polys(mesh, group):
    dg = dominant_groups(mesh); me = mesh.data
    return [p for p in me.polygons if all(dg[i] == group for i in p.vertices)]

def occupied_cells(mesh, group, v, o):
    """Voxel cells (integer triples) whose centre lies inside the part, by ray parity on the part's own faces."""
    me = mesh.data
    polys = group_polys(mesh, group)
    bvh = BVHTree.FromPolygons([vt.co[:] for vt in me.vertices], [p.vertices[:] for p in polys])
    pts = np.array([me.vertices[i].co[:] for p in polys for i in p.vertices])
    lo = np.floor((pts.min(0) - o) / v + 1e-6).astype(int); hi = np.ceil((pts.max(0) - o) / v - 1e-6).astype(int)
    d = Vector((1.0, 0.00131, 0.00217))
    occ = set()
    for cx in range(lo[0], hi[0]):
        for cy in range(lo[1], hi[1]):
            for cz in range(lo[2], hi[2]):
                p = Vector(((cx + 0.5) * v + o[0], (cy + 0.5) * v + o[1], (cz + 0.5) * v + o[2]))
                n = 0; org = p
                for _ in range(32):
                    h, _, _, _ = bvh.ray_cast(org, d)
                    if h is None:
                        break
                    n += 1; org = h + d * 1e-4
                if n % 2 == 1:
                    occ.add((cx, cy, cz))
    return occ

def shell_cells(occ):
    nb = [(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)]
    return {c for c in occ if any((c[0] + a, c[1] + b, c[2] + d) not in occ for a, b, d in nb)}

def cell_world(c, v, o):
    return Vector(((c[0] + 0.5) * v + o[0], (c[1] + 0.5) * v + o[1], (c[2] + 0.5) * v + o[2]))

def tip_cells(mesh, group, v, o, axis, depth, sign=1, shell=True):
    """Cells of a part within `depth` voxels of its extreme along `axis` (0=x,1=y,2=z), optionally shell only."""
    occ = occupied_cells(mesh, group, v, o)
    cells = shell_cells(occ) if shell else occ
    ext = max(c[axis] * sign for c in occ)
    return sorted(c for c in cells if c[axis] * sign >= ext - depth + 1)

# ------------------------------------------------------------------ pattern painting

def blobs(centres):
    """centres: [(x, y, z, r)] in voxel units. Returns fn(P) -> bool array for P = Nx3 cell centres in voxel units."""
    cs = np.array(centres, dtype=float)
    def fn(P):
        d = np.linalg.norm(P[:, None, :] - cs[None, :, :3], axis=2)
        return (d < cs[None, :, 3]).any(axis=1)
    return fn

def stripes(axis, period, width, phase=0):
    def fn(P):
        return ((np.floor(P[:, axis]) - phase) % period) < width
    return fn

def recolour_with_pattern(mesh, base_by_part, default, accent, contrast, pattern=None, dark_groups=(), glint_groups=None, white_ok=False):
    """Like recolour_parts, plus a pattern: {'groups': [...], 'fn': fn, 'ramp': [...], 'accent': [...]|None}."""
    img = atlas_of(mesh); px = read_px(img); W, H = img.size
    v = voxel_size(mesh); o = grid_origin(mesh, v)
    rects = part_pixel_rects(mesh)
    hsv_all = rgb_to_hsv(px[..., :3]); neutral_all = (hsv_all[..., 1] < 0.03) & (lum(px[..., :3]) > 0.88) & (px[..., 3] > 0.5)
    prot = np.zeros(px.shape[:2], dtype=bool)
    for gname, rl in rects.items():
        if glint_groups is not None and gname not in glint_groups:
            continue
        for x0, y0, x1, y1 in rl:
            sub = neutral_all[y0:y1, x0:x1]
            if sub.size and sub.mean() < 0.5:
                prot[y0:y1, x0:x1] |= sub
    pats = [pattern] if isinstance(pattern, dict) else list(pattern or [])
    pat_masks = []
    for pt in pats:
        pat = np.zeros(px.shape[:2], dtype=bool)
        me = mesh.data; uvl = me.uv_layers.active.data; dg = dominant_groups(mesh)
        for p in me.polygons:
            grp = dg[p.vertices[0]]
            if grp not in pt["groups"] or not all(dg[i] == grp for i in p.vertices):
                continue
            uvs = np.array([[uvl[li].uv[0] * W, uvl[li].uv[1] * H] for li in p.loop_indices])
            pos = np.array([me.vertices[i].co[:] for i in p.vertices])
            A = np.c_[uvs, np.ones(len(uvs))]
            M, *_ = np.linalg.lstsq(A, pos, rcond=None)           # affine uv -> xyz
            x0, y0 = int(math.floor(uvs[:, 0].min() + 1e-4)), int(math.floor(uvs[:, 1].min() + 1e-4))
            x1, y1 = int(math.ceil(uvs[:, 0].max() - 1e-4)), int(math.ceil(uvs[:, 1].max() - 1e-4))
            xs, ys = np.meshgrid(np.arange(x0, x1), np.arange(y0, y1))
            T = np.c_[xs.ravel() + 0.5, ys.ravel() + 0.5, np.ones(xs.size)]
            xyz = T @ M - np.array(p.normal[:]) * 0.5 * v        # step inside the voxel that owns this face
            P = (xyz - o) / v
            P = np.floor(P + 1e-6) + 0.5
            pat[ys.ravel(), xs.ravel()] = pt["fn"](P)
        pat_masks.append(pat)
    for grp, rl in rects.items():
        mask = np.zeros(px.shape[:2], dtype=bool)
        for x0, y0, x1, y1 in rl:
            mask[y0:y1, x0:x1] = True
        region = px[mask][:, :3]
        a = recolour_pixels(region, base_by_part.get(grp, default), accent, contrast=contrast, keep=prot[mask], dark_fur=grp in dark_groups, protect_hi=(1.1 if white_ok else 0.985))
        for pt, pm in zip(pats, pat_masks):
            if grp in pt["groups"]:
                bb = recolour_pixels(region, pt["ramp"], pt.get("accent"), contrast=pt.get("contrast", contrast), keep=prot[mask], dark_fur=(2 if pt.get("dark") else (grp in dark_groups)), protect_hi=(1.1 if white_ok else 0.985))
                a = np.where(pm[mask][:, None], bb, a)
        px[mask, :3] = a
    # pixels that no part rectangle covers (mixed-group faces such as tusks or head fronts) get the default ramp
    covered = np.zeros(px.shape[:2], dtype=bool)
    for rl in rects.values():
        for x0, y0, x1, y1 in rl:
            covered[y0:y1, x0:x1] = True
    left = (~covered) & (px[..., 3] > 0.5)
    if left.any():
        px[left, :3] = recolour_pixels(px[left][:, :3], default, accent, contrast=contrast, keep=None, dark_fur=bool(dark_groups), protect_hi=(1.1 if white_ok else 0.985))
    write_px(img, px)
    return img

# ------------------------------------------------------------------ add-on objects

def material_kind(name):
    return "Glass" if ("Glass" in name) else ""

def _material(name, hexcol, neon):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]; c = (*hex_to_rgb(hexcol), 1.0)
    b.inputs["Base Color"].default_value = c; b.inputs["Roughness"].default_value = 0.7 if not neon else 0.4
    if hexcol and material_kind(name) == "Glass":
        b.inputs["Alpha"].default_value = 0.65
        try: m.surface_render_method = "BLENDED"
        except Exception: pass
    if neon:
        dk = tuple(x*0.55 for x in c[:3]) + (1.0,)  # dim base so emission does not blow out to white
        b.inputs["Base Color"].default_value = dk
        b.inputs["Emission Color"].default_value = c; b.inputs["Emission Strength"].default_value = 0.45
    return m

def make_addon(name, cells, v, o, colour, material, arm, parent_group, size_mul=1.0, colours=None):
    """Separate mesh object of cubes (one per cell), parented to the bone `parent_group`. Returns the cell list."""
    bm = bmesh.new()
    for c in cells:
        bmesh.ops.create_cube(bm, size=v * size_mul, matrix=Matrix.Translation(cell_world(c, v, o)))
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    obj = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(obj)
    me.materials.append(_material(name + "_mat", colour, material == "Neon"))
    obj.parent = arm; obj.parent_type = "BONE"; obj.parent_bone = parent_group
    arm.data.pose_position = "REST"; bpy.context.view_layer.update()
    pb = arm.pose.bones[parent_group]
    obj.matrix_parent_inverse = (arm.matrix_world @ pb.matrix @ Matrix.Translation((0, pb.bone.length, 0))).inverted()   # bone parenting is relative to the bone tail
    return obj

def free_cube_addon(name, centres_vox, size_vox, v, o, colour, material, arm, parent_group):
    """Cubes that are not on the grid (floating motes, thin tufts). centres_vox: [(x,y,z)] voxel units; size_vox: (sx,sy,sz)."""
    bm = bmesh.new()
    for i, (cx, cy, cz) in enumerate(centres_vox):
        sz = size_vox[i] if isinstance(size_vox[0], (tuple, list)) else size_vox
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((cx * v + o[0], cy * v + o[1], cz * v + o[2])) @ Matrix.Diagonal((sz[0] * v, sz[1] * v, sz[2] * v, 1.0)))
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    obj = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(obj)
    me.materials.append(_material(name + "_mat", colour, material == "Neon"))
    obj.parent = arm; obj.parent_type = "BONE"; obj.parent_bone = parent_group
    arm.data.pose_position = "REST"; bpy.context.view_layer.update()
    pb = arm.pose.bones[parent_group]
    obj.matrix_parent_inverse = (arm.matrix_world @ pb.matrix @ Matrix.Translation((0, pb.bone.length, 0))).inverted()   # bone parenting is relative to the bone tail
    return obj

# ------------------------------------------------------------------ Roblox JSON

def merge_boxes(cells):
    """Greedy-merge integer cells into boxes ((x0,y0,z0),(x1,y1,z1)) inclusive."""
    cells = set(cells); boxes = []
    while cells:
        c = min(cells)
        x1 = c[0]
        while (x1 + 1, c[1], c[2]) in cells: x1 += 1
        y1 = c[1]
        while all((x, y1 + 1, c[2]) in cells for x in range(c[0], x1 + 1)): y1 += 1
        z1 = c[2]
        while all((x, y, z1 + 1) in cells for x in range(c[0], x1 + 1) for y in range(c[1], y1 + 1)): z1 += 1
        for x in range(c[0], x1 + 1):
            for y in range(c[1], y1 + 1):
                for z in range(z1 - (z1 - c[2]), z1 + 1):
                    cells.discard((x, y, z))
        boxes.append((c, (x1, y1, z1)))
    return boxes

def to_roblox(vec):
    """Blender (x, y, z), front -Y  ->  Roblox (x, y, z), front -Z: x flips, y/z swap."""
    return (-vec[0], vec[2], vec[1])

def roblox_part_from_box(name, parent, parent_centre, box, v, o, scale, colour, material, extra=None):
    (a, b) = box
    lo = np.array([a[0], a[1], a[2]], float) * v + o; hi = (np.array([b[0], b[1], b[2]], float) + 1) * v + o
    centre = (lo + hi) / 2; size = hi - lo
    off = to_roblox((centre - parent_centre) * scale)
    sz = (size[0] * scale, size[2] * scale, size[1] * scale)
    d = {"name": name, "parentPart": parent, "offset": [round(x, 3) for x in off], "size": [round(x, 3) for x in sz],
         "colour": colour, "material": material}
    if extra: d.update(extra)
    return d

def roblox_part_free(name, parent, parent_centre, centre_vox, size_vox, v, o, scale, colour, material, extra=None):
    centre = np.array(centre_vox, float) * v + o
    off = to_roblox((centre - parent_centre) * scale)
    sz = (size_vox[0] * v * scale, size_vox[2] * v * scale, size_vox[1] * v * scale)
    d = {"name": name, "parentPart": parent, "offset": [round(x, 3) for x in off], "size": [round(x, 3) for x in sz],
         "colour": colour, "material": material}
    if extra: d.update(extra)
    return d

def write_json(path, data):
    with open(path, "w") as f:
        json.dump(data, f, indent=2)
