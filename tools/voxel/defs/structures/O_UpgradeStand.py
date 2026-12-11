"""O_UpgradeStand_1..4: walk-up upgrade stand housings. Shared body: stone plinth (the old 6 x 6 x 3 base), two posts
and a wide sign board at the back (+Z) whose blank plate faces +Z (SurfaceGui Face = Back), a crest icon on top, and a
themed prop on the plinth. 1 = Fire Rate (blaster with a crank), 2 = Range (telescope on a tripod), 3 = Paint Power
(paint buckets and a brush), 4 = Pen Space (a model pen with a coop). Footprint 8 x 6 studs, 12 studs tall with the crest.
The plate face is flush with the +Z bounding face. Anchor = bottom centre; front faces -Z, sign faces +Z."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_UpgradeStand",
    "category": "prop",
    "tags": ["stand", "interactable", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (16, 24, 12),
    "budget": 1100,
    "variants": {"1": {}, "2": {}, "3": {}, "4": {}},
    "sockets": {"plateBack": {"face": "Back", "sizeStuds": [7, 4], "centreStuds": [0, 7, 3.0],
                              "note": "plate flush with the +Z bounding face; SurfaceGui Face = Back"},
                "standOn": "the 6 x 6 stud plinth, centred; the plinth top is 3 studs up"},
}

ICONS = {
    "1": ["#.#.#", ".###.", "##.##", ".###.", "#.#.#"],
    "2": ["#####", "#...#", "#.#.#", "#...#", "#####"],
    "3": ["..#..", ".###.", "#####", "#####", ".###."],
    "4": [".#.#.", "#####", "#####", ".###.", "..#.."],
}


def bitmap(g, rows, x0, y0, z0, z1, role):
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch == "#":
                g.box(x0 + i, y0 + len(rows) - 1 - j, z0, x0 + i + 1, y0 + len(rows) - j, z1, role)


def build(g, ctx):
    W, Hh, D = g.shape
    v = ctx.params["variant"]
    # plinth: 12 x 12 voxels centred in the 16 wide grid, 6 voxels (3 studs) high, stepped
    g.chamfer_box(2, 0, 0, 14, 2, D, "stone", corner=2)
    g.chamfer_box(2, 2, 0, 14, 6, D, "stone", corner=1)
    g.box(1, 5, 0, 15, 6, D, "stone.light")
    ashlar(g, g.is_("stone"), course=2, lens=(4, 5, 3), seed=2, joint_chance=0.5)
    g.paint(region(g, 1, 5, 0, 15, 6, D) & g.is_("stone.light"), "stone.light")
    g.paint(g.is_any("stone") & (g.Y < 1), "stone.shade")
    # sign: posts and board
    for px in (1, 12):
        g.box(px, 6, 7, px + 3, 17, 11, "wood")
        g.box(px - 0, 6, 7, px + 3, 8, 11, "bark")
    g.box(0, 10, 10, W, 19, 12, "wood")                                   # board 8 x 4.5 studs, 1 stud thick
    ring = ((g.X < 1) | (g.X >= W - 1) | (g.Y < 11) | (g.Y >= 18)) & region(g, 0, 10, 10, W, 19, 12)
    g.paint(ring, "bark")
    g.paint(region(g, 1, 11, 11, W - 1, 18, 12), "wood.shade")            # board body behind the plate
    g.paint(region(g, 1, 11, 11, W - 1, 18, 12), "wood.shade")
    g.box(1, 11, 11, W - 1, 18, 12, "trim")                                # plate: blank cream face, flush with +Z
    g.paint(region(g, 0, 10, 10, W, 19, 11), "bark")                       # front (-Z) of the board
    g.paint(region(g, 0, 19, 10, W, 20, 12), "bark.light")
    boards_x(g, g.is_("wood") & (g.Y < 17) & (g.Z < 11) & (g.Y > 6), width=1, seed=3, grain=0.0)
    # crest icon above the board
    bitmap(g, ICONS[v], 5, 19, 10, 12, "gold")
    g.paint(region(g, 5, 19, 10, 10, 24, 11), "gold.shade")
    # themed prop on the plinth, front half (z 0..8). v2: chunky, 2-3 voxel minimum features, up to y 22,
    # saturated colours so the silhouette reads from 20 studs.
    if v == "1":      # fire rate: a giant blaster with a paint tank dome and a crank wheel
        g.chamfer_box(4, 6, 1, 12, 9, 8, "bark", corner=1)                  # stand block
        g.chamfer_box(3, 9, 1, 13, 15, 8, "metal", corner=1)                # blaster body
        g.box(5, 11, 0, 11, 14, 1, "metal.shade")                           # muzzle collar
        g.box(6, 12, 0, 10, 13, 1, "glow")                                  # muzzle glow
        g.chamfer_box(4, 15, 2, 12, 21, 7, "accent", corner=2)              # paint tank dome
        g.box(5, 21, 3, 11, 22, 6, "accent.light")
        g.paint(region(g, 4, 17, 2, 12, 19, 7) & g.is_("accent"), "accent.light")
        g.box(1, 9, 3, 3, 15, 7, "gold")                                    # crank wheel (left)
        g.box(0, 11, 3, 1, 13, 7, "gold")
        g.box(13, 9, 3, 15, 15, 7, "gold")                                  # and right
        g.box(15, 11, 3, 16, 13, 7, "gold")
        g.paint(region(g, 1, 11, 3, 3, 13, 7) | region(g, 13, 11, 3, 15, 13, 7), "gold.shade")
        g.box(6, 15, 1, 10, 17, 2, "metal.shade")                           # sight
    elif v == "2":    # range: a big brass telescope on a stout tripod, tube aimed forward and up
        for (x, z) in ((4, 4), (10, 4), (7, 0)):
            g.box(x, 6, z, x + 2, 12, z + 2, "wood")
        g.box(3, 12, 1, 13, 14, 7, "bark")                                  # tripod head
        for i in range(10):                                                 # tube, 4 x 4 section rising to the front
            y = 14 + i * 8 // 10
            z = 6 - i * 6 // 10
            role = "metal" if i in (2, 6) else ("gold" if i % 2 else "gold.light")
            g.box(6, y, z, 10, y + 4, z + 2, role)
        g.box(5, 20, 0, 11, 24, 2, "metal") if False else None
        g.box(5, 19, 0, 11, 23, 2, "metal")                                 # lens barrel
        g.box(6, 20, 0, 10, 22, 1, "window")                                # lens
        g.box(5, 13, 5, 11, 18, 9, "gold")                                  # eyepiece housing at the back
        g.box(6, 18, 6, 10, 20, 8, "metal")
    elif v == "3":    # paint power: three big buckets overflowing, and a giant brush
        for (bx, bz, role) in ((1, 1, "accent"), (9, 1, "flower_a"), (5, 5, "flower_b")):
            g.chamfer_box(bx, 6, bz, bx + 6, 12, bz + 6, "metal", corner=1)
            g.paint(region(g, bx, 6, bz, bx + 6, 7, bz + 6) & g.is_any("metal"), "metal.shade")
            g.paint(region(g, bx, 9, bz, bx + 6, 10, bz + 6) & g.is_any("metal"), "metal.shade")
            g.box(bx + 1, 12, bz + 1, bx + 5, 13, bz + 5, role)             # paint surface, proud of the rim
            g.box(bx + 2, 13, bz + 2, bx + 4, 14, bz + 4, role + ".light") if False else None
            g.box(bx, 10, bz - 1 if bz > 1 else bz, bx + 2, 12, bz + 1, role) if False else None
            g.box(bx + 5, 7, bz + 1, bx + 6, 12, bz + 3, role)              # drip down the side
        g.box(7, 13, 6, 9, 19, 8, "wood")                                   # giant brush handle
        g.box(6, 19, 5, 10, 22, 9, "accent")                                # bristles
        g.box(6, 22, 5, 10, 23, 9, "accent.light")
        g.box(7, 17, 5, 9, 19, 9, "metal")                                  # ferrule
    else:             # pen space: model pen, chunky coop with a tall roof and a flag
        for (x, z) in ((1, 0), (13, 0), (1, 7), (13, 7)):
            g.box(x, 6, z, x + 2, 12, z + 2, "wood")
            g.box(x, 12, z, x + 2, 13, z + 2, "wood.light")
        for z in (0, 7):
            g.box(3, 8, z, 13, 9, z + 2, "wood.light")
            g.box(3, 10, z, 13, 11, z + 2, "wood")
        for x in (1, 13):
            g.box(x, 8, 2, x + 2, 9, 7, "wood.light")
            g.box(x, 10, 2, x + 2, 11, 7, "wood")
        g.box(3, 6, 2, 13, 7, 7, "path")                                    # straw floor
        g.chamfer_box(5, 7, 3, 11, 15, 9, "wood", corner=1)                 # coop
        g.box(7, 7, 3, 9, 12, 4, "bark.shade")                              # coop door
        g.box(4, 15, 2, 12, 17, 10, "roof")
        g.box(5, 17, 3, 11, 19, 9, "roof")
        g.box(6, 19, 4, 10, 20, 8, "roof.light")
        g.box(7, 20, 5, 8, 24, 6, "bark")                                   # flagpole
        g.box(8, 21, 5, 11, 23, 6, "flower_b")                              # pennant
        g.box(3, 7, 5, 4, 8, 6, "cloth")                                    # an egg in the pen
    # wear
    moss(g, g.is_any("stone", "stone.light", "stone.shade") & (g.Y < 3), role="grass", chance=0.2, seed=6)
