"""Hub (Skyport): assets/world/layouts/Hub/hub.json. Hub-local = world coordinates (centre (0, 0, 0)), -Z north.
3 x 3 cells of 96 studs: the plaza in the centre cell, 8 plots (64 x 64) in the outer cells, all axis-aligned.

Budget (world_spec 3.4, hub column): 60k tris, 900 MeshParts, 60 unique meshes, 200 collision, 40 Neon, 20
transparent, for the plaza and the 8 plots. The underside (shell) is listed separately, like an island shell.
Plots (hub2, 12 Dec): a P_PenFence_A_Lite ring and the four O_UpgradeStand_<n>_Lite stands (no Neon; the full stands
took the hub to 70.7k triangles and 47 Neon), so the 8 plots carry 3 Neon parts each (gift chest, rebirth shrine, Index
board) and the plaza keeps its portals, shop and fountain.
"""
from __future__ import annotations

import json
import os

import numpy as np

from ..core import meta, rot, yaw_for, foot, piece_stats
from ..spec import LAYOUTS

STAND_KIT = "O_UpgradeStand_{n}_Lite"  # O_UpgradeStand_<n>[_Lite] shows Config.Upgrades standOrder n
STAND_PALETTE = "Meadow"  # the stands' and pen fence's textures (their defs bake meadow and candy, no hub)
UPGRADES = os.path.join(os.path.dirname(LAYOUTS), "..", "..", "src", "Shared", "Config", "Upgrades.luau")


def upgrade_order() -> list[str]:
    """Config.Upgrades ids by standOrder (1 = the stand nearest the plot spawn)."""
    import re
    src = open(os.path.normpath(UPGRADES)).read()
    found = re.findall(r'id\s*=\s*"(\w+)".*?standOrder\s*=\s*(\d+)', src, re.S)
    return [i for i, _ in sorted(found, key=lambda t: int(t[1]))]


def assign_upgrades(stands: list[dict], spawn: list[float]) -> None:
    """upgradeId on each plot stand: Config.Upgrades standOrder left to right, front to back, as the player sees them
    from the spawn pad facing the plot front (12 Dec: the old nearest-first rule read Paint, Fire Rate, Range, Pen from
    the left). The stands are listed in that order already, so slot n gets standOrder n."""
    for st, uid in zip(sorted(stands, key=lambda st: st["slot"]), upgrade_order()):
        st["upgradeId"] = uid


class Hub:
    def __init__(self):
        self.pieces, self.slabs, self.shell = [], [], []
        self.rng = np.random.default_rng(2026)

    def add(self, k, x, y, z, yaw=0, cls=None, **kw):
        m = meta(k)
        step = 0.5 if m.get("voxelSize") == 0.25 else 1.0
        d = {"kit": k, "p": [round(x / step) * step, round(y * 2) / 2, round(z / step) * step], "yaw": int(yaw) % 360,
             "solid": False}
        if cls:
            d["class"] = cls
        d.update(kw)
        self.pieces.append(d)
        return d

    def slab(self, c, s, tag="prop", note=""):
        self.slabs.append({"tag": tag, "c": [round(float(v), 2) for v in c], "s": [round(float(v), 2) for v in s],
                           "note": note})

    def box_for(self, pc, scale=0.8, note=""):
        w, h, d = foot(pc["kit"])
        s = np.abs(rot(pc["yaw"])) @ np.array([w * scale, h, d * scale])
        self.slab([pc["p"][0], pc["p"][1] + h / 2, pc["p"][2]], s, "prop", note or pc["kit"])

    def build(self):
        HALF, PLAZA = 144, 48
        # ground: plaza paving in the centre cell, 32-stud tiles elsewhere; the edge is an 8-stud grass-lipped cliff
        for i in range(18):
            for j in range(18):
                x, z = -HALF + 8 + 16 * i, -HALF + 8 + 16 * j
                if abs(x) < PLAZA and abs(z) < PLAZA:
                    self.add(["H_PlazaTile_A", "H_PlazaTile_C"][(i * 7 + j * 3) % 2], x, -2, z, 90 * ((i + j) % 4), cls="ground")
        for i in range(9):
            for j in range(9):
                x, z = -HALF + 16 + 32 * i, -HALF + 16 + 32 * j
                if abs(x) < PLAZA and abs(z) < PLAZA:
                    # under the plaza paving (hub2: 9 big tiles instead of 36 T_Ground_Flat_C)
                    self.add("T_Ground_Flat_32_D", x, -6, z, 0, cls="detail", note="under the plaza paving")
                    continue
                self.add("T_Ground_Flat_32_D", x, -4, z, 90 * ((i * j) % 4), cls="ground")
        self.slab([0, -2, 0], [288, 4, 288], "ground", "hub floor")
        for e, (dx, dz) in (("N", (0, -1)), ("S", (0, 1)), ("W", (-1, 0)), ("E", (1, 0))):
            yaw = yaw_for((0, -1), (dx, dz))
            for n, a in enumerate(range(-136, 137, 16)):
                if e == "N" and a == 40:
                    continue  # bridge opening
                px, pz = (dx * 141, a) if dx else (a, dz * 141)
                self.add(["T_Cliff_Straight_H8_A", "T_Cliff_Straight_H8_B"][n % 2], px, -8, pz, yaw, cls="border")
        for (sx, sz), yaw in (((-1, -1), 0), ((1, -1), 270), ((1, 1), 180), ((-1, 1), 90)):
            self.add("T_Cliff_CornerOut_H8_A", sx * 141, -8, sz * 141, yaw, cls="border")

        # bridge lane north from the plaza between Plot2 and Plot3
        for z in (-56, -72, -88, -104, -120, -136):
            self.add("T_Path_Straight_B", 48, 0, z, 0, cls="path")

        # plaza
        f = self.add("H_Fountain_A", 0, 0, 6, 0, cls="XL", role="fountain")
        self.slab([0, 4, 6], [20, 8, 20], "prop", "fountain basin")
        portals = [("H_Portal_Meadow", -18, -40, 0, "Meadow"), ("H_Portal_Candy", 18, -40, 0, "Candy"),
                   ("H_Portal_Crystal", -40, -14, 90, "Crystal"), ("H_Portal_Storm", 40, -14, 270, "Storm")]
        pf = []
        for k, x, z, yaw, isl in portals:
            self.add(k, x, 0, z, yaw, cls="XL", role="portal", islandId=isl)
            R = rot(yaw)
            for sx in (-10, 10):
                c = R @ np.array([sx, 14.5, 0]) + np.array([x, 0, z])
                self.slab(c, np.abs(R) @ np.array([4, 29, 6]), "prop", "portal pillar")
            pf.append({"islandId": isl, "p": [x, 0, z], "yaw": yaw, "passage": "10 x 17 studs along local Z"})
        shop = self.add("H_EggShop_A", -32, 0, 26, 270, cls="XL", role="eggShop")
        self.box_for(shop, 0.9, "egg shop")
        egg = []
        for n, z in enumerate((8, 16, 36, 44)):
            pc = self.add("O_EggAltar_A", -14, 0, z, 270, cls="M", role="eggStand", slot=n + 1)
            self.box_for(pc, 0.8, "egg stand")
            egg.append({"slot": n + 1, "p": [-14, 0, z], "yaw": 270})
        lb = self.add("H_Leaderboard_A", 40, 0, 22, 90, cls="L", role="leaderboard")
        self.box_for(lb, 1.0, "leaderboard")
        for x, z, yaw in ((-24, -12, 90), (24, -12, 270), (24, 30, 270)):
            self.add("D_Bench_A", x, 0, z, yaw, cls="M")
        for x, z in ((-28, 4), (28, 4), (-24, 40), (24, 40), (0, 40)):
            self.add(["N_Flower_Daisy_A", "N_Flower_Tulip_A"][x > 0], x, 0, z, 0, cls="S")

        # plots: front faces the plaza (corner plots face along the north-south axis)
        cells = {1: (-96, -96, (0, 1)), 2: (0, -96, (0, 1)), 3: (96, -96, (0, 1)), 4: (96, 0, (-1, 0)),
                 5: (96, 96, (0, -1)), 6: (0, 96, (0, -1)), 7: (-96, 96, (0, -1)), 8: (-96, 0, (1, 0))}
        local = [("P_SpawnPad_A", 0, -20, 0, "spawn"),
                 # (12 Dec) upgrade stands in two columns either side of the spawn pad, boards facing inward, 16 apart
                 # (12 let the server's stand radius reach the neighbour), so the first view from the pad is the plaza
                 # and the islands. Local -x is the player's left facing the front: slot 1 left front, 2 left back,
                 # 3 right front, 4 right back. The gift chest and rebirth shrine moved back beside the pen.
                 # (12 Dec, hub2) the _Lite stands: same silhouette, pedestal, board and topper at 43 percent of the
                 # triangles and no Neon, which brings the hub back under 60k / 40 Neon
                 (STAND_KIT.format(n=1), -26, -24, 90, "stand1"), (STAND_KIT.format(n=2), -26, -8, 90, "stand2"),
                 (STAND_KIT.format(n=3), 26, -24, 270, "stand3"), (STAND_KIT.format(n=4), 26, -8, 270, "stand4"),
                 ("P_GiftChest_A", -22, 24, 0, "dailyGift"), ("P_RebirthShrine_A", 22, 10, 0, "rebirth"),
                 ("P_IndexBoard_A", -24, 12, 90, "index")]
        plots = {}
        for pid, (cx, cz, front) in cells.items():
            yaw = yaw_for((0, -1), front)
            R = rot(yaw)
            o = np.array([cx, 0, cz], float)
            info = {"plotId": f"Plot{pid}", "centre": [cx, 0, cz], "yaw": yaw, "front": list(front)}
            stands = []
            for k, lx, lz, lyaw, role in local:
                p = R @ np.array([lx, 0, lz], float) + o
                extra = {"palette": STAND_PALETTE} if role.startswith("stand") else {}
                pc = self.add(k, p[0], 0, p[2], (lyaw + yaw) % 360, cls="M", plot=f"Plot{pid}", role=role, **extra)
                if role not in ("penFloor", "spawn"):
                    self.box_for(pc, 0.8, f"Plot{pid} {role}")
                if role.startswith("stand"):
                    stands.append({"slot": int(role[-1]), "p": pc["p"], "yaw": pc["yaw"], "kit": k,
                                   "note": "O_UpgradeStand: board faces the lane beside the spawn pad"})
                else:
                    info[role] = {"p": pc["p"], "yaw": pc["yaw"]}
            assign_upgrades(stands, info["spawn"]["p"])
            info["stands"] = stands
            # pen fence (hub2): one P_PenFence_A_Lite ring (28 x 28, 8-stud gate gap and lintel on its front, four
            # planters, no Neon) instead of 11 F_Fence_8 panels and a gate: 544 tris a plot instead of 950. Its
            # colliders follow the ring and leave the gate open, so the gap is not an invisible wall.
            p = R @ np.array([0, 0, 12.0]) + o
            self.add("P_PenFence_A_Lite", p[0], 0, p[2], yaw, cls="M", plot=f"Plot{pid}", role="penFence",
                     palette=STAND_PALETTE)
            for sx, sz, sw, sd in ((-9, -1, 10, 1), (9, -1, 10, 1), (0, 25, 28, 1), (-13, 12, 1, 26), (13, 12, 1, 26)):
                c = R @ np.array([sx, 2.5, sz]) + o
                self.slab(c, np.abs(R) @ np.array([sw, 5, sd]), "prop", f"Plot{pid} pen fence")
            pen = R @ np.array([0, 0, 12.0]) + o
            info["pen"] = {"p": [round(pen[0]), 0, round(pen[2])], "size": [22, 1, 22], "note": "Pen part: the fenced lawn (pen floor top at y 0)"}
            ss = R @ np.array([0, 0, -5.0]) + o
            info["startSpawnZone"] = {"p": [round(ss[0]), 3, round(ss[2])], "size": [12, 6, 6], "yaw": 0,
                                      "note": "15 studs from the spawn pad, axis-aligned (spec 3.3)"}
            for lx, lz, lyaw in ((-24, 31, 0), (24, 31, 0), (-31, 16, 90), (31, 16, 90)):
                p = R @ np.array([lx, 0, lz], float) + o
                self.add("P_PlotBorder_A", p[0], 0, p[2], (lyaw + yaw) % 360, cls="M", plot=f"Plot{pid}")
            t = R @ np.array([24, 0, 24.0]) + o
            self.add("N_Tree_Puff_S_A", t[0], 0, t[2], 90 * (pid % 4), cls="L", plot=f"Plot{pid}")
            self.slab([t[0], 4, t[2]], [2, 8, 2], "prop", f"Plot{pid} tree trunk")
            plots[f"Plot{pid}"] = info

        # Puff Bridge to Meadow_01 (z -144 to -240 at x = +48): rope bridge spans on posts
        self.add("B_Bridge_End_A", 48, -2, -148, 90, cls="detail", role="bridge")
        for n in range(3):
            self.add("T_Bridge_Rope_32_A", 48, -9 + 2, -168 - 32 * n + 0, 90, cls="detail", role="bridge")
        self.slab([48, -1, -192], [8, 2, 96], "ground", "Puff Bridge deck")
        for sx in (-4.5, 4.5):
            self.slab([48 + sx, 2, -192], [1, 4, 96], "prop", "bridge rope rail")
        arch = self.add("G_WelcomeArch_A", 48, 0, -134, 0, cls="gate", note="hub side of the Puff Bridge")
        self.slab([40, 9, -134], [3, 18, 3], "prop", "arch post")
        self.slab([56, 9, -134], [3, 18, 3], "prop", "arch post")

        # edge dressing: cottages at the outer corners, a sky pier off the south edge
        for k, x, z, yaw in (("H_House_A", -132, -56, 90), ("H_House_C", 132, -56, 270), ("H_House_C", -132, 52, 90)):
            pc = self.add(k, x, 0, z, yaw, cls="L")
            self.box_for(pc, 0.8, "house")
        # hub2: start and end only; the two O_Pier_8_A spans carried a Neon part each
        for k, z in (("O_PierStart_A", 148), ("O_PierEnd_A", 154)):
            self.add(k, -16, -2, z, 0, cls="detail", role="pier")
        self.slab([-16, -1, 151], [8, 2, 12], "ground", "sky pier deck")

        # underside (Persistent): 3 x 3 of 96-stud chunks under the plaza ring, keel under the centre
        for i, x in enumerate((-96, 0, 96)):
            for j, z in enumerate((-96, 0, 96)):
                centre = (i, j) == (1, 1)
                k = f"T_Underside_Chunk_96_H{'144' if centre else '96'}_{'ABCD'[(i + 2 * j) % 4]}"
                h = 144 if centre else 96
                self.shell.append({"kit": k, "p": [x, -8 - h, z], "yaw": 90 * ((i + j) % 4), "solid": False, "role": "underside"})
        self.shell.append({"kit": "T_Underside_Keel_B", "p": [0, -8 - 144 - 104 + 6, 0], "yaw": 0, "solid": False, "role": "underside"})

        return {
            "hubId": "Hub", "palette": "Hub",
            "frame": "hub-local = world: centre (0, 0, 0) at plaza floor, -Z north, studs (Config.Islands.Hub origin (-144, 0, -144), cell 96)",
            "generator": "tools/voxel/compose/islands/hub.py",
            "notes": [
                "Plaza: fountain (Golden Flock ring), four island portals (Meadow and Candy on the north side, Crystal west, Storm east), egg shop with four egg stands on the west, the Highest-stage leaderboard on the east.",
                "Plots: spawn pad at the front, P_PenFence_A_Lite pen behind it (gate gap toward the spawn), four O_UpgradeStand_<n>_Lite pieces in two columns either side of the spawn pad (boards facing inward), gift chest and rebirth shrine beside the pen, Index board beside the pen, border posts.",
                "The Puff Bridge (rope spans) leaves the north edge between Plot2 and Plot3 (x = +48) and lands on Meadow_01's south rim.",
                "Pieces are art (solid false); collisionSlabs hold the floor, the bridge and pier decks and one box per prop.",
                "BuildStages has no hub builder yet: plots map to Workspace.Plots.PlotN with World.PlotParts names (functional.plots).",
            ],
            "pieces": self.pieces,
            "collisionSlabs": self.slabs,
            "functional": {
                "plots": plots, "portals": pf,
                "eggShop": {"p": shop["p"], "yaw": shop["yaw"], "eggStands": egg},
                "leaderboard": {"p": lb["p"], "yaw": lb["yaw"]},
                "flockRing": {"p": [0, 0, 6], "radius": 22},
                "puffBridge": {"from": [48, 0, -144], "to": [48, 0, -240], "toStage": "Meadow_01"},
                "fallBarriers": [{"c": [0, 6, -144.5], "s": [288, 12, 1], "gap": {"x": [44, 52]}},
                                 {"c": [0, 6, 144.5], "s": [288, 12, 1]}, {"c": [-144.5, 6, 0], "s": [1, 12, 288]},
                                 {"c": [144.5, 6, 0], "s": [1, 12, 288]}],
            },
            "shell": {"streaming": "Persistent", "pieces": self.shell},
        }


def build():
    h = Hub()
    data = h.build()
    out = os.path.join(LAYOUTS, "Hub", "hub.json")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w") as fh:
        json.dump(data, fh, indent=1)
        fh.write("\n")
    st = piece_stats(data["pieces"])
    sh = piece_stats(data["shell"]["pieces"])
    print(f"hub: {st}, slabs {len(data['collisionSlabs'])}; shell {len(data['shell']['pieces'])} meshes {sh['tris']} tris")
    return data


ISLAND_ORIGINS = {"Meadow": (-320, 0, -880), "Candy": (480, 40, -1360), "Crystal": (-1120, 80, -1360),
                  "Storm": (-320, 140, -1840)}  # Config.Islands origins


def hub_items(data):
    """[(layout-like, origin)] for the renderer: hub pieces, plot pieces and the shell, each in its own palette (a
    piece's `palette`, else the hub's), as BuildStages skins them."""
    groups: dict = {}
    for key, pcs in (("hub", data["pieces"]), ("hubshell", data["shell"]["pieces"])):
        for pc in pcs:
            groups.setdefault((key, (pc.get("palette") or data.get("palette") or "hub").lower()), []).append(pc)
    return [({"stageId": f"{k}_{pal}", "palette": pal, "pieces": pcs, "functional": {}}, np.zeros(3))
            for (k, pal), pcs in sorted(groups.items())]


def spawn_view(plot):
    """Third-person camera behind a plot's spawn pad, looking along the plot front (the first view on joining)."""
    sp = np.array(plot["spawn"]["p"], float)
    fr = np.array([plot["front"][0], 0, plot["front"][1]], float)
    return tuple(sp - fr * 11 + [0, 7.5, 0]), tuple(sp + fr * 80 + [0, 6, 0])


def sheet(out, islands=("Meadow", "Candy", "Crystal", "Storm")):
    """_hub_v3.png: overview, top-down, the first view from four spawn pads (third person), the plaza, the edge."""
    from PIL import Image, ImageDraw
    from ..render import island_items, render, font
    from ..spec import IslandSpec
    import importlib
    data = json.load(open(os.path.join(LAYOUTS, "Hub", "hub.json")))
    items = hub_items(data)
    for isl in islands:
        mod = importlib.import_module(f"..{isl.lower()}", __name__)
        items += island_items(IslandSpec(isl, mod.PARAMS), offset=ISLAND_ORIGINS[isl])
    P = data["functional"]["plots"]
    views = [("three-quarter from the south-east", (150, 170, 260), (0, 0, -40), 60, None),
             ("top-down (north up)", (0, 520, 0.6), (0, 0, 0), None, 320)]
    for pid, cap in (("Plot6", "south"), ("Plot2", "north"), ("Plot7", "south-west corner"), ("Plot4", "east")):
        eye, tgt = spawn_view(P[pid])
        views.append((f"first view from the {pid} spawn pad ({cap}, third person)", eye, tgt, 70, None))
    views += [("at the fountain, looking north to the portals and the islands", (26, 7, 40), (0, 50, -400), 70, None),
              ("egg shop and market stalls from the plaza", (6, 9, 6), (-40, 6, 30), 70, None),
              ("the hub's south-west edge and islets from the sky", (-330, 30, 330), (-60, -20, 60), 50, None)]
    W, cw, ch, cols = 2580, 850, 478, 3
    rows = (len(views) + cols - 1) // cols
    S = Image.new("RGB", (W, 70 + rows * (ch + 12)), (24, 22, 48))
    d = ImageDraw.Draw(S)
    st = piece_stats(data["pieces"])
    sh = piece_stats(data["shell"]["pieces"])
    d.text((20, 16), f"Hub (Skyport) v3: {st['tris']} tris (60k), {st['meshParts']} parts (900), {st['unique']} meshes (60), "
                     f"{len(data['collisionSlabs'])} slabs, Neon {st['neon']} (40); shell {len(data['shell']['pieces'])} "
                     f"meshes, {sh['tris']} tris", fill=(255, 255, 255), font=font(28))
    for n, (cap, eye, tgt, fov, ortho) in enumerate(views):
        img = render(items, np.array(eye, float), np.array(tgt, float), size=(cw, ch), fov=fov or 60, ortho=ortho)
        x, y = (n % cols) * (cw + 15), 70 + (n // cols) * (ch + 12)
        S.paste(img, (x, y))
        d.text((x + 10, y + 6), cap, fill=(255, 255, 255), font=font(18))
    S = S.resize((2048, int(S.height * 2048 / W)), Image.LANCZOS)
    S.quantize(colors=256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).save(out, optimize=True)
    print(out, S.size)
