"""Storm upgrade stands: a slate plinth carrying a dark metal sign board, no Neon. Same footprint and socket convention
as O_UpgradeStand: 6 x 6 stud plinth 3 studs high, plate flush on the +Z face, front faces -Z. Each variant reads as its
upgrade from the front, in Config.Upgrades standOrder, with its own trim colour, a crest painted on the board above the
prop and a chunky storm-made prop on the plinth:
  A Fire Rate   (yellow trim) a crank-fed storm blaster with a teal paint cell, muzzle forward
  B Range       (teal trim)   a brass telescope on a tripod, aimed forward and up
  C Paint Power (gold trim)   three paint pails, yellow, teal and white, and a big brush
  D Pen Space   (pale trim)   a little fenced pen with a slate-roofed coop and an egg
v3 had A to C differing only in trim, and A stood twice on every outpost."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_UpgradeStandStorm", "category": "prop", "tags": ["stand", "interactable", "solid", "storm"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (16, 24, 12), "budget": 1100, "sockets": {"plateBack": {"face": "Back", "sizeStuds": [7, 4], "centreStuds": [0, 7, 3.0], "note": "plate flush with the +Z bounding face; SurfaceGui Face = Back"}, "standOn": "the 6 x 6 stud plinth, centred; the plinth top is 3 studs up"},
    "variants": {"A": {"t": "accent", "u": "fire"}, "B": {"t": "accent2", "u": "range"},
                 "C": {"t": "gold", "u": "paint"}, "D": {"t": "trim", "u": "pen"}},
}

# crests, 5 x 5, painted on the front of the board above the prop (row 0 is the top)
CREST = {
    "fire": ["#.#.#", ".###.", "##.##", ".###.", "#.#.#"],    # burst
    "range": ["#####", "#...#", "#.#.#", "#...#", "#####"],   # target
    "paint": ["..#..", ".###.", "#####", "#####", ".###."],   # drop
    "pen": [".#.#.", "#####", "#####", ".###.", "..#.."],     # heart
}


def crest(g, rows, x0, y0, role):
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch == "#":
                g.box(x0 + i, y0 + len(rows) - 1 - j, 9, x0 + i + 1, y0 + len(rows) - j, 10, role)


def build(g, ctx):
    t, u = ctx.params["t"], ctx.params["u"]
    g.chamfer_box(2, 0, 0, 14, 6, 12, "rock", corner=2)
    g.chamfer_box(3, 6, 1, 13, 8, 11, "stone", corner=1)
    g.paint(g.exposed_top() & g.is_("stone"), "stone.light")
    g.box(2, 8, 9, 14, 24, 12, "metal.shade")                        # back panel
    g.box(1, 9, 10, 15, 19, 12, "metal")
    g.box(2, 10, 11, 14, 18, 12, "metal.shade")                      # plate area (flush on +Z)
    g.box(1, 19, 10, 15, 20, 12, t)
    g.box(1, 9, 10, 15, 10, 12, t)
    g.box(1, 9, 10, 2, 19, 12, t); g.box(14, 9, 10, 15, 19, 12, t)
    g.box(2, 23, 9, 14, 24, 12, t)                                   # trim cap on the panel
    crest(g, CREST[u], 5, 18, t)                                     # rows y 18..22, above every prop
    for x in (3, 12):
        g.box(x, 8, 9, x + 1, 11, 10, "rock.light")
    # the upgrade prop on the plinth, front half (z 1..9), under y 18 so the crest shows; 2-voxel minimum features
    # so it reads from 20 studs
    if u == "fire":
        g.chamfer_box(5, 8, 3, 11, 10, 8, "bark", corner=1)              # cradle
        g.chamfer_box(4, 10, 1, 12, 14, 8, "metal", corner=1)            # blaster body
        g.box(6, 11, 0, 10, 13, 1, "metal.shade")                        # muzzle
        g.box(7, 11, 0, 9, 13, 1, "accent")                              # painted bore
        g.chamfer_box(5, 14, 3, 11, 17, 8, "accent2", corner=1)          # paint cell on top
        g.box(6, 17, 4, 10, 18, 7, "metal.light")
        for x0 in (2, 12):                                               # crank wheels
            g.box(x0, 10, 3, x0 + 2, 14, 7, "accent")
            g.box(x0, 11, 4, x0 + 2, 13, 6, "metal.shade")
    elif u == "range":
        for (x, z) in ((4, 5), (10, 5), (7, 1)):                         # tripod legs
            g.box(x, 8, z, x + 2, 11, z + 2, "wood")
        g.box(4, 11, 2, 12, 13, 7, "bark")                               # tripod head
        for i in range(8):                                               # tube rising toward the front
            y, z = 13 + i * 2 // 8, 7 - i * 6 // 8
            g.box(6, y, z, 10, y + 3, z + 2, "metal" if i in (0, 4) else "gold")
        g.box(5, 13, 0, 11, 17, 2, "metal")                              # lens barrel
        g.box(6, 14, 0, 10, 16, 1, "window")                             # lens
        g.box(6, 12, 6, 10, 15, 9, "accent2")                            # eyepiece housing
    elif u == "paint":
        for (bx, bz, role) in ((2, 1, "accent"), (9, 1, "accent2"), (5, 5, "trim")):
            g.chamfer_box(bx, 8, bz, bx + 5, 13, bz + 4, "metal", corner=1)
            g.box(bx, 10, bz, bx + 5, 11, bz + 4, "metal.shade")
            g.box(bx + 1, 13, bz + 1, bx + 4, 14, bz + 3, role)          # paint, proud of the rim
            g.box(bx + 4, 9, bz + 1, bx + 5, 13, bz + 2, role)           # drip down the side
        g.box(11, 8, 6, 15, 11, 8, "wood")                               # brush lying at the pails' foot
        g.box(9, 8, 5, 11, 11, 9, "metal")                               # ferrule
        g.box(6, 8, 5, 9, 11, 9, "accent")                               # bristles, loaded with paint
    else:
        for (x, z) in ((2, 1), (12, 1), (2, 7), (12, 7)):                # pen posts
            g.box(x, 8, z, x + 2, 13, z + 2, "wood")
        for z in (1, 7):                                                 # rails
            g.box(4, 10, z, 12, 11, z + 1, "wood")
        for x in (2, 12):
            g.box(x, 10, 3, x + 2, 11, 7, "wood")
        g.box(4, 8, 3, 12, 9, 7, "path")                                 # straw floor
        g.chamfer_box(5, 9, 3, 11, 13, 8, "wood", corner=1)              # coop
        g.box(7, 9, 2, 9, 12, 3, "bark")                                 # coop door
        g.box(4, 13, 2, 12, 15, 9, "roof")                               # slate roof
        g.box(5, 15, 3, 11, 16, 8, "roof")
        g.box(6, 16, 4, 10, 17, 7, "accent2")                            # ridge
        g.box(3, 8, 1, 5, 11, 3, "trim")                                 # an egg in the pen
