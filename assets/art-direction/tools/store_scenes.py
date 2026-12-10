"""Store art scenes (ORIGINAL code; outputs are git-ignored). exec after store.py."""
LOAD = ("turntable.py", "addons.py", "creatures_meadow_candy.py", "creatures_crystal_storm.py", "creatures_extra.py", "creatures_rebuild.py", "world.py", "world_set.py", "world_scene.py", "store.py")

def scene_new(name, W, H, **kw):
    purge_all(); sc = new_scene(name); stage(sc, W, H, **kw); return sc

def _outline(full_path, mask_path, out_path, px=8, col=(0.106, 0.106, 0.184)):
    """Anti-aliased dark outline around the silhouette in the mask render's alpha, composited onto the full render outside the silhouette.
    px is the width on the 512 master; 8 px there is 2 px at 128 and about 1 px at 50, which is what keeps the bunny reading at small sizes."""
    import numpy as np
    A = bpy.data.images.load(full_path); M = bpy.data.images.load(mask_path); w, h = A.size
    a = np.array(A.pixels[:], dtype=np.float32).reshape(h, w, 4); m = np.array(M.pixels[:], dtype=np.float32).reshape(h, w, 4)[..., 3]
    d = m.copy(); r = int(math.ceil(px)) + 1
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            dist = math.hypot(dx, dy)
            if dist > px + 0.5 or (dx == 0 and dy == 0): continue
            wgt = min(1.0, px + 0.5 - dist)                                      # soft last pixel for an anti-aliased edge
            sh = np.zeros_like(m); ys, yd = (slice(dy, None), slice(None, -dy)) if dy > 0 else (slice(None, dy or None), slice(-dy, None))
            xs, xd = (slice(dx, None), slice(None, -dx)) if dx > 0 else (slice(None, dx or None), slice(-dx, None))
            sh[ys, xs] = m[yd, xd] * wgt; np.maximum(d, sh, out=d)
    oa = np.clip(d - m, 0.0, 1.0)[..., None]
    a[..., :3] = a[..., :3] * (1 - oa) + np.array(col, dtype=np.float32) * oa
    img = bpy.data.images.new("outlined", w, h, alpha=True); img.pixels = a.ravel().tolist(); img.filepath_raw = out_path; img.file_format = "PNG"; img.save()
    bpy.data.images.remove(A); bpy.data.images.remove(M); bpy.data.images.remove(img)

def icon(W=512, out=None, samples=64):
    out = out or STORE + "/icon_512.png"
    sc = scene_new("ICON", W, W, samples=samples, sky=((0.35, 0.74, 1.0), (0.05, 0.32, 0.96)), exposure=-0.3)
    em, meshes, (lo, hi) = creature(sc, "PuffBun", (0, 0, 0.3), face=(0.45, -1), size=5.6)
    c = (lo + hi) / 2
    keep_before = set(sc.objects)
    splat_flat(sc, (0, 1.8, c.z + 0.1), (0, -1, 0.05), R=4.6, seed=4, lobes=12, drops=22)
    splash_objs = set(sc.objects) - keep_before; b2 = set(sc.objects)
    dabs(sc, meshes, c, n=14, size=0.2, seed=7, radius=10)
    dab_objs = set(sc.objects) - b2
    burst3d(sc, (c.x + 2.6, c.y - 1.6, c.z + 2.0), R=0.5, seed=2, spikes=10, drops=6)
    sparkles(sc, c, 3.8, n=10, col="#FFFFFF", seed=3, size=0.1)
    camera(sc, (0, -10.0, c.z + 0.5), (0, 0, c.z), lens=50, shift=(-0.07, 0.05))   # bunny nudged right and down: top-left stays clear
    raw = STORE + "/_icon_raw.png"; msk = STORE + "/_icon_mask.png"
    render(sc, raw)
    only = {o for o in sc.objects if o.type == "MESH" and (o in dab_objs or o in set(_walk(em)) or o.name in set(em.get("meshes", [])))}
    only |= {o for o in sc.objects if o.type == "ARMATURE" or o.type == "MESH" and o.parent is not None and o.parent.type == "ARMATURE"}
    for o in sc.objects:
        if o.type == "MESH" and o not in only: o.hide_render = True
    sc.render.film_transparent = True; render(sc, msk)
    _outline(raw, msk, out, px=8)

def _walk(o):
    yield o
    for c in o.children: yield from _walk(c)

def _streak(sc, a, b, n=8, col=MAG, s=0.22, seed=1):
    a = Vector(a); b = Vector(b); d = (b - a); q = d.to_track_quat("X", "Z"); rnd = random.Random(seed)
    for i in range(n):
        t = (i + 0.5) / n; p = a.lerp(b, t) + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * s * 0.5
        sphere(sc, s * (0.5 + t), p, mat(col, 1.0, 0.2), scale=(2.6, 1, 1), rot=q.to_euler(), seg=10)

def _from(camp, yaw, bearing, elev, dist):
    b, e = yaw + math.radians(bearing), math.radians(elev)
    return camp + Vector((math.sin(b) * math.cos(e), math.cos(b) * math.cos(e), math.sin(e))) * dist

def hero(W=1920, H=1080, out=None, samples=64, cam_back=6.0, cam_side=6.8, cam_h=4.4, head_yaw=-72.0, lens=30):
    """Thumbnail A: our avatar on Meadow, over-the-shoulder 3/4 from its right (blaster side), firing a paint shot at a glowing Glimmerhorn
    (Meadow has no Legendary, so the Epic stag gets a Legendary-strength aura). Sky islands sit right of centre; top-left stays sky for the title."""
    sc = scene_new("HERO", W, H, samples=samples, sky=((0.36, 0.78, 1.0), (0.04, 0.32, 0.97)), exposure=-0.35)
    island(sc, "meadow", (0, -42, 0), dress=False)
    pl = Vector((0.0, 0.0, 0.0)); tg = Vector((3.5, 11.5, 0.0))
    f = (tg - pl).normalized(); left = Vector((-f.y, f.x, 0.0))
    camp = pl - f * cam_back - left * cam_side + Vector((0, 0, cam_h))
    look = pl.lerp(tg, 0.55) + Vector((0, 0, 4.2)); yaw = math.atan2(look.x - camp.x, look.y - camp.y)
    # meadow dressing kept off the shot line and out of the top-left
    for (x, y, kk) in ((30, 26, 0.75), (46, 14, 0.7), (40, 44, 0.75)): add_boxes(sc, tree(), (x, y, 0), 0.0, k=K * kk)
    for (x, y) in ((8, 4), (-3, 9), (12, 10), (1, 18), (10, 20), (-6, 3)): add_boxes(sc, flower_patch(), (x, y, 0), 0.0, k=K * 0.4)
    for (x, y) in ((16, 20),): add_boxes(sc, mushroom(), (x, y, 0), 0.0, k=K * 0.8)
    # sky islands, right of centre and well back
    for (nm, b, e, d) in (("candy", 25, 3, 340), ("crystal", 18, 10, 520), ("storm", 4, 13, 700)):
        p = _from(camp, yaw, b, e, d); island(sc, nm, (p.x, p.y, p.z))
    for (b, e, d, kk, nm) in ((-26, -1, 260, 1.0, "Cloud1"), (10, 2, 300, 1.2, "Cloud2"), (30, 8, 240, 1.0, "Cloud4")):
        p = _from(camp, yaw, b, e, d); add_boxes(sc, cloud(nm), (p.x, p.y, p.z), 0.0, k=K * kk)
    # the creature, with a Legendary-strength glow: gold halo, aura shell, ground ring, warm point light, sparkles
    fc = (camp - tg).lerp(pl - tg, 0.35); ccr, meshes, (lo, hi) = creature(sc, "Glimmerhorn", tg, face=(fc.x, fc.y), size=8.4)
    c = (lo + hi) / 2; tocam = (camp - c); tocam.z = 0; tocam.normalize()
    hb = c - tocam * 2.6
    halo(sc, hb, 6.2, "#FFB31A", 2.2, toward=tocam); halo(sc, hb + tocam * 0.1, 3.8, "#FFF0A0", 1.6, toward=tocam)
    ring(sc, (c.x, c.y, lo.z + 0.12), 3.8, "#FFE14D", tube=0.14, emit=7.0); ring(sc, (c.x, c.y, lo.z + 0.12), 4.8, "#FFFFFF", tube=0.07, emit=4.0)
    lt = bpy.data.lights.new("Glow", "POINT"); lt.color = (1.0, 0.8, 0.35); lt.energy = 2500; lo_ = bpy.data.objects.new("Glow", lt); sc.collection.objects.link(lo_); lo_.location = c - tocam * 1.0 + Vector((0, 0, 1.5))
    sparkles(sc, c, 5.4, n=18, col="#FFB31A", seed=4, size=0.17)
    # the avatar: faces the creature, head turned toward the camera so part of the face shows
    av = avatar(sc, pl, face=(f.x, f.y), s=1.0, head_yaw=head_yaw); bpy.context.view_layer.update()
    muz = next(o for o in _walk(av) if o.name.startswith("muzzle")).matrix_world.translation.copy()
    hit = Vector((c.x, c.y, lo.z + (hi.z - lo.z) * 0.36)) - tocam * 1.6 - f * 1.4    # flank, below the face
    burst3d(sc, muz + f * 0.35, R=0.45, seed=3, spikes=12, drops=8)                                      # muzzle flash
    _shot(sc, muz + f * 0.6, hit)
    burst3d(sc, hit, R=1.3, seed=11, spikes=26, drops=24)
    dabs(sc, meshes, c - Vector((0, 0, 1.2)), n=9, size=0.26, seed=5, radius=14)
    camera(sc, camp, look, lens=lens)
    render(sc, out or STORE + "/thumb_a_hero_1920x1080.png")
    return sc

def _shot(sc, a, b, col=MAG):
    """A paint shot in flight: a fat glossy glob near the target with a tapering trail of droplets back to the muzzle."""
    a = Vector(a); b = Vector(b); d = b - a; q = d.to_track_quat("X", "Z"); rnd = random.Random(7)
    head = a.lerp(b, 0.72); sphere(sc, 0.5, head, mat(col, 1.4, 0.15), scale=(1.9, 1, 1), rot=q.to_euler(), seg=20)
    sphere(sc, 0.28, head + d.normalized() * 0.15 + Vector((0, 0, 0.18)), mat("#FFFFFF", 2.0, 0.2), seg=10)
    for i in range(10):
        t = 0.66 * (i + 0.5) / 10; p = a.lerp(b, t) + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * 0.08
        sphere(sc, 0.08 + 0.3 * t, p, mat(col if i % 3 else CYAN, 1.2, 0.2), scale=(2.4, 1, 1), rot=q.to_euler(), seg=10)

def _dark(h):
    return {"#FFFFFF": "#7A62B8", "#F2F8FF": "#5E4A9C", "#DCEAF8": "#463A80"}.get(h.upper(), "#463A80")

def rod_tips(loc, name="storm"):
    """World positions of the lightning-rod caps (the white Neon caps) in an island's dressing."""
    out = []
    for b in DRESS[name]():
        if b["colour"].upper() == "#FFFFFF" and b["material"] == "Neon":
            x, y, z = b["offset"]; out.append(Vector(loc) + Vector((x * K, -z * K, (y + b["size"][1] / 2) * K)))
    return out

def rares(W=1920, H=1080, out=None, samples=64, cam=(4, -62, 17), look=(4, 24, 8), lens=28):
    """Thumbnail B: Tempest Whale and Aurora Ray over the Storm island. Camera framed low enough that the island top and its lightning rods
    read, and the bolts are thick with a cyan and yellow glow, striking the rods. Top-left stays clear."""
    sc = scene_new("RARES", W, H, samples=samples, sky=((0.62, 0.20, 0.78), (0.05, 0.06, 0.34)), exposure=-0.15, key=3.2, key_col=(0.8, 0.85, 1.0), rim_col=(1.0, 0.3, 0.9), strength=0.9)
    iloc = (-22, 34, -11); island(sc, "storm", iloc)
    for (x, y, z, kk, nm) in ((60, 170, 70, 1.8, "Cloud6"), (150, 120, 30, 1.5, "Cloud1"), (-150, 110, 15, 1.4, "Cloud2"), (80, 70, -22, 1.2, "Cloud4"), (-70, 60, -24, 1.4, "Cloud6")):
        add_boxes(sc, cloud(nm), (x, y, z), 0.0, k=K * kk, recolour=_dark)
    whale, wm, (wlo, whi) = creature(sc, "TempestWhale", (42, 58, 31), face=(-0.5, -1), size=40.0, on_ground=False)
    ray, rm, (rlo, rhi) = creature(sc, "AuroraRay", (20, 0, 8), face=(-0.2, -1), size=22.0, on_ground=False)
    sparkles(sc, (42, 58, 31), 26, n=30, col="#7DF4FF", seed=2, size=0.35); sparkles(sc, (20, 0, 8), 15, n=24, col="#FF8FE8", seed=3, size=0.3)
    tips = rod_tips(iloc); sc["rod_tips"] = [list(t) for t in tips]
    # thick bolts striking the two front rods: yellow-white core with yellow and cyan glow, a fork each, and a flash disc on each cap
    tc = (Vector(cam) - Vector(look)).normalized()
    for (src, tip, sd, fk) in (((16, 22, 70), tips[2], 3, 1), ((12, 30, 76), tips[0], 8, -1)):
        tip = Vector(tip) + Vector((0, 0, 0.3)); bolt(sc, src, tip, w=0.36, seed=sd, segs=14)
        mid = Vector(src).lerp(tip, 0.4); bolt(sc, mid, mid + Vector((7 * fk, -2, -10)), w=0.2, seed=sd + 1, segs=5)
        halo(sc, tip + tc * 1.5, 4.0, "#FFE14D", 3.5, toward=tc); halo(sc, tip + tc * 1.6, 2.2, "#B8FFFF", 3.0, toward=tc)
    camera(sc, cam, look, lens=lens)
    render(sc, out or STORE + "/thumb_b_rares_1920x1080.png")
    return sc

PEN = ["PuffBun", "Mudlet", "Emberbrush", "Glimmerhorn", "Sherbet", "Gumdrop", "Sugarflick", "Taffycat", "Frostnip", "Shardhorn", "Tundrabell", "Stormmane"]
RARITY_GLOW = {"Rare": "#3DA5FF", "Epic": "#B45CFF", "Legendary": "#FFB31A"}         # Rarities.luau colours
PEN_RARITY = {"Emberbrush": "Rare", "Sugarflick": "Rare", "Shardhorn": "Rare", "Glimmerhorn": "Epic", "Taffycat": "Epic", "Tundrabell": "Legendary", "Stormmane": "Legendary"}
def _vivid(h):
    return {"#6CCB4A": "#34C224", "#9BE35A": "#5CD62E", "#3FB83A": "#22A82A"}.get(h.upper(), h)

CAM_C = Vector((0, -35, 21))
def collection(W=1920, H=1080, out=None, samples=64):
    """Thumbnail C: a full pen of tamed creatures earning coins. Saturated pass: warm straw floor, vivid grass, a rarity-coloured glow behind
    every Rare-or-better creature and paint dabs on all of them. Camera shifted so the top-left stays sky."""
    sc = scene_new("COLLECT", W, H, samples=samples, sky=((0.34, 0.74, 1.0), (0.06, 0.40, 1.0)), exposure=-0.5, strength=1.0, fill=0.5, key=4.6)
    add_boxes(sc, ground("plot") + body("plot"), (0, 0, 0), name="plotisl", recolour=_vivid)
    fl = [dict(offset=[0, 0.2, 0], size=[26, 0.4, 26], colour="#F0B43C", material="SmoothPlastic"), dict(offset=[0, 0.1, 0], size=[27, 0.2, 27], colour="#C98A22", material="SmoothPlastic")]
    rnd0 = random.Random(12)
    for i in range(70):                                                                  # loose straw tufts so the floor reads as straw, not sand
        x, z = rnd0.uniform(-12.5, 12.5), rnd0.uniform(-12.5, 12.5); L = rnd0.uniform(0.8, 1.8)
        fl.append(dict(offset=[x, 0.45, z], size=[L, 0.12, 0.22] if i % 2 else [0.22, 0.12, L], colour=rnd0.choice(("#FFD25A", "#E09A28", "#F7C948")), material="SmoothPlastic"))
    fn = [b for b in fence(26) if b["offset"][2] < 11.0]
    add_boxes(sc, fl + fn, (0, 0, 0), name="pen")
    add_boxes(sc, place(rebirth_shrine(), 26, 0, -6, 90) + place(gift_chest(), -26, 0, -6, 270), (0, 0, 0), name="props")
    for (nm, x, y, z, kk) in (("Cloud3", 100, 90, 14, 1.3), ("Cloud5", 40, 140, 40, 1.5), ("Cloud2", 150, 30, -4, 1.2)): add_boxes(sc, cloud(nm), (x, y, z), 0.0, k=K * kk)
    rnd = random.Random(6); i = 0; cr = []
    for r in range(3):
        for cidx in range(4):
            cid = PEN[i]; i += 1
            x = -7.5 + cidx * 5.0 + rnd.uniform(-0.8, 0.8); y = -5.0 + r * 4.6 + rnd.uniform(-0.6, 0.6)
            em, ms, (lo, hi) = creature(sc, cid, (x, y, 0.35 * K), face=(rnd.uniform(-0.5, 0.5), -1), size=rnd.uniform(3.8, 4.6) if cid not in ("Stormmane", "Tundrabell") else 5.6)
            cr.append((em, ms, lo, hi, cid))
    for n, (em, ms, lo, hi, cid) in enumerate(cr):
        c = (lo + hi) / 2; rar = PEN_RARITY.get(cid)
        if rar:
            R = max(hi - lo) * (0.55 if rar != "Legendary" else 0.7); tc = (CAM_C - c).normalized()
            halo(sc, c - tc * 1.2, R, RARITY_GLOW[rar], 1.9 if rar == "Legendary" else 1.3, toward=tc)
            ring(sc, (c.x, c.y, lo.z + 0.08), max(hi.x - lo.x, hi.y - lo.y) * 0.6, RARITY_GLOW[rar], tube=0.07, emit=3.0)
        dabs(sc, ms, c, n=4 if rar is None else 6, size=0.15, seed=20 + n, radius=8)
    for k in range(16):                                                                 # coins kept high and right: no faces hidden, top-left clear
        coin(sc, (rnd.uniform(-1, 11), rnd.uniform(-4, 8), rnd.uniform(6.5, 11.5)), r=rnd.uniform(0.5, 0.8), rot=(rnd.uniform(0, 3), rnd.uniform(0, 3), rnd.uniform(0, 3)))
    sparkles(sc, (4, 0, 7), 8, n=22, col="#FFB31A", seed=8, size=0.2)
    camera(sc, CAM_C, (0, -1, 2.5), lens=40, shift=(0.06, 0.08))
    render(sc, out or STORE + "/thumb_c_collection_1920x1080.png")
    return sc
