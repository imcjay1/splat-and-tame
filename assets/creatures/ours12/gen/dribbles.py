"""Dribbles (Starter Splash): a pup whose ears are two loaded paintbrushes.
Signature: the bristle ears swing like wet brushes. Trick: shakes itself dry and leaves six drops in a neat ring."""
from vox12 import *
K = dict(coat="#FFF0D6", coat2="#F6DCB4", tan="#E8A562", tan2="#D08A48", dry="#F0C487", dry2="#DDA862", paint="#17B8B0", paint2="#0E9A9A", paint3="#5FE3D6", wood="#F2683C", wood2="#C94A2A", metal="#EDF2FA", metal2="#A3AFC6",
         nose="#4A2E3A", mouth="#7A3B4E", tongue="#FF7F95", cheek="#FFA38F", paw="#E8A562")
SHINY = dict(dry="#FFF1BF", dry2="#EBCB7C", coat="#EAF4FF", coat2="#C9DEFA", tan="#8FA4F2", tan2="#6F82DB", paint="#FF4FA0", paint2="#D92F86", paint3="#FFA3D2", wood="#FFC93A", wood2="#E09A1E", metal="#FFF3C9", metal2="#E8C978", tongue="#FF7F95", cheek="#FF9FD0", paw="#8FA4F2", nose="#33305C", mouth="#4A4486")
STUD = 4.0 / 30
DROPS = ["Drop%d" % i for i in range(6)]
def build(K=K):
    c = Creature("Dribbles", STUD); c.bone("Root", None, (0, 0, 0))
    c.bone("Body", "Root", (0, 4, 6)); c.bone("Head", "Body", (0, -1, 12)); c.bone("Tail", "Body", (0, 11, 10), jig=((0, 5, 5), 3.2, .30, 30))
    c.bone("Lids", "Head", (0, -8, 18), free=True)
    A, B = K["coat"], K["coat2"]
    def coat(x, y, z):
        if (x - 3) ** 2 / 20 + (y - 8) ** 2 / 22 + (z - 12) ** 2 / 12 < 1: return K["tan"]
        return B if z < 5 or hsh(x, y, z) < .07 else A
    c.ell("Body", (0, 4, 8.5), (6.4, 7.6, 5.2), coat, 2.7)
    # head: a wide soft box, a muzzle, one tan patch over his right eye
    c.ell("Head", (0, -4.5, 18), (8.8, 7, 7.2), lambda x, y, z: K["tan"] if y < 1 and ((x + 6.5) / 4.4) ** 2 + ((z - 18.6) / 4.6) ** 2 < 1 + .18 * math.sin(x * 2 + z) else (B if z < 12 else A), 3.0)
    c.ell("Head", (0, -11, 14), (4.4, 2.8, 2.9), A, 2.7)
    c.box("Head", -2, 1, -15, -13, 15, 16, K["nose"], True); c.paint((-2, -15, 16), "#8A6372")
    for x, z in ((-4, 14), (-3, 13), (-2, 13), (-1, 14), (0, 14), (1, 13), (2, 13), (3, 14)): c.front("Head", x, z, K["mouth"])
    c.box("Head", 1, 2, -14, -12, 11, 12, lambda x, y, z: K["tongue"] if z == 12 else lt(K["tongue"], .25), True)
    for s, n in SD:
        # an ear is a flat brush: a lacquered handle end behind the head, a silver ferrule, then bristles heavy with paint
        c.bone("Ear" + n, "Head", (7 * s, -2, 24.5), jig=((7 * s, 0, -14), 2.1, .20, 52))
        P = "Ear" + n; hx, hz, fx, fz = 4.6, 31.5, 10.2, 23.6; ax, az = fx - hx, fz - hz; Ln = math.hypot(ax, az); ax /= Ln; az /= Ln
        def brush(x, y, z):
            """colour of a cell of the brush, or None; u runs down its middle line, e across, y through it."""
            X, Z = x + .5, z + .5; Y = y + 1.5 + .5
            u = (X - hx) * ax + (Z - hz) * az; e = -(X - hx) * az + (Z - hz) * ax
            if u < 5.2:                                  # handle: a rounded end with a cream band
                r = 1.75 if u > 1 else 1.2
                return None if u < 0 or math.hypot(e, Y) > r + .1 else (K["coat"] if 2.4 < u < 3.6 else K["wood2"] if u < 1.2 else K["wood"])
            if u < 10.4:                                  # ferrule: flares from round to flat, two crimped rings
                k = (u - 5.2) / 5.2; ra, rb = 2.5 + 1.4 * k, 2.5 + .1 * k
                return None if abs(e / ra) ** 2.6 + abs(Y / rb) ** 2.6 > 1 else (K["metal2"] if 6.1 < u < 7.0 or 8.7 < u < 9.6 else K["metal"])
            return None
        cells = {(x, y, z): brush(x, y, z) for x in range(1, 16) for y in range(-6, 4) for z in range(15, 36)}
        for t, (u, w) in bez([(10.8, 23.0), (15.8, 21), (17.4, 13), (13.4, 8), (19.5, 3.5)], 70):
            r = (3.1 + 2.2 * math.sin(math.pi * min(1, t * .95 + .05)) ** .9) * (1 - .50 * lin(t, .55, .84)) * (1 - .66 * lin(t, .82, 1)); d = 2.3 - 1.0 * t
            for x in range(int(u - r) - 1, int(u + r) + 2):
                for z in range(int(w - r) - 1, int(w + r) + 2):
                    e = math.hypot(x + .5 - u, z + .5 - w)
                    if e > r: continue
                    for y in range(-6, 4):
                        if abs(y + 2) <= d * math.sqrt(max(0, 1 - (e / (r + .5)) ** 2)) + .3 and cells.get((x, y, z)) is None:
                            wet = .13 + .07 * math.sin(x * 2.4) + .04 * math.sin(y * 3 + x)
                            cells[(x, y, z)] = (K["dry2"] if (x + y) % 3 == 0 else K["dry"]) if t < wet else (K["paint3"] if (x * 2 + y + z // 5) % 6 == 0 and t < .8 else (K["paint2"] if (x + y * 2) % 4 == 0 or t > .93 else K["paint"]))
        for (x, y, z), col in cells.items(): c.put(P, (mx(x, s), y, z), col)
    for n, x, y in (("LegFL", 3.5, -1), ("LegFR", -3.5, -1), ("LegBL", 3.5, 8), ("LegBR", -3.5, 8)):
        s = 1 if x > 0 else -1; c.bone(n, "Body", (x, y, 5)); c.sbox(n, s, 1, 5, int(y) - 2, int(y) + 2, 0, 5, lambda X, Y, Z: None if (abs(X + .5) > 5 or abs(X + .5) < 1.6) and abs(Y - y) == 2 else (K["paw"] if Z < 2 and "F" in n or Z < 1 else (B if Z == 2 else A)))
        c.sbox(n, s, 2, 4, int(y) - 3, int(y) - 3, 0, 1, K["paw"] if "F" in n else A)
    # a stub of a tail that has been in the tin
    c.tube("Tail", [(0, 10, 10), (0, 14, 11), (0, 15.5, 16)], 1.9, 2.1, lambda x, y, z, t: A if t < .45 else (K["paint3"] if (x + z) % 4 == 0 else K["paint"]), 18)
    # six drops, parked in the middle of the head
    for i, n in enumerate(DROPS):
        c.stow(n, "Head", (0, -3, 17)); q = [(a, b) for a in range(-3, 3) for b in range(-3, 3) if math.hypot(a + .5, b + .5) < 2.75 + .5 * math.sin(3 * math.atan2(b + .5, a + .5) + i)]
        for a, b in q: c.put(n, (a, -3 + b, 17), K["paint3"] if (a, b) in ((-1, 0), (0, 1)) else (K["paint2"] if (a * 2 + b + i) % 5 == 0 else K["paint"]))
        for a, b in ((-1, -1), (0, -1), (-1, 0), (0, 0)): c.put(n, (a, -3 + b, 18), K["paint3"] if a + b == -1 else K["paint"])
    c.eyes("Head", 16, sep=3, w=4, h=4, cheek=K["cheek"], lid=A)
    for x, z in ((-7, 0), (-6, 0), (-5, 0), (-4, 0)):       # the lid over the patched eye is tan
        pass
    for q in [q for q in c.parts["Lids"]["vox"] if q[0] < 0 and c.parts["Lids"]["vox"][q] == A]: c.parts["Lids"]["vox"][q] = K["tan"]
    c.dab("Body", 0, 1, 5, 8, [K["paint"], K["paint3"]])
    return c.ground()

# ------------------------------------------------------------------ motion
LEGS = ("LegFL", "LegFR", "LegBL", "LegBR")
def squat(p, d):
    p.loc("Body", z=-d); [p.loc(n, z=d) for n in LEGS]
def ears(p, up=0., out=0.):
    """up lifts both ears like a startled pup; out swings them away from the head."""
    for s, n in SD: p.rot("Ear" + n, y=-s * (up + out), x=0)
def wag(p, t, k, f=4.): p.rot("Tail", z=30 * k * math.sin(2 * math.pi * f * t), x=-8 * k)
def sit(p, k):
    p.rot("Body", x=-24 * k); p.loc("Body", z=-1.5 * k, y=.5 * k); p.rot("Head", x=22 * k)
    for n in LEGS: p.rot(n, x=(24 if n[3] == "F" else -46) * k); p.loc(n, z=(-1.2 if n[3] == "F" else 1.8) * k, y=(0 if n[3] == "F" else -1.5) * k)
def idle(t):
    L = 7.0; w = 2 * math.pi / L; p = Pose(); S = lambda n, ph=0.: math.sin(n * w * t + ph)
    squat(p, .25 + .25 * S(3)); p.rot("Head", x=2 * S(3, -.8), y=17 * hold(t, .7, 2.3, .28, .3) - 15 * hold(t, 2.5, 3.9, .3, .3), z=10 * hold(t, .7, 2.3, .3, .3) - 12 * hold(t, 2.5, 3.9, .3, .3))
    # hears something: one ear pops up, then a happy double hop on the front paws
    p.rot("EarL", y=-44 * hold(t, .75, 2.2, .16, .4)); p.rot("EarR", y=40 * hold(t, 2.55, 3.8, .16, .4))
    h = abs(math.sin(math.pi * lin(t, 4.6, 5.4) * 2)); p.rot("Body", x=-9 * h); p.loc("Body", z=1.4 * h); [p.rot(n, x=-24 * h) for n in LEGS[:2]]; p.rot("Head", x=9 * h)
    wag(p, t, hold(t, 4.3, 6.2, .3, .5), 3); blink(p, t, .55, 2.42, 6.0); return p
def walk(t):
    L = .8; w = 2 * math.pi * t / L; p = Pose(); p.loc("Body", z=1.1 * abs(math.sin(w)), x=.5 * math.sin(w)); p.rot("Body", y=4 * math.sin(w), x=2 * math.sin(2 * w)); p.rot("Head", y=-5 * math.sin(w - .5), x=4 * math.sin(2 * w - .7))
    for i, n in enumerate(LEGS): p.rot(n, x=30 * math.sin(w + (0 if i in (0, 3) else math.pi))); p.loc(n, z=1.2 * max(0, math.cos(w + (0 if i in (0, 3) else math.pi))))
    wag(p, t, .7, 2.5); ears(p, out=6); return p
def run(t):
    L = .45; w = 2 * math.pi * t / L; s = math.sin(w); p = Pose(); p.loc("Body", z=2.4 * max(0, s) + .3); p.rot("Body", x=11 * math.cos(w)); p.rot("Head", x=-9 * math.cos(w - .5)); ears(p, up=26)
    for n in LEGS: p.rot(n, x=(48 * math.sin(w + .4) if n[3] == "F" else -48 * math.sin(w)))
    p.rot("Tail", x=-20, z=18 * s); return p
def eat(t):
    k = hold(t, 0, 1.2, .2, .25); n = math.sin(2 * math.pi * t / .24); p = Pose(); p.rot("Body", x=9 * k); [p.rot(q, x=-9 * k) for q in LEGS]; p.rot("Head", x=(30 + 6 * n) * k); p.loc("Head", y=-1 * k, z=-1.4 * k); wag(p, t, k, 5); blink(p, t, .45, .75); return p
def celebrate(t):
    p = Pose(); a = bump(t, .22, .95); e = go(t, .2, .95); squat(p, 1.8 * hold(t, 0, .24, .14, .08) + 2.0 * bump(t, .93, 1.2)); p.loc("Body", z=11 * a); p.rot("Body", z=360 * e, x=-14 * bump(t, .2, .6)); ears(p, up=60 * a)
    for n in LEGS: p.rot(n, x=(-46 if n[3] == "F" else 46) * a)
    p.rot("Head", x=-10 * a); shut(p, hold(t, .28, 1.1, .08, .1)); wag(p, t, 1, 5); return p
def spawn(t):
    p = Pose(); u = lin(t, 0, .55); p.loc("Root", z=13 * math.sin(math.pi * u) - 8 * (1 - lin(t, 0, .2))); p.rot("Root", z=-360 * ease(u)); squat(p, 2.4 * bump(t, .52, .84)); ears(p, up=70 * (1 - go(t, .3, .6)))
    for n in LEGS: p.rot(n, x=(-34 if n[3] == "F" else 34) * bump(t, 0, .6))
    shut(p, 1 - go(t, .3, .4)); p.rot("Head", x=12 * ring(t, .55, 3, 7)); wag(p, t, go(t, .5, .8), 5); return p
def ringpos(i, r=17.): a = math.radians(30 + 60 * i); return (math.cos(a) * r, math.sin(a) * r + 1.5)
def fling(p, t, t0, t1, stagger=.05, back0=None, back1=None, r=17., top=9.):
    """Drops leave the ears, land in a ring, wait, and later hop back into the brushes."""
    for i, n in enumerate(DROPS):
        a = t0 + i * stagger; b = a + (t1 - t0); x, y = ringpos(i, r); u = lin(t, a, b)
        if u <= 0: continue
        k = 1 if u > .04 else u / .04; s = 1 if x > 0 else -1; sx, sy, sz = 11 * s, -3, 19
        pos = (sx + (x - sx) * u, sy + (y - sy) * u, sz + (0.0 - sz) * u ** 1.6 + top * math.sin(math.pi * u) * (1 - u * .3) + 17 * 0); wob = 1.1 * bump(t, b, b + .14)
        pos = (pos[0], pos[1], max(-.6, pos[2]) + wob); rot = (0, 0, 0)
        if back0 is not None and t > back0 + i * .035:
            q = lin(t, back0 + i * .035, back1 + i * .035); tx, ty, tz = 10 * s, -2, 21; e = q ** 1.5
            pos = (x + (tx - x) * e, y + (ty - y) * e, tz * e + 7 * math.sin(math.pi * q)); k = 1 - lin(q, .93, 1)
        p.at(n, pos, rot, k)
def trick(t):
    """3.6 s: feels the wet, winds up, shakes from the nose back, looks round the ring he has made, sits up proud, and the
    drops hop home into the brushes."""
    p = Pose(); wet = hold(t, .1, .95, .3, .12); p.rot("Head", x=20 * wet, y=8 * wet * math.sin(5 * t)); squat(p, 2.0 * wet); p.rot("Body", y=5 * hold(t, .5, .95, .2, .05))
    A = lin(t, .92, 1.08) * (1 - go(t, 1.65, 1.95)); f = 2 * math.pi * 5.2
    p.rot("Head", y=34 * A * math.sin(f * (t - .92)), x=6 * A); p.rot("Body", y=17 * A * math.sin(f * (t - .92) - .9)); p.rot("Tail", y=30 * A * math.sin(f * (t - .92) - 1.8)); squat(p, 1.0 * A)
    ears(p, out=34 * A, up=9 * wet); [p.rot(n, x=(-10 if n[3] == "F" else 10) * A) for n in LEGS]
    fling(p, t, 1.02, 1.42, .07, 3.0, 3.24); g = hold(t, 1.98, 2.6, .2, .2); p.rot("Head", z=36 * hold(t, 1.95, 2.28, .14, .14) - 36 * hold(t, 2.26, 2.6, .14, .14), x=14 * g)
    H = go(t, 2.55, 2.8) * (1 - go(t, 3.35, 3.6)); sit(p, H); p.rot("Head", x=-11 * H, y=9 * H); wag(p, t, go(t, 2.6, 2.8) * (1 - go(t, 3.4, 3.6)), 4)
    shut(p, hold(t, .95, 1.85, .06, .08)); shut(p, hold(t, 2.72, 3.12, .08, .08)); ears(p, up=30 * bump(t, 3.2, 3.5)); p.loc("Head", z=-.8 * bump(t, 3.22, 3.45)); return p
def reveal(t):
    """4 s: gallops in with one ear on the floor like a brush, leaving a ribbon of paint, skids, bounces round behind it and
    sits up proud."""
    p = Pose(); u = lin(t, 0, 1.15); x = 27 - 38 * u + 3 * math.sin(math.pi * u); g = 1 - go(t, 1.08, 1.22); w = 2 * math.pi * t / .34; s = math.sin(w); brake = hold(t, 1.12, 1.62, .10, .16)
    turn = go(t, 1.62, 1.98); hop = bump(t, 1.62, 2.0); x += -3.0 * go(t, 1.15, 1.45); x += (0 - x) * turn
    p.loc("Root", x=x, y=6.5 - 4 * turn); p.rot("Root", z=-90 * (1 - turn) + 14 * bump(t, 1.95, 2.3)); p.loc("Body", z=2.4 * max(0, s) * g + 9 * hop); p.rot("Body", x=9 * math.cos(w) * g - 17 * brake, y=7 * g + 0 * brake)
    dip = (1 - go(t, 1.12, 1.35)); p.rot("Head", x=-8 * math.cos(w) * g + 10 * brake, y=5 * dip); p.loc("Head", z=-1.0 * dip); p.rot("EarL", y=2 * dip, x=6 * dip); p.rot("EarR", y=36 * g)
    for n in LEGS: p.rot(n, x=(46 * math.sin(w + .4) if n[3] == "F" else -46 * s) * g + (-34 if n[3] == "F" else -24) * brake + (-40 if n[3] == "F" else 40) * hop); p.loc(n, z=(.8 if n[3] == "F" else 1.8) * brake)
    for i, n in enumerate(DROPS):
        xx = 13 - 5.2 * i; a = (27 + 3 - xx) / 38 * 1.15; k = lin(t, a, a + .04)
        if k > 0: p.at(n, (xx, -13 + 1.2 * math.sin(i * 1.7), .3 + 1.5 * bump(t, a, a + .16) + 1.3 * bump(t, 2.0 + .03 * i, 2.22 + .03 * i)), (0, 0, 0), k)
    squat(p, 2.2 * bump(t, 1.96, 2.24)); ears(p, up=58 * hop); look_ = hold(t, 2.2, 2.75, .16, .18); p.rot("Head", x=17 * look_, z=14 * look_ * math.sin(4.5 * (t - 2.2)))
    H = go(t, 2.62, 2.92); sit(p, H); p.rot("Head", x=-10 * H, y=10 * snap(t, 2.9, .4)); wag(p, t, go(t, 2.7, 2.9), 3.5); shut(p, hold(t, 2.92, 3.3, .07, .08)); ears(p, up=26 * bump(t, 2.86, 3.2)); return p
TOL = (1 / 140, 2.4)
CLIPS = dict(Idle=dict(fn=idle, len=7.0, loop=True, fps=15, tol=(1 / 200, 1.6)), Walk=dict(fn=walk, len=.8, loop=True, fps=20), Run=dict(fn=run, len=.45, loop=True, fps=27, wind=(0, 900, 0)), Eat=dict(fn=eat, len=1.2, loop=False, fps=20),
    Celebrate=dict(fn=celebrate, len=1.3, loop=False, fps=20), Spawn=dict(fn=spawn, len=.9, loop=False, fps=20, under=True), Trick=dict(fn=trick, len=3.6, loop=False, fps=20, tol=TOL), Reveal=dict(fn=reveal, len=4.0, loop=False, fps=20, tol=TOL))
CLIPS = slim(CLIPS, trick=20)
HERO = ("Reveal", 3.9, -28, 10); ZOOM = .95
