"""Splat and Tame turntable and hero renderer for Blender 5.x (works through the Blender MCP).

Run inside Blender (never opens a .blend over the user's scene; every creature gets its own scene):

    import sys; sys.argv = ["x", "--", "--input", "<.blend path>", "--id", "PuffBun", "--out", "<renders_local folder>"]
    exec(open("/Users/cam77/Documents/Roblox/SplatAndTame/assets/art-direction/tools/turntable.py").read())

or call build_stage()/render_set() yourself after load_blend(). Library functions only; the CLI block at the bottom
runs when --input is given.

Licence guard: if the input is a pack file or derived from one, the output folder MUST contain "renders_local".
"""
import sys, os, math, random

try:
    import numpy as np
except ImportError:
    np = None
try:
    import bpy, bmesh
    from mathutils import Vector, Matrix
    from mathutils.bvhtree import BVHTree
except ImportError:
    bpy = None

ASSETS = os.environ.get("SAT_ASSETS", "/Users/cam77/Documents/Roblox/SplatAndTame/assets")
LICENSED_MARKERS = ("/Wild Lands/", "/Deep Blue/", "/Dino Valley/", "/Special/", "/Helpers/", "/ours/", "/_pack_")

# ----------------------------------------------------------------------------- colour helpers (pure numpy)

def hex_to_rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float32) / 255.0

def rgb_to_hsv(rgb):
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx, mn = rgb.max(-1), rgb.min(-1)
    d = mx - mn
    h = np.zeros_like(mx)
    m = d > 1e-6
    rc = np.where(m, (mx - r) / np.where(m, d, 1), 0); gc = np.where(m, (mx - g) / np.where(m, d, 1), 0); bc = np.where(m, (mx - b) / np.where(m, d, 1), 0)
    h = np.where(r == mx, bc - gc, np.where(g == mx, 2.0 + rc - bc, 4.0 + gc - rc))
    h = np.where(m, (h / 6.0) % 1.0, 0.0)
    s = np.where(mx > 1e-6, d / np.maximum(mx, 1e-6), 0.0)
    return np.stack([h, s, mx], -1)

def hsv_to_rgb(hsv):
    h, s, v = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    i = np.floor(h * 6.0).astype(int) % 6
    f = h * 6.0 - np.floor(h * 6.0)
    p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
    out = np.zeros(hsv.shape, dtype=np.float32)
    for k, (a, b, c) in enumerate([(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)]):
        m = i == k
        out[..., 0][m], out[..., 1][m], out[..., 2][m] = a[m], b[m], c[m]
    return out

def lum(c):
    return c[..., 0] * 0.2126 + c[..., 1] * 0.7152 + c[..., 2] * 0.0722

def _ramp_apply(flat, l, mask, ramp, contrast=0.9):
    base, shade, light = ramp
    med = np.median(l[mask]); spread = max(np.percentile(l[mask], 95) - np.percentile(l[mask], 5), 1e-3)
    t = np.clip((l[mask] - med) / (spread * contrast), -1, 1)[:, None]
    return np.clip(np.where(t < 0, base + (shade - base) * (-t), base + (light - base) * t), 0, 1)

def recolour_pixels(rgb, ramp_hex, accent_hex=None, protect_lo=0.14, protect_hi=0.985, contrast=0.9, keep=None, dark_fur=False):
    """Recolour a region of atlas pixels to a target ramp, keeping the pack's baked shading and per-voxel jitter.

    ramp_hex = [base, shade, light]: each pixel lands on the base->shade or base->light axis by its own brightness
    relative to the region's median, so darker voxels become the shade colour and lighter ones the light colour.
    accent_hex (same shape) recolours pixels clearly more saturated than the region (inner ears, nose, mouth).
    Eyes (near black) and highlights (near white) are untouched.
    """
    flat = rgb.reshape(-1, 3).astype(np.float32)
    l = lum(flat)
    neutral = keep if keep is not None else np.zeros(len(flat), dtype=bool)   # the pack's white eye glints stay white
    move = (l > protect_lo) & (l < protect_hi) & (flat.max(1) > 0.35) & ~neutral   # navy eyes and outlines stay
    if dark_fur:   # dark brown fur is recoloured; only navy (blue-dominant) eye pixels and the very darkest outlines stay
        navy = (flat[:, 2] > flat[:, 0] * 1.8 + 0.04) & (flat.max(1) < 0.45) & (dark_fur != 2)
        move = (l > 0.003) & (l < protect_hi) & ~neutral & ~navy
    if not move.any():
        return rgb
    res = flat.copy()
    acc = np.zeros(len(flat), dtype=bool)
    if accent_hex:
        sat = rgb_to_hsv(flat)[:, 1]
        acc = move & (sat > np.median(sat[move]) + 0.15)
        if acc.any():
            res[acc] = _ramp_apply(flat, l, acc, [hex_to_rgb(h) for h in accent_hex], contrast)
    main = move & ~acc
    if main.any():
        res[main] = _ramp_apply(flat, l, main, [hex_to_rgb(h) for h in ramp_hex], contrast)
    return res.reshape(rgb.shape)

# ----------------------------------------------------------------------------- blender helpers

def licence_guard(inp, out):
    p = os.path.abspath(inp).replace("\\", "/")
    if any(m in p for m in LICENSED_MARKERS) and "renders_local" not in os.path.abspath(out):
        raise RuntimeError("STOP: input is pack-derived, so the output folder must be inside renders_local (git-ignored).")

def new_scene(name):
    old = bpy.data.scenes.get(name)
    if old:
        for o in list(old.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.scenes.remove(old)
    sc = bpy.data.scenes.new(name)
    bpy.context.window.scene = sc
    return sc

def load_blend(path, cid):
    """Append the objects of a pack .blend into a fresh scene SAT_<cid>. Returns (scene, mesh_obj, armature)."""
    sc = new_scene("SAT_" + cid)
    with bpy.data.libraries.load(path, link=False) as (src, dst):
        dst.objects = list(src.objects)
    for o in dst.objects:
        sc.collection.objects.link(o)
    mesh = next(o for o in dst.objects if o.type == "MESH")
    arm = next(o for o in dst.objects if o.type == "ARMATURE")
    for m in mesh.data.materials:
        for n in m.node_tree.nodes:
            if n.type == "TEX_IMAGE":
                n.interpolation = "Closest"
    return sc, mesh, arm

def atlas_of(mesh):
    for m in mesh.data.materials:
        for n in m.node_tree.nodes:
            if n.type == "TEX_IMAGE" and n.image:
                return n.image

def read_px(img):
    w, h = img.size
    return np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)

def write_px(img, px):
    img.pixels = px.reshape(-1).tolist()
    img.update()

def voxel_size(mesh):
    from collections import defaultdict
    d = defaultdict(list)
    me = mesh.data
    for e in me.edges:
        a, b = (me.vertices[i].co for i in e.vertices)
        L = (a - b).length
        d[round(L, 3)].append(L)
    k = min(k for k, n in d.items() if len(n) >= 4 and k > 0.01)
    return sum(d[k]) / len(d[k])

def part_pixel_rects(mesh):
    """Map each vertex group (part) to the atlas pixel rectangles its faces use. Returns {group: [(x0,y0,x1,y1)]} in pixel coords, y from bottom."""
    img = atlas_of(mesh); W, H = img.size
    me = mesh.data; uv = me.uv_layers.active.data
    names = {g.index: g.name for g in mesh.vertex_groups}
    rects = {}
    for p in me.polygons:
        votes = {}
        for vi in p.vertices:
            for g in me.vertices[vi].groups:
                votes[g.group] = votes.get(g.group, 0) + g.weight
        if not votes:
            continue
        grp = names[max(votes, key=votes.get)]
        us = [uv[li].uv[0] * W for li in p.loop_indices]; vs = [uv[li].uv[1] * H for li in p.loop_indices]
        r = (int(math.floor(min(us) + 1e-4)), int(math.floor(min(vs) + 1e-4)), int(math.ceil(max(us) - 1e-4)), int(math.ceil(max(vs) - 1e-4)))
        rects.setdefault(grp, []).append(r)
    return rects

def recolour_parts(mesh, part_ramps, default_ramp, accent=None, contrast=0.9):
    """part_ramps: {group: [base, shade, light]}; groups not listed use default_ramp. Recolours the atlas in place."""
    img = atlas_of(mesh); px = read_px(img)
    rects = part_pixel_rects(mesh)
    # eye glints: near-white neutral texels on faces that are mostly NOT white (a mostly-white face is body colour)
    prot = np.zeros(px.shape[:2], dtype=bool)
    hsv_all = rgb_to_hsv(px[..., :3]); neutral_all = (hsv_all[..., 1] < 0.03) & (lum(px[..., :3]) > 0.88) & (px[..., 3] > 0.5)
    for rl in rects.values():
        for x0, y0, x1, y1 in rl:
            sub = neutral_all[y0:y1, x0:x1]
            if sub.size and sub.mean() < 0.5:
                prot[y0:y1, x0:x1] |= sub
    for grp, rl in rects.items():
        ramp = part_ramps.get(grp, default_ramp)
        mask = np.zeros(px.shape[:2], dtype=bool)
        for x0, y0, x1, y1 in rl:
            mask[y0:y1, x0:x1] = True
        region = px[mask][:, :3]
        px[mask, :3] = recolour_pixels(region, ramp, accent, contrast=contrast, keep=prot[mask])
    write_px(img, px)
    return img

def free_pixels(img, n=4):
    px = read_px(img)
    ys, xs = np.where(px[..., 3] < 0.01)
    if len(ys) < n:
        raise RuntimeError("atlas has no free pixels for the paint dab")
    order = np.argsort(-(ys * 100000 + xs))  # bottom-right first in image terms is irrelevant; any free pixel works
    return [(int(xs[i]), int(ys[i])) for i in order[:n]]

def add_dab(mesh, arm, group, target, axis, colour_hex, shape, seed=7):
    """Modelling step: add a paint dab of voxel cubes on a part's surface so the rig still drives it.

    target: approximate world point near the surface; axis: outward direction as a Vector ((1,0,0) = +X);
    shape: list of (i, j) cell offsets in the plane (2x2 = [(0,0),(1,0),(0,1),(1,1)]). Cubes are one pack voxel
    in size, half buried in the surface, aligned to the mesh's voxel grid, weighted 100 percent to `group`,
    and textured from free atlas pixels painted in the dab colour (with the pack-style jitter).
    """
    rnd = random.Random(seed)
    v = voxel_size(mesh)
    me = mesh.data
    bvh = BVHTree.FromPolygons([vt.co[:] for vt in me.vertices], [p.vertices[:] for p in me.polygons])
    axis = Vector(axis).normalized()
    hit, nrm, _, _ = bvh.ray_cast(Vector(target) + axis * 3.0, -axis)
    if hit is None:
        raise RuntimeError("dab ray missed the part")
    ai = max(range(3), key=lambda k: abs(axis[k])); sgn = 1 if axis[ai] > 0 else -1
    pl = [k for k in range(3) if k != ai]            # the two in-plane axes
    # in-plane axis order: first = horizontal-ish (x or y), second = vertical (z when available)
    if 2 in pl:
        pl = [k for k in pl if k != 2] + [2]
    cell0 = [math.floor(hit[k] / v) for k in pl]
    img = atlas_of(mesh); px = read_px(img)
    spots = free_pixels(img, 4); base = hex_to_rgb(colour_hex)
    for (x, y) in spots:
        j = 1 + rnd.uniform(-0.05, 0.05)
        px[y, x] = [*np.clip(base * j, 0, 1), 1.0]
    write_px(img, px)
    W, H = img.size
    bm = bmesh.new(); bm.from_mesh(me)
    dl = bm.verts.layers.deform.verify(); uvl = bm.loops.layers.uv.active
    gi = mesh.vertex_groups[group].index
    # the pack's heads and bodies are stepped: find each cell's surface depth, then sit the whole dab on the
    # outermost one so it reads as one flat splat instead of a staircase
    cells = []
    for (i, j) in shape:
        c = Vector((0, 0, 0))
        c[pl[0]] = (cell0[0] + i + 0.5) * v; c[pl[1]] = (cell0[1] + j + 0.5) * v
        o = Vector(c); o[ai] = hit[ai] + sgn * 3.0
        h2, _, _, _ = bvh.ray_cast(o, -axis)
        if h2 is not None:
            cells.append((c, h2[ai]))
    if not cells:
        raise RuntimeError("dab found no surface")
    depth = round((max if sgn > 0 else min)(d for _, d in cells) / v) * v
    for (c, _d) in cells:
        c[ai] = depth
        res = bmesh.ops.create_cube(bm, size=v, matrix=Matrix.Translation(c))
        sx, sy = spots[rnd.randrange(len(spots))]
        uvp = ((sx + 0.5) / W, (sy + 0.5) / H)
        for vt in res["verts"]:
            vt[dl][gi] = 1.0
        faces = {f for vt in res["verts"] for f in vt.link_faces}
        for f in faces:
            for l in f.loops:
                l[uvl].uv = uvp
    bm.to_mesh(me); bm.free(); me.update()
    return v, [c.copy() for c, _d in cells]

# ----------------------------------------------------------------------------- stage and render

def bounds(objs):
    pts = []
    dg = bpy.context.evaluated_depsgraph_get()
    for o in objs:
        if o.type == "MESH":
            e = o.evaluated_get(dg)
            pts += [e.matrix_world @ Vector(c) for c in e.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi

def build_stage(objs, size=1024, samples=32, grass="#6FBF5F", sky="blue"):
    scn = bpy.context.scene
    lo, hi = bounds(objs)
    centre = (lo + hi) / 2; h = hi.z - lo.z
    radius = math.hypot(hi.x - lo.x, hi.y - lo.y) / 2 * 0.95   # wide ears, wings and tails must not clip at 3/4 angles
    scn.render.resolution_x = scn.render.resolution_y = size
    scn.render.film_transparent = False
    scn.render.engine = "BLENDER_EEVEE"
    try:
        scn.eevee.taa_render_samples = samples
    except Exception:
        pass
    scn.view_settings.view_transform = "Standard"
    scn.view_settings.look = "None"

    pivot = bpy.data.objects.new("TurnPivot", None); scn.collection.objects.link(pivot)
    pivot.location = Vector((centre.x, centre.y, lo.z))
    for o in objs:
        if o.parent is None:
            o.parent = pivot; o.matrix_parent_inverse = pivot.matrix_world.inverted()

    w = bpy.data.worlds.new("SkyGradient"); w.use_nodes = True; scn.world = w
    nt = w.node_tree; nt.nodes.clear()
    coord = nt.nodes.new("ShaderNodeTexCoord"); sep = nt.nodes.new("ShaderNodeSeparateXYZ"); ramp = nt.nodes.new("ShaderNodeValToRGB")
    bg = nt.nodes.new("ShaderNodeBackground"); outn = nt.nodes.new("ShaderNodeOutputWorld")
    mad = nt.nodes.new("ShaderNodeMath"); mad.operation = "MULTIPLY_ADD"; mad.use_clamp = True
    mad.inputs[1].default_value = 1.25; mad.inputs[2].default_value = 0.5
    nt.links.new(coord.outputs["Generated"], sep.inputs[0]); nt.links.new(sep.outputs["Z"], mad.inputs[0]); nt.links.new(mad.outputs[0], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], bg.inputs["Color"]); nt.links.new(bg.outputs[0], outn.inputs[0])
    if sky == "blue":   # pale sky blue so cream creatures pop
        ramp.color_ramp.elements[0].position = 0.3; ramp.color_ramp.elements[0].color = (0.62, 0.84, 0.97, 1)
        ramp.color_ramp.elements[1].position = 0.9; ramp.color_ramp.elements[1].color = (0.30, 0.55, 0.95, 1)
    else:               # original warm sunset backdrop (Sherbet's approved board)
        ramp.color_ramp.elements[0].position = 0.45; ramp.color_ramp.elements[0].color = (1.0, 0.851, 0.659, 1)
        ramp.color_ramp.elements[1].position = 1.0; ramp.color_ramp.elements[1].color = (0.498, 0.722, 1.0, 1)
    bg.inputs["Strength"].default_value = 0.85

    focus = bpy.data.objects.new("Focus", None); scn.collection.objects.link(focus)
    focus.location = Vector((centre.x, centre.y, lo.z + h * 0.42))
    R = max(h, radius * 2) * 3

    def light(kind, name, rgb, energy, loc):
        d = bpy.data.lights.new(name, kind); d.color = rgb; d.energy = energy
        o = bpy.data.objects.new(name, d); scn.collection.objects.link(o); o.location = loc
        c = o.constraints.new("TRACK_TO"); c.target = focus; c.track_axis = "TRACK_NEGATIVE_Z"; c.up_axis = "UP_Y"
        return o
    az, el = math.radians(40), math.radians(18)
    light("SUN", "Key", (1.0, 0.702, 0.42), 3.6, focus.location + Vector((math.sin(az) * R, -math.cos(az) * R, math.sin(el) * R)))
    rim = light("AREA", "Rim", (0.604, 0.847, 1.0), 120 * (R / 3) ** 2 / 9, focus.location + Vector((-R * 0.7, R * 0.7, R * 0.5))); rim.data.size = R * 0.5

    r = max(radius * 1.0, h * 0.42)
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=r, depth=max(h * 0.08, 0.05), location=(centre.x, centre.y, lo.z - max(h * 0.04, 0.025)))
    disc = bpy.context.active_object; disc.name = "GrassDisc"
    mat = bpy.data.materials.new("GrassDisc"); mat.use_nodes = True
    gc = hex_to_rgb(grass); b = mat.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*gc, 1); b.inputs["Roughness"].default_value = 1.0
    disc.data.materials.append(mat)

    cam_data = bpy.data.cameras.new("Cam"); cam_data.lens = 50
    cam = bpy.data.objects.new("Cam", cam_data); scn.collection.objects.link(cam); scn.camera = cam
    fov = 2 * math.atan(cam_data.sensor_width / (2 * cam_data.lens))
    dist = max((h / 0.69) / (2 * math.tan(fov / 2)), radius * 2.43 / (2 * math.tan(fov / 2)))
    a, e = math.radians(35), math.radians(14)
    cam.location = focus.location + Vector((math.sin(a) * math.cos(e) * dist, -math.cos(a) * math.cos(e) * dist, math.sin(e) * dist))
    c = cam.constraints.new("TRACK_TO"); c.target = focus; c.track_axis = "TRACK_NEGATIVE_Z"; c.up_axis = "UP_Y"
    return pivot

def render_to(path):
    s = bpy.context.scene
    s.render.filepath = path; s.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)

def contact_sheet(files, out_path, size):
    sheet = np.zeros((size * 2, size * 4, 4), dtype=np.float32)
    for i, f in enumerate(files):
        img = bpy.data.images.load(f); px = np.array(img.pixels[:], dtype=np.float32).reshape(size, size, 4)
        r, c = divmod(i, 4)
        sheet[(1 - r) * size:(2 - r) * size, c * size:(c + 1) * size] = px
        bpy.data.images.remove(img)
    out = bpy.data.images.new("sheet_" + os.path.basename(out_path), size * 4, size * 2, alpha=True)
    out.pixels = sheet.reshape(-1).tolist(); out.filepath_raw = out_path; out.file_format = "PNG"; out.save()

def render_set(pivot, cid, out, size=1024, hero=True):
    os.makedirs(out, exist_ok=True)
    if hero:
        pivot.rotation_euler[2] = 0; bpy.context.view_layer.update()
        render_to(os.path.join(out, "%s_hero.png" % cid))
    files = []
    for i in range(8):
        pivot.rotation_euler[2] = math.radians(45 * i); bpy.context.view_layer.update()
        f = os.path.join(out, "%s_turn_%d.png" % (cid, i)); render_to(f); files.append(f)
    pivot.rotation_euler[2] = 0
    contact_sheet(files, os.path.join(out, "%s_sheet.png" % cid), size)
    return files

def cli():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    a = dict(zip([x.lstrip("-") for x in argv[::2]], argv[1::2]))
    inp = a["input"] if os.path.isabs(a["input"]) else os.path.join(ASSETS, a["input"])
    out = a["out"] if os.path.isabs(a["out"]) else os.path.join(ASSETS, a["out"])
    licence_guard(inp, out)
    sc, mesh, arm = load_blend(inp, a["id"])
    pivot = build_stage([mesh, arm], int(a.get("size", 1024)), int(a.get("samples", 32)))
    render_set(pivot, a["id"], out, int(a.get("size", 1024)))

if bpy is not None and "--input" in sys.argv:
    cli()
