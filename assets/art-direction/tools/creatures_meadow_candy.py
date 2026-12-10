"""Build recoloured Splat and Tame creatures from pack bases (Blender, via MCP). Mac-only output (git-ignored).

    exec(open(TOOLS + "/turntable.py").read()); exec(open(TOOLS + "/creatures_meadow_candy.py").read())
    build("PuffBun")                # builds, saves .blend + atlas to assets/creatures/ours/PuffBun/, builds the stage
    # then look through the camera; when happy:
    final("PuffBun")                # hero + 8 turntable frames + sheet into art-direction/renders_local/PuffBun/
"""
import os
ROOT = "/Users/cam77/Documents/Roblox/SplatAndTame/assets"
PACK = ROOT + "/creatures/Wild Lands/Sunny Meadow/"

# ramp = [base, shade, light]; accent recolours the saturated pixels (inner ears, nose, mouth)
CREATURES = {
    "PuffBun": dict(src="Bunny", rarity="Common", island="Meadow",
        default=["#FFEBC4", "#F9CFA0", "#FFF8E6"],
        parts={**{k: ["#FFD9A8", "#F5B07C", "#FFEBC4"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")},
               "EarL": ["#FFB080", "#F28A60", "#FFD0AA"], "EarR": ["#FFB080", "#F28A60", "#FFD0AA"],
               "Tail": ["#FFF8E6", "#FFE8C4", "#FFFFF2"]},
        accent=["#FF8F6B", "#E0674D", "#FFB59A"],
        dab=dict(group="Head", target=(0.12, -1.0, 0.48), axis=(0, -1, 0), colour="#7BC96F")),
}
CREATURES["Sherbet"] = dict(src="Chick", rarity="Common", island="Candy",
    default=["#FFA860", "#E8803F", "#FFD08A"],
    parts={"Shell": ["#8FF0D0", "#52C9A6", "#C4FFEC"], "LegL": ["#FF8FC7", "#E05FA3", "#FFC0E0"], "LegR": ["#FF8FC7", "#E05FA3", "#FFC0E0"],
           "WingL": ["#FF9A55", "#E0763A", "#FFC080"], "WingR": ["#FF9A55", "#E0763A", "#FFC080"]},
    accent=["#FF8FC7", "#E05FA3", "#FFC0E0"],
    dab=dict(group="Body", target=(0.3, -1.2, 0.38), axis=(0, -1, 0), colour="#8FF0D0"))
SHAPES = {"Common": [(0, 0), (1, 0), (0, 1), (1, 1)]}

def build(cid, quick=True):
    c = CREATURES[cid]
    sc, mesh, arm = load_blend(PACK + "%s/%s.blend" % (c["src"], c["src"]), cid)
    mesh.name = cid; arm.name = "Armature"
    recolour_parts(mesh, c["parts"], c["default"], c["accent"])
    d = c["dab"]
    arm.data.pose_position = 'REST'
    add_dab(mesh, arm, d["group"], d["target"], d["axis"], d["colour"], SHAPES[c["rarity"]])
    arm.data.pose_position = 'POSE'
    img = atlas_of(mesh); img.name = cid + "_Base"
    out = ROOT + "/creatures/ours/" + cid
    os.makedirs(out, exist_ok=True)
    img.filepath_raw = out + "/" + cid + "_Base.png"; img.file_format = "PNG"; img.save()
    bpy.ops.wm.save_as_mainfile(filepath=out + "/" + cid + ".blend", copy=True)
    pivot = build_stage([mesh, arm], 512 if quick else 1024, 16 if quick else 48)
    print(cid, "tris", sum(len(p.vertices) - 2 for p in mesh.data.polygons))
    return pivot

def final(cid, size=1024, samples=48):
    sc = bpy.data.scenes["SAT_" + cid]; bpy.context.window.scene = sc
    sc.render.resolution_x = sc.render.resolution_y = size
    sc.eevee.taa_render_samples = samples
    pivot = next(o for o in sc.objects if o.name.startswith("TurnPivot"))   # names are global: pick this scene's own
    out = ROOT + "/art-direction/renders_local/" + cid
    licence_guard(PACK, out)
    return render_set(pivot, cid, out, size)
