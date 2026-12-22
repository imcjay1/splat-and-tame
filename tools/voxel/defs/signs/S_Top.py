"""S_Top_*: the TOP PLAYERS sign on the three leaderboard frames: the words on a beam, a podium on the beam, a crown
nobody keeps. Moving: Step1, Step2, Step3, Crown, two Flags. S_Top_Back (the painted back of a leaderboard frame) and
the three medals (MedalCoin, MedalPaint, MedalReb) belong here too."""
import numpy as np

from _sign import art, canvas, disc, finish, grow, lettering, slab

M = {"tags": ["sign", "exempt-span", "floating"], "collision": "none", "palettes": ["hub"]}
STEP = {1: 16, 2: 12, 3: 9}  # voxels tall; the bottom 2 sit in the platform
MEDAL = {"meta": {"size": (12, 12, 4), "budget": 420}}
META = {"name": "S_Top", "size": (92, 24, 12), "budget": 2600, **M, "variants": {
    "Sign": {}, **{f"Step{n}": {"n": n, "meta": {"size": (12, h, 10), "budget": 300}} for n, h in STEP.items()},
    "Crown": {"meta": {"size": (12, 9, 12), "budget": 420}},
    "Flag": {"meta": {"size": (10, 8, 2), "budget": 120}},
    "Back": {"meta": {"size": (24, 26, 2), "budget": 700}},
    "MedalCoin": dict(MEDAL, medal="coin"), "MedalPaint": dict(MEDAL, medal="paint"), "MedalReb": dict({"meta": dict(MEDAL["meta"], budget=460)}, medal="reb")}}


def sign(g):
    # feet on the frames, a beam, the words in front of it
    for u in (4, 43, 82):
        g.box(u, 0, 4, u + 6, 4, 11, "stone"); g.box(u, 3, 4, u + 6, 4, 11, "stone.light")
    g.box(1, 4, 6, 91, 8, 11, "roof"); g.box(1, 7, 6, 91, 8, 11, "roof.light")
    lettering(g, [("TOP", 9, 7), ("PLAYERS", 34, 7)], z=1, fill="trim", lit="snow", low="cloth2", edge="gold", edge_lit="gold.light", depth=(2, 2, 3))
    # the platform the podium stands on
    g.box(24, 18, 3, 68, 20, 12, "bark"); g.box(24, 19, 3, 68, 20, 12, "wood.light")
    for u in (26, 62):
        g.box(u, 16, 7, u + 4, 18, 11, "bark")
    for u in (2, 87):  # flag poles
        g.box(u, 8, 7, u + 3, 24, 10, "snow"); g.box(u, 22, 7, u + 3, 24, 10, "gold")


NUM = {1: [".##.", "###.", ".##.", ".##.", "####"], 2: ["###.", "..##", ".##.", "##..", "####"], 3: ["####", "..##", ".###", "..##", "####"]}
ROLE = {1: "gold", 2: "cloud_grey", 3: "orange"}


def step(g, n):
    r = ROLE[n]
    h = g.H
    g.box(0, 0, 0, 12, h, 10, r); g.box(0, h - 1, 0, 12, h, 10, r + ".light"); g.box(0, 0, 0, 12, 1, 10, r + ".shade")
    g.box(0, 1, 0, 1, h - 1, 1, r + ".light")
    rows = NUM[n]
    m = canvas(g)
    for i, row in enumerate(rows):
        for j, ch in enumerate(row):
            if ch == "#":
                m[4 + j, h - 3 - i] = True
    slab(g, m, 0, 1, "ink", only_empty=False)


def crown(g):
    # square like everything here: a band with stones, four corner points and four between, a velvet cushion
    g.box(0, 0, 0, 12, 3, 12, "gold"); g.box(0, 1, 0, 12, 2, 12, "gold.light"); g.box(0, 0, 0, 12, 1, 12, "gold.shade")
    for a in (0, 5, 10):
        for b in (0, 5, 10):
            if (a, b) != (5, 5):
                h = 8 if a == 5 or b == 5 else 7
                g.box(a, 3, b, a + 2, h, b + 2, "gold"); g.box(a, h - 1, b, a + 2, h, b + 2, "gold.light")
                g.box(a - 1, 3, b, a + 3, 5, b + 2, "gold") if b in (0, 10) else g.box(a, 3, b - 1, a + 2, 5, b + 3, "gold")
    g.box(2, 0, 2, 10, 5, 10, "jelly"); g.box(3, 5, 3, 9, 6, 9, "jelly.light")
    for u, r in ((1, "jelly_lime"), (5, "berry"), (9, "jelly_blue")):
        g.box(u, 1, 0, u + 2, 3, 1, r)


def flag(g):
    art(g, ["BBBBBBBBBB", "BBBBBBBBB.", "BBWWBBBB..", "BBWWBBB...", "BBBBBBB...", "BBBBBBBB..", "BBBBBBBBB.", "BBBBBBBBBB"], 0, 0, 0, 1, {"B": "jelly", "W": "snow"})
    art(g, ["BBBBBBBBBB", "BBBBBBBBB.", "BBBBBBBB..", "BBBBBBB...", "BBBBBBB...", "BBBBBBBB..", "BBBBBBBBB.", "BBBBBBBBBB"], 0, 0, 1, 2, {"B": "jelly.shade"})


def back(g):
    # planks, and a podium with a big star painted on them: what the frame shows while there are no scores yet
    g.box(0, 0, 0, 24, 26, 2, "roof"); g.box(0, 20, 0, 24, 21, 1, "gold")
    for y in range(0, 26, 5):
        g.box(0, y, 0, 24, y + 1, 1, "roof.shade")
    for u, h, r in ((3, 5, "cloud_grey"), (9, 8, "gold"), (15, 3, "orange")):
        g.box(u, 1, 0, u + 6, 1 + h, 1, r); g.box(u, h, 0, u + 6, h + 1, 1, r + ".light")
    art(g, ["...WW...", "...WW...", "WWWWWWWW", ".WWWWWW.", "..WWWW..", ".WW..WW."], 8, 12, 0, 1, {"W": "snow"})


def medal(g, kind):
    disc(g, 6, 6, 6.1, 0, 4, "ink"); disc(g, 6, 6, 5.2, 0, 4, {"coin": "gold", "paint": "jelly_blue", "reb": "jelly_lime"}[kind])
    rows = {"coin": ["..##..", ".####.", "##..##", "##..##", ".####.", "..##.."], "paint": ["..##..", "..##..", ".####.", "######", "######", ".####."],
            "reb": ["..##.#", ".#..##", "#..###", "###..#", "##..#.", "#.##.."]}[kind]
    m = canvas(g)
    for i, row in enumerate(rows):
        for j, ch in enumerate(row):
            m[3 + j, 8 - i] = ch == "#"
    slab(g, m, 0, 1, "ink" if kind == "coin" else "snow", only_empty=False); slab(g, m, 3, 4, "ink" if kind == "coin" else "snow", only_empty=False)


def build(g, ctx):
    p = ctx.params
    if "n" in p:
        step(g, p["n"])
    elif "medal" in p:
        medal(g, p["medal"])
    else:
        globals()[p["variant"].lower()](g)
    finish(g)
