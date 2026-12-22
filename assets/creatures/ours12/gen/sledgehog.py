"""Sledgehog (winter exclusive): a hedgehog with icicles for spines who never gets off his sledge.
Signature: he slides, scarf streaming. Trick: builds a bump, charges it, leaves the sledge in mid-air while it loops the loop
under him, and belly-flops back on to it, landing face to face with you."""
from vox12 import *
K = dict(fur="#8A5A3E", fur2="#734731", cream="#FFE8CC", cream2="#F2CCA2", ice="#7FD4F7", ice2="#4FB3E8", ice3="#C9F1FF", tip="#FFFFFF", red="#E8414A", red2="#C22E3E", red3="#FF6F6C", wood="#D99A5B", wood2="#BF7E42", scarf="#FFF3DC", scarf2="#E9D3AE", band="#FF8A5C", nose="#33253A", mouth="#6A3A44", cheek="#FF948A", snow="#FFFFFF", snow2="#DDEFFB", dab="#FF6FB0", dab2="#FFA9D0", ear="#F2B392")
SHINY = dict(fur="#4A4A86", fur2="#3A3A70", cream="#EAF2FF", cream2="#C2D3F7", ice="#FF8FC9", ice2="#E863AC", ice3="#FFD0EA", tip="#FFF6D8", red="#2CC7A4", red2="#1BA386", red3="#7BEBCF", wood="#EADCFB", wood2="#CDB8EA", scarf="#FFE27A", scarf2="#EBC04C", band="#FF7FB8", nose="#2B2450", mouth="#4A4486", cheek="#FF9FD0", dab="#FFD25A", dab2="#FFE9A8", ear="#C2B4F0")
STUD = 5.0 / 32
SNOW = ["Snow%d" % i for i in range(5)]
def cone(c, part, o, d, L, r, K, i):
    """An icicle: fat and blue at the root, white and sharp at the end."""
    d = np.array(d, float); d /= np.linalg.norm(d); o = np.array(o, float); e = o + d * L; lo, hi = np.floor(np.minimum(o, e) - r).astype(int), np.ceil(np.maximum(o, e) + r).astype(int)
    for x in range(lo[0], hi[0] + 1):
        for y in range(lo[1], hi[1] + 1):
            for z in range(lo[2], hi[2] + 1):
                p = np.array([x + .5, y + .5, z + .5]) - o; u = p @ d / L; q = np.linalg.norm(p - d * (p @ d))
                if -.1 <= u <= 1 and q <= r * (1 - u) ** .8 + .45: c.put(part, (x, y, z), K["tip"] if u > .74 else (K["ice3"] if u > .5 or (x + y + z) % 5 == 0 else (K["ice2"] if u < .2 or hsh(x, y, i) < .15 else K["ice"])))
def build(K=K):
    c = Creature("Sledgehog", STUD); c.bone("Root", None, (0, 0, 0)); c.bone("Sledge", "Root", (0, 0, 3)); c.bone("Body", "Sledge", (0, 2, 6)); c.bone("Head", "Body", (0, 0, 13)); c.bone("Lids", "Head", (0, -8, 18), free=True)
    c.bone("Quills", "Head", (0, 3, 19), jig=((0, 9, 6), 4.6, .22, 12))
    # the sledge: two red runners that curl up at the front, five slats, a cross bar to hold
    for s in (1, -1):
        for t, (y, z) in bez([(13, .8), (-6, .8), (-22, .6), (-19, 10.5), (-13, 8.6)], 90):
            for k in (0, 1): c.sbox("Sledge", s, 7, 8, int(round(y)), int(round(y)) + 1, max(0, int(round(z)) + k - 1), max(0, int(round(z)) + k - 1), lambda x, Y, Z: K["red3"] if hsh(x, Y, Z) < .10 else (K["red2"] if Z == 0 else K["red"]))
        for y in (-7, 8): c.sbox("Sledge", s, 7, 8, y, y + 1, 2, 4, K["red2"])
    for i, y in enumerate(range(-10, 13, 5)): c.box("Sledge", -10, 9, y, y + 3, 4, 5, lambda x, Y, Z, i=i: K["wood2"] if (Y - y0(i)) == 3 or hsh(x // 4, Y, i) < .18 else K["wood"])
    c.box("Sledge", -7, 6, -10, 11, 4, 4, K["wood2"]); c.box("Sledge", -9, 8, -15, -14, 9, 10, lambda x, y, z: K["wood"] if x % 6 else K["wood2"])
    # him: a round seat, short legs braced against the bar
    c.ell("Body", (0, 2.5, 10.5), (7, 6.4, 5.6), lambda x, y, z: K["cream"] if y < 0 and abs(x + .5) < 5 else (K["fur2"] if hsh(x, y, z) < .1 else K["fur"]), 2.5)
    for s, n in SD:
        c.ell("Body", (4.4 * s, -6.5, 7.6), (2.5, 4, 2), K["fur"], 2.5); c.ell("Body", (4.6 * s, -10, 8.6), (2.6, 1.6, 3), lambda x, y, z: K["cream2"], 2.5)
    c.ell("Body", (0, -1.2, 13), (8.2, 8.2, 1.9), lambda x, y, z: K["band"] if (x + 40) % 7 < 2 else (K["scarf2"] if z < 13 else K["scarf"]), 2.4, True)
    def hd(x, y, z):
        X = abs(x + .5)
        if y < -4 and z < 23.4 - max(0, 2.4 - X) * 1.3 - max(0, X - 6.7) * 1.8: return K["cream"]
        return K["fur2"] if hsh(x, y, z) < .1 else K["fur"]
    c.ell("Head", (0, -2.5, 19), (8.8, 6.8, 6.6), hd, 2.7); c.ell("Head", (0, -9.6, 16.2), (3.4, 2.6, 2.3), K["cream"], 2.3); c.box("Head", -2, 1, -13, -12, 17, 18, K["nose"], True); c.paint((-2, -13, 18), "#7C6A86")
    for x, z in ((-3, 15), (-2, 14), (1, 14), (2, 15), (-1, 14), (0, 14)): c.front("Head", x, z, K["mouth"])
    for s, n in SD: c.ell("Head", (7.2 * s, -4.5, 24.2), (2.3, 1.3, 2.3), lambda x, y, z: K["ear"] if y == -6 or y == -5 and z < 25 else K["fur2"], 2.2)
    # icicles: three crowns of them, all pointing up and back
    n_ = 0
    for ring_, (el, L, r, az) in enumerate(((78, 9.5, 2.5, (-58, 0, 58)), (44, 11, 2.7, (-88, -46, 0, 46, 88)), (10, 10.5, 2.6, (-74, -26, 26, 74)))):
        for a in az:
            e, h = math.radians(el - (6 if ring_ == 1 and abs(a) > 80 else 0)), math.radians(a); d = (math.sin(h) * math.cos(e), math.cos(h) * math.cos(e), math.sin(e)); n_ += 1; o = (d[0] * 6.2, -.5 + d[1] * 4.4, 19.4 + d[2] * 4.2); cone(c, "Quills", o, d, L, r, K, n_)
    for a, el, L in ((-50, 12, 8), (0, 20, 9), (50, 12, 8)): e, h = math.radians(el), math.radians(a); d = (math.sin(h) * math.cos(e), math.cos(h) * math.cos(e), math.sin(e)); cone(c, "Body", (d[0] * 4.6, 2.5 + d[1] * 4, 9.5), d, L, 2.4, K, a)
    for s, n in SD:
        c.bone("Arm" + n, "Body", (6 * s, -1, 12.5)); c.tube("Arm" + n, [(6.4 * s, -1, 12.4), (8.2 * s, -7, 11.5), (6.4 * s, -13, 11.6)], 2.0, 1.7, lambda x, y, z, t: K["cream2"] if t > .82 else K["fur"], 16)
    c.bone("Scarf1", "Body", (6, 4, 14), jig=((3, 8, 0), 2.0, .28, 60)); c.bone("Scarf2", "Scarf1", (9, 11.5, 14), jig=((3, 9, -1), 1.7, .24, 60))
    def sc(x, y, z): return K["band"] if y % 6 in (0, 1) else (K["scarf2"] if hsh(x, y, z) < .12 else K["scarf"])
    for y in range(4, 13):
        x0 = 5 + round((y - 4) * .38); c.box("Scarf1", x0, x0 + 4, y, y, 13, 14, sc)
    for y in range(12, 22):
        x0 = 8 + round((y - 12) * .33); c.box("Scarf2", x0, x0 + 4, y, y, 13, 14, sc if y < 20 else (lambda x, yy, z, x0=x0: K["scarf2"] if (x - x0) % 2 == 0 else None))
    for i, n in enumerate(SNOW):
        c.stow(n, "Body", (0, 2, 11), 2.0); r = (2.9, 2.6, 2.3, 2.6, 2.2)[i]
        for x in range(-4, 4):
            for y in range(-4, 4):
                for z in range(-3, 3):
                    if (x + .5) ** 2 + (y + .5) ** 2 + ((z + .5) * 1.25) ** 2 <= r * r: c.put(n, (x, y + 2, z + 11), K["snow2"] if z < -1 or hsh(x, y, z, i) < .15 else K["snow"])
    c.eyes("Head", 18, sep=3, w=4, h=4, cheek=K["cheek"], lid=K["cream"]); c.dab("Head", 0, 1, -5, 19, [K["dab"], K["dab2"]], ((0, 0), (1, 0), (0, 1), (1, 1), (2, 0), (0, -1), (1, 2)))
    return c.ground()
def y0(i): return -10 + 5 * i

# ------------------------------------------------------------------ motion
def paws(p, k, up=0.):
    for s, n in SD: p.rot("Arm" + n, x=k); p.rot("Arm" + n, y=-s * up)
def idle(t):
    """7 s: rocks a little, looks about, breathes in for a sneeze; it shoots the sledge backwards and he shuffles it home."""
    L = 7.0; w = 2 * math.pi / L; p = Pose(); S = lambda n, ph=0.: math.sin(n * w * t + ph); p.rot("Sledge", x=1.2 * S(3)); p.rot("Head", x=2 * S(3, -.8), z=22 * hold(t, .5, 1.7, .25, .3) - 22 * hold(t, 1.8, 2.9, .3, .3)); p.loc("Body", z=.25 * S(3, .5) - .25)
    a = go(t, 3.1, 3.9) * (1 - go(t, 3.98, 4.06)); p.rot("Head", x=-24 * a + 26 * hold(t, 4.0, 4.4, .06, .3), y=3 * a * math.sin(40 * t)); p.rot("Body", x=-9 * a + 10 * hold(t, 4.0, 4.4, .06, .3)); shut(p, hold(t, 3.55, 4.5, .1, .12)); p.loc("Sledge", y=9 * (1 - (1 - lin(t, 4.02, 4.5)) ** 3) * (1 - go(t, 4.9, 5.3) * .5 - go(t, 5.6, 6.0) * .5)); p.rot("Sledge", x=5 * bump(t, 4.02, 4.4))
    for a0 in (4.75, 5.45): k = bump(t, a0, a0 + .6); p.rot("Body", x=11 * k); paws(p, -16 * k); p.rot("Head", x=-8 * k)
    p.rot("Quills", x=9 * ring(t, 4.02, 7, 4)); blink(p, t, .4, 1.74, 6.5); return p
def walk(t):
    """Paddles: both paws reach and pull, the sledge comes after."""
    L = .9; w = 2 * math.pi * t / L; s = math.sin(w); p = Pose(); p.loc("Sledge", y=-2.0 * math.sin(w - .9), z=.3 * abs(s)); p.rot("Sledge", x=2.5 * math.sin(w - .4), z=4 * math.sin(w)); p.rot("Body", x=8 * s, y=0); p.rot("Head", x=-7 * math.sin(w - .3), z=-4 * math.sin(w))
    for sd, n in SD: p.rot("Arm" + n, x=6 + 26 * math.sin(w + 2.4), z=sd * 34); p.loc("Arm" + n, y=-2.5 * math.cos(w + 2.4), x=sd * 1.5, z=1)
    return p
def run(t):
    """Flat out: he lies along the sledge and carves from edge to edge, throwing snow off the back."""
    L = .7; w = 2 * math.pi * t / L; s = math.sin(w); p = Pose(); p.rot("Sledge", y=11 * s, z=-9 * math.cos(w), x=-2 + 2 * math.sin(2 * w)); p.loc("Sledge", x=3.0 * math.sin(w - 1.2), z=1.2 + .7 * abs(math.cos(w))); p.rot("Body", x=20, y=6 * math.sin(w - .3)); p.rot("Head", x=-17, y=-9 * math.sin(w - .2)); paws(p, -14)
    for i, n in enumerate(SNOW[:4]):
        u = (t / L + i / 4) % 1.; sd = 1 if i % 2 else -1
        if u < .55: v = u / .55; p.at(n, (sd * (8 + 5 * v), 10 + 26 * v, -2.4 + 13 * math.sin(math.pi * min(1, v * 1.05))))
        else: v = (u - .55) / .45; p.at(n, (sd * (13 - 5 * v), 36 - 26 * v, -5.5 + (3.1 * v ** 6)))
    return p
def eat(t):
    k = hold(t, 0, 1.2, .2, .25); n = math.sin(2 * math.pi * t / .24); p = Pose(); p.rot("Body", x=12 * k); p.rot("Head", x=(15 + 6 * n) * k); p.rot("Sledge", x=2.0 * k * n)
    for s, q in SD: p.rot("Arm" + q, x=(-30 + 10 * n * s) * k)
    p.rot("Quills", x=3 * k * n); blink(p, t, .4, .72); return p
def celebrate(t):
    """Bounces the sledge off the floor and lets go of it: paws up, one full turn, bump, bump."""
    p = Pose(); a = bump(t, .2, .92); b = bump(t, .94, 1.22); p.loc("Sledge", z=9 * a + 2.5 * b); p.rot("Sledge", z=360 * go(t, .18, .96), x=-12 * bump(t, .14, .5) + 8 * bump(t, .5, .92)); p.loc("Body", z=-1.0 * hold(t, 0, .22, .12, .06) + 5 * bump(t, .4, 1.0) - 1.2 * bump(t, .96, 1.16)); paws(p, -70 * hold(t, .3, 1.15, .12, .16), 26 * hold(t, .3, 1.15, .12, .16)); shut(p, hold(t, .3, 1.2, .08, .1)); p.rot("Quills", x=8 * ring(t, .94, 6, 6)); return p
def spawn(t):
    p = Pose(); u = lin(t, 0, .5); p.loc("Root", z=22 * (1 - u) ** 1.0 * (1 - u * u) + 0, y=16 * (1 - ease(lin(t, 0, .62)))); p.rot("Root", x=24 * (1 - go(t, .28, .55))); p.loc("Body", z=-1.6 * bump(t, .46, .7) + 1.2 * bump(t, .3, .5)); p.rot("Head", x=14 * bump(t, .46, .75)); p.rot("Quills", x=9 * ring(t, .5, 6, 6)); p.loc("Root", z=1.5 * bump(t, .52, .72)); return p
MOUND = ((-3.4, 0, .5), (3.6, -.6, .4), (0, 1.2, 2.2), (-6.8, 1, -.5), (7, .8, -.6))
def trick(t):
    """4.2 s."""
    p = Pose(); Y = -13.
    # 1 he shakes a heap of snow out in front of himself and pats it
    for i, n in enumerate(SNOW):
        u = lin(t, .08 + .05 * i, .42 + .05 * i); mx_, my, mz = MOUND[i]; goal = (mx_, Y + my, mz + .2)
        if u > 0:
            a = (0, -6, 16); q = tuple(m + (g - m) * u + (9 * math.sin(math.pi * u) if j == 2 else 0) for j, (m, g) in enumerate(zip(a, goal))); k = lin(t, .08 + .05 * i, .14 + .05 * i)
            hit = lin(t, 1.62, 2.2)                         # the runners burst it
            if hit > 0: sx = (mx_ / 7) or .3; q = (goal[0] + 17 * sx * hit, goal[1] + (6 - 14 * (i % 2)) * hit, goal[2] + 13 * math.sin(math.pi * hit) * (.6 + .1 * i) - 3.2 * hit ** 3)
            if t > 2.2: q = (q[0], q[1], q[2] - 4 * lin(t, 2.9, 3.5))
            p.at(n, q, (0, 0, 0), k)
    pat = hold(t, .5, .82, .1, .1); p.rot("Body", x=9 * pat); p.rot("Head", x=12 * pat); [p.rot("Arm" + n, x=-20 * pat + 16 * pat * math.sin(26 * t + (0 if s > 0 else math.pi))) for s, n in SD]
    # 2 backs up, rocks, 3 charges, 4 flies: the sledge loops under him, 5 belly-flop, 6 a sliding turn to face you
    back = go(t, .84, 1.18); fly = lin(t, 1.62, 2.42); ch = lin(t, 1.3, 1.62) ** 1.5; y = 17 * back - 21 * ch - 15 * fly + 19 * go(t, 2.42, 3.15); lift = 22 * math.sin(math.pi * fly) if fly < 1 else 0
    p.loc("Root", y=y, z=lift); p.rot("Sledge", x=-7 * bump(t, 1.12, 1.34)); wind = hold(t, 1.12, 1.34, .1, .06); p.rot("Body", x=-14 * wind + 24 * hold(t, 1.32, 1.7, .08, .1)); p.rot("Head", x=6 * wind - 18 * hold(t, 1.32, 1.7, .08, .1)); p.rot("Root", x=-20 * hold(t, 1.58, 1.95, .1, .3) + 16 * bump(t, 1.95, 2.44))
    loop = 360 * ease(lin(t, 1.70, 2.34)); free = hold(t, 1.70, 2.42, .16, .10); p.rot("Sledge", x=-loop); p.rot("Body", x=loop)       # he does not turn with it
    b = np.array([0, 2, 3.]) ; R = rotm(-loop, 0, 0); d = R.T @ b - b; p.loc("Body", y=d[1], z=d[2]); up_ = R.T @ np.array([0, 0, 13. * free]); p.loc("Body", y=up_[1], z=up_[2]); p.rot("Body", x=72 * free); p.rot("Head", x=-58 * free); paws(p, -58 * free, 30 * free)
    p.loc("Body", z=-2.0 * bump(t, 2.40, 2.62)); flat = hold(t, 2.36, 2.95, .06, .3); p.rot("Body", x=38 * flat); p.loc("Body", z=-1.5 * flat); paws(p, -34 * flat, 16 * flat); p.rot("Head", x=-32 * flat + 10 * bump(t, 2.42, 2.6)); p.loc("Sledge", z=1.6 * bump(t, 2.52, 2.7)); p.rot("Quills", x=11 * ring(t, 2.42, 6, 5))
    p.rot("Root", z=360 * go(t, 2.5, 3.2), y=-7 * bump(t, 2.5, 3.2)); H = hold(t, 3.25, 4.02, .16, .18); p.rot("Body", x=-9 * H); p.rot("Arm" + "L", x=-88 * H, y=-24 * H); p.rot("Head", y=-9 * H, x=-3 * H); shut(p, hold(t, 3.35, 3.85, .08, .08)); shut(p, hold(t, 2.3, 2.5, .05, .06)); p.rot("Head", z=20 * ring(t, 3.0, 4.5, 7)); return p
def reveal(t):
    """4 s: down the ramp from behind and above, swings side on, stops in a wall of spray, sits up, tosses his scarf, one paw up."""
    p = Pose(); u = lin(t, 0, .95); q = u ** 1.25; p.loc("Root", y=44 * (1 - q) - 0, z=33 * (1 - q) ** 1.7); slope = 40 * (1 - go(t, .45, .95)); p.rot("Root", x=slope)
    turn = go(t, .92, 1.25); back = go(t, 1.75, 2.15); slide = 1 - (1 - lin(t, .95, 1.5)) ** 2.2; p.loc("Root", y=-7 * slide * (1 - back)); p.rot("Root", z=-82 * turn * (1 - back)); edge = hold(t, .98, 1.6, .12, .22); p.rot("Sledge", y=-17 * edge); p.rot("Body", x=22 * (1 - go(t, .85, 1.1)), y=9 * edge); p.rot("Head", x=-20 * (1 - go(t, .85, 1.1)), z=52 * hold(t, 1.0, 2.0, .2, .3)); paws(p, -10 * (1 - turn))
    p.loc("Sledge", z=2.2 * bump(t, 1.5, 1.72) + 2.5 * edge); p.rot("Sledge", y=6 * ring(t, 1.55, 4, 7)); p.rot("Quills", x=10 * ring(t, 1.5, 6, 5))
    for i, n in enumerate(SNOW):                           # the spray goes up in a fan towards you and lies where it lands
        a = 1.02 + .055 * i; v = lin(t, a, a + .62); xx = (i - 2) * 9.0
        if v > 0: p.at(n, (xx * (.45 + .55 * v), -12 - 7 * v - 1.5 * (i % 2), .4 + (16 + 5 * (2 - abs(i - 2))) * math.sin(math.pi * v) ** 1.0 * (1 - .25 * v) + .8 * bump(t, a + .62, a + .78)), (0, 0, 0), min(1, v * 14))
    s = hold(t, 2.15, 2.6, .12, .16); p.rot("Head", y=15 * s * math.sin(24 * t), x=6 * s); p.rot("Body", y=5 * s * math.sin(24 * t - 1)); shut(p, hold(t, 2.12, 2.58, .06, .08))
    H = go(t, 2.62, 2.9); p.rot("Body", x=-10 * H, y=3 * H); p.rot("Head", x=-2 * H, y=-9 * H); p.rot("ArmL", x=-92 * H, y=(-26 - 12 * math.sin(14 * (t - 2.7)) * (1 - go(t, 3.3, 3.6))) * H); p.loc("Body", z=1.6 * bump(t, 2.62, 2.95)); shut(p, hold(t, 3.0, 3.3, .07, .08)); return p
TOL = (1 / 140, 2.4)
CLIPS = dict(Idle=dict(fn=idle, len=7.0, loop=True, fps=15, tol=(1 / 160, 2.0), wind=(120, 260, 30)), Walk=dict(fn=walk, len=.9, loop=True, fps=20, wind=(0, 350, 0)), Run=dict(fn=run, len=.7, loop=True, fps=20, wind=(0, 1500, 60), under=True, tol=(1 / 200, 1.6)), Eat=dict(fn=eat, len=1.2, loop=False, fps=20),
    Celebrate=dict(fn=celebrate, len=1.35, loop=False, fps=20), Spawn=dict(fn=spawn, len=.95, loop=False, fps=20), Trick=dict(fn=trick, len=4.2, loop=False, fps=20, tol=TOL, under=True), Reveal=dict(fn=reveal, len=4.0, loop=False, fps=20, tol=TOL))
CLIPS = slim(CLIPS)
HERO = ("Reveal", 3.9, -28, 10); ZOOM = .92; STAND = ("Idle", 0.)
STRIP = .62
