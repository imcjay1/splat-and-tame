"""Index icons: transparent hero renders of built creatures (pack-derived, output git-ignored). exec turntable.py, addons.py, creatures_*.py, creatures_rebuild.py first."""
ICON_IDS = ["Emberbrush","Frostnip","Glacier","Glimmerhorn","Gumdrop","Mudlet","Nimbusneck","PuffBun","Shardhorn","Sherbet","Stormmane","Sugarflick","Taffycat","Thunderpaw","Tundrabell","Voltstripe","HaloRam","TempestWhale","AuroraRay"]
ICON_VIEW = {"Stormmane": dict(az=0, elev=10), "Thunderpaw": dict(az=38, elev=3), "Voltstripe": dict(az=90, elev=8),
             "Frostnip": dict(az=0, elev=8), "Glacier": dict(az=35, elev=26), "TempestWhale": dict(az=30, elev=38), "AuroraRay": dict(az=20, elev=58)}
ICON_RAW = ROOT + "/creatures/icons_local/_raw"

def icon_raw(cid, size=768):
    purge_all(); os.makedirs(ICON_RAW, exist_ok=True)
    sc, mesh, arm = load_blend("%s/creatures/ours/%s/%s.blend" % (ROOT, cid, cid), cid)
    h = dict(CREATURES[cid].get("hero") or {}); h.update(ICON_VIEW.get(cid, {}))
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
