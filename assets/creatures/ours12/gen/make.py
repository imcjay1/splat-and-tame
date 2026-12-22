"""Builds one store animal: python3 make.py <module> [files] [turn] [clips] [icon]
  files  ../<Id>_static.fbx, _Base/_Gold/_Shiny.png (and coats), the rig json in tools/studio/world/Store12
  turn   the turntable; clips: the Trick strip and one sheet of every clip; icon: ../<Id>_Icon.png
Pictures for the owner go to $OUT12 (default /home/claude/shared/out/pets12)."""
import sys, importlib, cv2
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from vox12 import *
from PIL import Image, ImageDraw, ImageFont
import bpy
from mathutils import Matrix, Vector
SHOW = os.environ.get("OUT12", "/home/claude/shared/out/pets12"); TMP = "/tmp/p12"
FONT = "/usr/share/fonts/truetype/google-fonts/Poppins-Bold.ttf"

def fbx(c, path):
    """Static parts, one mesh each, 1 unit = 1 stud, named as the rig json names them (the same settings as set 3)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for i, n in enumerate(c.parts):
        m = c.qp == i; me = bpy.data.meshes.new(n); k = int(m.sum()); me.from_pydata([tuple(v) for v in c.qv[m].reshape(-1, 3) * c.stud], [], [tuple(range(j * 4, j * 4 + 4)) for j in range(k)])
        uv = me.uv_layers.new(name="UV"); uv.data.foreach_set("uv", c.quv[m].reshape(-1)); ob = bpy.data.objects.new(n, me); bpy.context.scene.collection.objects.link(ob); ob.select_set(True)
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"MESH"}, axis_forward="Z", axis_up="Y", bake_anim=False, path_mode="STRIP", mesh_smooth_type="FACE", apply_unit_scale=True, apply_scale_options="FBX_SCALE_ALL")
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.fbx(filepath=path); ms = [o for o in bpy.data.objects if o.type == "MESH"]
    assert sorted(o.name for o in ms) == sorted(c.parts), "names changed on the way through"; return sum(len(o.data.polygons) for o in ms) * 2, max(len(o.data.polygons) * 2 for o in ms)

class Studio:
    """The beauty scene: soft blue sky, warm key, a grass disc, Cycles."""
    def __init__(s, things, size=640, samples=20, clear=False, disc=None):
        """things: [(creature, world matrices, offset, atlas or None)]"""
        bpy.ops.wm.read_factory_settings(use_empty=True); s.sc = sc = bpy.context.scene; sc.render.engine = "CYCLES"; cy = sc.cycles; cy.samples = samples; cy.use_denoising = True; cy.device = "CPU"; cy.max_bounces = 4; cy.transparent_max_bounces = 12
        sc.render.threads_mode = "FIXED"; sc.render.threads = 2; sc.render.resolution_x = sc.render.resolution_y = size; sc.view_settings.view_transform = "Standard"; sc.render.film_transparent = clear
        s.obs = []
        for c, W, off, atlas in things:
            px = c.atlas if atlas is None else atlas; im = bpy.data.images.new(c.cid, c.W, c.H, alpha=True); im.pixels.foreach_set(px.astype("f4").ravel()); im.update(); im.pack(); mats = {}
            for kd in (0, 1, 2):
                mt = bpy.data.materials.new("%s%d" % (c.cid, kd)); mt.use_nodes = True; nt = mt.node_tree; b = nt.nodes["Principled BSDF"]; t = nt.nodes.new("ShaderNodeTexImage"); t.image = im; t.interpolation = "Closest"
                nt.links.new(t.outputs["Color"], b.inputs["Base Color"]); b.inputs["Roughness"].default_value = .85
                if kd == 1: nt.links.new(t.outputs["Color"], b.inputs["Emission Color"]); b.inputs["Emission Strength"].default_value = .7
                if kd == 2:                              # plain clear plastic, as the builder sets it in Studio
                    nt.links.remove(b.inputs["Base Color"].links[0]); b.inputs["Base Color"].default_value = (.72, .90, 1, 1); b.inputs["Alpha"].default_value = .07; b.inputs["Roughness"].default_value = .12
                mats[kd] = mt
            for i, (n, P) in enumerate(c.parts.items()):
                m = c.qp == i; k = int(m.sum()); me = bpy.data.meshes.new(n); me.from_pydata([tuple(v) for v in c.qv[m].reshape(-1, 3)], [], [tuple(range(j * 4, j * 4 + 4)) for j in range(k)]); uv = me.uv_layers.new(name="UV"); uv.data.foreach_set("uv", c.quv[m].reshape(-1)); me.materials.append(mats[P["kind"]])
                ob = bpy.data.objects.new(n, me); sc.collection.objects.link(ob); ob.matrix_world = Matrix.Translation(off) @ Matrix(W[P["bone"]].tolist()); s.obs.append((ob, c, P["bone"], off))
                if P["kind"] == 2: ob.visible_shadow = False
        reach = max(max(c.top * 1.12, 30) for c, *_ in things); s.reach = reach
        w = bpy.data.worlds.new("Sky"); w.use_nodes = True; sc.world = w; nt = w.node_tree; nt.nodes.clear(); N = nt.nodes.new; co, sp, md, rp, lp, bgv, bgl, mixs, o = N("ShaderNodeTexCoord"), N("ShaderNodeSeparateXYZ"), N("ShaderNodeMath"), N("ShaderNodeValToRGB"), N("ShaderNodeLightPath"), N("ShaderNodeBackground"), N("ShaderNodeBackground"), N("ShaderNodeMixShader"), N("ShaderNodeOutputWorld")
        md.operation = "MULTIPLY_ADD"; md.inputs[1].default_value = 1.1; md.inputs[2].default_value = .42; L = nt.links.new; L(co.outputs["Window"], sp.inputs[0]); rp.color_ramp.elements[0].color = (*[v ** 2.2 for v in h2c("#DDEEF8")], 1); rp.color_ramp.elements[1].color = (*[v ** 2.2 for v in h2c("#8FBDEB")], 1); L(sp.outputs["Y"], rp.inputs[0]); L(rp.outputs[0], bgv.inputs[0])
        bgl.inputs[0].default_value = (.80, .88, 1.0, 1); bgl.inputs[1].default_value = .95; L(lp.outputs["Is Camera Ray"], mixs.inputs[0]); L(bgl.outputs[0], mixs.inputs[1]); L(bgv.outputs[0], mixs.inputs[2]); L(mixs.outputs[0], o.inputs[0])
        s.key = bpy.data.objects.new("Key", bpy.data.lights.new("Key", "SUN")); s.key.data.energy = 2.2; s.key.data.color = (1, .90, .76); s.key.data.angle = .12; sc.collection.objects.link(s.key)
        s.rim = bpy.data.objects.new("Rim", bpy.data.lights.new("Rim", "SUN")); s.rim.data.energy = 1.1; s.rim.data.color = (.75, .88, 1); sc.collection.objects.link(s.rim)
        s.fill = bpy.data.objects.new("Fill", bpy.data.lights.new("Fill", "SUN")); s.fill.data.energy = .75; s.fill.data.color = (1, .97, .92); s.fill.data.use_shadow = False; sc.collection.objects.link(s.fill)     # the game's soft front light: faces never go dark
        s.cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); s.cam.data.lens = 85; s.cam.data.clip_end = 5000; sc.collection.objects.link(s.cam); sc.camera = s.cam
        if not clear:
            r = disc or reach * .62; bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=r, depth=2.4, location=(0, 1, -1.22)); d = bpy.context.active_object; mt = bpy.data.materials.new("Grass"); mt.use_nodes = True; b = mt.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = (*[v ** 2.2 for v in h2c("#8CCB78")], 1); b.inputs["Roughness"].default_value = 1; d.data.materials.append(mt)
    def pose(s, W):
        for ob, c, b, off in s.obs: ob.matrix_world = Matrix.Translation(off) @ Matrix(W[b].tolist())
    def shoot(s, path, yaw=-32, pitch=12, zoom=1., at=None, w=None, h=None):
        sc = s.sc
        if w: sc.render.resolution_x, sc.render.resolution_y = w, h
        cx, cy, cz = at or (0, 1, s.reach * .43); d = s.reach * 3.15 / zoom; a, e = math.radians(yaw), math.radians(pitch); eye = Vector((cx + math.sin(a) * math.cos(e) * d, cy - math.cos(a) * math.cos(e) * d, cz + math.sin(e) * d))
        aim = lambda o, v: setattr(o, "rotation_euler", Vector(v).to_track_quat("-Z", "Y").to_euler()); s.cam.location = eye; aim(s.cam, Vector((cx, cy, cz)) - eye)
        aim(s.key, (-math.sin(a - .6) * .8, math.cos(a - .6) * .8, -.85)); aim(s.fill, Vector((cx, cy, cz)) - eye); aim(s.rim, (math.sin(a + .5), -math.cos(a + .5), -.5)); sc.render.filepath = path; sc.render.image_settings.file_format = "PNG"; bpy.ops.render.render(write_still=True); return path

def stand(m, c):
    """The pose for stills: (clip, seconds)."""
    cl, t = getattr(m, "STAND", ("Idle", 0.)); C_ = m.CLIPS[cl]; f = frames(c, C_, C_.get("fps", 20)); return f[round(t / C_["len"] * (len(f) - 1))]
def label(im, text, sub=None):
    d = ImageDraw.Draw(im); d.text((26, 14), text, font=ImageFont.truetype(FONT, 40), fill="white", stroke_width=4, stroke_fill=NAVY)
    if sub: d.text((28, 66), sub, font=ImageFont.truetype(FONT, 18), fill="white", stroke_width=3, stroke_fill=NAVY)
    return im
def outline(path, out, size=512, ink=7):
    im = np.array(Image.open(path).convert("RGBA")); a = im[..., 3]; ys, xs = np.where(a > 12); im = Image.fromarray(im[ys.min():ys.max() + 1, xs.min():xs.max() + 1]); k = (size - 2 * ink - 6) / max(im.size); im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    o = Image.new("RGBA", (size, size)); o.paste(im, ((size - im.width) // 2, (size - im.height) // 2)); al = np.array(o)[..., 3]; r = ink; ker = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1)); big = cv2.GaussianBlur(cv2.dilate(cv2.threshold(al, 40, 255, 0)[1], ker), (0, 0), .8)
    bg = np.zeros((size, size, 4), "u1"); bg[..., :3] = [int(v * 255) for v in h2c(NAVY)]; bg[..., 3] = big; Image.alpha_composite(Image.fromarray(bg), o).save(out, optimize=True)

if __name__ == "__main__":
    name, what = sys.argv[1], sys.argv[2:] or ["files", "turn", "clips", "icon"]; m = importlib.import_module(name); c = m.build().mesh(); R_ = getattr(m, "REACH", None); os.makedirs(SHOW, exist_ok=True); os.makedirs(RIGS, exist_ok=True); D = OUT + "/" + c.cid
    if "files" in what:
        n, big = fbx(c, D + "_static.fbx"); save_png(c.atlas, D + "_Base.png"); save_png(gold(c.atlas), D + "_Gold.png")
        for k, pal in dict(Shiny=m.SHINY, **getattr(m, "COATS", {})).items(): save_png(c.bake(m.build(dict(m.K, **pal))), D + "_%s.png" % k)
        r, sz = rig(c, m.CLIPS); json.dump(r, open("%s/%s.json" % (RIGS, c.cid), "w"), separators=(",", ":")); bad = check(c, m.CLIPS)
        print("##", c.cid, "tris", n, "biggest part", big, "parts", len(c.parts), "voxels tall", c.top, "packed KB", round(sum(sz.values()) / 1024, 1), "notes", bad or "none")
    if "turn" in what:
        W = stand(m, c); st = Studio([(c, W, (0, 0, 0), None)], 480, 12); st.reach = R_ or st.reach; T_ = Image.new("RGB", (4 * 480, 2 * 480)); z = getattr(m, "ZOOM", 1.)
        for i in range(8): T_.paste(Image.open(st.shoot(TMP + "/t.png", yaw=-32 + 45 * i, zoom=z)).convert("RGB"), (480 * (i % 4), 480 * (i // 4)))
        label(T_, c.cid, "%d triangles, %d parts, %d voxels tall" % (c.tris, len(c.parts), c.top)).save("%s/%s_turntable.png" % (SHOW, c.cid))
    if "icon" in what:
        cl, t, yaw, pitch = getattr(m, "HERO", ("Idle", 0., -28, 10)); C_ = m.CLIPS[cl]; f = frames(c, C_, C_.get("fps", 20)); W = f[round(t / C_["len"] * (len(f) - 1))]
        for b in c.park: W[b] = W[b] if getattr(m, "ICON_LOOSE", False) else T4((0, 0, -9999))
        st = Studio([(c, W, (0, 0, 0), None)], 800, 20, clear=True); st.reach = R_ or st.reach; st.shoot(TMP + "/i.png", yaw=yaw, pitch=pitch, zoom=.72); outline(TMP + "/i.png", D + "_Icon.png")
    if "clips" in what:
        kw = dict(veil=getattr(m, "veil", None), skin2=c.bake(m.build(dict(m.K, **m.COATS["CoatViolet"]))) if hasattr(m, "COATS") else None, reach=R_, zoom=getattr(m, "STRIP", getattr(m, "ZOOM", 1.) * .82), yaw=-28)
        strip(c, m.CLIPS, "Trick", "%s/%s_trick.png" % (SHOW, c.cid), 18, cols=6, size=320, **kw); strip(c, m.CLIPS, "Reveal", "%s/%s_reveal.png" % (SHOW, c.cid), 18, cols=6, size=320, **kw)
        ims = []; [ims.extend(strip(c, m.CLIPS, k, None, 10, size=230, **dict(kw, yaw=-55 if k in ("Walk", "Run") else -28))) for k in ("Idle", "Walk", "Run", "Eat", "Celebrate", "Spawn")]; sheet(ims, "%s/%s_clips.png" % (SHOW, c.cid), 10)
