"""Where every piece of a hub sign sits and what it turns about: the one source, written out as
src/Shared/Boards/SignSpec.luau (python3 tools/voxel/defs/signs/_spec.py). The Studio tool places from it, the client
moves by it, the filmstrips draw it.

Reader's frame of a sign (studs): +x to the reader's right, +y up, +z towards the reader. Its origin is the bottom centre
of the sign's main piece. A part: p = where the piece's own bottom centre goes, j = its joint, r = how its joint's frame
is turned (degrees, x then y then z), up = the part that carries it, hide = not drawn at rest."""
from __future__ import annotations

import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
OUT = os.path.join(REPO, "src", "Shared", "Boards", "SignSpec.luau")


def dims(kid):
    """(W, H, D, voxel) of a piece, from its def."""
    import importlib
    stem, var = kid.rsplit("_", 1)
    m = importlib.import_module(stem).META
    meta = dict(m, **m["variants"][var].get("meta", {}))
    return (*meta["size"], meta.get("voxel", 0.5))


class Sign:
    def __init__(self, main, pos, yaw, radius, cost, period, sparks=None):
        self.W, self.H, self.D, self.v = dims(main)
        self.main, self.pos, self.yaw, self.radius, self.cost, self.period = main, pos, yaw, radius, cost, period
        self.parts = {}
        self.add("Main", main, still=True)

    def pt(self, u, y, z):
        """A voxel point of the main piece in studs of the reader's frame."""
        return ((u - self.W / 2) * self.v, y * self.v, (self.D / 2 - z) * self.v)

    def add(self, name, kit, at=None, hold=None, r=(0, 0, 0), up=None, hide=False, still=False):
        """at: the joint, a voxel point (u, y, z) of the main piece. hold: the piece's own voxel point that sits there
        (default: its bottom centre)."""
        w, h, d, v = dims(kit)
        j = self.pt(*at) if at else (0, 0, 0)
        hu, hy, hz = hold if hold else (w / 2, 0, d / 2)
        off = (-(hu - w / 2) * v, -hy * v, -(d / 2 - hz) * v)  # piece origin from the joint, in the joint's frame
        self.parts[name] = dict(kit=kit, j=j, o=off, r=r, up=up, hide=hide, still=still)
        return self


def signs():
    S = {}
    # ---------------------------------------------------------------- Puffmeadow
    s = Sign("S_Meadow_Sign", (0, 29.5, -172), 180, 260, 3, 12)
    f = (44, 25, 3.2)
    for i in range(6):
        s.add(f"Petal{i + 1}", "S_Meadow_Petal", (f[0], f[1], f[2] + 1), (4, -2.2, 2), r=(0, 0, 60 * i))
    s.add("Heart", "S_Meadow_Heart", f, (4, 4, 2))
    s.add("LeafR", "S_Meadow_Leaf", (45, 16, 4), (1, 3, 2))
    s.add("LeafL", "S_Meadow_Leaf", (43, 16, 4), (1, 3, 2), r=(0, 180, 0))
    s.add("VineL", "S_Meadow_Vine", (4, 4, 6), (2.5, 16, 2))
    s.add("VineR", "S_Meadow_Vine", (52, 4, 6), (2.5, 16, 2))
    s.add("Bee", "S_Meadow_Bee", (44, 26, -0.5), (9, 6, 5))
    s.add("WingL", "S_Meadow_Wing", (44, 28.4, 1), (3, 0, 1), up="Bee", r=(0, 0, 0))
    s.add("WingR", "S_Meadow_Wing", (44, 28.4, -2), (3, 0, 1), up="Bee", r=(0, 0, 0))
    S["Meadow"] = s
    # ---------------------------------------------------------------- Sugar Shelf
    s = Sign("S_Candy_Sign", (172, 29.5, 22), 90, 260, 3, 9)
    for i, c in enumerate("SUGAR"):
        s.add(f"L{i + 1}", f"S_Candy_Letter{c}", (16 + 8 * i, 18.2, 6), (5, 0, 3))
    s.add("Cherry", "S_Candy_Cherry", (6, 25, 7), (4, 0, 4))
    s.add("Drop", "S_Candy_Drop", (55.5, 13.5, 1.2), (2, 4, 2))
    s.add("String", "S_Candy_String", (55.5, 13.5, 1.2), (1, 0, 1))
    s.add("PopL", "S_Candy_Pop", (6, 6, 5), (6, 6, 2))
    s.add("PopR", "S_Candy_Pop", (58, 6, 7), (6, 6, 2))
    S["Candy"] = s
    # ---------------------------------------------------------------- Glassreach
    s = Sign("S_Crystal_Sign", (0, 29.5, 172), 0, 260, 4, 10)
    for i, c in enumerate("GLASS"):
        s.add(f"T{i + 1}", f"S_Crystal_Letter{c}", (10 + 10 * i, 17, 5), (5, 0, 3))
    for i, c in enumerate("REACH"):
        s.add(f"B{i + 1}", f"S_Crystal_Letter{c}", (10 + 10 * i, 2, 5), (5, 0, 3))
    s.add("Beam", "S_Crystal_Beam", (2, 2.5, 9.5), (1, 0, 1))
    s.add("Prism", "S_Crystal_Prism", (62, 24, 6), (5, 11, 5))
    for n, a in (("RayA", 24), ("RayB", 0), ("RayC", -24)):
        s.add(n, "S_Crystal_" + n, (62, 24, 6), (0, 1, 1), r=(0, 0, a))
    s.add("Shard1", "S_Crystal_Shard", (30, 36, 6), (2, 6, 2))
    s.add("Shard2", "S_Crystal_Shard", (30, 36, 6), (2, 6, 2))
    S["Crystal"] = s
    # ---------------------------------------------------------------- Thunderhead
    s = Sign("S_Storm_Mast", (-172, 29.5, 22), 270, 260, 3, 8)
    s.add("Word", "S_Storm_Word", (28, 26, 3), (29, 29, 4))
    s.add("Lit", "S_Storm_Lit", (28, 26, -1.2), (29, 29, 1), up="Word", hide=True)
    s.add("CloudL", "S_Storm_CloudL", (20, 35, 6), (10, 0, 4))
    s.add("CloudR", "S_Storm_CloudR", (47, 36, 4), (8, 0, 4))
    for i, y in enumerate((16, 21, 26)):
        s.add(f"Charge{i + 1}", "S_Storm_Charge", (60, y - 1, 6), (5, 0, 5), hide=True)
    s.add("Bolt", "S_Storm_Bolt", (52, 14, -2.5), (6, 0, 1), hide=True)
    s.add("Cups", "S_Storm_Cups", (2.5, 30, 6.5), (7, 0, 7))
    S["Storm"] = s
    # ---------------------------------------------------------------- Pet Pods
    s = Sign("S_Pods_Sign", (-62, 11.5, -118.5), 180, 200, 3, 9)
    s.add("PostL", "S_Pods_Post", (3, -23, 5), still=True)
    s.add("PostR", "S_Pods_Post", (73, -23, 5), still=True)
    s.add("Egg", "S_Pods_Egg", (45, 8, 4), (7, 0, 6))
    s.add("Pal", "S_Pods_Pal", (45, 11, 4), (6, 0, 4), up="Egg", hide=False)
    s.add("Pupils", "S_Pods_Pupils", (45, 15.4, -0.2), (4, 0, 0.5), up="Pal")
    s.add("Lid", "S_Pods_Lid", (45, 14, 4), (7, 0, 6), up="Egg")
    S["Pods"] = s
    # ---------------------------------------------------------------- Fuse Pets
    s = Sign("S_Fuse_Rail", (-98, 14.5, -134.5), 180, 200, 2, 8)
    s.add("PostL", "S_Fuse_Post", (10, -29, 5.5), still=True)
    s.add("PostR", "S_Fuse_Post", (74, -29, 5.5), still=True)
    s.add("WordL", "S_Fuse_WordL", (19, 5, 5), (18, 1, 4))
    s.add("WordR", "S_Fuse_WordR", (65, 5, 5), (18, 1, 4))
    for n in ("HalfL", "HalfR"):
        s.add(n, "S_Fuse_" + n, (42, 25, 5), (13, 12, 5), hide=True)
    s.add("Gold", "S_Fuse_Gold", (42, 14.4, 5), (13, 12, 5))
    S["Fuse"] = s
    # ---------------------------------------------------------------- Skills
    from S_Skills import CU, CY, STARS
    import math
    s = Sign("S_Skills_Sign", (-120, 26, -135.5), 180, 220, 3, 11)
    s.add("PostL", "S_Skills_Post", (3, -52, 7), still=True)
    s.add("PostR", "S_Skills_Post", (49, -52, 7), still=True)
    s.add("Ring", "S_Skills_Ring", (CU, CY, 4), (27, 27, 2))
    for i, (a, b) in enumerate(STARS):
        s.add(f"Star{i + 1}", "S_Skills_Star", (CU + a + .5, CY + b + .5, 1.4), (4.5, 4.5, 1))
        c, e = STARS[(i + 1) % 5]
        ang = math.degrees(math.atan2(e - b, c - a))
        n = "S_Skills_LineS" if i < 3 else "S_Skills_LineL"
        s.add(f"Line{i + 1}", n, (CU + (a + c) / 2 + .5, CY + (b + e) / 2 + .5, 1.9), (3 if i < 3 else 6, .5, .5), r=(0, 0, ang))
    s.add("Comet", "S_Skills_Comet", (CU, CY + 1, -1), (8.5, 3.5, 2))
    S["Skills"] = s
    # ---------------------------------------------------------------- Top Players
    s = Sign("S_Top_Sign", (62, 15, -137), 180, 260, 2, 9)
    for n, u in ((1, 46), (2, 32.5), (3, 59.5)):
        s.add(f"Step{n}", f"S_Top_Step{n}", (u, 18, 7.5), (6, 0, 5))
    s.add("Crown", "S_Top_Crown", (46, 34, 7.5), (6, 0, 6))
    s.add("FlagL", "S_Top_Flag", (5, 18, 8.5), (0, 4, 1))
    s.add("FlagR", "S_Top_Flag", (87, 18, 8.5), (0, 4, 1), r=(0, 180, 0))
    S["Top"] = s
    # ---------------------------------------------------------------- Catch Pets
    s = Sign("S_Catch_Sign", (0, 7.5, -207.5), 180, 260, 3, 9)
    s.add("PostL", "S_Catch_Post", (3, -15, 7.5), still=True)
    s.add("PostR", "S_Catch_Post", (53, -15, 7.5), still=True)
    from S_Catch import AU, AY
    for i, r in enumerate(((0, 5), (5, 9), (9, 13), (13, 18))):
        s.add(f"Dab{i + 1}", f"S_Catch_Dab{i + 1}", (AU + 12, AY + 18 - r[1], 3.6), (12, 0, 1))
    s.add("Roller", "S_Catch_Roller", (56.8, 24.4, 0.7), (8, 10.5, 2.5))
    s.add("Bucket", "S_Catch_Bucket", (6, 30, 3.5), (4, 12, 4))
    S["Catch"] = s
    # the four islands' signs stand on their portals: legs down to the pillars' tops, 17 studs up, 10.5 out
    for k in ("Meadow", "Candy", "Crystal", "Storm"):
        s = S[k]
        for n, x in (("LegL", -10.5), ("LegR", 10.5)):
            s.add(n, "S_Leg_" + k, (s.W / 2 + x / s.v, -25, s.D / 2 + 4), still=True)
    return S


def num(x):
    s = f"{x:.4f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def vec(v):
    return "{ " + ", ".join(num(x) for x in v) + " }"


def luau():
    out = ["--!strict", "-- Generated by tools/voxel/defs/signs/_spec.py; change it there. Pure data: where every piece of a hub sign sits.",
           "-- Reader's frame of a sign (studs): +x to the reader's right, +y up, +z towards the reader; the sign's own CFrame",
           "-- turned half round. j: the part's joint. r: how the joint's frame is turned (degrees, CFrame.Angles order).",
           "-- o: the piece's bottom centre from the joint, in the joint's frame. up: the part that carries it. hide: not drawn",
           "-- at rest. still: never moves. The client finds a part by the attribute Part on its Model.", "",
           "export type Part = { name: string, kit: string, j: { number }, o: { number }, r: { number }?, up: string?, hide: boolean?, still: boolean? }",
           "export type Sign = { pos: { number }, yaw: number, radius: number, cost: number, period: number, parts: { Part } }", "",
           "local SignSpec: { [string]: Sign } = {"]
    for k, s in signs().items():
        out.append(f"\t{k} = {{")
        out.append(f"\t\tpos = {vec(s.pos)}, yaw = {num(s.yaw)}, radius = {s.radius}, cost = {s.cost}, period = {s.period},")
        out.append("\t\tparts = {")
        for n, p in s.parts.items():
            x = [f'name = "{n}"', f'kit = "{p["kit"]}"', f'j = {vec(p["j"])}', f'o = {vec(p["o"])}']
            if any(p["r"]):
                x.append(f'r = {vec(p["r"])}')
            if p["up"]:
                x.append(f'up = "{p["up"]}"')
            if p["hide"]:
                x.append("hide = true")
            if p["still"]:
                x.append("still = true")
            out.append("\t\t\t{ " + ", ".join(x) + " },")
        out.append("\t\t},")
        out.append("\t},")
    out += ["}", "", "return SignSpec", ""]
    return "\n".join(out)


if __name__ == "__main__":
    import sys
    sys.path.insert(0, HERE)
    open(OUT, "w").write(luau())
    print("wrote", os.path.relpath(OUT, REPO))
