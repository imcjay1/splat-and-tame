"""Bluff Pod (Meadow 15): a cloudberry cliff. A spring runs down its face for ever, islets drift round it, and its
grassy top lifts off, looks about and sets down with a thump."""
from _eggkit import *

META = meta(["Low", "Up", "Falls", "Islet"], budget=2000)


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=9.5, H=22, seam=13, bite=0, cut=0.45)
    chan = (np.abs(E.x) < 2.1) & (E.z < 0)
    if part == "Low":
        m = E.cut(part)
        band = ((g.Y + (E.sector(6) % 2)) // 3) % 4
        for i, role in enumerate(("rock", "soil.light", "rock.light", "rock.shade")):
            g.paint(m & (band == i), role)
        # ledges: every third course sticks out a voxel
        led = (E.rr <= E.prof + 1.1) & (E.rr > E.prof - 1) & ((g.Y % 6) == 5) & (g.Y < 12) & (E.sector(10) % 3 != 1)
        g.fill(led, "rock.light")
        front = chan & (E.z < -E.prof + 1.7)
        g.fill(front & (g.Y >= 2), None)
        wall = chan & (E.z < -E.prof + 3.3) & (E.z >= -E.prof + 1.7) & (g.Y < 13)
        g.fill(wall & (E.prof > 3), "rock.dark")
        # foam at the foot
        g.box(16, 0, 8, 24, 2, 13, "snow")
        g.box(17, 2, 9, 19, 3, 12, "snow.light")
        g.box(21, 2, 9, 24, 3, 12, "snow.light")
        E.inside(part)
    if part == "Up":
        m = E.cut(part)
        g.paint(m, "grass")
        g.paint(m & (g.Y > 17), "grass.light")
        g.paint(m & (g.Y < 15) & (E.sector(14) % 3 != 0), "rock.light")
        g.paint(m & (g.Y == 13), "rock")
        lip = (E.rr <= E.prof + 1.2) & (E.rr > E.prof - 1) & (g.Y >= 15) & (g.Y < 17)
        g.fill(lip, "grass")
        # the spring: a stone mouth over the falls
        g.box(16, 13, 8, 24, 17, 12, "rock.light")
        g.box(18, 13, 8, 22, 15, 11, None)
        g.box(16, 17, 8, 24, 18, 12, "grass.light")
        # cloudberry bush
        ball(g, 22, 21, 22, 4.2, "leaf", "leaf.light", "leaf.shade")
        ball(g, 17, 20, 20, 3.0, "leaf", "leaf.light")
        for x, y, z in ((22, 24, 18), (25, 22, 20), (19, 22, 17), (20, 25, 22), (24, 21, 25), (15, 21, 19), (17, 22, 23)):
            g.box(x, y, z, x + 2, y + 2, z + 2, "orange")
            g.box(x, y + 1, z, x + 1, y + 2, z + 1, "orange.light")
        E.inside(part)
    if part == "Falls":
        # a repeating strip: slides down 4 voxels and starts again; its ends hide in the mouth and in the podium
        g.box(18, 0, 10, 22, 18, 11, "water")
        for y in range(0, 18):
            k = y % 4
            if k == 0:
                g.box(18, y, 10, 20, y + 1, 11, "water.light")
            if k == 2:
                g.box(20, y, 10, 22, y + 1, 11, "water.light")
            if k == 3:
                g.box(19, y, 10, 21, y + 1, 11, "water.shade")
    if part == "Islet":
        disc(g, 20, 6, 3, 14, 16, "grass")
        disc(g, 20, 6, 2.6, 12, 14, "soil")
        disc(g, 20, 6, 1.6, 10, 12, "rock")
        g.box(19, 16, 5, 21, 18, 7, "orange")
        g.box(18, 16, 7, 19, 17, 8, "flower_a")
        g.box(19, 18, 5, 20, 19, 6, "leaf.light")
