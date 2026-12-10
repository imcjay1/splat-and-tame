"""Compose and render the world style frames. exec turntable.py, addons.py, world.py, world_set.py first (Blender). Studs -> Blender: 0.1 unit per stud, (x, -z, y)."""
SPEC = dict(  # name: (half, theme, depth, cell, ground colour, dressing items, inset, spacing, gate-axis island?)
    meadow=(75, "meadow", 12, 6, "#6CCB4A"), candy=(55, "candy", 12, 5, "#FF8FC7"), crystal=(47.5, "crystal", 11, 5, "#CFEFFF"), storm=(42.5, "storm", 10, 5, "#4A5B70"), plot=(32, "plot", 10, 4, "#6CCB4A"))

def body(name, seed=3):
    h, th, d, c, _ = SPEC[name]; return island_body(h, th, d, c, seed=seed)

def ground(name):
    return ground_square(SPEC[name][0], SPEC[name][4])

def _ring_dress(half, items, inset, step, keep_axes, keep_corner, seed):
    """Props round the margin of an island (outside the spawn zone). items = list of (fn, yawfix). Skips the axis keep-outs (gates, arrival, bridges)."""
    rnd = random.Random(seed); out = []; n = 0
    edge = half - inset
    for side in range(4):
        t = keep_axes
        while t <= half - keep_corner:
            for sg in (-1, 1):
                fn = items[(n + rnd.randint(0, 2)) % len(items)]; n += 1
                tt = sg * t
                x, z, yaw = {0: (tt, -edge, 180), 1: (tt, edge, 0), 2: (-edge, tt, 270), 3: (edge, tt, 90)}[side]
                out += place(fn(), x, 0, z, yaw)
            t += step + rnd.choice((0, 2, 4))
    return out

def meadow_island():
    items = [tree, mushroom, tree, rock_cluster, tree, flower_patch, mushroom, rock_cluster]
    return _ring_dress(75, items, 8, 15, 14, 12, 4)

def candy_island():
    return _ring_dress(55, [lollipop, gumdrop_cluster, candy_cane, cupcake, lollipop, gumdrop_cluster], 6, 13, 14, 10, 5)

def crystal_island():
    return _ring_dress(47.5, [crystal_cluster, frost_tree, ice_boulder, crystal_spire, frost_tree], 6, 13, 14, 10, 6)

def storm_island():
    return _ring_dress(42.5, [lightning_rod, slate_spire, bolt_stone, storm_cloud_puff, slate_spire], 5, 13, 14, 9, 7)

DRESS = dict(meadow=meadow_island, candy=candy_island, crystal=crystal_island, storm=storm_island)

def plot_set():
    """Plausible layout for the render only: the real props go at their tagged parts. Plot Ground 64x64, props face -Z."""
    out = place(fence(26), 0, 0, -4)
    for n, a in enumerate(["#FFD166", "#FF8FC7", "#4FB8FF", "#B58BFF"]): out += place(upgrade_stand(a), -8 + n * 8, 0, 22)
    out += place(gift_chest(), -24, 0, -12) + place(rebirth_shrine(), 24, 0, -12) + place(index_board(), 0, 0, -26) + place(sky_ladder(), -23, 0, 22)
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
    pivot = build_stage(objs, size, samples, sky="blue"); sc.view_settings.exposure = -0.75
    for nd in sc.world.node_tree.nodes:
        if nd.type == "VALTORGB":
            nd.color_ramp.elements[0].color = (0.30, 0.68, 1.0, 1); nd.color_ramp.elements[1].color = (0.06, 0.34, 0.95, 1)
        if nd.type == "BACKGROUND": nd.inputs["Strength"].default_value = 0.8
    nt = sc.world.node_tree; ramp = [n for n in nt.nodes if n.type == "VALTORGB"][0]; bgn = [n for n in nt.nodes if n.type == "BACKGROUND"][0]
    lp = nt.nodes.new("ShaderNodeLightPath"); mx = nt.nodes.new("ShaderNodeMixRGB")   # camera sees the blue sky; lighting uses a near-neutral sky so colours stay true
    mx.inputs[1].default_value = (0.92, 0.92, 0.92, 1); nt.links.new(lp.outputs["Is Camera Ray"], mx.inputs[0]); nt.links.new(ramp.outputs[0], mx.inputs[2]); nt.links.new(mx.outputs[0], bgn.inputs["Color"])
    for o in sc.objects:
        if o.name == "Key": o.data.color = (1.0, 0.95, 0.85); o.data.energy = 4.2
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


def overview_groups():
    """All four islands, one plot, bridge, gates, egg shop, clouds. Islands are staggered for the picture (in game they stack vertically 70 apart)."""
    G = []
    def isl(name, dx, dy, dz, extra=()):
        G.append((body(name) + DRESS[name]() + list(extra), dx, dy, dz)); G.append((ground(name), dx, dy, dz))
    egg = place(egg_shop(), -40, 0, 58, 180) + sum((place(egg_pedestal(a), -52 + 8 * i * 1.5, 0, 46, 180) for i, a in enumerate(["#FFD166", "#FF8FC7", "#4FB8FF", "#B58BFF"])), [])
    isl("meadow", 0, 0, 0, place(gate_arch("meadow"), 63, 0, 0, 90) + egg)
    G.append((bridge(), 0, 0, -120)); G.append((place(ground("plot") + body("plot") + plot_set(), 0, 0, 0, 180), 0, 0, -177))
    isl("candy", 190, 70, -30, place(gate_arch("candy"), 43, 0, 0, 90) + place(gate_arch("meadow"), -43, 0, 0, 270))
    isl("crystal", 340, 140, -100, place(gate_arch("crystal"), 36, 0, 0, 90) + place(gate_arch("candy"), -36, 0, 0, 270))
    isl("storm", 460, 210, -170, place(gate_arch("storm"), -30, 0, 0, 270))
    for k, (n, x, y, z) in enumerate((("Cloud1", 95, 30, 40), ("Cloud3", 265, 95, 30), ("Cloud5", 60, -10, -70), ("Cloud2", 400, 170, -40), ("Cloud4", 140, 20, 90), ("Cloud6", 520, 120, -110))): G.append((cloud(n), x, y, z))
    return G

def sheet_groups(which=0):
    """Props contact sheet: row 1 gates and bridge piece, row 2 candy and crystal dressing, row 3 storm dressing, egg shop, clouds."""
    A = [[gate_arch("meadow"), gate_arch("candy"), gate_arch("crystal"), gate_arch("storm"), egg_pedestal(), egg_shop()],
         [lollipop(), candy_cane(), gumdrop_cluster(), cupcake(), crystal_cluster(), ice_boulder(), frost_tree(), crystal_spire()]]
    B = [[lightning_rod(), slate_spire(), bolt_stone(), storm_cloud_puff(), tree(), mushroom(), rock_cluster(), flower_patch()],
         [cloud(n) for n in CLOUDS]]
    rows = (A, B)[which]; G = []
    for r, row in enumerate(rows):
        for c, b in enumerate(row): G.append((b, c * (40 if r == 0 and which == 0 else 34) - 130, 0, -r * 55))
    return G
