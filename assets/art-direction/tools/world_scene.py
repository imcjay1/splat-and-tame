"""Compose and render the world style frame. exec turntable.py, addons.py, world.py first (Blender). Studs -> Blender: 0.1 unit per stud, (x, -z, y)."""
def ground_disc(R, col="#7BC96F", col2="#6FBF5F"):
    g = Grid((2, 2, 2)); n = int(R / 2) + 1
    for i in range(-n, n):
        for k in range(-n, n):
            if math.hypot((i + .5) * 2, (k + .5) * 2) <= R: g.set(i, -2, k, col if (i + k) % 3 else col2)
    return g.boxes()

def meadow_island():
    dress = []
    for (x, z, f) in ((-40, -20, 0), (30, -40, 0), (-20, 38, 0), (44, 20, 0), (-60, 10, 0), (10, -10, 0)): dress += place(tree(), x, 0, z)
    for (x, z) in ((-30, 0), (20, 10), (-5, -35), (35, -10), (0, 40)): dress += place(flower_patch(), x, 0, z)
    for (x, z) in ((-50, -40), (50, 40), (0, 62)): dress += place(rock_cluster(), x, 0, z)
    for (x, z) in ((-10, 20), (-45, 30), (25, 55), (55, -20)): dress += place(mushroom(), x, 0, z)
    return dress

def plot_set(Rp=48):
    acc = ["#FFD166", "#FF8FC7", "#9AD8FF", "#C9B6FF"]
    out = place(fence(44), 0, 0, -6)
    for n, a in enumerate(acc): out += place(upgrade_stand(a), -18 + n * 12, 0, 26)
    out += place(gift_chest(), 32, 0, -8, 90) + place(rebirth_shrine(), -32, 0, -8, 90) + place(index_board(), 0, 0, -36) + place(sky_ladder(), 0, 0, 38)
    return out

def render_boxes(groups, path, size=1536, samples=48, elev=14, az=30, zoom=1.0):
    purge_all(); sc = new_scene("SAT_world"); mats = {}; objs = []
    S = 0.1
    for (boxes, dx, dy, dz) in groups:
        bym = {}
        for b in boxes: bym.setdefault((b["colour"], b["material"]), []).append(b)
        for (col, mat), bl in bym.items():
            bm = bmesh.new()
            for b in bl:
                x, y, z = b["offset"]; sx, sy, sz = b["size"]
                bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation(((x + dx) * S, -(z + dz) * S, (y + dy) * S)) @ Matrix.Diagonal((sx * S, sz * S, sy * S, 1.0)))
            me = bpy.data.meshes.new("m"); bm.to_mesh(me); bm.free()
            ob = bpy.data.objects.new("box_" + col, me); sc.collection.objects.link(ob)
            k = (col, mat)
            if k not in mats: mats[k] = _material("w_" + col + mat, col, mat == "Neon")
            me.materials.append(mats[k]); objs.append(ob)
    pivot = build_stage(objs, size, samples, sky="blue"); sc.view_settings.exposure = -0.7
    for o in list(sc.objects):
        if o.name.startswith("GrassDisc"): bpy.data.objects.remove(o, do_unlink=True)
    cam = bpy.data.objects["Cam"]; foc = bpy.data.objects["Focus"]
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    foc.location = (lo + hi) / 2
    rad = (hi - lo).length / 2
    a_, e_ = math.radians(az), math.radians(elev)
    persp = cam.data.type == 'PERSP'
    dd = rad * 2.0 * zoom * (cam.data.lens / cam.data.sensor_width) if persp else (cam.location - foc.location).length
    if not persp: cam.data.ortho_scale = rad * 2.1 * zoom
    cam.location = foc.location + Vector((math.sin(a_) * math.cos(e_) * dd, -math.cos(a_) * math.cos(e_) * dd, math.sin(e_) * dd))
    render_to(path)
