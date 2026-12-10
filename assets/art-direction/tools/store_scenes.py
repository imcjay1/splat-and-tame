"""Store art scenes (ORIGINAL code; outputs are git-ignored). exec after store.py."""
LOAD = ("turntable.py", "addons.py", "creatures_meadow_candy.py", "creatures_crystal_storm.py", "creatures_extra.py", "creatures_rebuild.py", "world.py", "world_set.py", "world_scene.py", "store.py")

def scene_new(name, W, H, **kw):
    purge_all(); sc = new_scene(name); stage(sc, W, H, **kw); return sc

def icon(W=512, out=None, samples=64):
    sc = scene_new("ICON", W, W, samples=samples, sky=((0.35, 0.74, 1.0), (0.05, 0.32, 0.96)), exposure=-0.3)
    em, meshes, (lo, hi) = creature(sc, "PuffBun", (0, 0, 0.3), face=(0.45, -1), size=5.6)
    c = (lo + hi) / 2
    splat_flat(sc, (0, 1.8, c.z + 0.1), (0, -1, 0.05), R=4.6, seed=4, lobes=12, drops=22)
    dabs(sc, meshes, c, n=14, size=0.2, seed=7, radius=10)
    burst3d(sc, (c.x + 2.6, c.y - 1.6, c.z + 2.0), R=0.5, seed=2, spikes=10, drops=6)
    sparkles(sc, c, 3.8, n=10, col="#FFFFFF", seed=3, size=0.1)
    camera(sc, (0, -10.0, c.z + 0.5), (0, 0, c.z), lens=50)
    render(sc, out or STORE + "/icon_512.png")

def _walk(o):
    yield o
    for c in o.children: yield from _walk(c)

def _streak(sc, a, b, n=8, col=MAG, s=0.22, seed=1):
    a = Vector(a); b = Vector(b); d = (b - a); q = d.to_track_quat("X", "Z"); rnd = random.Random(seed)
    for i in range(n):
        t = (i + 0.5) / n; p = a.lerp(b, t) + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * s * 0.5
        sphere(sc, s * (0.5 + t), p, mat(col, 1.0, 0.2), scale=(2.6, 1, 1), rot=q.to_euler(), seg=10)

def hero(W=1920, H=1080, out=None, samples=64):
    sc = scene_new("HERO", W, H, samples=samples, sky=((0.38, 0.78, 1.0), (0.05, 0.33, 0.95)), exposure=-0.35)
    island(sc, "meadow", (0, -42, 0), dress=False)
    for (x, y, kk) in ((-34, 12, 0.7), (-52, 5, 0.8), (40, 14, 0.75), (60, 6, 0.7)): add_boxes(sc, tree(), (x, y, 0), 0.0, k=K * kk)
    for (x, y) in ((-3, -9), (-12, -5), (9, -6)): add_boxes(sc, flower_patch(), (x, y, 0), 0.0, k=K * 0.4)
    for (x, y) in ((13, -2), (-15, 6), (2, 14)): add_boxes(sc, mushroom(), (x, y, 0), 0.0, k=K * 0.8)
    island(sc, "candy", (175, 235, 62))
    island(sc, "crystal", (250, 420, 105))
    island(sc, "storm", (340, 560, 150))
    for (nm, x, y, z, kk) in (("Cloud1", -50, 140, 18, 1.1), ("Cloud2", -120, 230, 46, 1.2)): add_boxes(sc, cloud(nm), (x, y, z), 0.0, k=K * kk)
    pl = Vector((-3.5, -5.5, 0.0)); tg = Vector((7.5, 4.5, 0.0))
    ccr, meshes, (lo, hi) = creature(sc, "Stormmane", tg, face=(-0.55, -1), size=8.0)
    c = (lo + hi) / 2
    halo(sc, (c.x, c.y + 2.5, c.z + 0.5), 8.0, "#3FE0D0", 1.8); halo(sc, (c.x, c.y + 2.2, c.z + 0.5), 5.0, "#FFE14D", 1.2)
    av = avatar(sc, pl, face=(tg.x - pl.x, tg.y - pl.y), s=0.95, aim=(0.0, -1, 0.18)); bpy.context.view_layer.update()
    gun = next(o for o in _walk(av) if o.name.startswith("gun")); muz = gun.matrix_world @ Vector((0, 0, 3.0 * K))
    hit = Vector((c.x - 1.6, c.y - 2.2, c.z + 0.6))
    _streak(sc, muz, hit, n=9, s=0.2); burst3d(sc, hit, R=2.0, seed=11, spikes=34, drops=34)
    dabs(sc, meshes, c, n=14, size=0.3, seed=5, radius=14)
    sparkles(sc, c, 6.5, n=34, col="#FFE14D", seed=4, size=0.2); sparkles(sc, c, 7.5, n=18, col="#FFFFFF", seed=9, size=0.14)
    camera(sc, (-4.5, -20.0, 3.2), (3.6, 4.0, 5.8), lens=32, shift=(-0.06, 0.0))
    render(sc, out or STORE + "/thumb_a_hero_1920x1080.png")

def _dark(h):
    return {"#FFFFFF": "#7A62B8", "#F2F8FF": "#5E4A9C", "#DCEAF8": "#463A80"}.get(h.upper(), "#463A80")

def rares(W=1920, H=1080, out=None, samples=64):
    sc = scene_new("RARES", W, H, samples=samples, sky=((0.62, 0.20, 0.78), (0.05, 0.06, 0.34)), exposure=-0.15, key=3.2, key_col=(0.8, 0.85, 1.0), rim_col=(1.0, 0.3, 0.9), strength=0.9)
    island(sc, "storm", (-22, 34, -11))
    for (x, y, z, kk, nm) in ((60, 170, 70, 1.8, "Cloud6"), (150, 120, 30, 1.5, "Cloud1"), (-150, 110, 15, 1.4, "Cloud2"), (80, 70, -22, 1.2, "Cloud4"), (-70, 60, -24, 1.4, "Cloud6")):
        add_boxes(sc, cloud(nm), (x, y, z), 0.0, k=K * kk, recolour=_dark)
    whale, wm, (wlo, whi) = creature(sc, "TempestWhale", (22, 30, 28), face=(-0.45, -1), size=40.0, on_ground=False)
    ray, rm, (rlo, rhi) = creature(sc, "AuroraRay", (-6, 16, 17), face=(0.35, -1), size=28.0, on_ground=False)
    sparkles(sc, (22, 30, 28), 26, n=30, col="#7DF4FF", seed=2, size=0.35); sparkles(sc, (-6, 16, 17), 18, n=24, col="#FF8FE8", seed=3, size=0.3)
    for (a, b, sd, col) in (((52, 70, 80), (46, 52, -2), 1, "#FFE14D"), ((70, 60, 62), (62, 50, 20), 4, "#FFE14D")): bolt(sc, a, b, col, w=0.2, seed=sd)
    camera(sc, (2, -50, 8), (6, 22, 14), lens=30)
    render(sc, out or STORE + "/thumb_b_rares_1920x1080.png")

PEN = ["PuffBun", "Mudlet", "Emberbrush", "Glimmerhorn", "Sherbet", "Gumdrop", "Sugarflick", "Taffycat", "Frostnip", "Shardhorn", "Tundrabell", "Stormmane"]
def collection(W=1920, H=1080, out=None, samples=64):
    sc = scene_new("COLLECT", W, H, samples=samples, sky=((0.38, 0.78, 1.0), (0.05, 0.33, 0.95)), exposure=-0.35)
    add_boxes(sc, ground("plot") + body("plot"), (0, 0, 0), name="plotisl")
    fl = [dict(offset=[0, 0.2, 0], size=[26, 0.4, 26], colour="#F4DDA0", material="SmoothPlastic"), dict(offset=[0, 0.1, 0], size=[27, 0.2, 27], colour="#E2C27A", material="SmoothPlastic")]
    fn = [b for b in fence(26) if b["offset"][2] < 11.0]
    add_boxes(sc, fl + fn, (0, 0, 0), name="pen")
    add_boxes(sc, place(rebirth_shrine(), 26, 0, -6, 90) + place(gift_chest(), -26, 0, -6, 270), (0, 0, 0), name="props")
    for (nm, x, y, z, kk) in (("Cloud1", -90, 80, 20, 1.2), ("Cloud3", 100, 90, 14, 1.3), ("Cloud5", 10, 140, 45, 1.5), ("Cloud2", -150, 30, -4, 1.2)): add_boxes(sc, cloud(nm), (x, y, z), 0.0, k=K * kk)
    rnd = random.Random(6); i = 0; cr = []
    for r in range(3):
        for cidx in range(4):
            cid = PEN[i]; i += 1
            x = -7.5 + cidx * 5.0 + rnd.uniform(-0.8, 0.8); y = -5.0 + r * 4.6 + rnd.uniform(-0.6, 0.6)
            em, ms, (lo, hi) = creature(sc, cid, (x, y, 0.35 * K), face=(rnd.uniform(-0.5, 0.5), -1), size=rnd.uniform(3.8, 4.6) if cid not in ("Stormmane", "Tundrabell") else 5.6)
            cr.append((em, ms, lo, hi, cid))
    for (em, ms, lo, hi, cid) in cr:
        if cid in ("Tundrabell", "Stormmane"): halo(sc, ((lo.x + hi.x) / 2, (lo.y + hi.y) / 2 + 1.0, (lo.z + hi.z) / 2), 5.0, "#FFE14D" if cid == "Stormmane" else "#9AD8FF", 2.4)
    for k in range(26):
        coin(sc, (rnd.uniform(-9, 9), rnd.uniform(-6, 6), rnd.uniform(4.5, 12)), r=rnd.uniform(0.5, 0.85), rot=(rnd.uniform(0, 3), rnd.uniform(0, 3), rnd.uniform(0, 3)))
    sparkles(sc, (0, 0, 7), 11, n=40, col="#FFE14D", seed=8, size=0.22)
    camera(sc, (0, -35, 21), (0, -1, 2.5), lens=40, shift=(-0.08, 0.08))
    render(sc, out or STORE + "/thumb_c_collection_1920x1080.png")
