"""Voxel renders for the full-colour UI images (ORIGINAL box models, no pack content). exec in Blender after store.py
(uses mat, cube, cyl, scene_new, stage helpers). Writes raw RGBA renders to store_local/_ui_raw/; ui_art.py colour() adds the ink outline.
Models are built in Blender units, z up, front facing -Y (towards the camera)."""
import bpy, math
from mathutils import Vector

RAW = STORE + "/_ui_raw"
WOOD, WOOD2, GOLD, GOLD2, GOLD3 = "#6B4B3A", "#54392B", "#FFC93C", "#FFE79A", "#C28A10"

def B(sc, size, loc, col, emit=0.0, parent=None, rot=(0, 0, 0)):
    return cube(sc, size, loc, mat(col, emit, 0.45), rot, parent)

def empty(sc, name, loc=(0, 0, 0), rot=(0, 0, 0)):
    e = bpy.data.objects.new(name, None); sc.collection.objects.link(e); e.location = loc; e.rotation_euler = rot; return e

def coin3d(sc, loc, r=1.0, t=0.28, rot=(math.pi / 2, 0, 0), parent=None):
    """Chunky 12-sided coin: rim, face, raised splat-ish centre."""
    e = empty(sc, "coin", loc, rot);
    if parent: e.parent = parent
    cyl(sc, r, t, (0, 0, 0), mat(GOLD3, 0, 0.4), (0, 0, 0), 12, e); cyl(sc, r * 0.86, t + 0.04, (0, 0, 0), mat(GOLD, 0.15, 0.35), (0, 0, 0), 12, e)
    cyl(sc, r * 0.42, t + 0.1, (0, 0, 0), mat(GOLD2, 0.2, 0.35), (0, 0, 0), 8, e)
    return e

def chest(sc, open_=False):
    """Daily Gift chest (matches the in-world GiftChest shape): wood body, barrel lid, gold bands, lock; lid hinged at the back."""
    B(sc, (5.0, 4.0, 0.5), (0, 0, 0.25), GOLD3); B(sc, (5.0, 4.0, 2.5), (0, 0, 1.75), WOOD)
    for x in (-1.75, 1.75):
        B(sc, (0.5, 4.5, 3.0), (x, 0, 1.5), GOLD)
    B(sc, (5.1, 4.1, 0.5), (0, 0, 3.0), GOLD)                                    # rim
    B(sc, (1.0, 0.5, 2.0), (0, -2.25, 2.5), GOLD); B(sc, (0.4, 0.2, 0.5), (0, -2.55, 2.4), "#2A1A10")
    hinge = empty(sc, "lid", (0, 2.0, 3.25), (math.radians(-100) if open_ else 0, 0, 0))
    for (y0, y1, zh, col) in ((0.0, 1.0, 2.0, WOOD), (1.0, 1.5, 1.5, WOOD), (1.5, 2.0, 1.0, WOOD)):
        B(sc, (5.0, zh * 2, y1 - y0), (0, -2.0, y0 + (y1 - y0) / 2), col, parent=hinge)
    for x in (-1.75, 1.75):
        for (y0, y1, zh) in ((0.0, 1.0, 2.5), (1.0, 1.5, 2.0), (1.5, 2.0, 1.5), (2.0, 2.5, 1.0)):
            B(sc, (0.5, zh * 2, y1 - y0), (x, -2.0, y0 + (y1 - y0) / 2), GOLD, parent=hinge)
    B(sc, (5.0, 0.3, 0.2), (0, -2.0, 0.1), WOOD2, parent=hinge)
    if open_:
        B(sc, (4.6, 3.6, 0.2), (0, 0, 2.6), "#3A2A20")                           # dark inside
        for (x, y, z, rx) in ((-1.3, -0.6, 2.95, 0.2), (0.0, -0.9, 3.1, -0.3), (1.2, -0.4, 2.95, 0.4), (-0.5, 0.6, 3.05, 0.1), (0.8, 0.7, 3.0, -0.2), (0.2, 0.0, 3.35, 0.5)):
            coin3d(sc, (x, y, z), 0.75, 0.22, (math.pi / 2 - 0.9 + rx, rx, 0))
        cyl(sc, 2.2, 0.05, (0, 0, 3.2), mat("#FFF2B0", 4.0, 0.3), (0, 0, 0), 24)  # light glow disc over the coins

def fence(sc):
    for x in (-2.4, 0, 2.4):
        B(sc, (0.8, 0.8, 4.0), (x, 0, 2.0), "#D9A066"); B(sc, (0.6, 0.6, 0.6), (x, 0, 4.25), "#F2CF98", rot=(0, math.radians(45), 0))
    for z in (1.4, 3.0): B(sc, (6.0, 0.5, 0.6), (0, -0.5, z), "#B07A44")
    B(sc, (2.4, 0.7, 0.8), (2.2, -1.2, 5.2), "#5BD46B"); B(sc, (0.8, 0.7, 2.4), (2.2, -1.2, 5.2), "#5BD46B")  # plus shape

def blaster(sc, loc=(0, 0, 0)):
    e = empty(sc, "bl", loc)
    B(sc, (4.0, 1.0, 1.3), (0, 0, 0), "#2B2F6B", parent=e); B(sc, (1.6, 1.05, 0.5), (-0.4, 0, 0.4), "#FF2BD6", parent=e)
    cyl(sc, 0.35, 1.6, (2.6, 0, 0.1), mat("#9A9AB8", 0, 0.3), (0, math.pi / 2, 0), 12, e); cyl(sc, 0.5, 0.35, (3.4, 0, 0.1), mat("#18E0FF", 1.5, 0.3), (0, math.pi / 2, 0), 12, e)
    B(sc, (0.8, 0.9, 1.6), (-1.0, 0, -1.2), "#1A1A2A", parent=e, rot=(0, math.radians(-15), 0))
    cyl(sc, 0.7, 0.9, (0.4, 0, 1.0), mat("#FF2BD6", 0.5, 0.2), (0, 0, 0), 12, e)
    return e

def gear(sc, loc, r=1.3, col="#FFC93C"):
    e = empty(sc, "gear", loc, (math.pi / 2, 0, 0))
    cyl(sc, r, 0.5, (0, 0, 0), mat(col, 0.1, 0.4), (0, 0, 0), 16, e); cyl(sc, r * 0.38, 0.6, (0, 0, 0), mat("#2B2F6B", 0, 0.4), (0, 0, 0), 12, e)
    for k in range(8):
        a = k * math.pi / 4; B(sc, (0.5, 0.5, 0.5), (math.cos(a) * r * 1.1, math.sin(a) * r * 1.1, 0), col, parent=e, rot=(0, 0, a))
    return e

def clover(sc, loc, s=1.0, col="#2FC23A", col2="#1E8A2A"):
    e = empty(sc, "clover", loc, (math.pi / 2, 0, 0))
    for (dx, dy) in ((0, 1), (1, 0), (0, -1), (-1, 0)):
        for side in (-1, 1):                                                       # each leaf = two round lobes side by side (a heart)
            px, py = (dx * 0.85 - dy * 0.32 * side) * s, (dy * 0.85 + dx * 0.32 * side) * s
            cyl(sc, 0.5 * s, 0.4, (px, py, 0), mat(col, 0.1, 0.4), (0, 0, 0), 12, e)
    cyl(sc, 0.35 * s, 0.5, (0, 0, 0), mat(col2, 0, 0.4), (0, 0, 0), 10, e)
    B(sc, (0.3 * s, 1.6 * s, 0.4), (0.5 * s, -1.6 * s, 0), col2, parent=e, rot=(0, 0, math.radians(25)))
    return e

def crown(sc, loc, s=1.0):
    e = empty(sc, "crown", loc)
    B(sc, (3.2 * s, 1.6 * s, 1.0 * s), (0, 0, 0), "#FFC93C", parent=e)
    for x, h in ((-1.3, 1.2), (0, 1.6), (1.3, 1.2)):
        B(sc, (0.7 * s, 1.0 * s, h * s), (x * s, 0, (0.5 + h / 2) * s), "#FFC93C", parent=e)
        B(sc, (0.5 * s, 0.5 * s, 0.5 * s), (x * s, 0, (0.5 + h + 0.2) * s), "#FF4FA3", 0.3, parent=e, rot=(0, math.radians(45), 0))
    B(sc, (3.3 * s, 1.7 * s, 0.3 * s), (0, 0, -0.35 * s), "#E89A00", parent=e)
    for x, c in ((-0.9, "#18E0FF"), (0, "#FF2BD6"), (0.9, "#5BD46B")): B(sc, (0.4 * s, 0.2, 0.4 * s), (x * s, -0.85 * s, 0), c, 0.4, parent=e)
    return e

def lure(sc, loc):
    """Fishing lure: a chunky fish body with a stripe, eye, tail fin, a ring on top and a hook below."""
    e = empty(sc, "lure", loc, (0, math.radians(-12), 0))
    B(sc, (2.6, 1.1, 1.3), (0, 0, 0), "#FF4FA3", parent=e); B(sc, (2.0, 1.15, 0.45), (0.1, 0, -0.45), "#FFFFFF", parent=e)
    B(sc, (0.9, 1.0, 1.0), (1.6, 0, 0), "#FF4FA3", parent=e); B(sc, (0.35, 1.2, 0.35), (1.55, -0.05, 0.2), "#1A1A2A", parent=e)
    for zt in (0.55, -0.55): B(sc, (0.9, 0.4, 0.7), (-1.6, 0, zt), "#FFC93C", parent=e, rot=(0, math.radians(35 if zt > 0 else -35), 0))
    B(sc, (2.0, 1.15, 0.2), (0, 0, 0.2), "#FFC93C", parent=e)
    B(sc, (0.6, 0.25, 0.6), (0.3, 0, 0.95), "#9A9AB8", parent=e); B(sc, (0.25, 0.25, 0.7), (0.0, 0, -1.0), "#C0C0D0", parent=e)
    B(sc, (0.6, 0.25, 0.25), (0.25, 0, -1.3), "#C0C0D0", parent=e); B(sc, (0.25, 0.25, 0.45), (0.45, 0, -1.1), "#C0C0D0", parent=e)
    return e

def clock_ring(sc, loc, R=2.6):
    e = empty(sc, "ring", loc, (math.pi / 2, 0, 0))
    for k in range(12):
        a = k * math.pi / 6; B(sc, (0.55, 0.9, 0.5), (math.cos(a) * R, math.sin(a) * R, 0), "#4FB8FF" if k % 3 else "#FFFFFF", 0.3, parent=e, rot=(0, 0, a))
    for k in range(24):
        a = k * math.pi / 12 + math.pi / 24; B(sc, (0.35, 0.75, 0.35), (math.cos(a) * R, math.sin(a) * R, 0), "#2B6FD0", parent=e, rot=(0, 0, a))
    return e

def coin_stack(sc, loc, n=4, r=1.0):
    for i in range(n): coin3d(sc, (loc[0], loc[1], loc[2] + i * 0.34), r, 0.3, (0, 0, i * 0.4))

MODELS = dict(
    chest_daily=(lambda sc: chest(sc, False), 9.0),
    chest_daily_open=(lambda sc: chest(sc, True), 10.5),
    shop_DoubleCoins=(lambda sc: (coin_stack(sc, (-0.9, 0.4, 0), 5, 1.2), coin_stack(sc, (1.0, -0.6, 0), 3, 1.2), coin3d(sc, (1.1, -1.2, 2.2), 1.1)), 5.6),
    shop_AutoTag=(lambda sc: (blaster(sc, (0, 0, 0.3)), gear(sc, (2.6, -0.8, 1.6), 1.0)), 8.6),
    shop_BiggerPen=(lambda sc: fence(sc), 8.6),
    shop_VIP=(lambda sc: (coin3d(sc, (0, 0.3, 1.6), 2.0, 0.5), crown(sc, (0, -0.6, 3.6), 0.85)), 7.0),
    shop_LuckyLure=(lambda sc: (lure(sc, (-0.6, 0, 0.2)), clover(sc, (1.6, -0.8, -1.0), 0.9)), 7.4),
    shop_LuckBoost30=(lambda sc: (clock_ring(sc, (0, 0.4, 0)), clover(sc, (0, -0.4, 0), 1.25)), 7.2),
)

def render_ui(name, size=512, samples=32):
    build, ortho = MODELS[name]
    sc = scene_new("UI_" + name, size, size, samples=samples, sky=((0.6, 0.6, 0.65), (0.6, 0.6, 0.65)), exposure=-0.35, key=3.2, strength=0.5, fill=0.55)
    sc.render.film_transparent = True
    build(sc); bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in sc.objects if o.type == "MESH" for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))); hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    c = (lo + hi) / 2
    cam = camera(sc, c + Vector((0.55, -1.0, 0.62)).normalized() * 40, c, lens=50)
    cam.data.type = "ORTHO"; cam.data.ortho_scale = ortho
    render(sc, "%s/%s.png" % (RAW, name))
