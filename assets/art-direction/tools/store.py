"""Store-art composition tools for Splat and Tame (ORIGINAL code). Outputs show pack-derived creatures, so they go ONLY to assets/art-direction/store_local/ (git-ignored).
exec in Blender after: turntable.py, addons.py, creatures_*.py, world.py, world_set.py, world_scene.py.
Scale: world geometry is built at K = 0.8 Blender units per stud, which matches the creature models (1 BU is about 1.25 studs). Studio axes -> Blender (x, -z, y) * K."""
import bpy, bmesh, math, random, os
from mathutils import Vector, Matrix, Euler

K = 0.8
STORE = ROOT + "/art-direction/store_local"
MAG, CYAN, GOLD = "#FF2BD6", "#18E0FF", "#FFC93C"

def _rgb(h): h = h.lstrip("#"); return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
def _lin(c): return tuple((x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c)

_M = {}
def mat(hexcol, emit=0.0, rough=0.55, key=None):
    k = key or (hexcol, emit, rough)
    if k in _M and k[0] in bpy.data.materials.keys() or False: pass
    m = bpy.data.materials.new("sm_" + hexcol[1:]); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]; c = (*_rgb(hexcol), 1.0)
    b.inputs["Base Color"].default_value = c; b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = c; b.inputs["Emission Strength"].default_value = emit
    return m

def glow_mat(hexcol, strength=3.0, power=2.4, cap=0.4):
    """Soft aura shell: clear in the middle, emissive towards the silhouette (Fresnel^power, capped)."""
    m = bpy.data.materials.new("aura_" + hexcol[1:]); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial"); mix = nt.nodes.new("ShaderNodeMixShader"); tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    em = nt.nodes.new("ShaderNodeEmission"); lw = nt.nodes.new("ShaderNodeLayerWeight"); pw = nt.nodes.new("ShaderNodeMath"); pw.operation = "POWER"; pw.inputs[1].default_value = power
    mu = nt.nodes.new("ShaderNodeMath"); mu.operation = "MULTIPLY"; mu.inputs[1].default_value = cap; mu.use_clamp = True
    em.inputs["Color"].default_value = (*_rgb(hexcol), 1); em.inputs["Strength"].default_value = strength; lw.inputs["Blend"].default_value = 0.5
    nt.links.new(lw.outputs["Facing"], pw.inputs[0]); nt.links.new(pw.outputs[0], mu.inputs[0]); nt.links.new(mu.outputs[0], mix.inputs[0])
    nt.links.new(tr.outputs[0], mix.inputs[1]); nt.links.new(em.outputs[0], mix.inputs[2]); nt.links.new(mix.outputs[0], out.inputs[0])
    try: m.surface_render_method = "BLENDED"
    except Exception: pass
    return m

def clear_stray(sc):
    for o in list(sc.objects):
        if o.name.startswith(("Cube", "Camera", "Light")) and o.parent is None and o.type in ("MESH", "CAMERA", "LIGHT"): bpy.data.objects.remove(o, do_unlink=True)

def stage(sc, W, H, samples=48, sky=((0.30, 0.68, 1.0), (0.06, 0.34, 0.95)), exposure=-0.45, key=4.2, key_col=(1.0, 0.95, 0.85), key_dir=(0.5, -0.6, 0.65), rim_col=(0.6, 0.85, 1.0), strength=0.8):
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = W, H, 100
    sc.render.engine = "BLENDER_EEVEE"
    try: sc.eevee.taa_render_samples = samples
    except Exception: pass
    sc.render.film_transparent = False
    sc.view_settings.view_transform = "Standard"; sc.view_settings.look = "None"; sc.view_settings.exposure = exposure
    w = bpy.data.worlds.new("StoreSky"); w.use_nodes = True; sc.world = w; nt = w.node_tree; nt.nodes.clear()
    coord = nt.nodes.new("ShaderNodeTexCoord"); sep = nt.nodes.new("ShaderNodeSeparateXYZ"); ramp = nt.nodes.new("ShaderNodeValToRGB")
    bg = nt.nodes.new("ShaderNodeBackground"); outn = nt.nodes.new("ShaderNodeOutputWorld"); mad = nt.nodes.new("ShaderNodeMath"); mad.operation = "MULTIPLY_ADD"; mad.use_clamp = True
    mad.inputs[1].default_value = 1.25; mad.inputs[2].default_value = 0.5
    lp = nt.nodes.new("ShaderNodeLightPath"); mx = nt.nodes.new("ShaderNodeMixRGB"); mx.inputs[1].default_value = (0.92, 0.92, 0.92, 1)
    nt.links.new(coord.outputs["Generated"], sep.inputs[0]); nt.links.new(sep.outputs["Z"], mad.inputs[0]); nt.links.new(mad.outputs[0], ramp.inputs[0])
    nt.links.new(lp.outputs["Is Camera Ray"], mx.inputs[0]); nt.links.new(ramp.outputs[0], mx.inputs[2]); nt.links.new(mx.outputs[0], bg.inputs["Color"]); nt.links.new(bg.outputs[0], outn.inputs[0])
    ramp.color_ramp.elements[0].position = 0.3; ramp.color_ramp.elements[0].color = (*sky[0], 1)
    ramp.color_ramp.elements[1].position = 0.9; ramp.color_ramp.elements[1].color = (*sky[1], 1); bg.inputs["Strength"].default_value = strength
    d = bpy.data.lights.new("Key", "SUN"); d.color = key_col; d.energy = key; o = bpy.data.objects.new("Key", d); sc.collection.objects.link(o)
    v = Vector(key_dir).normalized(); o.rotation_euler = (-v).to_track_quat("-Z", "Y").to_euler()
    o.rotation_euler = Vector((-v.x, -v.y, -v.z)).to_track_quat("-Z", "Y").to_euler()
    f = bpy.data.lights.new("Fill", "SUN"); f.color = rim_col; f.energy = 1.2; fo = bpy.data.objects.new("Fill", f); sc.collection.objects.link(fo)
    fo.rotation_euler = Vector((0.5, 0.6, -0.4)).to_track_quat("-Z", "Y").to_euler()

def camera(sc, loc, target, lens=35, shift=(0, 0)):
    cd = bpy.data.cameras.new("Cam"); cd.lens = lens; cd.shift_x, cd.shift_y = shift; cam = bpy.data.objects.new("Cam", cd); sc.collection.objects.link(cam); sc.camera = cam
    cam.location = loc; t = bpy.data.objects.new("CamTarget", None); sc.collection.objects.link(t); t.location = target
    c = cam.constraints.new("TRACK_TO"); c.target = t; c.track_axis = "TRACK_NEGATIVE_Z"; c.up_axis = "UP_Y"; return cam

def render(sc, path):
    os.makedirs(os.path.dirname(path), exist_ok=True); sc.render.filepath = path; sc.render.image_settings.file_format = "PNG"; bpy.ops.render.render(write_still=True)

# ---------------------------------------------------------------- geometry helpers
def _link(sc, me, name, m, parent=None, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1), smooth=True):
    ob = bpy.data.objects.new(name, me); sc.collection.objects.link(ob); me.materials.append(m)
    ob.location = loc; ob.rotation_euler = rot; ob.scale = scale
    if parent: ob.parent = parent
    if smooth:
        for p in me.polygons: p.use_smooth = True
    return ob

def sphere(sc, r, loc, m, scale=(1, 1, 1), rot=(0, 0, 0), seg=16, parent=None):
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=max(seg // 2, 6), radius=r); me = bpy.data.meshes.new("s"); bm.to_mesh(me); bm.free()
    return _link(sc, me, "sph", m, parent, loc, rot, scale)

def cube(sc, size, loc, m, rot=(0, 0, 0), parent=None):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0); me = bpy.data.meshes.new("c"); bm.to_mesh(me); bm.free()
    return _link(sc, me, "cube", m, parent, loc, rot, size, smooth=False)

def cone(sc, r, h, loc, m, rot=(0, 0, 0), seg=10):
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=0.0, depth=h); me = bpy.data.meshes.new("k"); bm.to_mesh(me); bm.free()
    return _link(sc, me, "cone", m, None, loc, rot)

def cyl(sc, r, d, loc, m, rot=(0, 0, 0), seg=24, parent=None):
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=d); me = bpy.data.meshes.new("y"); bm.to_mesh(me); bm.free()
    return _link(sc, me, "cyl", m, parent, loc, rot)

def add_boxes(sc, boxes, loc=(0, 0, 0), yaw=0.0, k=K, recolour=None, name="boxes"):
    """Studio-space box list -> one mesh per (colour, material), under an Empty. Neon boxes get emission."""
    em = bpy.data.objects.new(name, None); sc.collection.objects.link(em); em.location = loc; em.rotation_euler = (0, 0, yaw)
    by = {}
    for b in boxes:
        c = recolour(b["colour"]) if recolour else b["colour"]; by.setdefault((c, b["material"]), []).append(b)
    for (c, mt), bl in by.items():
        bm = bmesh.new()
        for b in bl:
            x, y, z = b["offset"]; sx, sy, sz = b["size"]
            bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((x * k, -z * k, y * k)) @ Matrix.Diagonal((sx * k, sz * k, sy * k, 1.0)))
        me = bpy.data.meshes.new("m"); bm.to_mesh(me); bm.free()
        _link(sc, me, "box_" + c[1:], mat(c, 0.9 if mt == "Neon" else 0.0, 0.4 if mt == "Neon" else 0.7), parent=em, smooth=False)
    return em

def island(sc, name, loc, yaw=0.0, dress=True, recolour=None):
    """Voxel island (ground block + body + optional dressing ring) at world scale."""
    boxes = ground(name) + body(name) + (DRESS[name]() if dress and name in DRESS else [])
    return add_boxes(sc, boxes, loc, yaw, recolour=recolour, name="isl_" + name)

# ---------------------------------------------------------------- creatures
def creature(sc, cid, loc=(0, 0, 0), face=(0, -1), size=None, rot=None, on_ground=True):
    """Append ours/<cid>.blend, parent to an Empty, optionally scale so the biggest dimension is `size` BU, face direction (dx, dy) in Blender XY, base on loc.z (or centre if not on_ground)."""
    path = "%s/creatures/ours/%s/%s.blend" % (ROOT, cid, cid)
    with bpy.data.libraries.load(path, link=False) as (s, d): d.objects = list(s.objects)
    em = bpy.data.objects.new("cr_" + cid, None); sc.collection.objects.link(em); objs = []
    for o in d.objects:
        if o is None: continue
        if o.name.startswith(("Cube", "Camera", "Light")) and o.parent is None: bpy.data.objects.remove(o); continue
        sc.collection.objects.link(o); objs.append(o)
    arm = next(o for o in objs if o.type == "ARMATURE"); arm.parent = em
    h = dict(CREATURES.get(cid, {}).get("hero") or {}); r = rot if rot is not None else h.get("rot")
    if r: arm.rotation_euler = tuple(math.radians(x) for x in r)
    bpy.context.view_layer.update()
    meshes = [o for o in objs if o.type == "MESH"]
    lo, hi = bounds(meshes); dim = max(hi - lo)
    s = (size / dim) if size else 1.0; em.scale = (s, s, s)
    em.rotation_euler = (0, 0, math.atan2(face[0], -face[1]))
    bpy.context.view_layer.update(); lo, hi = bounds(meshes)
    c = (lo + hi) / 2; base = lo.z if on_ground else c.z
    em.location = Vector(loc) + Vector((-c.x, -c.y, -base)) * 1.0
    bpy.context.view_layer.update(); lo, hi = bounds(meshes)
    em["meshes"] = [o.name for o in meshes]
    return em, meshes, (lo, hi)

def dabs(sc, meshes, centre, n=14, cols=(MAG, CYAN), size=0.28, seed=1, spread=1.0, radius=8.0):
    """Paint splatters stuck to the creature: ray-cast onto the mesh and lay squashed blobs on the surface."""
    rnd = random.Random(seed); dg = bpy.context.evaluated_depsgraph_get(); out = []; names = {m.name for m in meshes}; tries = 0
    while len(out) < n and tries < n * 12:
        tries += 1
        d = Vector((rnd.uniform(-1, 1) * spread, rnd.uniform(-1.2, 0.2), rnd.uniform(-0.2, 1))).normalized()   # mostly from the camera side and above
        hit, loc, nor, idx, ob, mw = sc.ray_cast(dg, Vector(centre) + d * radius, -d)
        if not hit or ob.name not in names: continue
        col = cols[len(out) % len(cols)]; s = size * rnd.uniform(0.6, 1.4); q = nor.to_track_quat("Z", "Y")
        sphere(sc, s, loc + nor * s * 0.12, mat(col, 0.35, 0.25), scale=(1, 1, 0.28), rot=q.to_euler(), seg=12); out.append(loc)
        for k in range(rnd.randint(1, 3)):                                                # satellite droplets
            a = rnd.uniform(0, 6.28); off = q @ Vector((math.cos(a), math.sin(a), 0)) * s * rnd.uniform(1.3, 2.2)
            sphere(sc, s * rnd.uniform(0.18, 0.35), loc + off + nor * s * 0.05, mat(col, 0.35, 0.25), scale=(1, 1, 0.4), rot=q.to_euler(), seg=8)
    return out

# ---------------------------------------------------------------- paint
def splat_flat(sc, centre, normal=(0, -1, 0), R=4.0, cols=(MAG, CYAN), seed=3, lobes=11, drops=26, parent=None):
    """Flat splat disc facing `normal` (toward the camera) with spiky lobes, a second colour on top and flung droplets."""
    rnd = random.Random(seed); q = Vector(normal).normalized().to_track_quat("Z", "Y"); out = []
    em = bpy.data.objects.new("splat", None); sc.collection.objects.link(em); em.location = centre; em.rotation_euler = q.to_euler()
    ph = [rnd.uniform(0, 6.28) for _ in range(lobes)]
    for layer, (col, rr, z, off) in enumerate(((cols[0], 1.0, 0.0, (0, 0)), (cols[1], 0.66, 0.16, (R * 0.10, R * 0.06)), (cols[0], 0.30, 0.30, (-R * 0.1, R * 0.05)))):
        bm = bmesh.new(); N = 120; vs = []
        for i in range(N):
            a = 2 * math.pi * i / N; lobe = sum(max(0, math.cos((a - p) * 1.0)) ** 14 * rnd.uniform(0.15, 0.5) for p in ph[:lobes // 2 + 1]) * 0 + sum(max(0, math.cos((a * lobes / 2) + 0)) ** 6 * 0 for _ in [0])
            sp = max(0.0, math.cos(a * lobes / 2 + ph[0])) ** 5
            r = R * rr * (0.62 + 0.30 * sp + 0.12 * math.sin(a * 3 + ph[1]) + 0.07 * math.sin(a * 7 + ph[2]))
            vs.append(bm.verts.new((math.cos(a) * r + off[0], math.sin(a) * r + off[1], 0)))
        f = bm.faces.new(vs); r = bmesh.ops.extrude_face_region(bm, geom=[f]); vv = [e for e in r["geom"] if isinstance(e, bmesh.types.BMVert)]
        bmesh.ops.translate(bm, vec=(0, 0, R * 0.12), verts=vv); me = bpy.data.meshes.new("sp"); bm.to_mesh(me); bm.free()
        ob = _link(sc, me, "splat%d" % layer, mat(col, 0.35, 0.22), em, (0, 0, z), smooth=False)
        b = ob.modifiers.new("bev", "BEVEL"); b.width = R * 0.03; b.segments = 2
    for i in range(drops):                                                               # flung droplets (teardrops pointing outwards)
        a = rnd.uniform(0, 6.28); dd = R * rnd.uniform(1.0, 1.55); s = R * rnd.uniform(0.025, 0.07); col = cols[i % 2]
        pos = Vector((math.cos(a) * dd, math.sin(a) * dd, rnd.uniform(0.0, 0.2)))
        sphere(sc, s, pos, mat(col, 0.35, 0.22), scale=(2.0, 1.0, 1.0), rot=(0, 0, a), seg=10, parent=em)
    return em

def burst3d(sc, centre, R=2.0, cols=(MAG, CYAN), seed=5, spikes=30, drops=30, strength=0.9):
    """Mid-air paint burst: a glossy core, radial spikes with droplet tips and detached drops in all directions."""
    rnd = random.Random(seed)
    sphere(sc, R * 0.34, centre, mat(cols[0], strength, 0.2), seg=20); sphere(sc, R * 0.2, centre, mat(cols[1], strength, 0.2), seg=14)
    for i in range(spikes):
        d = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized(); L = R * rnd.uniform(0.55, 1.25); col = cols[i % 2]
        q = d.to_track_quat("Z", "Y"); cone(sc, R * rnd.uniform(0.07, 0.13), L, Vector(centre) + d * L / 2, mat(col, strength, 0.2), rot=q.to_euler())
        sphere(sc, R * rnd.uniform(0.07, 0.14), Vector(centre) + d * (L + R * 0.02), mat(col, strength, 0.2), seg=10)
    for i in range(drops):
        d = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized(); dd = R * rnd.uniform(1.3, 2.4); col = cols[(i + 1) % 2]
        q = d.to_track_quat("X", "Z"); sphere(sc, R * rnd.uniform(0.04, 0.1), Vector(centre) + d * dd, mat(col, strength, 0.2), scale=(1.8, 1, 1), rot=q.to_euler(), seg=8)

def sparkles(sc, centre, R, n=24, col=GOLD, seed=2, size=0.12, emit=6.0):
    rnd = random.Random(seed); m = mat(col, emit, 0.3)
    for i in range(n):
        d = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 0.7))).normalized(); p = Vector(centre) + d * R * rnd.uniform(0.6, 1.2)
        s = size * rnd.uniform(0.5, 1.5)
        bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=s, radius2=0, depth=s * 2.2); bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=s, radius2=0, depth=-s * 2.2, matrix=Matrix.Translation((0, 0, 0)))
        me = bpy.data.meshes.new("sp"); bm.to_mesh(me); bm.free(); _link(sc, me, "sparkle", m, None, p, (rnd.uniform(0, 3), rnd.uniform(0, 3), rnd.uniform(0, 3)), smooth=False)

def aura(sc, meshes, col, grow=1.18, strength=2.2):
    """Glow shell around a creature: a scaled copy hull is overkill, so wrap its bounding ellipsoid."""
    lo, hi = bounds(meshes); c = (lo + hi) / 2; d = hi - lo
    return sphere(sc, 1.0, c, glow_mat(col, strength), scale=(d.x * 0.62 * grow, d.y * 0.62 * grow, d.z * 0.62 * grow), seg=32)

def coin(sc, loc, r=0.55, rot=(0, 0, 0)):
    em = bpy.data.objects.new("coin", None); sc.collection.objects.link(em); em.location = loc; em.rotation_euler = rot
    cyl(sc, r, r * 0.22, (0, 0, 0), mat("#E89A00", 0.5, 0.3), (math.pi / 2, 0, 0), 24, em); cyl(sc, r * 0.82, r * 0.26, (0, 0, 0), mat(GOLD, 1.6, 0.25), (math.pi / 2, 0, 0), 24, em)
    cube(sc, (r * 0.16, r * 0.3, r * 0.62), (0, -r * 0.14, 0), mat("#FFF3B0", 2.0, 0.3), (0, 0, 0), em); cube(sc, (r * 0.16, r * 0.3, r * 0.62), (0, -r * 0.14, 0), mat("#FFF3B0", 2.0, 0.3), (0, math.pi / 2, 0), em)
    return em

def bolt(sc, a, b, col="#FFE14D", w=0.35, seed=1, segs=9, emit=8.0):
    rnd = random.Random(seed); a = Vector(a); b = Vector(b); pts = [a]
    for i in range(1, segs): pts.append(a.lerp(b, i / segs) + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * (b - a).length * 0.06)
    pts.append(b); m = mat(col, emit, 0.3)
    for p, q in zip(pts[:-1], pts[1:]):
        d = q - p; cyl(sc, w, d.length, (p + q) / 2, m, d.to_track_quat("Z", "Y").to_euler(), 6)

# ---------------------------------------------------------------- player avatar (original blocky figure)
def avatar(sc, loc, face=(1, 0), s=1.0, aim=(1, 0, 0.25)):
    """Simple blocky paintballer (R6-style proportions, 1 stud = K BU, scaled by s) with a paint marker aimed along `aim`. Front faces -Y before the yaw."""
    em = bpy.data.objects.new("avatar", None); sc.collection.objects.link(em); em.location = loc; em.scale = (s, s, s)
    u = K; skin, shirt, pants, hat = "#F4C48F", "#18C8FF", "#2B2F6B", "#FF2BD6"
    def P(size, pos, col, e=0.0, parent=em, rot=(0, 0, 0)): return cube(sc, (size[0] * u, size[1] * u, size[2] * u), (pos[0] * u, pos[1] * u, pos[2] * u), mat(col, e, 0.6), rot, parent)
    P((1, 1, 2), (-0.5, 0, 1), pants); P((1, 1, 2), (0.5, 0, 1), pants)                              # legs
    P((2, 1, 2), (0, 0, 3), shirt); P((2.05, 1.05, 0.4), (0, 0, 2.1), "#FFFFFF")                      # torso + belt
    P((1.25, 1.25, 1.25), (0, 0, 4.7), skin); P((1.35, 1.35, 0.45), (0, 0, 5.45), hat); P((1.35, 0.5, 0.2), (0, -0.85, 5.3), hat)   # head + cap + peak
    P((1.1, 0.1, 0.38), (0, -0.68, 4.85), "#18E0FF", 1.5)                                              # goggle band
    P((0.14, 0.05, 0.14), (-0.3, -0.64, 4.45), "#222222"); P((0.14, 0.05, 0.14), (0.3, -0.64, 4.45), "#222222")
    P((1, 1, 2), (-1.5, 0, 3), shirt)                                                                  # off arm
    # aiming arm: pivot at shoulder, pointing along aim (in front-facing local space +X is the avatar's right; marker points to local +X/forward blend)
    sh = Vector((1.5, 0, 3.9)); d = Vector(aim).normalized(); q = d.to_track_quat("Z", "Y")
    arm = bpy.data.objects.new("arm", None); sc.collection.objects.link(arm); arm.parent = em; arm.location = sh * u; arm.rotation_euler = q.to_euler()
    P((1, 1, 2), (0, 0, 1.0), skin if False else shirt, parent=arm)
    P((0.9, 0.9, 0.5), (0, 0, 2.1), skin, parent=arm)
    gun = bpy.data.objects.new("gun", None); sc.collection.objects.link(gun); gun.parent = arm; gun.location = (0, 0, 2.3 * u)
    P((0.45, 0.45, 2.2), (0, 0, 0.8), "#2A2A3A", parent=gun); P((0.28, 0.28, 1.4), (0, 0, 2.3), "#8A8AA0", parent=gun)
    P((0.6, 0.6, 0.4), (0, 0, 1.0), MAG, 1.0, parent=gun)
    sphere(sc, 0.5 * u, (0, 0, 1.45 * u), mat(MAG, 1.2, 0.2), parent=gun)                              # hopper
    em.rotation_euler = (0, 0, math.atan2(face[0], -face[1]))
    return em

def halo(sc, centre, R, col, strength=2.4, toward=(0, -1, 0)):
    """Soft glowing disc (radial gradient, emissive) standing behind a creature and facing the camera."""
    m = bpy.data.materials.new("halo_" + col[1:]); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial"); mix = nt.nodes.new("ShaderNodeMixShader"); tr = nt.nodes.new("ShaderNodeBsdfTransparent"); em = nt.nodes.new("ShaderNodeEmission")
    tc = nt.nodes.new("ShaderNodeTexCoord"); gr = nt.nodes.new("ShaderNodeTexGradient"); gr.gradient_type = "SPHERICAL"; mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Location"].default_value = (-0.5, -0.5, 0); mp.inputs["Scale"].default_value = (1, 1, 1); rp = nt.nodes.new("ShaderNodeValToRGB")
    rp.color_ramp.elements[0].position = 0.5; rp.color_ramp.elements[0].color = (0, 0, 0, 1); rp.color_ramp.elements[1].position = 1.0; rp.color_ramp.elements[1].color = (1, 1, 1, 1)
    em.inputs["Color"].default_value = (*_rgb(col), 1); em.inputs["Strength"].default_value = strength
    nt.links.new(tc.outputs["UV"], mp.inputs["Vector"]); nt.links.new(mp.outputs[0], gr.inputs["Vector"]); nt.links.new(gr.outputs["Fac"], rp.inputs["Fac"])
    nt.links.new(rp.outputs["Color"], mix.inputs[0]); nt.links.new(tr.outputs[0], mix.inputs[1]); nt.links.new(em.outputs[0], mix.inputs[2]); nt.links.new(mix.outputs[0], out.inputs[0])
    try: m.surface_render_method = "BLENDED"
    except Exception: pass
    bm = bmesh.new(); bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=R); uv = bm.loops.layers.uv.new("UV")
    for f in bm.faces:
        for l in f.loops: l[uv].uv = ((l.vert.co.x / R + 1) / 2, (l.vert.co.y / R + 1) / 2)
    me = bpy.data.meshes.new("halo"); bm.to_mesh(me); bm.free()
    q = Vector(toward).normalized().to_track_quat("Z", "Y")
    return _link(sc, me, "halo", m, None, centre, q.to_euler(), smooth=False)
