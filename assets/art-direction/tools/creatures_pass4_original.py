"""Pass 4 ORIGINAL pets: one mascot per island plus its evolved (fuse tier 2) form. Built from code with original.py's
Creature class, in the pack's style (24-35 voxels tall, head about half the height, navy 3x3 eyes with a white glint,
3 to 4 colours with shades, per-voxel jitter). No pack data. Outputs to creatures/original/<Id>/ (FBX, atlas, json).

exec after turntable.py, addons.py, original.py and creatures_pass4.py (for shiny_px / gold_px):
    c = build_original("Puffling"); render_original(c); export_original(c)
"""
import math, os, json
import numpy as np

ORIG_OUT = AR + "/creatures/original"

def _shade(h, k):
    return _lerp(h, "#2A2340", k)

def _light(h, k):
    return _lerp(h, "#FFF8EC", k)

# ------------------------------------------------------------------ specs
# body / belly / accent / extra colours; ear style; tail style; head topper; evolved add-ons
OSPEC = {
    "Puffling": dict(name="Puffling", island="Meadow", rarity="Rare", tier=1, base=None, scale=1.0,
                     body="#FFF6E8", face="#FFD6B8", belly="#FFFFFF", accent="#8FD67F", ears="cloud", tail="puff", topper="sprout",
                     wool=True, dab="#FF9DB8", trait="Coins", movement="Walk",
                     brief="Puffmeadow mascot: a cloud-wool lamb with a peach face, cloud ears and a two-leaf sprout."),
    "Puffram": dict(name="Puffram", island="Meadow", rarity="Rare", tier=2, base="Puffling", scale=1.3,
                    body="#FFF6E8", face="#FFD6B8", belly="#FFFFFF", accent="#8FD67F", ears="cloud", tail="puff", topper="horns",
                    wool=True, wings="#E3EEFB", halo=False, dab="#FF9DB8", trait="Coins", movement="Walk", horn="#FFD166",
                    brief="Puffling evolved: a bigger cloud ram with golden curled horns and little cloud wings."),
    "Gummiboo": dict(name="Gummiboo", island="Candy", rarity="Rare", tier=1, base=None, scale=1.0,
                     body="#FF8FB8", face="#FFB8D2", belly="#FFE0EC", accent="#8FF0D0", ears="round", tail="nub", topper="swirl",
                     dab="#8FF0D0", trait="Luck", movement="Walk",
                     brief="Sugar Shelf mascot: a strawberry gummy bear cub with a mint belly and a candy swirl on its head."),
    "Gummigrizz": dict(name="Gummigrizz", island="Candy", rarity="Rare", tier=2, base="Gummiboo", scale=1.3,
                       body="#FF8FB8", face="#FFB8D2", belly="#FFE0EC", accent="#8FF0D0", ears="round", tail="nub", topper="crown",
                       wings="#FFF0BE", dab="#8FF0D0", trait="Luck", movement="Walk", horn="#FFF3A0",
                       brief="Gummiboo evolved: a bigger gummy bear with a lemon-drop crown and wafer wings."),
    "Facetkit": dict(name="Facetkit", island="Crystal", rarity="Rare", tier=1, base=None, scale=1.0,
                     body="#9FD0F8", face="#D8EEFF", belly="#F2F8FF", accent="#C9B6FF", ears="crystal", tail="fox", topper=None,
                     dab="#7FE6FF", trait="Reach", movement="Walk",
                     brief="Glassreach mascot: an ice-blue fox kit with lilac crystal ears and a frost-tipped tail."),
    "Facetfox": dict(name="Facetfox", island="Crystal", rarity="Rare", tier=2, base="Facetkit", scale=1.3,
                     body="#9FD0F8", face="#D8EEFF", belly="#F2F8FF", accent="#C9B6FF", ears="crystal", tail="fox", topper="gemcrown",
                     wings="#D8F4FF", dab="#7FE6FF", trait="Reach", movement="Walk", horn="#BFF6FF",
                     brief="Facetkit evolved: a bigger crystal fox with a gem crown and frost wings."),
    "Boltcub": dict(name="Boltcub", island="Storm", rarity="Rare", tier=1, base=None, scale=1.0,
                    body="#C0CDE0", face="#DCE6F2", belly="#F2F6FB", accent="#FFE14D", ears="pointy", tail="bolt", topper="cloud",
                    dab="#3FE0D0", trait="Paint", movement="Walk",
                    brief="Thunderhead mascot: a storm-silver kitten with a little thundercloud cap and a lightning-bolt tail."),
    "Boltking": dict(name="Boltking", island="Storm", rarity="Rare", tier=2, base="Boltcub", scale=1.3,
                     body="#C0CDE0", face="#DCE6F2", belly="#F2F6FB", accent="#FFE14D", ears="pointy", tail="bolt", topper="cloudmane",
                     wings="#E6ECF5", dab="#3FE0D0", trait="Paint", movement="Walk", horn="#FFE14D",
                     brief="Boltcub evolved: a bigger storm lion cub with a rolling cloud mane, bolt crown and cloud wings."),
}
ORIG_IDS = list(OSPEC)

def build_original(cid):
    sp = OSPEC[cid]; ev = sp["tier"] >= 2
    c = Creature(cid, v=0.1 * sp["scale"], scale=1.5, rarity=sp["rarity"])
    B, F, BL, AC = sp["body"], sp["face"], sp["belly"], sp["accent"]
    Bd, Bl = _shade(B, 0.22), _light(B, 0.35)
    # bones (voxel units, +Z up, front -Y)
    c.bone("Root", None, (0, 0, 0)); c.bone("Body", "Root", (0, 1, 7)); c.bone("Head", "Body", (0, -3, 12))
    for n, x, y in (("LegFL", 3, -2), ("LegFR", -3, -2), ("LegBL", 3, 5), ("LegBR", -3, 5)):
        c.bone(n, "Body", (x, y, 4))
    c.bone("Tail", "Body", (0, 8, 8)); c.bone("EarL", "Head", (4, -4, 21)); c.bone("EarR", "Head", (-4, -4, 21))
    for n in ("Body", "Head", "LegFL", "LegFR", "LegBL", "LegBR", "Tail", "EarL", "EarR"):
        c.part(n, n)
    c.part("Topper", "Head"); c.part("Dab", "Body")
    if ev:
        c.bone("WingL", "Body", (5, 2, 11)); c.bone("WingR", "Body", (-5, 2, 11))
        c.part("WingL", "WingL"); c.part("WingR", "WingR"); c.part("Glow", "Head", glow=True)
    else:
        c.part("Glow", "Head", glow=True)
    # body: rounded, belly lighter underneath and at the front
    def bodyc(x, y, z):
        if z <= 6 or (y < -1 and abs(x) <= 2 and z <= 10): return BL
        return Bd if z >= 12 else B
    c.ell("Body", (0, 1.5, 9), (5.2, 7.0, 4.8), bodyc)
    if sp.get("wool"):
        for (x, y, z, r) in ((3, -1, 12, 2.6), (-3, 0, 12, 2.6), (0, 3, 13, 2.8), (3, 5, 11.5, 2.4), (-3, 5, 11.5, 2.4), (0, 7, 11, 2.2), (4.5, 2, 9, 2.0), (-4.5, 2, 9, 2.0)):
            c.ell("Body", (x, y, z), (r, r, r * 0.9), lambda X, Y, Z, z0=z: _light(B, 0.4) if Z >= z0 else B)
    # legs
    for n, x, y in (("LegFL", 3, -2), ("LegFR", -3, -2), ("LegBL", 3, 5), ("LegBR", -3, 5)):
        c.box(n, x - 1, x + 1, y - 1, y + 1, 0, 4, lambda X, Y, Z: _shade(F if sp.get("wool") else B, 0.3) if Z == 0 else (F if sp.get("wool") else B))
    # head: big, about half the total height
    def headc(x, y, z):
        if y <= -7 and z <= 17 and abs(x) <= 3: return _light(F, 0.4)
        return F if (y <= -5 or sp.get("wool") is None) else (F if not sp.get("wool") else F)
    c.ell("Head", (0, -3.5, 18), (7.2, 6.2, 6.6), headc)
    if sp.get("wool"):   # wool cap over the head
        c.ell("Head", (0, -1.5, 22.5), (6.6, 5.2, 3.2), lambda X, Y, Z: _light(B, 0.4) if Z >= 23 else B)
    # face: navy 3x3 eyes with white glint, nose, cheeks
    for ex in (2, -3):   # 2 wide x 3 tall eyes near the centre of the face, where the head front is flat
        for dx in range(2):
            for dz in range(3):
                cell = c.outer(1, -1, ex + dx, 17 + dz, parts=["Head"])
                if cell: c.paint(cell, "#2A2340")
        gx = ex + 1 if ex > 0 else ex
        cell = c.outer(1, -1, gx, 19, parts=["Head"])
        if cell: c.paint(cell, "#FFFFFF")
        ck = c.outer(1, -1, ex + 3 if ex > 0 else ex - 2, 15, parts=["Head"])
        if ck: c.paint(ck, "#F6A0B4")
    for nx in (-1, 0):
        n_ = c.outer(1, -1, nx, 15, parts=["Head"])
        if n_: c.paint(n_, "#4A3048")
    # ears
    es = sp["ears"]
    for n, sx in (("EarL", 1), ("EarR", -1)):
        x0 = 4 * sx
        if es == "cloud":
            c.ell(n, (x0 + sx * 2.5, -3, 20), (2.4, 1.6, 1.8), lambda X, Y, Z: _light(B, 0.4) if Z >= 20 else B)
        elif es == "round":
            c.ell(n, (x0, -2, 24), (2.2, 1.4, 2.2), lambda X, Y, Z: F if abs(X - x0) <= 0.5 and Y <= -3 else B)
        elif es == "crystal":
            for k in range(5):
                c.box(n, x0 - 1 + (k // 2) * sx, x0 + (k // 2) * sx, -3, -2, 23 + k, 23 + k, AC if k < 4 else _light(AC, 0.5))
        elif es == "pointy":
            for k in range(4):
                w = 2 - k // 2
                c.box(n, x0 - w + (k // 3) * sx, x0 + w - 1 + (k // 3) * sx, -3, -2, 23 + k, 23 + k, B if k < 3 else AC)
    # tail
    ts = sp["tail"]
    if ts == "puff":
        c.ell("Tail", (0, 9.5, 10), (2.2, 2.0, 2.2), _light(B, 0.4))
    elif ts == "nub":
        c.ell("Tail", (0, 9, 8), (1.6, 1.4, 1.6), Bd)
    elif ts == "fox":
        for k in range(7):
            r = 1.8 + 0.25 * min(k, 4) - (0.5 if k >= 6 else 0)
            c.ell("Tail", (0, 8.5 + k, 9 + k * 0.9), (r, 1.2, r), (lambda X, Y, Z, k=k: _light(AC, 0.5) if k >= 5 else B))
    elif ts == "bolt":
        pts = [(0, 8, 9), (0, 9, 11), (1, 10, 12), (0, 11, 13), (-1, 12, 14), (0, 13, 16), (1, 14, 17)]
        for i, (x, y, z) in enumerate(pts):
            c.box("Tail", x - 1, x, y, y, z, z + 1, B if i < 4 else AC)
    # topper
    tp = sp["topper"]
    if tp == "sprout":
        c.box("Topper", 0, 0, -3, -3, 25, 26, "#4FA24F"); c.box("Topper", 1, 2, -3, -3, 27, 27, AC); c.box("Topper", -2, -1, -3, -3, 27, 28, AC)
    elif tp == "swirl":
        for k, (x, z) in enumerate(((0, 25), (1, 25), (1, 26), (0, 27), (-1, 26), (-1, 25))):
            c.box("Topper", x, x, -3, -2, z, z, AC if k % 2 else "#FFFFFF")
    elif tp == "cloud":
        c.ell("Topper", (0, -2, 25.5), (4.0, 3.2, 1.8), lambda X, Y, Z: "#F4F8FC" if Z >= 26 else "#B8C6DA")
    elif tp == "cloudmane":
        # 14 Dec: a big rolling storm mane that frames the face: slate underside, white puffy top, yellow bolt streaks
        def manec(X, Y, Z):
            if (X + Z) % 7 == 0 and abs(X) >= 6 and 15 <= Z <= 23: return AC
            return "#F4F8FC" if Z >= 23 else ("#C8D2E2" if Z >= 19 else "#7F8EA8")
        c.ell("Topper", (0, 0.5, 18.5), (10.5, 6.0, 9.0), manec)
        for (x, y, z, r) in ((7, -2, 24, 2.6), (-7, -2, 24, 2.6), (0, 0, 27, 3.0), (9.5, 1, 18, 2.4), (-9.5, 1, 18, 2.4), (4, 3, 26, 2.4), (-4, 3, 26, 2.4)):
            c.ell("Topper", (x, y, z), (r, r, r * 0.85), lambda X, Y, Z, z0=z: "#FFFFFF" if Z >= z0 else "#DCE3EE")
    # evolved add-ons
    if ev:
        hc = sp.get("horn", "#FFD166")
        if tp == "horns":
            # 14 Dec: big 2x2 ram horns that curl back, out and down past the cheeks, ridged gold with a darker tip
            path = ((5, -2, 23), (6, -1, 25), (7, 0, 26), (9, 1, 26), (10, 2, 25), (11, 2, 23), (11, 1, 21), (10, 0, 19), (9, -1, 18), (8, -2, 18))
            for sx in (1, -1):
                for k, (x, y, z) in enumerate(path):
                    col = _shade(hc, 0.25) if k >= len(path) - 2 else (hc if k % 2 == 0 else _shade(hc, 0.12))
                    xs = sorted((sx * x, sx * (x + 1)))
                    c.box("Topper", xs[0], xs[1], y, y + 1, z, z + 1, col)
        elif tp in ("crown", "gemcrown", "cloudmane"):
            for k, x in enumerate((-3, -1, 1, 3)):
                h = 2 if x in (-1, 1) else 1
                c.box("Glow", x, x, -3, -3, 25, 25 + h, hc)
            c.box("Glow", -3, 3, -3, -3, 24, 24, hc)
        for n, sx in (("WingL", 1), ("WingR", -1)):
            wc = sp["wings"]
            for k in range(5):
                c.box(n, sx * (6 + k) if sx > 0 else sx * (6 + k), sx * (6 + k) if sx > 0 else sx * (6 + k), 0 + k // 2, 4 - k // 3, 11 + k, 13 + k, wc if k < 4 else _light(wc, 0.5))
    # paint dab (signature): 2x2 for Rare mascots, 3x3 for evolved forms
    n = 3 if ev else 2
    for dy in range(n):
        for dz in range(n):
            cell = c.outer(0, 1, 0 + dy, 9 + dz, parts=["Body"])
            if cell:
                c.put("Dab", (cell[0] + 1, cell[1], cell[2]), sp["dab"])
    if not c.parts["Glow"]["vox"]:
        del c.parts["Glow"]
    for k in [k for k, P in c.parts.items() if not P["vox"]]:
        del c.parts[k]
    return c

def anims_original(c):
    ev = "WingL" in c.bones
    legs = ("LegFL", "LegFR", "LegBL", "LegBR")
    def gait(t, P, amp, bob):
        d = {"Body": {"loc": (0, 0, abs(sine(t, P, 0, bob)))}, "Head": {"rot": (sine(t, P, 0.5, 4), 0, 0)}, "Tail": {"rot": (0, 0, sine(t, P, 0, 18))},
             "EarL": {"rot": (0, sine(t, P, 0.3, 8), 0)}, "EarR": {"rot": (0, -sine(t, P, 0.3, 8), 0)}}
        for i, n in enumerate(legs):
            ph = 0 if i in (0, 3) else math.pi
            d[n] = {"rot": (sine(t, P, ph, amp), 0, 0)}
        if ev:
            d["WingL"] = {"rot": (0, sine(t, P / 2, 0, 20), 0)}; d["WingR"] = {"rot": (0, -sine(t, P / 2, 0, 20), 0)}
        return d
    def idle(t):
        d = {"Body": {"loc": (0, 0, sine(t, 2.4, 0, 0.35))}, "Head": {"rot": (sine(t, 2.4, 1, 3), 0, sine(t, 4.8, 0, 6))},
             "Tail": {"rot": (0, 0, sine(t, 1.2, 0, 14))}, "EarL": {"rot": (0, sine(t, 2.4, 0, 6), 0)}, "EarR": {"rot": (0, -sine(t, 2.4, 0, 6), 0)}}
        if ev:
            d["WingL"] = {"rot": (0, sine(t, 1.2, 0, 12), 0)}; d["WingR"] = {"rot": (0, -sine(t, 1.2, 0, 12), 0)}
        return d
    def eat(t):
        k = math.sin(math.pi * min(t / 0.9, 1))
        return {"Head": {"rot": (-28 * k + sine(t, 0.3, 0, 4 * k), 0, 0)}, "Tail": {"rot": (0, 0, sine(t, 0.3, 0, 20))}}
    def cel(t):
        L = 1.2; k = math.sin(math.pi * t / L)
        d = {"Body": {"loc": (0, 0, 5 * k), "rot": (0, 0, 360 * ease(t / L))}, "Head": {"rot": (10 * k, 0, 0)}, "Tail": {"rot": (0, 0, sine(t, 0.2, 0, 25))}}
        for n in legs: d[n] = {"rot": (-30 * k if "F" in n[3] else 30 * k, 0, 0)}
        if ev:
            d["WingL"] = {"rot": (0, sine(t, 0.25, 0, 35), 0)}; d["WingR"] = {"rot": (0, -sine(t, 0.25, 0, 35), 0)}
        return d
    def spawn(t):
        # Roblox bone animation has no scale track, so the pop-in is a hop up from below with a spin and a landing squash
        L = 0.85; u = min(t / L, 1.0); e = ease(u)
        hop = 7 * math.sin(math.pi * min(u / 0.75, 1.0)) - 6 * (1 - min(u / 0.35, 1.0))
        land = math.sin(math.pi * max(0.0, (u - 0.75) / 0.25)) if u > 0.75 else 0.0
        d = {"Root": {"loc": (0, 0, hop), "rot": (0, 0, 360 * ease(min(u / 0.75, 1.0)))}, "Head": {"rot": (-12 * land, 0, 0)},
             "Body": {"loc": (0, 0, -0.8 * land)}, "Tail": {"rot": (0, 0, sine(t, 0.2, 0, 25 * (1 - e)))}}
        for n in legs: d[n] = {"rot": ((25 if "F" in n[3] else -25) * (1 - e), 0, 0)}
        if ev:
            d["WingL"] = {"rot": (0, sine(t, 0.2, 0, 35), 0)}; d["WingR"] = {"rot": (0, -sine(t, 0.2, 0, 35), 0)}
        return d
    # the session already holds pack actions called Idle, Walk...; Blender suffixes ours, so keep the objects themselves
    c.acts = {"Idle": c.action("Idle", 4.8, idle), "Walk": c.action("Walk", 0.8, lambda t: gait(t, 0.8, 28, 0.6)),
              "Run": c.action("Run", 0.4, lambda t: gait(t, 0.4, 40, 1.0)), "Eat": c.action("Eat", 0.9, eat),
              "Celebrate": c.action("Celebrate", 1.2, cel), "Spawn": c.action("Spawn", 0.85, spawn)}

def run_original(cid, size=512, turn=384):
    """Build, animate, stage, render (hero + 8-frame sheet + Shiny + Gold), json and FBX. Does not purge the session."""
    import bpy
    prev = bpy.context.window.scene
    safe_cleanup(); before = _snapshot()
    try:
        c = build_original(cid)
        c.build_mesh()
        anims_original(c)
        c.stage(size, 16)
        out = ORIG_OUT + "/" + cid; os.makedirs(out, exist_ok=True)
        base_px = read_px(c.image).copy()
        save_px((shiny_storm_px if OSPEC[cid]["island"] == "Storm" else shiny_px)(base_px), out + "/" + cid + "_Shiny.png", cid + "_ShinyTmp")
        save_px(gold_px(base_px), out + "/" + cid + "_Gold.png", cid + "_GoldTmp")
        sc = bpy.context.scene; rd = P4_RENDERS + "/" + cid; os.makedirs(rd, exist_ok=True)
        try: sc.eevee.taa_render_samples = 16
        except Exception: pass
        c.pivot.rotation_euler[2] = 0; bpy.context.view_layer.update(); render_to(rd + "/%s_hero.png" % cid)
        for which in ("Shiny", "Gold"):
            f = bpy.data.images.load(out + "/%s_%s.png" % (cid, which)); write_px(c.image, read_px(f)); bpy.data.images.remove(f)
            render_to(rd + "/%s_%s.png" % (cid, which.lower()))
        write_px(c.image, base_px)
        sc.render.resolution_x = sc.render.resolution_y = turn
        files = []
        for i in range(8):
            c.pivot.rotation_euler[2] = math.radians(45 * i); bpy.context.view_layer.update()
            fn = rd + "/%s_turn_%d.png" % (cid, i); render_to(fn); files.append(fn)
        c.pivot.rotation_euler[2] = 0
        contact_sheet(files, rd + "/%s_sheet.png" % cid, turn)
        sp = OSPEC[cid]
        c.json(dict(displayName=sp["name"], island=sp["island"], petTrait=sp["trait"], movement=sp["movement"], brief=sp["brief"],
                    variantTextures={"Shiny": cid + "_Shiny.png", "Gold": cid + "_Gold.png"},
                    animations=["Idle", "Walk", "Run", "Eat", "Celebrate", "Spawn"],
                    evolves=(dict(base=sp["base"], tier=sp["tier"]) if sp["base"] else None)))
        # FBX: this armature's own six actions only, pushed to NLA strips (never bake_anim_use_all_actions in the shared session)
        arm = c.arm; ad = arm.animation_data
        for n, a in c.acts.items():
            tr = ad.nla_tracks.new(); tr.name = n; st = tr.strips.new(n, 1, a); st.name = n
        for o in sc.objects: o.select_set(False)
        for o in c.objs: o.select_set(True)
        arm.select_set(True); bpy.context.view_layer.objects.active = arm; ad.action = None; sc.render.fps = 30
        bpy.ops.export_scene.fbx(filepath=out + "/" + cid + ".fbx", use_selection=True, object_types={"ARMATURE", "MESH"},
                                 axis_forward="Z", axis_up="Y", add_leaf_bones=False, bake_anim=True, bake_anim_use_all_actions=False,
                                 bake_anim_use_nla_strips=True, path_mode="COPY", embed_textures=True, mesh_smooth_type="FACE")
        export_clips(c, out + "/anims")
        return dict(tris=c.tris, parts=len(c.parts), bones=len(c.bones))
    finally:
        after = _snapshot(); _MINE.clear(); _MINE.update({k: after[k] - before[k] for k in after})
        bpy.context.window.scene = prev


ROBLOX_CLIPS = ("Idle", "Walk", "Run", "Celebrate", "Spawn")
LOOPED = {"Idle": True, "Walk": True, "Run": True, "Celebrate": False, "Spawn": False}

def export_clips(c, outdir):
    """One FBX per clip (armature + skinned parts + that clip only) for Studio's Animation Editor 'Import from FBX
    Animation' on the already-imported rig; the bone names match the model FBX. Also writes clips.json (length, loop)."""
    import bpy
    os.makedirs(outdir, exist_ok=True)
    sc = bpy.context.scene; arm = c.arm; ad = arm.animation_data
    for t in ad.nla_tracks: t.mute = True
    meta = {}
    for n in ROBLOX_CLIPS:
        a = c.acts[n]; ad.action = a
        f0, f1 = [int(round(x)) for x in a.frame_range]
        sc.frame_start, sc.frame_end = f0, f1; sc.render.fps = 30
        for o in sc.objects: o.select_set(False)
        for o in c.objs: o.select_set(True)
        arm.select_set(True); bpy.context.view_layer.objects.active = arm
        fn = "%s/%s_%s.fbx" % (outdir, c.cid, n)
        bpy.ops.export_scene.fbx(filepath=fn, use_selection=True, object_types={"ARMATURE", "MESH"},
                                 axis_forward="Z", axis_up="Y", add_leaf_bones=False, bake_anim=True, bake_anim_use_all_actions=False,
                                 bake_anim_use_nla_strips=False, bake_anim_force_startend_keying=True, path_mode="COPY", embed_textures=False,
                                 mesh_smooth_type="FACE")
        meta[n] = dict(file=os.path.basename(fn), seconds=round((f1 - f0) / 30.0, 3), looped=LOOPED[n],
                       priority=("Movement" if n in ("Walk", "Run") else ("Idle" if n == "Idle" else "Action")))
    ad.action = None
    for t in ad.nla_tracks: t.mute = False
    for pb in arm.pose.bones:
        pb.location = (0, 0, 0); pb.rotation_euler = (0, 0, 0); pb.scale = (1, 1, 1)
    with open(outdir + "/clips.json", "w") as f:
        json.dump(dict(id=c.cid, fps=30, bones=list(c.bones), clips=meta,
                       note="Import each FBX onto the imported rig with the Animation Editor (Import > From FBX Animation), set Looped and Priority as listed, publish as an Animation."), f, indent=2)
    return meta
