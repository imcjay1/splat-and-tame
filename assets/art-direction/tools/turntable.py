"""Splat and Tame turntable and hero renderer for Blender 4.x.

Run on Cameron's Mac (Blender with the MCP server, or headless):

  blender -b -P turntable.py -- --input "<path to .blend or .fbx>" --id PuffBun \
      --out "/Users/cam77/Documents/Roblox/SplatAndTame/assets/art-direction/renders_local/PuffBun" \
      --preset PuffBun

Or from the Blender MCP, set sys.argv = ["x", "--", ...] then exec(open(path).read()).

What it does
  1. Loads the model, optionally recolours its atlas (see --preset / --ramp / --probe).
  2. Builds the style-sheet lighting: warm sunset key, sky gradient, cool rim, round grass disc.
  3. Renders <Id>_hero.png (3/4 angle) and <Id>_turn_0..7.png (45 degree steps), 1024 px,
     plus <Id>_sheet.png, a 4x2 contact sheet.

Licence guard: if the input is a pack file or derived from one (path contains Wild Lands, Deep Blue,
Dino Valley, Special, Helpers or /ours/), the output folder MUST contain "renders_local" or the
script stops. Those renders never go in git.
"""
import sys, os, math, json

try:
    import numpy as np
except ImportError:  # Blender ships numpy; this only matters for local tests
    np = None

try:
    import bpy
    from mathutils import Vector
except ImportError:  # lets tests import the pure functions outside Blender
    bpy = None

DEFAULT_ASSETS = os.environ.get("SAT_ASSETS", "/Users/cam77/Documents/Roblox/SplatAndTame/assets")
LICENSED_MARKERS = ("/Wild Lands/", "/Deep Blue/", "/Dino Valley/", "/Special/", "/Helpers/", "/ours/", "/_pack_")

# Target ramps, base first, then shade, light, accent. Muted creature colours from the style sheet.
PRESETS = {
    "PuffBun":     ["#F2E6D2", "#E4D3BA", "#FBF6EC", "#F2A98B"],
    "Sherbet":     ["#F7A15C", "#E08747", "#FFE6C2", "#F2C35C"],
    "Mudlet":      ["#E8A0B0", "#C97E92", "#F6D3DB", "#8CBF7C"],
    "Emberbrush":  ["#E39C78", "#C27B5A", "#F4E3C8", "#E8C679"],
    "Glimmerhorn": ["#B98F63", "#8A6746", "#EFE3C4", "#9AD8C0"],
    "Gumdrop":     ["#9ADBC4", "#6FB9A2", "#F7EBD9", "#E79BBD"],
    "Sugarflick":  ["#EFDF9C", "#D2C07A", "#FBF3DA", "#E79BBD"],
    "Taffycat":    ["#E79BBD", "#C47A9C", "#F7EBD9", "#9ADBC4"],
}

# ----------------------------------------------------------------------------- pure numpy helpers

def hex_to_rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float32) / 255.0

def lum(c):
    return c[..., 0] * 0.2126 + c[..., 1] * 0.7152 + c[..., 2] * 0.0722

def dominant_colours(rgb, k, protect_lo=0.16, protect_hi=0.97):
    """Top-k colour clusters by pixel count after 5-bit quantisation, eyes and highlights excluded."""
    flat = rgb.reshape(-1, 3)
    l = lum(flat)
    keep = (l > protect_lo) & (l < protect_hi)
    q = (flat[keep] * 31).round().astype(np.int32)
    keys = q[:, 0] * 1024 + q[:, 1] * 32 + q[:, 2]
    uniq, counts = np.unique(keys, return_counts=True)
    order = np.argsort(-counts)
    centres = []
    for idx in order:
        key = uniq[idx]
        c = np.array([key // 1024, (key // 32) % 32, key % 32], dtype=np.float32) / 31.0
        if all(np.linalg.norm(c - o) > 0.09 for o in centres):  # merge near-identical shades
            centres.append(c)
        if len(centres) == k:
            break
    return centres

def remap_atlas(rgb, ramp_hex, max_dist=0.16, protect_lo=0.16, protect_hi=0.97):
    """Recolour an atlas by luminance rank, keeping per-voxel jitter.

    rgb: float32 HxWx3 in 0..1. The k most common colours (k = len(ramp)) are sorted by luminance and
    mapped to the ramp sorted by luminance. Each pixel goes to its nearest cluster and keeps its own
    brightness relative to that cluster, so the hand-made jitter survives. Eyes (very dark), white
    highlights, and pixels far from every cluster (pink ears, noses) are left alone.
    """
    target = [hex_to_rgb(h) for h in ramp_hex]
    src = dominant_colours(rgb, len(target), protect_lo, protect_hi)
    src.sort(key=lum)
    target.sort(key=lum)
    n = min(len(src), len(target))
    src, target = np.stack(src[:n]), np.stack(target[:n])
    flat = rgb.reshape(-1, 3)
    d = np.linalg.norm(flat[:, None, :] - src[None, :, :], axis=2)
    near = d.argmin(axis=1)
    dist = d.min(axis=1)
    l = lum(flat)
    move = (l > protect_lo) & (l < protect_hi) & (dist < max_dist)
    ratio = (l / np.maximum(lum(src[near]), 1e-4))[:, None]
    out = flat.copy()
    out[move] = np.clip(target[near][move] * ratio[move], 0, 1)
    return out.reshape(rgb.shape)

# ----------------------------------------------------------------------------- blender helpers

def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    a = {"input": None, "id": None, "out": None, "preset": None, "ramp": None, "atlas": None,
         "probe": False, "size": 1024, "samples": 32, "assets": DEFAULT_ASSETS}
    i = 0
    while i < len(argv):
        k = argv[i].lstrip("-")
        if k == "probe":
            a["probe"] = True; i += 1; continue
        a[k] = argv[i + 1]; i += 2
    a["size"], a["samples"] = int(a["size"]), int(a["samples"])
    if a["ramp"]:
        a["ramp"] = a["ramp"].split(",")
    elif a["preset"]:
        a["ramp"] = PRESETS[a["preset"]]
    return a

def licence_guard(inp, out):
    p = os.path.abspath(inp).replace("\\", "/")
    if any(m in p for m in LICENSED_MARKERS) and "renders_local" not in os.path.abspath(out):
        raise SystemExit("STOP: input is pack-derived, so --out must be inside a renders_local folder (git-ignored).")

def load_model(path):
    ext = os.path.splitext(path)[1].lower()
    if ext == ".blend":
        bpy.ops.wm.open_mainfile(filepath=path)
        for o in list(bpy.data.objects):
            if o.type in {"CAMERA", "LIGHT"}:
                bpy.data.objects.remove(o)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        if ext == ".fbx":
            bpy.ops.import_scene.fbx(filepath=path)
        elif ext in {".glb", ".gltf"}:
            bpy.ops.import_scene.gltf(filepath=path)
        elif ext == ".obj":
            bpy.ops.wm.obj_import(filepath=path)
        else:
            raise SystemExit("Unsupported input: " + ext)
    return [o for o in bpy.data.objects if o.type in {"MESH", "ARMATURE"}]

def atlas_images():
    imgs = []
    for m in bpy.data.materials:
        if m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image and n.image not in imgs:
                    imgs.append(n.image)
    return imgs

def make_nearest(images):
    for m in bpy.data.materials:
        if m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE":
                    n.interpolation = "Closest"

def get_rgb(img):
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    return px[..., :3], px[..., 3:]

def set_rgb(img, rgb, alpha):
    w, h = img.size
    img.pixels = np.concatenate([rgb, alpha], axis=2).reshape(-1).tolist()
    img.update()

def probe(images):
    for img in images:
        rgb, _ = get_rgb(img)
        print("ATLAS", img.name, img.size[:])
        for c in dominant_colours(rgb, 8):
            print("  #%02X%02X%02X" % tuple(int(round(v * 255)) for v in c))

def recolour(images, ramp, out_dir, cid):
    done = []
    for img in images:
        if "tint" in img.name.lower() or "icon" in img.name.lower():
            continue
        rgb, alpha = get_rgb(img)
        set_rgb(img, remap_atlas(rgb, ramp), alpha)
        img.filepath_raw = os.path.join(out_dir, "%s_Base.png" % cid)
        img.file_format = "PNG"
        img.save()
        done.append(img.filepath_raw)
    return done

def bounds(objs):
    pts = []
    for o in objs:
        if o.type == "MESH":
            pts += [o.matrix_world @ Vector(c) for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi

def build_stage(objs, size, samples):
    lo, hi = bounds(objs)
    centre = (lo + hi) / 2
    h = hi.z - lo.z
    radius = max(hi.x - lo.x, hi.y - lo.y) / 2
    scn = bpy.context.scene
    scn.render.resolution_x = scn.render.resolution_y = size
    scn.render.film_transparent = False
    try:
        scn.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        scn.render.engine = "BLENDER_EEVEE"
    scn.eevee.taa_render_samples = samples
    scn.view_settings.view_transform = "Standard"
    scn.view_settings.look = "None"

    # pivot the model turns on, at the feet
    pivot = bpy.data.objects.new("TurnPivot", None)
    scn.collection.objects.link(pivot)
    pivot.location = Vector((centre.x, centre.y, lo.z))
    for o in objs:
        if o.parent is None:
            o.parent = pivot
            o.matrix_parent_inverse = pivot.matrix_world.inverted()

    # sky gradient world
    w = bpy.data.worlds.new("SkyGradient"); w.use_nodes = True; scn.world = w
    nt = w.node_tree; nt.nodes.clear()
    coord = nt.nodes.new("ShaderNodeTexCoord"); sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB"); bg = nt.nodes.new("ShaderNodeBackground"); outn = nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(coord.outputs["Generated"], sep.inputs[0]); nt.links.new(sep.outputs["Z"], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], bg.inputs["Color"]); nt.links.new(bg.outputs[0], outn.inputs[0])
    ramp.color_ramp.elements[0].position = 0.45; ramp.color_ramp.elements[0].color = (1.0, 0.851, 0.659, 1)  # #FFD9A8 horizon
    ramp.color_ramp.elements[1].position = 1.0; ramp.color_ramp.elements[1].color = (0.498, 0.722, 1.0, 1)    # #7FB8FF zenith
    bg.inputs["Strength"].default_value = 0.9

    def light(kind, name, rgb, energy, loc, target):
        d = bpy.data.lights.new(name, kind); d.color = rgb; d.energy = energy
        o = bpy.data.objects.new(name, d); scn.collection.objects.link(o); o.location = loc
        c = o.constraints.new("TRACK_TO"); c.target = target; c.track_axis = "TRACK_NEGATIVE_Z"; c.up_axis = "UP_Y"
        return o
    focus = bpy.data.objects.new("Focus", None); scn.collection.objects.link(focus)
    focus.location = Vector((centre.x, centre.y, lo.z + h * 0.5))
    R = max(h, radius * 2) * 3
    az, el = math.radians(40), math.radians(18)   # Blender front is -Y, so front-right is +X, -Y
    key = light("SUN", "Key", (1.0, 0.702, 0.42), 3.5, focus.location + Vector((math.sin(az) * R, -math.cos(az) * R, math.sin(el) * R)), focus)
    light("AREA", "Rim", (0.604, 0.847, 1.0), 120, focus.location + Vector((-R * 0.7, R * 0.7, R * 0.5)), focus).data.size = R * 0.5

    # round grass disc with soft contact shadow (voxel-flat, no reflections)
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=max(radius * 1.8, h * 0.8), depth=max(h * 0.08, 0.05),
                                         location=(centre.x, centre.y, lo.z - max(h * 0.04, 0.025)))
    disc = bpy.context.active_object; disc.name = "GrassDisc"
    mat = bpy.data.materials.new("GrassDisc"); mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.31, 0.62, 0.30, 1)
    mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    disc.data.materials.append(mat)

    # camera: 3/4 hero, 35 degrees off front, 14 degrees up, 50 mm
    cam_data = bpy.data.cameras.new("Cam"); cam_data.lens = 50
    cam = bpy.data.objects.new("Cam", cam_data); scn.collection.objects.link(cam); scn.camera = cam
    fov = 2 * math.atan(cam_data.sensor_width / (2 * cam_data.lens))
    dist = (h / 0.70) / (2 * math.tan(fov / 2))
    dist = max(dist, radius * 2.6 / (2 * math.tan(fov / 2)))
    a, e = math.radians(35), math.radians(14)
    cam.location = focus.location + Vector((math.sin(a) * math.cos(e) * dist, -math.cos(a) * math.cos(e) * dist, math.sin(e) * dist))
    c = cam.constraints.new("TRACK_TO"); c.target = focus; c.track_axis = "TRACK_NEGATIVE_Z"; c.up_axis = "UP_Y"
    return pivot

def render(path):
    bpy.context.scene.render.filepath = path
    bpy.context.scene.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)

def contact_sheet(files, out_path, size):
    sheet = np.zeros((size * 2, size * 4, 4), dtype=np.float32)
    for i, f in enumerate(files):
        img = bpy.data.images.load(f)
        px = np.array(img.pixels[:], dtype=np.float32).reshape(size, size, 4)
        r, c = divmod(i, 4)
        sheet[(1 - r) * size:(2 - r) * size, c * size:(c + 1) * size] = px  # Blender rows run bottom-up
    out = bpy.data.images.new("sheet", size * 4, size * 2, alpha=True)
    out.pixels = sheet.reshape(-1).tolist()
    out.filepath_raw = out_path; out.file_format = "PNG"; out.save()

def main():
    a = parse_args()
    if not a["input"] or not a["id"] or not a["out"]:
        raise SystemExit("Need --input, --id and --out")
    inp = a["input"] if os.path.isabs(a["input"]) else os.path.join(a["assets"], a["input"])
    out = a["out"] if os.path.isabs(a["out"]) else os.path.join(a["assets"], a["out"])
    licence_guard(inp, out)
    os.makedirs(out, exist_ok=True)
    objs = load_model(inp)
    imgs = atlas_images()
    make_nearest(imgs)
    if a["probe"]:
        probe(imgs); return
    if a["atlas"]:
        for img in imgs:
            img.filepath = a["atlas"]; img.reload()
    elif a["ramp"]:
        print("Recoloured atlas:", recolour(imgs, a["ramp"], out, a["id"]))
    pivot = build_stage(objs, a["size"], a["samples"])
    render(os.path.join(out, "%s_hero.png" % a["id"]))
    files = []
    for i in range(8):
        pivot.rotation_euler[2] = math.radians(45 * i)
        bpy.context.view_layer.update()
        f = os.path.join(out, "%s_turn_%d.png" % (a["id"], i))
        render(f); files.append(f)
    contact_sheet(files, os.path.join(out, "%s_sheet.png" % a["id"]), a["size"])
    print("DONE", out)

if bpy is not None and "--test" not in sys.argv:
    main()
