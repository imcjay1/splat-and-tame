"""Blendle (the pod's first animal): a chameleon who takes the colour of whatever he stands on.
Signature: two turret eyes that look two ways at once, and a tail rolled up like the end of a paint tube. Trick: melts away
until only his eyes and grin are left, creeps off, and floods back in your own paint colour.
COATS are the same animal on the same UVs in the game's eight paint colours: the client swaps TextureID."""
from vox12 import *
K = dict(coat="#63CF5A", coat2="#3FAE4B", coat3="#A6EC84", plum="#8A3F8F", plum2="#6B2D74", plum3="#B765B8", cream="#FFF1CF", cream2="#F0D9A6", metal="#E3E9F3", metal2="#A6B2C8", teeth="#FFFFFF", lip="#5A2350", cheek="#FF9BA8", tongue="#FF6F9C", tongue2="#FFA0BE", dab="#FFC93A", dab2="#FFE58C")
SHINY = dict(coat="#FF9ED2", coat2="#EE74B8", coat3="#FFD0EA", plum="#2F9FB0", plum2="#1F7D8E", plum3="#6CD3DC", cream="#FFFDF0", cream2="#FFE3B8", lip="#1C5A68", cheek="#FF6FA5", tongue="#7C5CF0", tongue2="#B4A0FF", dab="#FFE469", dab2="#FFF6BF")
# the game's paint colours (Config.Economy.paintColours), in order
_PAINT = dict(Red="#FF4F6D", Blue="#3DA5FF", Green="#5BD46B", Gold="#FFB31A", Violet="#B45CFF", Aqua="#3FE0D0", Pink="#FF8FC7", Orange="#FF7A1A")
COATS = {"Coat" + n: dict(coat=h, coat2=lerp(h, "#2A2050", .24), coat3=lerp(h, "#FFFFFF", .46)) for n, h in _PAINT.items()}
STUD = 5.0 / 31
TC = (0, 14.5, 15.5)                                      # the middle of the roll
def build(K=K):
    c = Creature("Blendle", STUD); c.bone("Root", None, (0, 0, 0)); c.bone("Body", "Root", (0, 3, 9)); c.bone("Head", "Body", (0, -1, 13)); c.bone("Tail", "Body", (0, 8, 9)); c.bone("Coil", "Tail", TC, jig=((0, -1, 8), 2.6, .22, 16))
    A = lambda x, y, z: K["coat2"] if hsh(x // 2, y // 2, z // 2, 3) < .13 else (K["coat3"] if hsh(x // 2, y // 2, z // 2, 8) < .10 else K["coat"])
    def bd(x, y, z):
        if z < 8 and abs(x + .5) < 5: return K["cream2"] if y % 3 == 0 else K["cream"]
        if (y + 30) % 5 == 0 and z > 9 and abs(x + .5) > 1: return K["coat3"]
        return A(x, y, z)
    c.ell("Body", (0, 3.5, 10), (6, 8, 5.2), bd, 2.5)
    for y in range(-2, 10):                                # a plum saw-edge down the back
        q = c.outer(2, 1, 0, y, ["Body"]); h = 2 if y % 3 == 0 else (1 if y % 3 == 1 else 0)
        for k in range(1, h + 1): c.box("Body", -1, 0, y, y, q[2] + k, q[2] + k, K["plum"] if k < 2 else K["plum3"])
    # head: a broad wedge with a tall plum casque sweeping back
    c.ell("Head", (0, -5, 16.4), (8.6, 7.2, 6.4), lambda x, y, z: K["cream"] if z < 14 and y < -3 else A(x, y, z), 2.7)
    for y in range(-8, 8):
        for z in range(18, 33):
            t = (y + 8) / 15.; top = 21.4 + 9.4 * t ** .8; bot = 17 + max(0, y - 1) * 1.9
            if bot <= z <= top:
                w = 3 - (z > top - 3) - (z > top - 1.4); edge = z > top - 1.6 or y > 5 and z < bot + 2
                c.box("Head", -w, w - 1, y, y, z, z, K["plum3"] if edge else (K["plum2"] if (y + z) % 5 == 0 else K["plum"]))
    for x in (-2, 1): c.front("Head", x, 17, K["coat2"])
    # the grin is its own piece: it stays when the rest of him goes
    c.twin("Grin", "Head"); 
    for x in range(-7, 7):
        X = abs(x + .5); z0 = 13 + (X > 2) + (X > 4) + (X > 5) + (X > 6)
        for z, col in ((z0, K["lip"]), (z0 + 1, K["teeth"] if X < 5 else (K["lip"] if X > 5 else K["teeth"]))):
            q = c.outer(1, -1, x, z, ["Head"])
            if q: c.put("Grin", q, col, True)
    for s, n in SD:
        ex, ey, ez = 6.6 * s, -7.5, 21.0; c.bone("Eye" + n, "Head", (ex, ey, ez)); E = "Eye" + n
        def ec(x, y, z):
            r = math.hypot(x + .5 - ex, z + .5 - ez); return K["coat3"] if y > -10 and int(y + 40) % 3 == 0 else (K["cream"] if y < -10 else K["coat"])
        c.ell(E, (ex, ey, ez), (4.7, 4.7, 4.7), ec, 2.2); c.bone("Lid" + n, E, (ex, ey, ez), free=True)
        x0 = 5 if s > 0 else -8
        for i in range(4):
            for k in range(4):
                x, z = (x0 + i, 19 + k); q = c.outer(1, -1, x, z, [E])
                if not q: continue
                c.paint(q, NAVY); c.put("Lid" + n, (q[0], q[1] + 2, q[2]), K["plum2"] if (k == 2 if i in (1, 2) else k == 1) else K["coat"])
        g = x0 + (2 if s > 0 else 1)
        for z in (21, 22): c.paint(c.outer(1, -1, g, z, [E]), WHITE)
        c.paint(c.outer(1, -1, x0 if s > 0 else x0 + 3, 19, [E]), SHINE)
        for z in (15, 16): c.front("Head", mx(6, s), z, K["cheek"]); c.front("Head", mx(7, s), z, K["cheek"])
        for nm, y in (("LegF", -1), ("LegB", 8)):         # mittens: two toes in front, one behind
            b = nm + n; c.bone(b, "Body", (5 * s, y, 8)); c.tube(b, [(5 * s, y, 8), (8.4 * s, y - .5, 6.5), (7 * s, y - .5, 1.5)], 2.0, 1.7, lambda x, yy, z, t: A(x, yy, z) if t < .72 else K["coat2"], 14)
            c.sbox(b, s, 5, 6, y - 4, y + 1, 0, 1, lambda x, yy, z: K["plum3"] if yy < y - 2 else K["coat2"]); c.sbox(b, s, 8, 9, y - 4, y + 1, 0, 1, lambda x, yy, z: K["plum3"] if yy < y - 2 else K["coat2"])
    # the tail is the end of a paint tube: a wide flat strip with cream label edges, rolled up, a crimped metal end in the middle
    c.tube("Tail", [(0, 9, 9), (0, 15, 5), (0, 20, 6), (0, 22.4, 10)], 3.4, 2.8, lambda x, y, z, t: (K["coat3"] if int(t * 14) % 4 == 0 else A(x, y, z)), 24, 2.4, (1.0, .8, .8))
    for i in range(420):
        t = i / 419; a = math.radians(-34 + 660 * t); r = 8.4 - 6.3 * t; y, z = TC[1] + r * math.cos(a), TC[2] + r * math.sin(a); w = 3
        for x in range(-w, w):
            for dr in (0, .9):
                q = (x, math.floor(y - dr * math.cos(a)), math.floor(z - dr * math.sin(a)))
                if q in c.owner: continue
                col = K["metal2"] if t > .93 else (K["metal"] if t > .80 else (K["cream"] if x in (-w, w - 1) else (K["plum"] if .16 < t < .24 else (K["coat3"] if int(t * 40) % 5 == 0 else K["coat"])))); c.put("Coil", q, col)
    # the tongue waits inside the head
    c.bone("Tongue", "Head", (0, -8, 14), free=True); c.box("Tongue", -1, 0, -9, 3, 13, 14, K["tongue"]); c.ell("Tongue", (0, -9, 14), (2, 1.8, 2), lambda x, y, z: K["tongue2"] if z > 14 else K["tongue"], 2.3)
    c.dab("Body", 0, 1, 2, 9, [K["dab"], K["dab2"]])
    return c.ground()

# ------------------------------------------------------------------ motion
LEGS = ("LegFL", "LegFR", "LegBL", "LegBR")
def squat(p, d): p.loc("Body", z=-d); [p.loc(n, z=d) for n in LEGS]
def eye(p, n, yaw=0., nod=0.): p.rot("Eye" + n, x=nod, z=yaw)
def lids(p, k, w="LR"): [p.loc("Lid" + n, y=-2.45 * k) for n in w]
def lick(p, t, a, L=.34, far=11.5):
    """The tongue: a flat snap out, a sag, and back faster than it went."""
    k = go(t, a, a + .07) * (1 - go(t, a + L - .12, a + L)); p.loc("Tongue", y=-far * k); p.rot("Tongue", x=5 * bump(t, a + .06, a + L)); p.rot("Head", x=-7 * k)
def curl(p, k): p.rot("Coil", x=-70 * k); p.rot("Tail", x=8 * k)       # plus winds the tube tighter
def idle(t):
    """7 s: one eye goes wandering, then the other; they notice each other, and he checks both ways before settling."""
    L = 7.0; w = 2 * math.pi / L; p = Pose(); S = lambda n, ph=0.: math.sin(n * w * t + ph); squat(p, .3 + .3 * S(3)); p.rot("Body", y=2.5 * S(1), x=0); [p.rot(n, y=-2.5 * S(1)) for n in LEGS]; p.rot("Head", x=2 * S(3, -.7), y=-2 * S(1, -.4)); curl(p, .16 * S(2) + .55 * bump(t, 3.9, 5.6))
    e = keys(t, [(0, (0, 0)), (.3, (0, 0)), (.55, (40, -10)), (1.3, (40, -10)), (1.5, (30, 24)), (2.2, (30, 24)), (2.45, (0, 0)), (3.1, (-22, 4)), (3.6, (-22, 4)), (3.8, (0, 0)), (7, (0, 0))]); eye(p, "L", *e)
    e = keys(t, [(0, (0, 0)), (.9, (0, 0)), (1.1, (-42, 14)), (1.9, (-42, 14)), (2.1, (-20, -26)), (2.8, (-20, -26)), (3.1, (22, 4)), (3.6, (22, 4)), (3.8, (0, 0)), (7, (0, 0))]); eye(p, "R", *e)
    p.rot("Head", z=24 * hold(t, 4.3, 5.1, .25, .25) - 24 * hold(t, 5.2, 6.1, .25, .3), y=8 * hold(t, 3.05, 3.7, .2, .2)); lids(p, hold(t, 3.72, 3.92, .06, .07)); lids(p, hold(t, 5.1, 5.3, .06, .07)); lids(p, hold(t, 6.4, 6.62, .06, .07), "L"); lids(p, hold(t, 6.55, 6.77, .06, .07), "R"); return p
def walk(t):
    """The leaf walk: two rocks forward and one back with every step, as if the wind had moved him."""
    L = 1.2; w = 2 * math.pi * t / L; r = math.sin(w) * .8 + .55 * math.sin(2 * w); p = Pose(); p.loc("Body", y=-1.3 * r, z=.5 * abs(math.sin(w))); p.rot("Body", x=3 * r, z=4 * math.sin(w), y=3 * math.sin(w + .6)); p.rot("Head", x=-4 * r, z=-5 * math.sin(w - .3)); curl(p, .22 * math.sin(w - .8))
    for i, n in enumerate(LEGS): a = w + (0 if i in (0, 3) else math.pi); p.rot(n, x=22 * math.sin(a) + 5 * math.sin(2 * a)); p.loc(n, z=2.0 * max(0, math.cos(a)))
    eye(p, "L", 20 * math.sin(w), 8 * math.cos(w)); eye(p, "R", 20 * math.sin(w + 2.2), 8 * math.cos(w + 2)); return p
def run(t):
    """All elbows: a low waddling scuttle, the roll held high behind, eyes swivelling to keep up."""
    L = .5; w = 2 * math.pi * t / L; s = math.sin(w); p = Pose(); p.loc("Body", z=1.6 * abs(s) - .4, x=.8 * s); p.rot("Body", z=13 * s, y=6 * math.cos(w), x=4); p.rot("Head", z=-12 * math.sin(w - .3), x=-6); p.rot("Tail", x=16, z=-14 * math.sin(w - .7)); curl(p, .25 + .12 * math.sin(2 * w))
    for i, n in enumerate(LEGS): a = w + (0 if i in (0, 3) else math.pi); p.rot(n, x=44 * math.sin(a), y=0); p.loc(n, z=2.6 * max(0, math.cos(a)))
    eye(p, "L", 12 * s, -4); eye(p, "R", 12 * s, -4); return p
def eat(t):
    k = hold(t, 0, 1.25, .16, .2); p = Pose(); squat(p, 1.0 * k); eye(p, "L", -20 * k, 8 * k); eye(p, "R", 20 * k, 8 * k); lick(p, t, .2); lick(p, t, .62); n = math.sin(2 * math.pi * t / .2) * hold(t, .92, 1.2, .06, .06); p.rot("Head", x=5 * n); lids(p, hold(t, .92, 1.2, .05, .06)); curl(p, .3 * k); return p
def celebrate(t):
    """Hop with a full turn while the roll unwinds and snaps shut; the eyes go round the other way."""
    p = Pose(); a = bump(t, .22, .98); squat(p, 1.8 * hold(t, 0, .26, .14, .08) + 1.8 * bump(t, .96, 1.25)); p.loc("Body", z=10 * a); p.rot("Body", z=-360 * go(t, .2, .98)); [p.rot(n, x=(-34 if n[3] == "F" else 34) * a, y=(-1 if n[-1] == "L" else 1) * 24 * a) for n in LEGS]; curl(p, -1.5 * bump(t, .2, .8) + .9 * bump(t, .8, 1.25)); eye(p, "L", 28 * math.sin(12 * t) * a, 20 * math.cos(12 * t) * a); eye(p, "R", 28 * math.sin(12 * t + 3) * a, 20 * math.cos(12 * t + 3) * a); lids(p, hold(t, .96, 1.28, .06, .06)); return p
def spawn(t):
    p = Pose(); u = lin(t, 0, .5); p.loc("Root", z=12 * math.sin(math.pi * u) - 8 * (1 - lin(t, 0, .18))); p.rot("Root", z=180 * ease(u) - 180); squat(p, 2.2 * bump(t, .48, .8)); curl(p, 1.4 * (1 - snap(t, .4, .45))); eye(p, "L", 34 * ring(t, .5, 3, 5)); eye(p, "R", -34 * ring(t, .5, 3, 5)); lids(p, 1 - go(t, .3, .4)); return p
# When the skin fades: seconds -> how see-through each piece is. The client plays this beside the clip (docs/pets12.md).
ORDER = ("Coil", "Tail", "LegBL", "LegBR", "Body", "LegFL", "LegFR", "Head", "Tongue")
VEIL = dict(Trick=dict(out=(.80, 1.15), back=(2.62, 3.05), stagger=.05, coat=True), Reveal=dict(out=None, back=(1.75, 2.35), stagger=.07, coat=False))
def veil(clip, t):
    """Part -> how see-through (0 solid, 1 gone). Eyes, lids and grin never fade."""
    v = VEIL.get(clip); out = {}
    for i, n in enumerate(ORDER if v else ()):
        gone = 1. if v["out"] is None else go(t, v["out"][0] + (len(ORDER) - 1 - i) * v["stagger"] * .5, v["out"][1] + (len(ORDER) - 1 - i) * v["stagger"] * .5)
        out[n] = gone * (1 - go(t, v["back"][0] + i * v["stagger"] * .5, v["back"][1] + i * v["stagger"] * .5))
    return out
def trick(t):
    """4.2 s: a wink, he flattens and fades from the head back, the eyes and grin sneak away sideways, look both ways, and he
    floods back in from the tail with a flourish."""
    p = Pose(); lids(p, hold(t, .12, .42, .06, .07), "L"); p.rot("Head", y=9 * hold(t, .08, .5, .1, .12)); d = hold(t, .5, 2.72, .28, .16); squat(p, 3.0 * d); [p.rot(n, y=(-1 if n[-1] == "L" else 1) * 15 * d) for n in LEGS]; p.rot("Tail", x=-10 * d); curl(p, .5 * d)
    x = keys(t, [(0, 0.), (1.2, 0.), (1.5, 6.), (1.62, 6.), (1.95, 13.), (2.5, 13.), (3.0, 0.)]); p.loc("Root", x=-x); step = bump(t, 1.2, 1.5) + bump(t, 1.62, 1.95); p.loc("Body", z=1.3 * step); [p.rot(n, y=9 * math.sin(16 * t + i * 1.6) * step) for i, n in enumerate(LEGS)]
    p.rot("Head", z=-26 * hold(t, 1.15, 2.0, .15, .15) + 0); s = hold(t, 1.98, 2.5, .1, .1); eye(p, "L", 38 * s, -8 * s); eye(p, "R", -38 * s, 10 * s); lids(p, hold(t, 2.44, 2.62, .05, .06))
    up = bump(t, 2.72, 3.14); p.loc("Body", z=9 * up); p.rot("Body", z=-360 * go(t, 2.68, 3.16)); [p.rot(n, y=(-1 if n[-1] == "L" else 1) * 30 * up) for n in LEGS]; curl(p, -1.5 * bump(t, 2.62, 3.05) + .8 * bump(t, 3.05, 3.45)); squat(p, 1.8 * bump(t, 3.12, 3.4))
    H = hold(t, 3.3, 4.02, .16, .18); p.rot("Body", x=-11 * H); [p.rot(n, x=11 * H) for n in LEGS]; p.rot("LegFL", x=-30 * H, y=-34 * H); p.loc("LegFL", z=2 * H); p.rot("Head", y=-8 * H, x=5 * H); lids(p, hold(t, 3.42, 3.8, .06, .08)); return p
def reveal(t):
    """4 s: two eyes open in the dark, look about each on its own and find you; the grin; colour runs in from the tail; he rears up,
    flicks out his tongue and holds the pose."""
    p = Pose(); lids(p, 1 - go(t, .22, .30), "L"); lids(p, 1 - go(t, .48, .56), "R"); d = 1 - go(t, 2.2, 2.45); squat(p, 3.0 * d); [p.rot(n, y=(-1 if n[-1] == "L" else 1) * 15 * d) for n in LEGS]
    a = keys(t, [(0, (30, 10)), (.6, (30, 10)), (.8, (-26, -14)), (1.1, (-26, -14)), (1.3, (0, 0)), (4, (0, 0))]); eye(p, "L", *a); a = keys(t, [(0, (-10, -16)), (.7, (-10, -16)), (.9, (-34, 12)), (1.2, (-34, 12)), (1.4, (0, 0)), (4, (0, 0))]); eye(p, "R", *a); lids(p, hold(t, 1.48, 1.68, .05, .06))
    p.loc("Root", x=9 * (1 - go(t, .95, 1.35))); curl(p, 1.2 * (1 - go(t, 1.7, 2.0)) - 1.6 * bump(t, 1.75, 2.45) + .9 * bump(t, 2.4, 2.8)); sh = bump(t, 1.8, 2.4); p.rot("Body", y=5 * sh * math.sin(34 * t))
    r = go(t, 2.4, 2.66) * (1 - .55 * go(t, 3.2, 3.5)); p.rot("Body", x=-30 * r); p.loc("Body", z=2.0 * r + 5 * bump(t, 2.36, 2.7)); p.rot("Head", x=24 * r); [p.rot(n, x=30 * r) for n in LEGS[2:]]; [p.loc(n, z=(-1.2) * r) for n in LEGS[2:]]
    for s, n in SD: p.rot("LegF" + n, x=-34 * r, y=-s * 34 * r + s * 9 * math.sin(15 * t) * r * (1 - go(t, 3.0, 3.3)))
    lick(p, t, 2.78, .36, 11.5); H = go(t, 3.2, 3.5); p.rot("Head", y=-8 * H); lids(p, hold(t, 3.25, 3.6, .07, .08)); return p
TOL = (1 / 140, 2.4)
CLIPS = dict(Idle=dict(fn=idle, len=7.0, loop=True, fps=15, tol=(1 / 160, 2.0)), Walk=dict(fn=walk, len=1.2, loop=True, fps=15, tol=(1 / 200, 1.6)), Run=dict(fn=run, len=.5, loop=True, fps=24, tol=(1 / 200, 1.6)), Eat=dict(fn=eat, len=1.25, loop=False, fps=20),
    Celebrate=dict(fn=celebrate, len=1.35, loop=False, fps=20), Spawn=dict(fn=spawn, len=.95, loop=False, fps=20, under=True), Trick=dict(fn=trick, len=4.2, loop=False, fps=20, tol=TOL), Reveal=dict(fn=reveal, len=4.0, loop=False, fps=20, tol=TOL))
CLIPS = slim(CLIPS)
HERO = ("Reveal", 3.9, 40, 9); ZOOM = .92
