"""Index icons: transparent hero renders of built creatures (pack-derived, output git-ignored). exec turntable.py, addons.py, creatures_*.py, creatures_rebuild.py first."""
ICON_IDS = ["Emberbrush","Frostnip","Glacier","Glimmerhorn","Gumdrop","Mudlet","Nimbusneck","PuffBun","Shardhorn","Sherbet","Stormmane","Sugarflick","Taffycat","Thunderpaw","Tundrabell","Voltstripe","HaloRam","TempestWhale","AuroraRay"]
ICON_RAW = ROOT + "/creatures/icons_local/_raw"

def icon_raw(cid, size=768):
    purge_all(); os.makedirs(ICON_RAW, exist_ok=True)
    sc, mesh, arm = load_blend("%s/creatures/ours/%s/%s.blend" % (ROOT, cid, cid), cid)
    h = CREATURES[cid].get("hero") or {}
    if h.get("rot"): arm.rotation_euler = tuple(math.radians(x) for x in h["rot"]); bpy.context.view_layer.update()
    for o in list(sc.objects):
        if o.name.startswith(("Cube", "Camera", "Light")): bpy.data.objects.remove(o, do_unlink=True)
    objs = [o for o in sc.objects if o.type in ("MESH", "ARMATURE")]
    pivot = build_stage(objs, size, 16, sky="blue")
    for o in list(sc.objects):
        if o.name.startswith("GrassDisc"): bpy.data.objects.remove(o, do_unlink=True)
    sc.render.film_transparent = True
    pivot.rotation_euler[2] = 0
    # frame by the model itself
    cam = bpy.data.objects["Cam"]; foc = bpy.data.objects["Focus"]
    if h.get("zoom"): cam.location = foc.location + (cam.location - foc.location) * h["zoom"]
    if h.get("elev"):
        dd = (cam.location - foc.location).length; a_, e_ = math.radians(h.get("az", 25)), math.radians(h["elev"])
        cam.location = foc.location + Vector((math.sin(a_) * math.cos(e_) * dd, -math.cos(a_) * math.cos(e_) * dd, math.sin(e_) * dd))
    render_to(ICON_RAW + "/%s.png" % cid)
