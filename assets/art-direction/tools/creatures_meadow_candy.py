"""Build recoloured Splat and Tame creatures from pack bases (Blender, via MCP). Mac-only output (git-ignored).

    T = ".../assets/art-direction/tools/"
    exec(open(T + "turntable.py").read()); exec(open(T + "addons.py").read()); exec(open(T + "creatures_meadow_candy.py").read())
    build("Mudlet")      # purge, recolour, patterns, dab, add-ons, atlas, .blend, roblox.json, stage
    # look through the camera, tweak the config, rebuild; then:
    finish("Mudlet")     # hero + 8 turntable frames + sheet to renders_local, then FBX with the six clips
"""
import os
ROOT = "/Users/cam77/Documents/Roblox/SplatAndTame/assets"
WL = ROOT + "/creatures/Wild Lands/"

# ramp = [base, shade, light]; accent recolours the saturated pixels (inner ears, nose, mouth)
# dab shapes by rarity (cell offsets in the surface plane; negative j = drips below)
SHAPES = {
    "Common":   [(0, 0), (1, 0), (0, 1), (1, 1)],
    "Uncommon": [(0, 0), (1, 0), (0, 1), (1, 1), (0, -1)],
    "Rare":     [(0, 0), (1, 0), (2, 0), (0, 1), (1, 1), (2, 1), (1, -1)],
    "Epic":     [(i, j) for i in range(3) for j in range(3)] + [(0, -1), (2, -1)],
    "Legendary": [(i, j) for i in range(3) for j in range(3)] + [(0, -1), (2, -1), (3, 1), (-1, 2)],
    "Mythic": [(i, j) for i in range(4) for j in range(3)] + [(0, -1), (2, -1), (3, -1), (1, -2)],
    "Secret": [(i, j) for i in range(5) for j in range(3)] + [(0, -1), (2, -1), (4, -1), (1, -2), (3, -2), (5, 1), (-1, 2)],
}
CREATURES = {}

CREATURES["PuffBun"] = dict(src="Bunny", biome="Sunny Meadow", game_scale=2.0, rarity="Common", island="Meadow", contrast=0.6, sky="blue",
    default=["#FFE2A8", "#EFA574", "#FFF3D0"],
    parts={**{k: ["#FFC890", "#E8905A", "#FFE2B0"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")},
           "EarL": ["#FFA870", "#E67848", "#FFC8A0"], "EarR": ["#FFA870", "#E67848", "#FFC8A0"],
           "Tail": ["#FFF3D0", "#FFD8A0", "#FFFFEE"]},
    accent=["#FF8F6B", "#E0674D", "#FFB59A"],
    dab=dict(group="Head", target=(0.12, -1.0, 0.48), axis=(0, -1, 0), colour="#7BC96F"))
CREATURES["Sherbet"] = dict(src="Chick", biome="Sunny Meadow", game_scale=2.2, rarity="Common", island="Candy", sky="blue",
    default=["#FFA860", "#E8803F", "#FFD08A"],
    parts={"Shell": ["#8FF0D0", "#52C9A6", "#C4FFEC"], "LegL": ["#FF8FC7", "#E05FA3", "#FFC0E0"], "LegR": ["#FF8FC7", "#E05FA3", "#FFC0E0"],
           "WingL": ["#FF9A55", "#E0763A", "#FFC080"], "WingR": ["#FF9A55", "#E0763A", "#FFC080"]},
    accent=["#FF8FC7", "#E05FA3", "#FFC0E0"],
    dab=dict(group="Body", target=(0.3, -1.2, 0.38), axis=(0, -1, 0), colour="#8FF0D0"))

def _src(c):
    return "%s%s/%s/%s/%s.blend" % (ROOT + "/creatures/", c.get("world", "Wild Lands"), c["biome"], c["src"], c["src"])

def build(cid, quick=True, clean=True):
    c = CREATURES[cid]
    if clean:
        purge_all()
    sc, mesh, arm = load_blend(_src(c), cid)
    mesh.name = cid; arm.name = "Armature"
    v = voxel_size(mesh); o = grid_origin(mesh, v); info = part_info(mesh); scale = c["game_scale"]
    out = ROOT + "/creatures/ours/" + cid; os.makedirs(out, exist_ok=True)
    if c.get("remove"):
        dg = dominant_groups(mesh); bm = bmesh.new(); bm.from_mesh(mesh.data); bm.faces.ensure_lookup_table(); bm.verts.ensure_lookup_table()
        dead = [f for f in bm.faces if all(dg[v.index] in c["remove"] for v in f.verts)]
        bmesh.ops.delete(bm, geom=dead, context="FACES"); bm.to_mesh(mesh.data); bm.free(); mesh.data.update()
    img = recolour_with_pattern(mesh, c["parts"], c["default"], c["accent"], c.get("contrast", 0.9), c.get("pattern"), c.get("dark_groups", ()), c.get("glint_groups"), c.get("white_ok", False))
    img.name = cid + "_Base"
    img.filepath_raw = out + "/" + cid + "_Base.png"; img.file_format = "PNG"; img.save()     # Roblox atlas: pack layout, no dab pixels
    arm.data.pose_position = 'REST'
    jparts = []; extra_objs = []
    # separate add-on parts first (trim, motes, tufts), parented to their bone
    for a in c.get("addons", []):
        if a["kind"] == "tip":
            cells = tip_cells(mesh, a["parent"], v, o, a["axis"], a["depth"], a.get("sign", 1), a.get("shell", True))
            extra_objs.append(make_addon(a["name"], cells, v, o, a["colour"], a["material"], arm, a["parent"], a.get("grow", 1.06)))
            for i, b in enumerate(merge_boxes(cells)):
                jparts.append(roblox_part_from_box("%s_%d" % (a["name"], i + 1), a["parent"], info[a["parent"]][2], b, v, o, scale, a["colour"], a["material"],
                                                   {"note": a.get("note", "")} if a.get("note") else None))
            for p in jparts[-len(merge_boxes(cells)):]:
                p["size"] = [round(s + 0.08 * v * scale, 3) for s in p["size"]]       # slight overhang so it does not z-fight the template
        elif a["kind"] == "free":
            extra_objs.append(free_cube_addon(a["name"], a["centres"], a["size"], v, o, a["colour"], a["material"], arm, a["parent"]))
            for i, ctr in enumerate(a["centres"]):
                jparts.append(roblox_part_free("%s_%d" % (a["name"], i + 1), a["parent"], info[a["parent"]][2], ctr, (a["size"][i] if isinstance(a["size"][0], (tuple, list)) else a["size"]), v, o, scale,
                                               a["colours"][i] if a.get("colours") else a["colour"], a["material"], ({"motion": a["motion"]} if a.get("motion") else ({"note": a["note"]} if a.get("note") else None))))
    d = c["dab"]
    _, centres = add_dab(mesh, arm, d["group"], d["target"], d["axis"], d["colour"], SHAPES[c["rarity"]])
    cells = [tuple(int(math.floor((p[k] - o[k]) / v)) for k in range(3)) for p in centres]
    for i, b in enumerate(merge_boxes(cells)):
        jparts.append(roblox_part_from_box("PaintDab_%d" % (i + 1), d["group"], info[d["group"]][2], b, v, o, scale, d["colour"], "Neon" if d.get("neon") else "SmoothPlastic"))
    if d.get("neon"):
        arm.data.pose_position = 'REST'
        extra_objs.append(make_addon("PaintDabGlow", cells, v, o, d["colour"], "Neon", arm, d["group"], 1.08))
    arm.data.pose_position = 'POSE'
    att = [dict(name=t["name"], bone=t["bone"], offsetFromPart=[round(x, 3) for x in to_roblox((np.array(t["pos"], float) * v + o - info[t["bone"]][2]) * scale)], **t["spec"]) for t in c.get("attach", [])]
    img.pack()
    write_json(out + "/" + cid + "_roblox.json", {
        "id": cid, "templateAnimal": c["src"], "textureFile": cid + "_Base.png", "scaleVsBlender": scale,
        "voxelStuds": round(v * scale, 4),
        "note": "offset is in studs from the parent MeshPart's CFrame (its bounding-box centre) at the template's default size, in Roblox axes (-Z forward, +Y up); sizes are Roblox X,Y,Z studs.",
        "parts": jparts, "attachments": att, "rebuiltFrom": c["src"], **c.get("extra_json", {})})
    bpy.ops.wm.save_as_mainfile(filepath=out + "/" + cid + ".blend", copy=True)
    objs = [mesh, arm] + extra_objs
    h = c.get("hero")
    if h and h.get("rot"):
        arm.rotation_euler = tuple(math.radians(x) for x in h["rot"]); bpy.context.view_layer.update()
    pivot = build_stage(objs, 512 if quick else 1024, 16 if quick else 48, sky=c.get("sky", "blue"))
    if h and h.get("zoom", 1.0) != 1.0:
        cam = bpy.data.objects["Cam"]; foc = bpy.data.objects["Focus"]; cam.location = foc.location + (cam.location - foc.location) * h["zoom"]
    if h and h.get("elev"):
        cam = bpy.data.objects["Cam"]; foc = bpy.data.objects["Focus"]
        dd = (cam.location - foc.location).length; a_, e_ = math.radians(h.get("az", 25)), math.radians(h["elev"])
        cam.location = foc.location + Vector((math.sin(a_) * math.cos(e_) * dd, -math.cos(a_) * math.cos(e_) * dd, math.sin(e_) * dd))
    if h and h.get("shift"):
        cam = bpy.data.objects["Cam"]; foc = bpy.data.objects["Focus"]; bpy.context.view_layer.update()
        right = cam.matrix_world.to_3x3() @ Vector((1, 0, 0)); dd = (cam.location - foc.location).length * h["shift"]
        cam.location += right * dd; foc.location += right * dd
    print(cid, "tris", sum(len(p.vertices) - 2 for p in mesh.data.polygons), "roblox parts", len(jparts))
    return pivot

def finish(cid, size=1024, samples=32):
    c = CREATURES[cid]
    sc = bpy.data.scenes["SAT_" + cid] if ("SAT_" + cid) in bpy.data.scenes else bpy.context.scene
    bpy.context.window.scene = sc
    sc.render.resolution_x = sc.render.resolution_y = size
    try:
        sc.eevee.taa_render_samples = samples
    except Exception:
        pass
    pivot = next(o for o in sc.objects if o.name.startswith("TurnPivot"))
    out = ROOT + "/art-direction/renders_local/" + cid
    licence_guard(WL, out)
    files = render_set(pivot, cid, out, size)
    if c.get("hero"):
        next(o for o in sc.objects if o.type == "ARMATURE").rotation_euler = (0, 0, 0); bpy.context.view_layer.update()
    export_fbx(cid, sc)
    return files

def export_fbx(cid, sc):
    arm = next(o for o in sc.objects if o.type == "ARMATURE")
    mine = {}
    for t in arm.animation_data.nla_tracks:
        for s in t.strips:
            mine[s.action] = t.name
    for a in [a for a in bpy.data.actions if a not in mine]:
        bpy.data.actions.remove(a)
    for a, n in mine.items():
        a.name = n
    for o in sc.objects:
        o.select_set(False)
    for o in sc.objects:
        if o.type == "MESH" and o.name not in ("GrassDisc",) and not o.name.startswith("GrassDisc"):
            o.select_set(True)
    arm.select_set(True); sc.view_layers[0].objects.active = arm; sc.render.fps = 30
    bpy.ops.export_scene.fbx(filepath=ROOT + "/creatures/ours/%s/%s.fbx" % (cid, cid), use_selection=True, object_types={'ARMATURE', 'MESH'},
                             axis_forward='Z', axis_up='Y', add_leaf_bones=False, bake_anim=True, bake_anim_use_all_actions=True,
                             bake_anim_use_nla_strips=False, path_mode='COPY', embed_textures=True, mesh_smooth_type='FACE')
    for a, n in mine.items():
        a.name = cid + "_" + n
