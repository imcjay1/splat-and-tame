"""Swatchtail (pod): a peacock whose tail is a painter's fan deck of seven colour cards on one brass rivet.
Signature: the deck opens one card at a time. Trick: snaps it shut, bows, and flicks it open like a card sharp."""
from vox12 import *
K = dict(navy="#33478F", navy2="#283A78", navy3="#4A62B4", teal="#22B5AE", teal2="#149793", teal3="#6FE0D2", cream="#FFF3DC", cream2="#EBD8B4", beak="#FFB52E", beak2="#E8922A", foot="#F59A2A", brass="#FFCB4A", brass2="#D9962A", cheek="#FF9CA6", ink="#33305C", dab="#FF5FA2", dab2="#FFA0C8",
         c0="#FF4F6D", c1="#FF7A1A", c2="#FFB31A", c3="#4CC95E", c4="#2FCFC4", c5="#3D8FFF", c6="#A45CFF")
SHINY = dict(navy="#F7F1FF", navy2="#DDD0F5", navy3="#FFFFFF", teal="#FF8FC7", teal2="#EE6BAE", teal3="#FFC6E4", cream="#FFF9EC", beak="#7C6CF0", beak2="#5F4FD0", foot="#8E7BE8", brass="#FFE28A", brass2="#E8B84A", cheek="#FF7FB0", ink="#4A4486", dab="#5CF0D8", dab2="#B8FFF2",
             c0="#FF9DB0", c1="#FFB98A", c2="#FFE08A", c3="#A9EBA6", c4="#9BF0E6", c5="#A6CCFF", c6="#D3B0FF")
STUD = 6.0 / 35
PV = (0, 7, 11); STEP = 25.; N = 7
CARDS = ["Card%d" % i for i in range(N)]
def build(K=K):
    c = Creature("Swatchtail", STUD); c.bone("Root", None, (0, 0, 0)); c.bone("Body", "Root", (0, 0, 7)); c.bone("Head", "Body", (0, -1.5, 14)); c.bone("Lids", "Head", (0, -7, 20), free=True); c.bone("Crest", "Head", (0, -2, 26), jig=((0, 0, 7), 3.4, .22, 26))
    def bd(x, y, z):
        if z > 11: return K["teal3"] if (x + z * 2 + y + 60) % 4 == 0 else K["teal"]               # a scaled teal collar over a navy coat
        if y < -3 and abs(x + .5) < 4.6: return K["teal"] if (x + z * 2 + 60) % 4 == 0 else (K["teal3"] if (x + z * 2 + 60) % 4 == 2 else K["teal2"])
        return K["navy3"] if (x + z * 2 + 60) % 6 == 0 and y < 0 else (K["navy2"] if hsh(x, y, z) < .12 else K["navy"])
    c.ell("Body", (0, .5, 9), (6.8, 6.6, 6.4), bd, 2.4)
    def hd(x, y, z):
        X = abs(x + .5)
        if y < -4 and math.hypot((X - 5.2) * .9, z + .5 - 21) < 3.7: return K["cream"]              # an almond round each eye, never a whole white face
        if X < 1.6 and z > 21 or z > 25.6: return K["navy"] if hsh(x, y, z) > .1 else K["navy2"]
        if y < -4 and X > 3 and z < 17.6 and z > 16: return K["navy"]
        return K["teal2"] if hsh(x, y, z) < .10 else (K["teal3"] if hsh(x, y, z) > .94 else K["teal"])
    c.ell("Head", (0, -2.5, 20.4), (8.8, 6.9, 6.8), hd, 2.7)
    c.box("Head", -2, 1, -12, -9, 18, 19, K["beak"], True); c.box("Head", -1, 0, -13, -13, 18, 18, K["beak"]); c.box("Head", -1, 0, -12, -9, 17, 17, K["beak2"], True)
    # crest: three dressmaker's pins with drops of paint for heads
    for x, dx, col, h in ((0, -3.6, "c0", 31), (0, 0, "c2", 32), (0, 3.6, "c4", 31)):
        for t, (a, b) in ((t, q[:2]) for t, q in bez([(dx * .3, 26), (dx * .8, 28.5), (dx * 1.25, h - 1)], 12)): c.put("Crest", (math.floor(a), -2, math.floor(b)), K["brass2"])
        c.ell("Crest", (dx * 1.3, -1.5, h + .6), (1.5, 1.5, 1.7), lambda X, Y, Z, col=col, h=h: lt(K[col], .45) if Z > h else K[col], 2.1)
    for s, n in SD:
        c.bone("Wing" + n, "Body", (6 * s, -1, 12))
        for (u, w), (t, d) in capsule((7.0, 11.5), (9.4, 5.0), 3.0, 1.4).items():
            for y in (-2, -1, 0, 1):
                if d < 2.7 - abs(y + .5) * .5: c.put("Wing" + n, (mx(u, s), y, w), K["brass"] if t > .82 else (K["navy2"] if d > 2.1 else (K["navy3"] if int(t * 9) % 3 == 1 else K["navy"])))
        c.bone("Leg" + n, "Body", (3 * s, 0, 4)); c.sbox("Leg" + n, s, 2, 4, -1, 1, 0, 4, K["foot"]); c.sbox("Leg" + n, s, 1, 5, -4, -2, 0, 1, lambda x, y, z: K["foot"] if abs(x + .5) in (1.5, 3.5, 5.5) or y > -4 else None); c.sbox("Leg" + n, s, 3, 3, 2, 3, 0, 1, K["beak2"])
    # the rivet, front and back, and a short bracket to his back
    c.bone("Rivet", "Body", PV)
    c.box("Rivet", -2, 1, 5, 7, 9, 12, K["navy2"])
    for x in range(-4, 4):
        for z in range(7, 15):
            r = math.hypot(x + .5, z + .5 - PV[2])
            if r < 3.3: c.put("Rivet", (x, 16, z), K["brass"] if r < 2.2 else K["brass2"]); c.put("Rivet", (x, 8, z), K["brass2"])
    c.box("Rivet", -1, 0, 8, 16, 10, 11, K["brass2"])
    # seven cards, one voxel thick, one behind the other: a cream name strip, then the colour from pale to full, rounded top
    for i, n in enumerate(CARDS):
        c.bone(n, "Rivet", (0, 9.5 + i, PV[2]), free=True); base = K["c%d" % i]; c.rest[n] = (0, (i - 3) * STEP, 0)
        for x in range(-5, 5):
            for z in range(PV[2] - 3, 35):
                X = abs(x + .5); h = z - PV[2]
                if h < 6 and X > 2.2 + max(0, h + 2) * .34: continue       # narrow at the rivet
                if z > 33 and X > 4 - (z - 34) * 1.0 + (z == 34) * 0: continue
                if math.hypot(x + .5, h + .5) < 1.3: continue
                if h < 7: col = K["cream"] if not (h == 5 and -3 <= x <= 1) else K["ink"]
                elif h < 8: col = K["cream2"]
                else:
                    k = min(3, (h - 8) // 4); col = (lerp(base, "#FFFFFF", .62), lerp(base, "#FFFFFF", .34), base, lerp(base, "#2A2050", .07))[k]
                    if (h - 8) % 4 == 3 and h < 23: col = K["cream"]
                    elif X > 4: col = K["cream"]
                    elif hsh(x, z, i) < .08: col = lt(col, .25)
                c.put(n, (x, 9 + i, z), col)
    c.eyes("Head", 19, sep=3, w=4, h=4, cheek=K["cheek"], lid=K["teal"]); c.dab("Body", 0, 1, -2, 7, [K["dab"], K["dab2"]], ((0, 0), (1, 0), (0, 1), (1, 1), (0, -1), (2, 1)))
    c.ground(); c.top = 35; return c          # the cards are the tallest thing on him

# ------------------------------------------------------------------ motion
def fan(p, k, tilt=0.):
    """k: how far open, a number or a function of the card (0 shut, 1 fanned). tilt lays the whole deck back (minus) or forward."""
    for i, n in enumerate(CARDS): p.rot(n, y=(i - 3) * STEP * (k(i) if callable(k) else k))
    p.rot("Rivet", x=tilt)
def squat(p, d): p.loc("Body", z=-d); [p.loc("Leg" + n, z=d) for n in "LR"]
def wings(p, k): [p.rot("Wing" + n, y=-s * k) for s, n in SD]
def lean(p, x): p.rot("Body", x=x); [p.rot("Leg" + n, x=-x) for n in "LR"]
def idle(t):
    """8 s: the deck breathes; the end card slips, he hears it, looks round, and shrugs it back into line."""
    L = 8.0; w = 2 * math.pi / L; p = Pose(); S = lambda n, ph=0.: math.sin(n * w * t + ph); squat(p, .3 + .3 * S(3)); slip = keys(t, [(0, 0.), (2.7, 0.), (2.82, .22), (2.95, .16), (3.3, .34), (3.42, .3), (4.55, .3), (4.66, -.1), (4.8, .04), (4.95, 0.), (8, 0.)])
    fan(p, lambda i: 1 + .035 * math.sin(3 * w * t - i * .5) + (slip * 1.0 if i == 6 else 0), 2.5 * S(3, -.6)); p.rot("Head", x=2.5 * S(3, -.7), z=20 * hold(t, .7, 2.0, .2, .2) + 46 * hold(t, 3.4, 4.35, .22, .16), y=-8 * hold(t, .7, 2.0, .2, .2)); wings(p, 3 + 3 * S(3) + 26 * bump(t, 4.4, 4.85)); k = bump(t, 4.46, 4.8); p.loc("Body", z=3.4 * k); lean(p, -7 * hold(t, 4.45, 5.6, .1, .4)); p.rot("Rivet", x=9 * ring(t, 4.55, 3, 5)); p.rot("Head", x=-6 * hold(t, 4.8, 5.7, .1, .3))
    shut(p, hold(t, 5.0, 5.5, .07, .08)); blink(p, t, .55, 2.1, 6.9); return p
def walk(t):
    """A strut: the head stays put while the body catches it up, the deck held half open and swaying a beat late."""
    L = .9; w = 2 * math.pi * t / L; s = math.sin(w); p = Pose(); p.loc("Body", z=.9 * abs(s), x=.9 * s); p.rot("Body", y=5 * s, z=5 * math.cos(w)); p.loc("Head", y=-1.5 * math.sin(2 * w)); p.rot("Head", y=-5 * s, z=-5 * math.cos(w), x=3 * math.sin(2 * w)); wings(p, 8 + 5 * math.sin(2 * w)); fan(p, lambda i: .62 + .03 * math.sin(2 * w - i * .6), -16 + 3 * math.sin(2 * w - .8)); p.rot("Rivet", y=-7 * math.sin(w - .7))
    for sd, n in SD: p.rot("Leg" + n, x=sd * 30 * s); p.loc("Leg" + n, z=1.6 * max(0, sd * math.cos(w)))
    return p
def run(t):
    """Deck shut and laid flat behind like a tail wind-vane, wings out, head down, legs a blur."""
    L = .42; w = 2 * math.pi * t / L; s = math.sin(w); p = Pose(); p.loc("Body", z=2.0 * abs(s) + 1); p.rot("Body", x=16, y=6 * s); p.rot("Head", x=-12, y=-5 * s); wings(p, 46 + 12 * math.sin(2 * w)); fan(p, lambda i: .10 + .03 * math.sin(w - i), -70 + 5 * math.sin(2 * w - .8)); p.rot("Rivet", z=7 * math.sin(w - .8))
    for sd, n in SD: p.rot("Leg" + n, x=sd * 52 * s - 12); p.loc("Leg" + n, z=2 * max(0, sd * math.cos(w)))
    return p
def eat(t):
    k = hold(t, 0, 1.2, .18, .22); n = math.sin(2 * math.pi * t / .22); p = Pose(); lean(p, 24 * k); p.rot("Head", x=(18 + 11 * n) * k); wings(p, 14 * k); fan(p, 1 - .16 * k, -18 * k); blink(p, t, .4, .75); return p
def celebrate(t):
    """Leaps, and the deck riffles shut and open again in the air."""
    p = Pose(); a = bump(t, .22, 1.0); squat(p, 1.8 * hold(t, 0, .26, .14, .08) + 1.8 * bump(t, .98, 1.28)); p.loc("Body", z=10 * a); wings(p, 62 * a + 22 * math.sin(26 * t) * a); p.rot("Body", z=360 * go(t, .22, 1.0)); fan(p, lambda i: 1 - hold(t, .10 + .02 * i, .62 + .06 * i, .14, .16) * .94, -10 * a + 7 * ring(t, 1.0, 3.4, 5)); [p.rot("Leg" + n, x=26 * a) for n in "LR"]; shut(p, hold(t, .3, 1.15, .08, .1)); return p
def spawn(t):
    p = Pose(); u = lin(t, 0, .5); p.loc("Root", z=13 * math.sin(math.pi * u) - 8 * (1 - lin(t, 0, .18))); p.rot("Root", z=360 * ease(u) - 360); squat(p, 2.0 * bump(t, .46, .72)); wings(p, 50 * (1 - go(t, .4, .7))); fan(p, lambda i: snap(t, .42 + .018 * abs(i - 3), .42), -20 * (1 - go(t, .4, .6))); return p
def trick(t):
    """4.2 s: a look down the row, SNAP shut from the ends, a full stop, a deep bow with the deck swept over his head, and a flick of
    the wrist that throws it open card by card."""
    p = Pose(); ripple = hold(t, .1, .8, .1, .1); sh = lambda i: lin(t, .86 + .012 * (3 - abs(i - 3)), .98 + .012 * (3 - abs(i - 3))) ** 2
    fl = lambda i: snap(t, 2.62 + .075 * i, .34, 6.6); p.rot("Head", z=(-26 + 52 * go(t, .3, .65)) * hold(t, .1, .82, .14, .1)); wings(p, 34 * bump(t, .78, 1.1)); squat(p, 1.6 * bump(t, .82, 1.12)); p.rot("Rivet", x=13 * ring(t, .98, 3.6, 5))
    fan(p, lambda i: (1 + .05 * ripple * math.sin(11 * t - i * .9)) * (1 - sh(i)) + fl(i) * (t > 2.5), 0.); b = hold(t, 1.32, 2.42, .36, .22); lean(p, 44 * b); p.rot("Head", x=22 * b); p.rot("Rivet", x=30 * b); p.loc("Body", z=-1.2 * b); wings(p, 58 * b); p.rot("WingR", z=54 * b); shut(p, hold(t, 1.46, 2.34, .1, .08))
    wd = hold(t, 2.36, 2.62, .12, .06); p.rot("Rivet", y=-26 * wd + 16 * bump(t, 2.62, 3.3), x=-12 * wd); p.rot("Body", z=22 * wd - 14 * bump(t, 2.62, 3.1)); p.rot("Head", z=-20 * wd + 12 * bump(t, 2.62, 3.1)); p.loc("Body", z=4.5 * bump(t, 2.6, 2.95)); squat(p, 1.2 * bump(t, 2.92, 3.15))
    H = hold(t, 3.2, 4.0, .18, .2); lean(p, -9 * H); p.rot("Head", x=-3 * H, y=8 * H); wings(p, 24 * H); shut(p, hold(t, 3.38, 3.78, .07, .08)); return p
def reveal(t):
    """4.6 s: back turned, deck shut, a dark tall shape; he glances round, spins to face you, and the seven cards click out one at a time, each with
    its own nod; a last shake, chest out."""
    p = Pose(); turn = go(t, .95, 1.35); p.rot("Root", z=180 * (1 - turn)); p.rot("Head", z=-58 * hold(t, .35, .95, .16, .14)); squat(p, 2.0 * (1 - go(t, .9, 1.2)) + 1.4 * bump(t, 1.3, 1.6)); p.loc("Body", z=4 * bump(t, .98, 1.36)); order = (0, 1, 2, 3, 4, 5, 6); T0, DT = 1.62, .19
    def op(i):                                              # the closed part of the deck waits on the left; each click sends the rest on
        j = lin(0, 0, 1); a = 0.
        for q in range(1, N):
            if i >= q: a += snap(t, T0 + DT * q, .30, 7.0)
        return a
    k0 = go(t, T0 - .2, T0 + .05); H = go(t, 3.35, 3.6); sway = hold(t, 3.05, 3.5, .08, .2)
    for i, n in enumerate(CARDS): p.rot(n, y=-3 * STEP * k0 + STEP * op(i) + 3.2 * sway * math.sin(34 * t - i * .7))
    for q in range(1, N): a = T0 + DT * q; p.rot("Head", x=9 * bump(t, a, a + DT), z=(-9 + 3 * q) * bump(t, a - .04, a + DT + .04)); p.loc("Body", z=.8 * bump(t, a, a + DT * .9))
    wings(p, 20 * bump(t, .95, 1.4) + 40 * bump(t, 2.95, 3.4) + 22 * H); lean(p, -9 * H); p.rot("Head", x=-3 * H, y=-8 * H); p.rot("Rivet", x=8 * ring(t, 3.4, 2.6, 4)); shut(p, hold(t, 3.55, 3.9, .07, .08)); return p
TOL = (1 / 140, 2.4)
CLIPS = dict(Idle=dict(fn=idle, len=8.0, loop=True, fps=15, tol=(1 / 160, 2.0)), Walk=dict(fn=walk, len=.9, loop=True, fps=20, tol=(1 / 200, 1.6)), Run=dict(fn=run, len=.42, loop=True, fps=24, tol=(1 / 200, 1.6), wind=(0, 700, 0)), Eat=dict(fn=eat, len=1.2, loop=False, fps=20),
    Celebrate=dict(fn=celebrate, len=1.35, loop=False, fps=20), Spawn=dict(fn=spawn, len=.95, loop=False, fps=20, under=True), Trick=dict(fn=trick, len=4.2, loop=False, fps=20, tol=TOL), Reveal=dict(fn=reveal, len=4.6, loop=False, fps=20, tol=TOL))
CLIPS = slim(CLIPS)
HERO = ("Reveal", 4.4, -24, 8); ZOOM = .82
def pose0(c): return frames(c, CLIPS["Idle"], 15)[0]
