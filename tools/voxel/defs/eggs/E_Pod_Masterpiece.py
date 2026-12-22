"""Masterpiece Pod (Robux store): a round walnut pod in a carved gold frame, canvas shut across the front. A gloved hand
with a brush keeps touching it up; in the hatch it signs the canvas, the canvas tears, and the animal steps out."""
from _eggkit import *

META = meta(["Body", "Frame", "Canvas_L", "Canvas_R", "Brush"], budget=2800)
CY = 12


def build(g, ctx):
    part = ctx.params["part"]
    X, Y, Z = g.X + .5 - 20, g.Y + .5 - CY, g.Z + .5
    if part == "Body":
        E = Egg(g, R=9, H=22, belly=0.46, tip=0.5, seam=0, bite=0)
        m = E.shell
        g.fill(m, "bark")
        g.paint(m & (E.sector(16) % 2 == 0), "choc.light")
        g.paint(m & (g.Y > 17), "bark.light")
        for y in (3, 11, 18):
            b = (E.r <= E.prof + 0.7) & (E.r > E.prof - 1.2) & (g.Y >= y) & (g.Y < y + 2)
            g.fill(b, "gold")
            g.paint(b & (g.Y == y), "gold.shade")
        E.inside("Low", "ink")
        # the front is open behind the canvas
        g.fill((np.abs(X) < 6.6) & (np.abs(Y) < 7.6) & (Z < 18), None)
        disc(g, 20, 20, 6, 0, 1, "gold.shade")
        g.box(17, 21, 17, 23, 23, 23, "gold")
        ball(g, 20, 24, 20, 2.2, "berry", "berry.light")
    if part == "Frame":
        ax, ay = np.abs(X), np.abs(Y)
        d = np.maximum(ax - 7.0, ay - 8.0)  # distance out from the opening
        on = (d > 0) & (d <= 4.1)
        for lo, hi, z0, z1, role in ((0, 1.1, 11, 14, "choc.light"), (1, 2.1, 10, 14, "gold.light"), (2, 3.1, 10, 14, "gold"), (3, 4.2, 11, 14, "gold.shade")):
            g.fill(on & (d > lo) & (d <= hi) & (g.Z >= z0) & (g.Z < z1), role)
        # carving: leaves along each side
        t = np.where(ax - 7.0 > ay - 8.0, ay, ax)
        g.fill(on & (d > 1.2) & (d < 3) & (np.floor(t / 2).astype(int) % 2 == 0) & (g.Z == 9) & (t > 1.5) & (t < 9), "gold.light")
        for sx in (-1, 1):  # corner scrolls
            for sy in (-1, 1):
                cx, cy = 20 + sx * 10, CY + sy * 11
                ball(g, cx, cy, 11.5, 3.0, "gold", "gold.light", "gold.shade")
                g.fill((np.abs(g.X + .5 - cx) < 1.1) & (np.abs(g.Y + .5 - cy) < 1.1) & (g.Z == 8), "berry" if sx * sy > 0 else "leaf_alt")
        # the crest: a gold splat with a gem
        for x, y, r in ((20, 25.5, 3.0), (16.6, 24.4, 1.8), (23.4, 24.4, 1.8), (17.6, 28.2, 1.4), (22.4, 28.2, 1.4), (20, 29.6, 1.4)):
            g.fill(((g.X + .5 - x) ** 2 + (g.Y + .5 - y) ** 2 <= r * r) & (g.Z >= 10) & (g.Z < 13), "gold.light")
        g.box(19, 24, 9, 21, 27, 11, "accent")
        g.set(19, 26, 9, "accent.light")
        # wet paint left on the frame: the signature of this world
        for x, y, h, role in ((9, 9, 4, "accent"), (10, 8, 3, "accent"), (30, 17, 5, "leaf_alt"), (29, 19, 3, "leaf_alt"), (13, 1, 3, "sky")):
            g.box(x, y, 9, x + 1, y + h, 11, role)
    if part in ("Canvas_L", "Canvas_R"):
        left = part == "Canvas_L"
        # a torn edge down the middle: teeth of the two halves fit into each other
        tooth = np.array([0, 1, 2, 1, 0, -1, -2, -1])[(g.Y // 1) % 8] * 0.6
        side = (X < tooth) if left else (X >= tooth)
        m = (np.abs(X) < 7) & (np.abs(Y) < 8) & (g.Z == 12) & side
        g.fill(m, "trim.light")
        # one big wet splat on bare canvas, lit from the left. It says nothing about who is inside
        r = np.sqrt(X * X + (Y - 0.5) ** 2)
        a = np.arctan2(Y - 0.5, X)
        edge = 4.2 + 1.5 * np.cos(a * 5 + 0.9) + 0.5 * np.cos(a * 3)
        g.paint(m & (r < edge), "accent")
        g.paint(m & (r < edge) & (r > edge - 1.6) & (X + Y < -1.5), "accent.shade")
        g.paint(m & (np.sqrt((X + 1.5) ** 2 + (Y - 2.2) ** 2) < 1.5), "accent.light")
        for x, y, h in ((-3, -6, 3), (2, -7, 4)):  # and it ran
            g.paint(m & (np.floor(X) == x) & (Y > y) & (Y < y + h), "accent")
        for x, y, role in ((-6, 5, "cloth2.shade"), (5, 6, "leaf_alt"), (5, -4, "cloth2.shade"), (-6, -3, "leaf_alt")):
            g.paint(m & (np.abs(X - x) < 1.1) & (np.abs(Y - y) < 1.1), role)
    if part == "Brush":
        bx, bz = 34, 8  # upright, bristles down; the game holds it at an angle
        g.box(bx - 1, 9, bz - 1, bx + 1, 11, bz + 1, "gold.light")
        g.box(bx - 2, 11, bz - 1, bx + 2, 14, bz + 1, "gold")
        g.box(bx - 1, 11, bz - 2, bx + 1, 14, bz + 2, "gold")
        g.box(bx - 2, 14, bz - 1, bx + 2, 16, bz + 1, "metal.light")
        g.box(bx - 1, 16, bz - 1, bx + 1, 28, bz + 1, "berry")
        g.box(bx - 1, 26, bz - 1, bx + 1, 28, bz + 1, "trim.light")
        # the glove: a fat white mitt round the handle, thumb in front, a frilled cuff
        g.box(bx - 3, 17, bz - 2, bx + 3, 22, bz + 3, "snow")
        g.box(bx - 3, 21, bz - 2, bx + 3, 22, bz + 3, "snow.light")
        for y in (18, 20):
            g.box(bx - 3, y, bz - 3, bx + 2, y + 1, bz - 2, "snow.light")
        g.box(bx + 2, 19, bz - 3, bx + 4, 23, bz - 1, "snow.light")
        g.box(bx - 2, 18, bz + 3, bx + 2, 21, bz + 5, "accent")
        g.box(bx - 3, 17, bz + 5, bx + 3, 22, bz + 6, "accent.light")
