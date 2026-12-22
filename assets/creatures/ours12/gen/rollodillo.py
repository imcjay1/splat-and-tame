"""Rollodillo (299): an armadillo whose banded shell is the sleeve of a paint roller, and whose tail is the roller's handle.
Signature: the sleeve turns. Trick: tucks in, rolls a figure of eight with a coral stripe behind, pops open dizzy."""
from vox12 import *
K = dict(skin="#7C93BA", skin2="#667DA5", skin3="#9DB2D4", cream="#FFEBD0", cream2="#F3D3AC", nap="#FF6B57", nap2="#E94B45", nap3="#FF9A82", rim="#4C5F88", rim2="#667DA5", metal="#E8EDF6", metal2="#A9B5CC", grip="#FFC24A", grip2="#E89A2A",
         ear="#FFB7A3", nose="#3A3A5E", mouth="#4A4468", cheek="#FF9A8C", claw="#FFEBD0", dab="#FFC24A", dab2="#FFE39A")
SHINY = dict(skin="#4B4A7E", skin2="#3B3A68", skin3="#6B69A6", cream="#E6F7FF", cream2="#B9DFF2", nap="#2FD3B5", nap2="#17AF9C", nap3="#8FF2DA", rim="#33325C", rim2="#4B4A7E", grip="#FF6FB0", grip2="#D94A90", ear="#A9F0E0", nose="#262548", mouth="#3B3A68", cheek="#7FE3D0", claw="#E6F7FF", dab="#FF6FB0", dab2="#FFB3D6")
STUD = 5.0 / 32
AX = (0, 5, 14); RAD = 10.4
STRIPES = ["Stripe%d" % i for i in range(5)]
def build(K=K):
    c = Creature("Rollodillo", STUD); c.bone("Root", None, (0, 0, 0)); c.bone("Body", "Root", AX); c.bone("Sleeve", "Body", AX); c.bone("Head", "Body", (0, -3, 14)); c.bone("Lids", "Head", (0, -8, 18), free=True); c.bone("Tail", "Body", AX)
    # the sleeve: ten plates of wet nap with a seam between them, slate rims, a cream cap and a metal axle
    for x in range(-13, 13):
        X = abs(x + .5)
        for y in range(-8, 19):
            for z in range(1, 28):
                dy, dz = y + .5 - AX[1], z + .5 - AX[2]; r = math.hypot(dy, dz); a = (math.degrees(math.atan2(dz, dy)) + 360 + 18) % 36
                if X < 9:                                  # nap
                    seam = a < 7.5 or a > 28.5; R = 9.6 if seam else 10.6
                    if r <= R:
                        h = hsh(x // 2, int((math.degrees(math.atan2(dz, dy)) + 360) // 9), 3); c.put("Sleeve", (x, y, z), K["nap2"] if seam else (K["nap3"] if h < .16 else (lerp(K["nap"], K["nap2"], .45) if h > .82 else K["nap"])))
                elif X < 10:                               # paint has crept over the edge here and there
                    if r <= 9.7: c.put("Sleeve", (x, y, z), K["nap"] if r > 7.4 + 2.2 * hsh(int((math.degrees(math.atan2(dz, dy)) + 360) // 14), x) and hsh(int((math.degrees(math.atan2(dz, dy)) + 360) // 14), 7) > .45 else K["rim"])
                elif X < 11:
                    if r <= 7.9: c.put("Sleeve", (x, y, z), K["rim2"] if r > 5.6 else (K["cream2"] if int((a + 18) // 18) and r > 3.2 else K["cream"]))
                elif X < 12:
                    if r <= 2.5: c.put("Sleeve", (x, y, z), K["metal"] if r > 1.2 else K["metal2"])
    # what shows of him below and in front of it: a cream belly and a slate neck
    c.ell("Body", (0, -2.4, 11), (6.6, 4.3, 5.4), lambda x, y, z: K["cream2"] if z % 3 == 0 and abs(x + .5) < 5 and y < -5 else (K["cream"] if abs(x + .5) < 5 else K["skin"]), 2.5)
    # head: slate, cream face, three coral bands of armour over the brow, tall ears
    def hd(x, y, z):
        X = abs(x + .5)
        if y < -8 and z < 22.6 - (X < 1.2) * 2.4 - max(0, X - 6.2) * 2.2: return K["cream"]
        return K["skin2"] if hsh(x, y, z) < .08 else K["skin"]
    c.ell("Head", (0, -8.5, 19.5), (8.9, 7, 7.2), hd, 2.9)
    c.ell("Head", (0, -15.4, 15.4), (3.9, 3.2, 2.7), K["cream"], 2.4); c.ell("Head", (0, -17.2, 15.6), (2.6, 2.6, 2.1), K["cream2"], 2.4)
    c.box("Head", -2, 1, -20, -19, 16, 17, K["nose"], True); c.paint((-2, -20, 17), "#77779C")
    for x in range(-7, 7):                                # brow plates: raised one voxel, the front edge scalloped
        for y in range(-15, -2):
            q = c.outer(2, 1, x, y, ["Head"])
            if q and q[2] >= 24 and y > -13.6 + .35 * abs(x + .5): c.put("Head", (x, y, q[2] + 1), K["nap2"] if (y + 14) % 4 == 3 else (K["nap3"] if hsh(x, y) < .15 else K["nap"]))
    for x, z in ((-4, 14), (-3, 13), (-2, 13), (1, 13), (2, 13), (3, 14)): c.front("Head", x, z, K["mouth"])
    for s, n in SD:
        c.bone("Ear" + n, "Head", (5.6 * s, -5, 25), jig=((3.4 * s, 0, 8), 3.4, .28, 34))
        for (u, w), (t, d) in capsule((6.2, 25.4), (9.4, 30.2), 2.2, 2.5).items():
            for y in (-7, -6, -5): 
                if y != -5 or d < 1.2: c.put("Ear" + n, (mx(u, s), y, w), K["ear"] if y == -7 and d < 1.35 and .08 < t else (K["skin2"] if d > 1.7 else K["skin"]))
        for nm, y in (("LegF", -4), ("LegB", 9)):
            b = nm + n; c.bone(b, "Body", (5 * s, y, 5)); c.sbox(b, s, 3, 7, y - 2, y + 2, 0, 4, lambda x, Y, z, y=y: None if abs(Y - y) == 2 and abs(x + .5) in (3.5, 7.5) else (K["skin2"] if z > 0 else K["skin"]))
            for x in (3, 5, 7): c.put(b, (mx(x, s), y - 3, 0), K["claw"]); c.put(b, (mx(x, s), y - 3, 1), K["claw"])
            c.sbox(b, s, 4, 4, y - 3, y - 3, 0, 1, K["skin"]); c.sbox(b, s, 6, 6, y - 3, y - 3, 0, 1, K["skin"])
    # the tail: a bent rod from the axle on his right, round behind him, and up into a fat yellow grip
    rod = lambda x, y, z, t=0: K["metal"] if (x + y + z) % 5 else K["metal2"]
    c.box("Tail", -15, -13, 4, 6, 13, 15, rod); c.box("Tail", -15, -14, 6, 18, 14, 15, rod); c.box("Tail", -15, 0, 18, 19, 14, 15, rod); c.box("Tail", -1, 0, 18, 19, 15, 20, rod)
    for z in range(20, 34):
        r = 2.1 if z in (20, 33) else (2.7 if z in (21, 22, 30, 31, 32) else 2.35)
        for x in range(-4, 4):
            for y in range(15, 23):
                if math.hypot(x + .5, y + .5 - 19) <= r: c.put("Tail", (x, y, z), K["grip2"] if z in (21, 24, 26, 28) else K["grip"])
    c.box("Tail", -1, 0, 16, 21, 31, 31, lambda x, y, z: K["grip2"], True)
    for i, n in enumerate(STRIPES):                        # five lengths of wet stripe, stowed in the sleeve
        c.stow(n, "Body", AX, 1.5)
        for x in range(-9, 9):
            a0, a1 = -4 + (hsh(x, i) < .3), 3 - (hsh(x, i, 2) < .3)
            for y in range(a0, a1 + 1): c.put(n, (x, 5 + y, 14), K["nap3"] if hsh(x, 5) < .22 else (K["nap2"] if hsh(x, 9) > .8 or x in (-9, 8) else K["nap"]))
    c.eyes("Head", 17, sep=3, w=4, h=4, cheek=K["cheek"], lid=K["cream"])
    c.dab("Head", 0, 1, -7, 21, [K["dab"], K["dab2"]])
    return c.ground()

# ------------------------------------------------------------------ motion
LEGS = ("LegFL", "LegFR", "LegBL", "LegBR")
def squat(p, d): p.loc("Body", z=-d); [p.loc(n, z=d) for n in LEGS]
def tuck(p, k, face=0.):
    """k 1: head, ears and feet are inside the sleeve and it sits on the floor. face: how far the head still looks out."""
    h = k * (1 - face); p.loc("Body", z=-3.6 * k); p.loc("Head", y=12.9 * h + 1.0 * k * face, z=-6.4 * h - 2.4 * k * face); p.rot("Head", x=-6 * k * face)
    for s, n in SD: p.rot("Ear" + n, x=-62 * k, y=s * 10 * k); p.loc("Ear" + n, z=-7.5 * h - 1 * k, x=-s * 2.5 * h, y=-3 * h)
    for n in ("Sleeve", "Tail"): p.loc(n, y=-3.2 * k, z=-.9 * k)
    p.loc("Body", z=.9 * k)
    for n in LEGS: p.loc(n, z=5.2 * k, y=(5 if n[3] == "F" else -4) * k); p.rot(n, x=(36 if n[3] == "F" else -36) * k)
def handle(p, a): p.rot("Tail", x=a)                       # minus drops it backwards
def roll(p, dist): p.rot("Sleeve", x=math.degrees(dist / RAD))
def idle(t):
    L = 7.0; w = 2 * math.pi / L; p = Pose(); S = lambda n, ph=0.: math.sin(n * w * t + ph)
    squat(p, .3 + .3 * S(3)); p.rot("Head", x=2 * S(3, -.7), z=20 * hold(t, .6, 1.9, .25, .25) - 18 * hold(t, 2.0, 3.2, .3, .3), y=-7 * hold(t, .6, 1.9, .25, .25)); handle(p, 4 * S(3, -1) - 10 * ring(t, 5.0, 2.2, 3.5) * 1)
    # gives the sleeve a quick spin with a shrug, listens to it whirr, and looks pleased
    k = hold(t, 3.7, 4.3, .22, .12); squat(p, 1.6 * k); p.loc("Body", z=2.6 * bump(t, 4.25, 4.7)); p.rot("Sleeve", x=-20 * k + 360 * (1 - (1 - lin(t, 4.25, 6.4)) ** 2.4)); p.rot("Head", z=-26 * hold(t, 4.75, 6.2, .25, .4), x=-5 * hold(t, 4.75, 6.2, .25, .4), y=8 * hold(t, 4.75, 6.2, .25, .4))
    p.rot("EarL", y=-16 * bump(t, .5, .9)); p.rot("EarR", y=16 * bump(t, 1.95, 2.35)); blink(p, t, .5, 1.95); shut(p, hold(t, 5.4, 6.1, .08, .08)); return p
def walk(t):
    L = .8; w = 2 * math.pi * t / L; s = math.sin(w); p = Pose(); p.loc("Body", z=.9 * abs(s)); p.rot("Body", y=6 * s, z=3 * math.cos(w)); p.rot("Head", y=-7 * math.sin(w - .5), x=3 * math.sin(2 * w)); p.rot("Sleeve", x=5 * math.sin(2 * w - .8)); handle(p, -8 + 6 * math.sin(2 * w - 1.2))
    for i, n in enumerate(LEGS): a = w + (0 if i in (0, 3) else math.pi); p.rot(n, x=26 * math.sin(a)); p.loc(n, z=1.3 * max(0, math.cos(a)))
    return p
def run(t):
    """He runs like a road roller: feet up, the sleeve does the work, the face stays out in front."""
    L = .6; w = 2 * math.pi * t / L; p = Pose(); tuck(p, 1, 1); roll(p, 2 * math.pi * RAD * t / L); p.loc("Body", z=.7 * abs(math.sin(w * 2))); p.rot("Body", y=2.2 * math.sin(w)); p.rot("Head", x=-3 + 4 * math.sin(2 * w)); handle(p, -26 + 7 * math.sin(2 * w - 1)); return p
def eat(t):
    k = hold(t, 0, 1.2, .2, .25); n = math.sin(2 * math.pi * t / .24); p = Pose(); p.rot("Body", x=7 * k); [p.rot(q, x=-7 * k) for q in LEGS]; p.rot("Head", x=(26 + 6 * n) * k); p.loc("Head", y=-2 * k, z=-1.5 * k); p.rot("Sleeve", x=9 * k * n); handle(p, 14 * k); blink(p, t, .4, .72); return p
def celebrate(t):
    """Tucks at the top of a leap, one whole turn in the air, lands on his feet."""
    p = Pose(); squat(p, 2.0 * hold(t, 0, .26, .16, .08) + 2.2 * bump(t, 1.0, 1.3)); a = bump(t, .22, 1.04); p.loc("Body", z=15 * a); k = hold(t, .28, .98, .16, .16); tuck(p, k); p.loc("Body", z=3.6 * k); p.rot("Body", x=360 * go(t, .24, 1.0)); p.rot("Sleeve", x=360 * go(t, .3, 1.35)); handle(p, 30 * bump(t, 1.0, 1.35) * 1)
    shut(p, hold(t, 1.02, 1.38, .06, .06)); return p
def spawn(t):
    p = Pose(); u = lin(t, 0, .5); k = 1 - go(t, .52, .74); p.loc("Root", z=14 * math.sin(math.pi * u) - 8 * (1 - lin(t, 0, .18))); tuck(p, k); roll(p, 60 * (ease(lin(t, 0, .7)) - 1)); squat(p, 2.0 * bump(t, .7, .95)); handle(p, -40 * k + 16 * ring(t, .66, 3, 6)); return p
# the figure of eight, walked by its length so the roller keeps its speed
_A, _B, _N = 20.0, 11.0, 400
_P = [(_A * math.sin(2 * math.pi * i / _N), 2 - _B * math.sin(4 * math.pi * i / _N) * -1) for i in range(_N + 1)]
_S = [0.]
for (a, b), (x, y) in zip(_P, _P[1:]): _S.append(_S[-1] + math.hypot(x - a, y - b))
def eight(s):
    """(x, y, heading) at a length along the path; before the start and past the end it goes straight on."""
    T_ = _S[-1]; q = max(0, min(T_ - 1e-6, s)); i = min(_N - 1, int(np.searchsorted(_S, q, side="right")) - 1); f = (q - _S[i]) / max(1e-9, _S[i + 1] - _S[i]); (a, b), (x, y) = _P[i], _P[i + 1]; dx, dy = x - a, y - b
    e = math.atan2(dx, -dy); o = s - q; n = math.hypot(dx, dy); return a + dx * f + dx / n * o, b + dy * f + dy / n * o, math.degrees(e)
_H0, _H1 = eight(0)[2], eight(_S[-1] - .01)[2]
def heading(s):
    """The heading without jumps, so the body never turns the long way round."""
    h, last = 0., None; n = max(1, int(s / 1.5))
    for i in range(n + 1):
        v = eight(s * i / n)[2]
        if last is not None: v += 360 * round((last - v) / 360)
        last = v
    return last
_HC = {}
def trick(t):
    """4 s: looks both ways, tucks, rolls the eight, pops open, reels about dizzy, shakes it off, beams."""
    p = Pose(); T_ = _S[-1]; k = go(t, .42, .62) * (1 - go(t, 2.52, 2.68)); u = lin(t, .62, 2.55); s = T_ * (u * u * (3 - 2 * u) * .45 + u * .55); x, y, _ = eight(s); r = round(s, 1); h = _HC.get(r) or _HC.setdefault(r, heading(max(.1, r)))
    face0 = go(t, .34, .62); end = go(t, 2.5, 2.9); h1 = 360 * round(h / 360) if t > 2.5 else 0
    yaw = h * face0 if t < 2.5 else h + (h1 - h) * end; p.loc("Root", x=x, y=y - 2); p.rot("Root", z=yaw)
    lean = 0 if not .62 < t < 2.55 else (heading_rate(s)); p.rot("Body", y=lean * k)
    p.rot("Head", z=22 * hold(t, .02, .22, .08, .08) - 22 * hold(t, .2, .42, .08, .08)); squat(p, 2.0 * hold(t, .22, .5, .16, .1)); tuck(p, k); roll(p, s); handle(p, -26 * k + 20 * ring(t, 2.55, 2.4, 4))
    for i, n in enumerate(STRIPES):
        q = s - 7.5 - 6.6 * i; on = lin(q, -1, .3) * (1 - lin(t, 2.95 + .12 * (4 - i), 3.07 + .12 * (4 - i)))
        if .6 < t and on > 0 and q > -1: a, b, e = eight(max(0, q)); e = heading(max(.1, round(q, 1))); p.at(n, (a, b + AX[1] - 2, -.55 - .03 * i), (0, 0, e), on)
    pop = bump(t, 2.55, 2.86); p.loc("Body", z=6 * pop); d = go(t, 2.8, 2.95) * (1 - go(t, 3.45, 3.7)); f = 2 * math.pi * 1.7 * (t - 2.8)      # dizzy: the head goes round, the body a beat behind
    p.rot("Head", y=17 * d * math.sin(f), x=11 * d * math.cos(f)); p.rot("Body", y=7 * d * math.sin(f - 1.1)); p.loc("Root", x=2.2 * d * math.sin(f - .6)); shut(p, hold(t, 2.86, 3.5, .06, .06)); squat(p, 1.0 * d)
    p.rot("Head", z=24 * ring(t, 3.5, 5, 7), x=-8 * hold(t, 3.68, 3.95, .1, .1)); return p
def heading_rate(s):
    a, b = heading(max(.2, s - 1.5)), heading(s + 1.5); return max(-8, min(8, -(b - a) * .35))
def reveal(t):
    """4.4 s: rolls in, straight up an invisible wall and leaves a wide coral stroke on it, drops off the top, lands in front
    of his own backdrop and pops open."""
    p = Pose(); WALL = 15.5; u = lin(t, 0, .8); climb = lin(t, .8, 1.75); top = 31.0; drop = lin(t, 1.86, 2.34); k = 1 - go(t, 2.42, 2.6)
    y0 = -16 + (WALL - RAD + 16) * (u ** .8); d1 = (WALL - RAD + 16)
    y = y0 if t < 1.86 else (WALL - RAD) - (WALL - RAD) * ease(drop) * 1.0; z = top * (1 - (1 - climb) ** 1.5) if t < 1.86 else top * (1 - drop ** 2) + 5 * math.sin(math.pi * drop); dist = d1 * (u ** .8) + top * (1 - (1 - climb) ** 1.5)
    x = 14 * (1 - u) ** 1.4; turn = 180 * go(t, 1.84, 2.36); p.loc("Root", x=x, y=y - 0, z=z); p.rot("Root", z=180 + turn); tuck(p, k); roll(p, dist if t < 1.86 else dist + 14 * drop); handle(p, -24 * k - 36 * bump(t, .92, 1.8) + 24 * ring(t, 2.36, 2.4, 4))
    for i, n in enumerate(STRIPES):                        # the stroke on the wall, bottom to top
        zc = 6.5 + 6.4 * i; h = top * (1 - (1 - climb) ** 1.5) + RAD; on = lin(h, zc, zc + 1.5)
        if on > 0 and t > .8: p.at(n, (0, WALL + .5, zc), (90, 0, 0), on)
    squat(p, 2.4 * bump(t, 2.32, 2.62)); p.loc("Body", z=7 * bump(t, 2.5, 2.86)); p.rot("Sleeve", x=200 * go(t, 2.45, 3.2)); p.rot("Head", x=-14 * bump(t, 2.5, 2.9), z=18 * ring(t, 2.8, 4, 6))
    H = go(t, 3.0, 3.25); p.rot("Head", y=-9 * H, x=-7 * H); p.loc("LegFR", z=4.2 * H, y=-2.5 * H); p.rot("LegFR", x=(-58 + 16 * math.sin(16 * (t - 3.1)) * (1 - go(t, 3.7, 4.0))) * H); p.rot("Body", y=-4 * H); shut(p, hold(t, 3.15, 3.6, .07, .08)); return p
TOL = (1 / 140, 2.4)
CLIPS = dict(Idle=dict(fn=idle, len=7.0, loop=True, fps=15, tol=(1 / 200, 1.6)), Walk=dict(fn=walk, len=.8, loop=True, fps=20), Run=dict(fn=run, len=.6, loop=True, fps=20, wind=(0, 700, 0)), Eat=dict(fn=eat, len=1.2, loop=False, fps=20),
    Celebrate=dict(fn=celebrate, len=1.4, loop=False, fps=20), Spawn=dict(fn=spawn, len=.95, loop=False, fps=20, under=True), Trick=dict(fn=trick, len=4.0, loop=False, fps=20, tol=TOL), Reveal=dict(fn=reveal, len=4.4, loop=False, fps=20, tol=TOL))
CLIPS = slim(CLIPS)
HERO = ("Reveal", 3.95, -30, 10)
STRIP = .60
