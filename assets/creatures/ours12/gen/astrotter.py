"""Astrotter (the pod's top animal): an otter astronaut who floats on his back, juggling a tiny planet.
Signature: the planet and two moons circle him; drops of paint float in his helmet. Trick: throws the planet, spins under
it, catches it on his nose."""
from vox12 import *
K = dict(suit="#F4F6FB", suit2="#D5DCEA", suit3="#B4BFD4", trim="#FF8A3C", trim2="#E0662A", fur="#B0744A", fur2="#935B38", cream="#FFE2BC", cream2="#F3C893", nose="#3A2433", mouth="#6A3A44", cheek="#FF9A86", glass="#BFEAFF",
         tank1="#FF5FA2", tank2="#35C6F0", sea="#36C7C0", land="#FFD25A", land2="#FF9D5C", ringa="#FFE9B0", ringb="#FF7FB0", moon="#E7DFFF", moon2="#BBAAF0", moonb="#FFC2D9", moonb2="#F08DB4", p1="#FF5FA2", p2="#FFD25A", p3="#35C6F0", navy="#33406E", shine="#FFFFFF", spec="#EAFBFF")
SHINY = dict(suit="#2E3566", suit2="#262C57", suit3="#1C2147", trim="#5CF0D8", trim2="#2FC7B4", fur="#B9A3E8", fur2="#9A82D2", cream="#F6EEFF", cream2="#DDCBFA", nose="#2B2450", mouth="#5A4A8A", cheek="#FF9FD6", tank1="#FFD25A", tank2="#FF6FB0", sea="#7A5CF0", land="#FF8FC4", land2="#FFC2E0", ringa="#BFFFF2", ringb="#5CF0D8", moon="#FFF1B8", moon2="#F0CC62", moonb="#BFF7FF", moonb2="#74DDF0", p1="#5CF0D8", navy="#8E7BE0", glass="#D8C8FF")
STUD = 7.0 / 36
HC = (0, 6, 22.5); BUB = 13.3                             # the helmet's middle and radius
HOME = (17, -5, 21)                                       # where the planet waits: over his left paw
def build(K=K):
    c = Creature("Astrotter", STUD); c.bone("Root", None, (0, 0, 0)); c.bone("Body", "Root", (0, 1, 11)); c.bone("Head", "Body", (0, 6, 15)); c.bone("Lids", "Head", (0, 1, 22), free=True)
    for n in ("Bubble",): c.bone(n, "Body", HC, kind=2)
    c.parts["Bubble"].update(centre=HC, radius=BUB)
    S = lambda x, y, z: K["suit2"] if hsh(x, y, z) < .10 else K["suit"]
    # he lies along Y: collar and helmet at the back, belly up, feet towards you
    c.ell("Body", (0, -3.5, 10.5), (6.8, 10, 5.6), lambda x, y, z: K["trim"] if y in (-9, -8) else (K["suit3"] if y == -7 or y == -10 else S(x, y, z)), 2.7)
    for x in range(-14, 14):                              # collar ring, trimmed in orange
        for y in range(-8, 20):
            r = math.hypot(x + .5, y + .5 - HC[1])
            if 6 < r <= 9.6: c.put("Body", (x, y, 11), K["trim2"]); c.put("Body", (x, y, 12), K["trim"] if r > 8.2 else K["suit3"])
    c.ell("Body", (0, 6, 9.5), (7.4, 7.4, 3.4), S, 2.4)
    c.box("Body", -3, 2, -5, -2, 15, 16, lambda x, y, z: K["navy"] if (x, y) not in ((-2, -4), (0, -4), (1, -3)) or z < 16 else (K["p1"] if x == -2 else K["land"] if x == 0 else K["tank2"]), True)
    for s, n in SD:                                       # two paint tanks under his back
        c.tube("Body", [(3.6 * s, -4, 4.4), (3.6 * s, 7, 4.4)], 2.7, 2.7, lambda x, y, z, t, s=s: K["suit3"] if t < .12 or t > .9 else (lt(K["tank1" if s > 0 else "tank2"], .45) if z >= 6 else K["tank1" if s > 0 else "tank2"]), 16)
    # head: round, brown, a wide cream muzzle, small ears, whisker dots
    def hd(x, y, z):
        X = abs(x + .5)
        if y < 3 and (z < 25.6 - (X < 1.6) * (2.4 - X) * 1.2 - max(0, X - 6.4) * 1.9): return K["cream"]
        return K["fur2"] if hsh(x, y, z) < .09 or z > 27 and hsh(x, y) < .3 else K["fur"]
    c.ell("Head", (0, 6, 21.8), (9.4, 7.4, 7.3), hd, 2.8)
    c.ell("Head", (0, -1.1, 18.6), (4.6, 2, 2.6), K["cream"], 2.5); c.box("Head", -2, 1, -4, -3, 19, 20, K["nose"], True); c.paint((-2, -4, 20), "#7C5A6C")
    for x, z in ((-3, 17), (-2, 16), (-1, 17), (0, 17), (1, 16), (2, 17)): c.front("Head", x, z, K["mouth"])
    for x, z in ((-5, 18), (-4, 17), (4, 18), (3, 17)): c.front("Head", x, z, K["cream2"])
    for s, n in SD: c.ell("Head", (8.6 * s, 6.5, 26.5), (2, 1.7, 2.1), lambda x, y, z: K["cream2"] if y < 6 and z < 27 else K["fur2"], 2.2)
    # the helmet: only its outside is drawn; a painted glint and a rim sit on it
    c.twin("Shell", "Bubble")
    for x in range(-15, 15):
        for y in range(-9, 22):
            for z in range(12, 38):
                r = math.sqrt((x + .5 - HC[0]) ** 2 + (y + .5 - HC[1]) ** 2 + (z + .5 - HC[2]) ** 2)
                if BUB - 1.05 < r <= BUB:             # a white hood behind, an orange lip, and clear glass in front of his face
                    if y >= 6: c.put("Shell", (x, y, z), K["trim"] if y <= 7 else (K["suit3"] if y == 8 or (x + y * 2 + z) % 9 == 0 and y < 17 and False else (K["trim"] if x in (-1, 0) and z > 20 else S(x, y, z))))
                    else: c.put("Bubble", (x, y, z), K["glass"])
    for x in range(-15, 15):                              # a broad painted glint, two voxels wide, and a small one below it
        for z in range(14, 38):
            r, a = math.hypot(x + .5, z + .5 - HC[2]), math.degrees(math.atan2(z + .5 - HC[2], x + .5))
            if 10.2 < r < 12.0 and (118 < a < 152):
                q = c.outer(1, -1, x, z, ["Bubble"]); q and c.put("Shell", (q[0], q[1] - 1, q[2]), K["shine"])
    for s, n in SD:                                       # earphone discs where the helmet turns
        for y in range(4, 14):
            for z in range(17, 28):
                r = math.hypot(y + .5 - HC[1] - 3, z + .5 - HC[2])
                if r < 4.4: c.put("Shell", (mx(12, s), y, z), K["trim2"] if r > 3.2 else K["trim"], True); c.put("Shell", (mx(13, s), y, z), K["suit"] if r < 2.6 else (K["trim"] if r < 3.8 else None), True)
    # floating drops of paint inside the glass, each its own size
    c.bone("Floats", "Body", HC, free=True)
    for (x, y, z), k, big in (((-10, 1, 18), "p1", 1), ((9, -1, 17), "p2", 1), ((3, 0, 31), "p3", 1), ((-5, 4, 31), "p2", 0), ((10, 3, 27), "p1", 0), ((-9, 8, 28), "p3", 0)):
        for i in range(1 + big):
            for j in range(1 + big):
                for h in range(1 + big): c.put("Floats", (x + i, y + j, z + h), lt(K[k], .4) if h and not i else K[k])
    for s, n in SD:
        # arms reach up and out; brown paws in orange cuffs
        c.bone("Arm" + n, "Body", (6 * s, 0, 12))
        for t, q in bez([(6.2 * s, 0, 12.5), (10.5 * s, -3, 12.5), (12.5 * s, -5, 16)], 14): c.ell("Arm" + n, q, (2.3, 2.3, 2.2), lambda x, y, z: S(x, y, z), 2.4)
        for x in range(9, 16):
            for y in range(-8, -1):
                if math.hypot(x + .5 - 12.6, y + .5 + 5) < 2.7: c.put("Arm" + n, (mx(x, s), y, 17), K["trim"], True)
        c.ell("Arm" + n, (12.6 * s, -5, 18.6), (2.4, 2.4, 1.6), lambda x, y, z: K["fur2"] if z == 18 else K["fur"], 2.5)
        # boots, soles towards you
        c.bone("Leg" + n, "Body", (4 * s, -11, 11)); c.ell("Leg" + n, (4.2 * s, -13, 11), (2.9, 3.4, 2.9), lambda x, y, z: K["trim"] if y == -13 else S(x, y, z), 2.6)
        c.ell("Leg" + n, (4.4 * s, -16.4, 12.4), (3.3, 2.2, 4), lambda x, y, z: K["suit3"] if y < -17 else S(x, y, z), 2.7)
        for x, z in ((3, 14), (4, 14), (5, 14), (3, 11), (4, 11), (5, 11), (3, 10), (5, 10)):
            q = c.outer(1, -1, mx(x, s), z, ["Leg" + n]); q and c.paint(q, K["trim"])
    # a long flat rudder of a tail, brown where it leaves the suit
    c.bone("Tail", "Body", (0, -8, 7), jig=((0, -14, -3), 1.5, .30, 34))
    c.tube("Tail", [(0, -8, 8), (0, -15, 4), (0, -20, 4), (0, -24, 9)], 3.0, 2.1, lambda x, y, z, t: K["trim"] if .36 < t < .44 else (S(x, y, z) if t < .4 else (K["fur2"] if (x + y) % 4 == 0 else K["fur"])), 26, 2.3, (1.15, 1, .62))
    # the planet: a teal sea, sherbet islands and a painted ring; its two moons
    px, py, pz = HOME; c.bone("Planet", "Root", HOME, free=True); c.loose = {"Planet", "MoonA", "MoonB"}
    for x in range(px - 9, px + 9):
        for y in range(py - 9, py + 9):
            for z in range(pz - 6, pz + 6):
                X, Y, Z = x + .5 - px, y + .5 - py, z + .5 - pz; r = math.sqrt(X * X + Y * Y + Z * Z); rr = math.hypot(X, Y); a = math.atan2(Y, X)
                if r <= 4.7: h = math.sin(a * 2 + Z * .8) + .6 * math.sin(a * 3 - Z); c.put("Planet", (x, y, z), K["land"] if h > .75 else (K["land2"] if h > .55 else (dk(K["sea"], .12) if hsh(x, y, z) < .15 else (lt(K["sea"], .5) if abs(Z) > 3.6 else K["sea"]))))
                elif 6.1 <= rr <= 8.2 and int(math.floor(z + .5 - pz - X * .34 + .5)) == 0: c.put("Planet", (x, y, z), K["ringa"] if rr < 7.2 else K["ringb"])
    for n, (x, y, z), r, a, b in (("MoonA", (-17, -4, 25), 2.6, "moon", "moon2"), ("MoonB", (0, -20, 23), 2.1, "moonb", "moonb2")):
        c.bone(n, "Root", (x, y, z), free=True)
        for i in range(-3, 3):
            for j in range(-3, 3):
                for h in range(-3, 3):
                    if math.sqrt((i + .5) ** 2 + (j + .5) ** 2 + (h + .5) ** 2) <= r: c.put(n, (x + i, y + j, z + h), K[b] if hsh(i, j, h) < .22 or h == -3 else K[a])
    c.eyes("Head", 21, sep=3, w=4, h=4, cheek=K["cheek"], lid=K["cream"])
    c.dab("Body", 2, 1, 3, -13, [K["p1"], lt(K["p1"], .3)], ((0, 0), (1, 0), (0, 1), (1, 1), (0, 2), (-1, 0), (1, -1)))
    return c.ground()

# ------------------------------------------------------------------ motion. The planets hang from the Root, not from him, so
# they keep their own way while he tumbles; UP is how high he floats
UP = 6.0
def orbit(a, up=0., k=1.):
    """A place on the ring round him: 0 his left, 90 in front, 180 his right, 270 behind; it dips in front, so his face stays clear."""
    c_, s_ = math.cos(math.radians(a)), math.sin(math.radians(a)); return (20.5 * c_ * k, (3 - 25 * s_ if s_ > 0 else 3 - 19 * s_) * k, 26 + up - (6 * s_ if s_ > 0 else -7 * -s_ * 1) + 2 * c_)
def put(p, b, pos, spin=0., tip=0.):
    home = dict(Planet=HOME, MoonA=(-17, -4, 25), MoonB=(0, -20, 23))[b]; p.loc(b, *(a - q for a, q in zip(pos, home))); p.rot(b, z=spin, x=tip)
def floats(p, t, w, k=1.): p.loc("Floats", x=1.0 * k * math.sin(w * t), z=.9 * k * math.sin(w * t * 2 + 1))
def base(t, w, k=1.):
    p = Pose(); p.loc("Body", z=UP + 1.3 * k * math.sin(w * t)); p.rot("Body", x=-4 + 2.5 * k * math.sin(w * t - .6), y=3 * k * math.sin(w * t + 1.2)); p.rot("Tail", x=7 * k * math.sin(w * t - 1.2)); floats(p, t, w, k)
    for s, n in SD: p.rot("Leg" + n, x=7 * k * math.sin(w * t + s * 1.1)); p.rot("Arm" + n, y=-s * 6 * k * math.sin(w * t + .8))
    return p
def arm(p, n, up=0., inn=0., x=0.): s = 1 if n == "L" else -1; p.rot("Arm" + n, y=-s * up, z=-s * inn, x=x)
def idle(t):
    """8 s: the planet and its moons go round him; he follows the planet with his head and bats it on with one paw, then the other."""
    L = 8.0; w = 2 * math.pi / L; p = base(t, 2 * w); a = 360 * t / L + 16 * math.sin(2 * w * t)
    put(p, "Planet", orbit(a, 1.0 * math.sin(3 * w * t)), -360 * t / L, 8); put(p, "MoonA", orbit(a + 128, 3)); put(p, "MoonB", orbit(a + 236, 1))
    p.rot("Head", z=26 * math.cos(math.radians(a)) * (1 - .8 * bump(t, 4.4, 7.6)), x=10 * bump(t, .8, 3.2) - 5 * bump(t, 4.8, 7.2)); blink(p, t, 4.3, 7.3)
    arm(p, "L", 12 * bump(t, 7.3, 8) - 10 * bump(t, .1, .5) + 12 * bump(t, .45, 1.1), 36 * bump(t, .4, 1.1)); arm(p, "R", -10 * bump(t, 2.6, 3) + 12 * bump(t, 2.95, 3.6), 36 * bump(t, 2.9, 3.6)); return p
def walk(t):
    """Drifts along on his back, sculling with paws and tail, the planet riding over one paw."""
    L = 1.2; w = 2 * math.pi / L; p = base(t, w, .7); p.rot("Body", x=-4, z=4 * math.sin(w * t)); p.rot("Tail", z=16 * math.sin(w * t - .8)); a = 360 * t / L
    put(p, "Planet", (19 + 1.0 * math.sin(w * t), 0, 31 + 1.4 * math.cos(w * t)), -a, 8); put(p, "MoonA", (-18 + 1.5 * math.cos(w * t), 2 + 3 * math.sin(w * t), 31)); put(p, "MoonB", (19 + 11 * math.cos(w * t), 11 * math.sin(w * t), 33 + 4 * math.sin(w * t)))
    for s, n in SD: p.rot("Arm" + n, x=26 * math.sin(w * t + (0 if s > 0 else math.pi)), y=-s * 10 * math.cos(w * t)); p.rot("Leg" + n, x=16 * math.sin(2 * w * t + (0 if s > 0 else math.pi)))
    return p
def run(t):
    """Feet first like a luge: leaned right back, arms swept behind, the planet and moons strung out in his wake."""
    L = .6; w = 2 * math.pi / L; p = Pose(); p.loc("Body", z=UP + 2.4 + 1.0 * math.sin(w * t), x=1.0 * math.cos(w * t)); p.rot("Body", x=-24 + 3 * math.sin(w * t - .5), y=9 * math.sin(w * t)); p.rot("Head", x=20 - 2 * math.sin(w * t), y=-6 * math.sin(w * t)); p.rot("Tail", x=20, z=10 * math.sin(w * t - 1)); floats(p, t, w, .8)
    for s, n in SD: p.rot("Arm" + n, z=s * 62, x=10 * math.sin(w * t + s), y=s * 8); p.rot("Leg" + n, x=11 * math.sin(2 * w * t + (0 if s > 0 else math.pi)))
    put(p, "Planet", (3 * math.sin(w * t - .8), 27, 31 + 1.5 * math.cos(w * t - .8)), -360 * t / L, 8); put(p, "MoonA", (-10 + 3 * math.sin(w * t - 1.6), 34, 28 + 2 * math.cos(w * t - 1.6))); put(p, "MoonB", (10 + 3 * math.sin(w * t - 2.3), 38, 34 + 2 * math.cos(w * t - 2.3))); return p
def rest(p, t=0., k=1.):
    """The planets where Idle starts and ends, so a one-off clip leaves and rejoins it without a jump."""
    put(p, "Planet", orbit(0), 0, 8); put(p, "MoonA", orbit(128, 3)); put(p, "MoonB", orbit(236, 1))
def eat(t):
    k = hold(t, 0, 1.2, .2, .25); n = math.sin(2 * math.pi * t / .3); p = base(t, 2 * math.pi / 1.2, .6); rest(p); p.rot("Head", x=(14 + 5 * n) * k)
    for q in "LR": arm(p, q, (8 + 7 * n) * k, 50 * k)
    blink(p, t, .45, .8); return p
def celebrate(t):
    """Backflip inside the ring while everything whips round him once."""
    p = base(t, 2 * math.pi / 1.4, .5); a = bump(t, .2, 1.2); g = go(t, .2, 1.15); p.loc("Body", z=-3.0 * hold(t, 0, .26, .16, .1) + 17 * a); p.rot("Body", x=-360 * g); shut(p, hold(t, .3, 1.15, .08, .1)); u = 360 * go(t, .1, 1.35)
    put(p, "Planet", orbit(u, 5 * a), -u, 8); put(p, "MoonA", orbit(128 + u, 3 + 9 * a)); put(p, "MoonB", orbit(236 + u, 1 - 6 * a)); [arm(p, q, 46 * a) for q in "LR"]; [p.rot("Leg" + q, x=-26 * a) for q in "LR"]; return p
def spawn(t):
    p = base(t, 2 * math.pi / .95, .3); u = lin(t, 0, .7); s = snap(t, .15, .6); p.loc("Body", z=(26 * (1 - ease(u)) + 0) + 2.5 * ring(t, .6, 2.4, 6)); p.rot("Body", z=360 * ease(u) - 360, x=-20 * (1 - u)); [arm(p, q, 50 * (1 - ease(u))) for q in "LR"]
    for b, a, up in (("Planet", 0, 0), ("MoonA", 128, 3), ("MoonB", 236, 1)): x, y, z = orbit(a - 200 * (1 - ease(u)), up); e = .25 + .75 * min(1.1, s); put(p, b, (x * e, 6 + (y - 6) * e, 28 + (z - 28) * e), 0, 8 if b == "Planet" else 0)
    return p
def nose(p, lift=0.):
    """Where a planet sits on the glass over his nose, for whatever way he is leaning in this pose."""
    b = p["Body"]; a = math.radians(52); q = np.array([0, HC[1] - (BUB + 4.4 + lift) * math.cos(a), HC[2] + (BUB + 4.4 + lift) * math.sin(a)]) - (0, 1, 11); return tuple(rotm(*b.get("rot", (0, 0, 0))) @ q + (0, 1, 11) + np.array(b.get("loc", (0, 0, 0))))
def trick(t):
    """4.4 s: takes the planet on one paw, dips, throws it out of sight, spins like a top under it, finds it, catches it on the
    tip of his nose, holds his breath while it wobbles, and tips it back to his paw."""
    p = base(t, 2 * math.pi / 2.2, .5 * (1 - hold(t, .2, 4.2, .3, .2))); x0, y0, z0 = orbit(0); palm = (17, -4, 30)
    dip = hold(t, .35, .86, .3, .08); up = go(t, .82, .96); p.loc("Body", z=UP * 0 - 4.5 * dip + 4 * bump(t, .84, 1.3)); p.rot("Body", x=6 * dip, y=11 * dip - 12 * bump(t, .84, 1.2)); arm(p, "L", -14 * dip + 58 * hold(t, .84, 1.25, .08, .3)); arm(p, "R", 14 * dip - 16 * bump(t, .84, 1.2)); p.rot("Head", z=30 * hold(t, .1, .9, .2, .12), x=6 * dip - 24 * hold(t, .86, 1.3, .1, .2))
    sp = go(t, 1.05, 2.15); p.rot("Body", z=-720 * sp); tuckd = hold(t, 1.08, 2.1, .2, .2); [arm(p, q, -26 * tuckd, 46 * tuckd) for q in "LR"]; [p.rot("Leg" + q, x=14 * tuckd) for q in "LR"]; shut(p, hold(t, 1.2, 2.0, .1, .1))
    bal = hold(t, 2.15, 3.72, .28, .26); p.rot("Body", x=-9 * bal); p.rot("Head", x=-13 * bal); p.loc("Body", y=1.5 * bal, z=-4.0 * bump(t, 2.5, 2.8)); wob = hold(t, 2.55, 3.6, .15, .3) * math.exp(-1.1 * max(0, t - 2.55))
    f = 2 * math.pi * 1.55 * (t - 2.52); lean = 7 * wob * math.sin(f); p.rot("Body", y=lean * .8, z=4 * wob * math.cos(f)); [arm(p, q, 26 * bal + (1 if q == "L" else -1) * 26 * wob * math.sin(f - .7), 0) for q in "LR"]; [p.rot("Leg" + q, x=(16 + s * 14 * wob * math.sin(f - 1)) * bal) for s, q in SD]
    top = (4, -2, 90); NOSE = nose(p)
    if t < .84: g = go(t, 0, .34); pos = tuple(a + (b - a) * g for a, b in zip((x0, y0, z0), palm)); pos = (pos[0] - 1.5 * dip, pos[1], pos[2] - 6 * dip)
    elif t < 1.55: u = lin(t, .84, 1.55); e = 1 - (1 - u) ** 2; pos = tuple(a + (b - a) * (e if i == 2 else u) for i, (a, b) in enumerate(zip((15.5, -4, 24), top)))
    elif t < 2.5: u = lin(t, 1.55, 2.5); pos = tuple(a + (b - a) * (u ** 2 if i == 2 else u) for i, (a, b) in enumerate(zip(top, NOSE)))
    elif t < 3.72: b = 5.5 * bump(t, 2.56, 2.86) + 1.6 * bump(t, 2.86, 3.06); pos = nose(p, b); pos = (pos[0] - 1.6 * wob * math.sin(f + .5), pos[1], pos[2])
    else: u = lin(t, 3.72, 4.2); pos = tuple(a + (b - a) * ease(u) + (7 * math.sin(math.pi * u) if i == 2 else 0) for i, (a, b) in enumerate(zip(NOSE, (x0, y0, z0))))
    put(p, "Planet", pos, -360 * 3 * lin(t, .84, 4.4) * 1, 8 + 0 * wob); p.rot("Head", z=22 * bump(t, 3.7, 4.4))
    u = go(t, .1, .8); q = go(t, 3.5, 4.3); follow = hold(t, 2.3, 3.8, .4, .5); a = 360 * go(t, .3, 4.3)
    for b, h, r in (("MoonA", 128, 3), ("MoonB", 236, 1)):
        O = orbit(h + a, r); th = math.radians(h + a * 2 + 90); N_ = (pos[0] + 13 * math.cos(th), pos[1] + 13 * math.sin(th), pos[2] + 3 * math.sin(th)); put(p, b, tuple(m + (n - m) * follow for m, n in zip(O, N_)))
    return p
def reveal(t):
    """4.8 s: a planet swings in out of the dark and stops, turning; its moons catch it up; he tumbles in after it, grabs it,
    is swung right round by it, and settles back with it over his paw, saluting."""
    p = base(t, 2 * math.pi / 2.4, .8 * go(t, 3.2, 3.8)); u = lin(t, 0, .95); e = 1 - (1 - u) ** 2.6; th = math.radians(250 * (1 - e)); R_ = 46 * (1 - e)
    pos = (R_ * math.cos(th), -4 + R_ * math.sin(th) * .6, 30 + 30 * (1 - e)); g = go(t, 2.3, 3.0); palm = (22, 0, 32); swing = lin(t, 1.95, 3.0)
    H = go(t, 3.0, 3.3); pos = tuple(a + (b - a) * g for a, b in zip(pos, palm)); pos = (pos[0], pos[1], pos[2] + 2.2 * ring(t, 1.95, 1.6, 3)); put(p, "Planet", pos, -360 * 2.5 * (1 - (1 - lin(t, 0, 4.8)) ** 2), 8)
    for b, d, h in (("MoonA", .22, 0), ("MoonB", .42, 180)):
        k = lin(t, d, d + .95); q = 1 - (1 - k) ** 2.4; a = math.radians(h + 430 * lin(t, 0, 4.8) * 1.0 + 200 * (1 - q)); r = 12 + 34 * (1 - q); put(p, b, (pos[0] + r * .55 * math.cos(a) + 2, pos[1] + r * math.sin(a), pos[2] + (3.5 + 7 * H) * math.sin(a + 1) + 22 * (1 - q)))
    v = lin(t, .85, 1.95); f = 1 - (1 - v) ** 1.6; p.loc("Body", x=-52 * (1 - f) + 0, y=14 * (1 - f), z=24 * (1 - f) + 5 * bump(t, 1.95, 3.0)); p.rot("Body", x=-360 * (1 - f), z=-40 * (1 - f) + 360 * ease(swing), y=22 * bump(t, 1.95, 3.0))
    reach = hold(t, 1.5, 3.0, .3, .3); arm(p, "L", 36 * reach + 14 * H, 30 * reach); arm(p, "R", 40 * hold(t, 1.0, 2.6, .3, .3)); [p.rot("Leg" + q, x=-20 * bump(t, 1.95, 3.0) + 12 * math.sin(9 * t + s) * hold(t, .9, 2.0, .2, .2)) for s, q in SD]
    p.rot("Head", z=24 * hold(t, 2.9, 3.4, .2, .25), x=-6 * H); p.rot("ArmR", y=(22 + 16 * math.sin(13 * (t - 3.2)) * (1 - go(t, 4.0, 4.3))) * H, z=-34 * H); shut(p, hold(t, 3.35, 3.8, .08, .08)); p.rot("Body", x=-3 * H, y=-5 * H); return p
TOL = (1 / 140, 2.4)
CLIPS = dict(Idle=dict(fn=idle, len=8.0, loop=True, fps=12, tol=(1 / 160, 2.0)), Walk=dict(fn=walk, len=1.2, loop=True, fps=15, tol=(1 / 200, 1.5)), Run=dict(fn=run, len=.6, loop=True, fps=20, tol=(1 / 200, 1.5)), Eat=dict(fn=eat, len=1.2, loop=False, fps=20),
    Celebrate=dict(fn=celebrate, len=1.4, loop=False, fps=20, tol=TOL), Spawn=dict(fn=spawn, len=.95, loop=False, fps=20, tol=TOL), Trick=dict(fn=trick, len=4.4, loop=False, fps=20, tol=TOL), Reveal=dict(fn=reveal, len=4.8, loop=False, fps=20, tol=TOL))
CLIPS = slim(CLIPS)
ZOOM = .72; HERO = ("Reveal", 4.6, -26, 8); STAND = ("Reveal", 4.4)
