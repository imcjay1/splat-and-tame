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
    # themed prop on the plinth, front half (z 0..8)
    if v == "1":      # fire rate: blaster on a post with a crank wheel and a paint tank
        g.box(6, 6, 3, 10, 8, 7, "bark")                                   # mount block
        g.box(7, 8, 1, 9, 11, 7, "metal")                                  # body
        g.box(7, 10, 0, 9, 11, 1, "metal.shade")
        g.box(7, 8, 0, 9, 10, 1, "metal")                                  # barrel
        g.box(7, 11, 5, 9, 14, 7, "accent")                                # paint tank
        g.paint(region(g, 7, 12, 5, 9, 13, 7), "accent.light")
        g.box(5, 8, 3, 6, 11, 5, "gold")                                   # crank wheel
        g.box(4, 9, 3, 5, 10, 5, "gold")
        g.box(10, 8, 3, 11, 11, 5, "gold")
        g.box(9, 10, 3, 10, 12, 4, "bark.shade") if False else None
    elif v == "2":    # range: telescope on a tripod, aimed forward and up
        for dx, dz in ((-2, 0), (2, 0), (0, 3)):
            g.box(8 + dx - 0, 6, 3 + dz, 9 + dx, 10, 4 + dz, "wood")
        g.box(6, 10, 2, 10, 11, 6, "bark")
        for i in range(7):                                                  # tube rises to the front
            g.box(7, 11 + i // 2, 5 - i, 9, 13 + i // 2, 6 - i, "gold" if i % 3 else "gold.light")
        g.box(7, 14, 0, 9, 16, 1, "metal")
        g.box(7, 15, 0, 9, 16, 1, "window")                                 # lens
        g.box(7, 11, 5, 9, 13, 7, "metal")
        g.set(3, 6, 5, "stone") if False else None
        g.box(11, 6, 1, 13, 7, 3, "flower_a") if False else None
    elif v == "3":    # paint power: three buckets and a brush
        for (bx, bz, role) in ((3, 2, "accent"), (7, 1, "flower_a"), (10, 3, "flower_b")):
            g.chamfer_box(bx, 6, bz, bx + 4, 10, bz + 4, "metal", corner=1)
            g.box(bx + 1, 10, bz + 1, bx + 3, 11, bz + 3, role)
            g.paint(region(g, bx, 9, bz, bx + 4, 10, bz + 4) & g.is_("metal"), "metal.shade")
            g.paint(region(g, bx + 1, 10, bz + 1, bx + 3, 11, bz + 3), role)
            g.box(bx + 1, 11, bz + 1, bx + 2, 12, bz + 2, role + ".light") if False else None
        g.box(7, 10, 5, 8, 17, 6, "wood")                                   # brush leaning on the board
        g.box(7, 17, 5, 8, 19, 6, "accent")
        g.set(5, 6, 6, "accent")
        g.box(3, 6, 6, 5, 7, 8, "accent.light")                             # a puddle splat
        g.box(11, 6, 6, 14, 7, 7, "flower_a")
    else:             # pen space: model pen with a coop
        for (x, z) in ((3, 1), (11, 1), (3, 7), (11, 7)):
            g.box(x, 6, z, x + 2, 9, z + 2, "wood")
        for z in (1, 7):
            g.box(5, 7, z, 11, 8, z + 1, "wood.light")
            g.box(5, 8, z, 11, 9, z + 1, "wood")
        for x in (3, 11):
            g.box(x, 7, 3, x + 1, 8, 7, "wood.light")
        g.box(5, 6, 2, 11, 7, 7, "path")                                    # straw floor
        g.box(6, 7, 4, 10, 11, 8, "wood")                                   # coop
        g.box(5, 11, 3, 11, 12, 9, "roof")
        g.box(6, 12, 4, 10, 13, 8, "roof")
        g.box(7, 7, 4, 9, 10, 5, "bark.shade")                              # coop door
        g.box(2, 6, 5, 3, 8, 6, "accent") if False else None
        g.set(8, 6, 1, "flower_b")
    # wear
    moss(g, g.is_any("stone", "stone.light", "stone.shade") & (g.Y < 3), role="grass", chance=0.2, seed=6)
