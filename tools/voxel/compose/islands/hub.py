"""Hub (Skyport): assets/world/layouts/Hub/hub.json. Hub-local = world coordinates (centre (0, 0, 0)), -Z north.
3 x 3 cells of 96 studs: the plaza in the centre cell, 8 plots (64 x 64) in the outer cells, all axis-aligned.

Budget (world_spec 3.4, hub column): 60k tris, 900 MeshParts, 60 unique meshes, 200 collision, 40 Neon, 20
transparent, for the plaza and the 8 plots. The underside (shell) is listed separately, like an island shell.
Dressing (hub2, 12 Dec): see edge(), rim(), plot_path(), plaza(), gardens() and islets(); every dressing piece is
placed in a palette it is already uploaded with, except D_Flag_A's Candy_A, Crystal_A and Storm_A textures.
Plots (hub2): a P_PenFence_A_Lite ring and the four O_UpgradeStand_<n>_Lite stands (no Neon; the full stands
took the hub to 70.7k triangles and 47 Neon), so the 8 plots carry 3 Neon parts each (gift chest, rebirth shrine, Index
board) and the plaza keeps its portals, shop and fountain.
Pass 9 (hub9, 14 Dec): every plot rebuilt round a two-gate pen (spawn pad at the back, pen ahead, claim spots within
13 studs of the pad, decoration tiers decor1..3), a path network with H_WayPost signposts, three reserved leaderboard
mounts, Kaizen banners, lanterns, flower beds and a pond. Budget set by the pass-9 brief: hub + shell within +25 percent
of 113.6k triangles (142k); HERO_FOUNTAIN switches the hero statue off.
"""
from __future__ import annotations

import json
import math
import os

import numpy as np

from ..core import meta, rot, yaw_for, yaw_two, foot, piece_stats
from ..spec import LAYOUTS

STAND_KIT = "O_UpgradeStand_{n}_Lite"  # O_UpgradeStand_<n>[_Lite] shows Config.Upgrades standOrder n
STAND_PALETTE = "Meadow"  # the stands' and pen fence's textures (their defs bake meadow and candy, no hub)
EDGE_PALETTE = "Meadow"  # rim cliffs and parapet: uploaded with meadow textures (no hub bake)
PATH_PALETTE = "Meadow"  # T_Path_Straight_B and T_Path_Corner_B both have meadow textures uploaded
# rock1/rock2 exterior kit (compose/exterior.py, README "Exterior kit"): rock rim with turf lips round the hub, lobes
# under it and one great hanging mass under the middle, in the hub palette, all in the shell (Persistent, no
# collision). False keeps the old H24 cliffs and underside chunks.
HUB_EXTERIOR = True
# (hub5, review pass 5 item 3) the plaza is a dais 3 studs over the lawn (H_PlazaDais_A: three 1-stud steps round the
# whole edge, corners notched 8), so the hub has three levels: lawn, plaza and the hero fountain's spire
# (hub5b) the plaza dais stands on a grass terrace (H_LawnTerrace_A, 3 over the lawn), so the plaza top is at +6:
# lawn and plots 0, inner lawn ring +3, plaza +6, then the hero fountain's spire
TERRACE = 3
TERRACE_LEVELS = ((64, 1), (62, 2), (60, 3))
PY = 6
DAIS_LEVELS = ((48, 1), (46, 2), (44, 3))   # (half size, top) per step, as H_PlazaDais
DAIS_NOTCH = 8
BRIDGE_WALK = 20   # Puff Bridge walkable width between the rails (bridges4)
BRIDGE_MOUTH = 16  # between the gate posts at each end: the hub and Meadow rim lip openings, x 40 to 56
UPGRADES = os.path.join(os.path.dirname(LAYOUTS), "..", "..", "src", "Shared", "Config", "Upgrades.luau")

# ---- hub9 (pass 9): plots, decoration tiers, paths and signs ----
# The hero fountain (H_HeroFountain_A: basin, rock spire, a giant tamed creature on top) is still waiting for
# Cameron's approval: False puts the plain H_Fountain_A basin in its place (same flock ring), nothing else moves.
HERO_FOUNTAIN = True
# plot cell centre and the view from its spawn pad (local -z)
PLOT_CELLS = {1: (-96, -96, (0, -1)), 2: (0, -96, (0, -1)), 3: (96, -96, (0, -1)), 4: (96, 0, (-1, 0)),
              5: (96, 96, (0, -1)), 6: (0, 96, (0, -1)), 7: (-96, 96, (0, -1)), 8: (-96, 0, (1, 0))}
PEN_KIT = "P_PenFence_Duo_A"
# (hub9b) every plot stands on a low terrace (H_PlotTerrace, top 3 over the lawn: three 1-stud grass steps, mown
# stripes, a stone kerb), level with the plaza's inner lawn ring, inside a ring of low clipped hedges with gaps at the
# middle of each side and at the corners: a garden room
PLOT_Y = 3
PEN_RING = 28
# (hub9b, Studio v137 review) the pad moved 8 studs nearer the pen and the stands out of the first view: in Studio the
# front pair (8 studs ahead of the pad, 24 to the side) filled about 40 percent of the spawn camera. Now one pair stands
# level with the pad at the plot's sides (59 degrees off the camera's axis: outside a 16:9 view) and the other pair
# behind the camera, along the back edge; the Index board and rebirth shrine stand between them
PEN_Z = -8           # pen centre, local: ring z -22 to +6, gates on both z sides
SPAWN_Z = 14
NEST_SPOT = (10, 14)        # R9 Paint Nest: the P_NestPedestal_A beside the pad (10 studs), marker tagged PaintNest
SHOWCASE_SPOT = (-10, 22)   # R10 showcase plinth: behind the gift chest (12.8 studs)
# (kit, local x, local z, local yaw, role). Local -x is the player's left looking along the view. Stands: slot 1 left
# front, 2 left back, 3 right front, 4 right back (validate_layout stand-order), boards facing the pad lane, and out of
# the 90-degree view ahead of the pad (stand-view)
PLOT_LOCAL = [("P_SpawnPad_A", 0, SPAWN_Z, 0, "spawn"),
              ("O_UpgradeStand_1_Lite", -24, 13, 90, "stand1"), ("O_UpgradeStand_2_Lite", -24, 29, 180, "stand2"),
              ("O_UpgradeStand_3_Lite", 24, 13, 270, "stand3"), ("O_UpgradeStand_4_Lite", 24, 29, 180, "stand4"),
              # (pet reach, 17 Dec) Pet Range and Pet Power beside the pen, level with the lawn between the hedge gap and stand 1
              # (17 studs from it, outside the pad view), clear of the decor beds and the path through the side gap. They reuse the telescope (Range) and blaster (Power)
              # stand art until the upload agent has meshes for O_UpgradeStand_5_Lite and _6_Lite
              ("O_UpgradeStand_2_Lite", -24, -4, 90, "stand5"), ("O_UpgradeStand_1_Lite", 24, -4, 270, "stand6"),
              # (hub9c, Studio v139) the chest steps 2 out and 3 forward (12.4 studs from the pad): it frames the view's
              # left corner instead of filling a quarter of it
              ("P_GiftChest_A", -12, SPAWN_Z - 3, 90, "dailyGift"),
              ("P_RebirthShrine_A", 11, 28, 0, "rebirth"), ("P_IndexBoard_A", -11, 28, 0, "index"),
              # (pass 11 QA2) the walk-up Luck stand (tag LuckStand, src/Server/Data/LuckService): a gold trophy on the
              # right-hand stand row between stand 3 and stand 4 (pass 11 QA3: at (17, 20) it sat clipped in the spawn view
              # corner as a white block), about 25 studs from the pad. BuildStages
              # parents the art under the tagged prompt part so StandGate hides all of it until "luck_odds" opens
              ("P_PlotTrophy_A", 24, 21, 270, "luckStand")]
# Decoration tiers (role decor<n>): src/Server/World/PlotDecor shows tier n and below for the plot's owner
# (Config.PlotDecor: Pen Space level or rebirths). Walk-through dressing only (no collision slabs: a hidden piece must
# not leave an invisible wall). Tier 0 is always there.
PLOT_DECOR = [
    (0, "H_FlowerBed_A", -21, -26, 0), (0, "H_FlowerBed_B", 21, -26, 90),
    (1, "H_Lantern_A", -17, 6, 0), (1, "H_Lantern_A", 17, 6, 0),
    (1, "H_Verge_16_A", -16.5, -8, 90), (1, "H_Verge_16_A", 16.5, -8, 90),
    (2, "H_Banner_A", -7, -25, 0), (2, "H_Banner_B", 7, -25, 0),
    (2, "H_FlowerBed_B", -21, -14, 0), (2, "H_FlowerBed_A", 21, -14, 90),
    (3, "P_PlotTrophy_A", -13, -28, 0), (3, "P_PlotTrophy_A", 13, -28, 0),
]
SHOP_P = (-32, 26)
BRIDGE_MOUTH_P = (48, -144)


def _bearing(a, b) -> float:
    """Degrees from the view `a` to the direction `b` (both (x, z)), positive clockwise seen from above."""
    return math.degrees(math.atan2(a[0] * b[1] - a[1] * b[0], a[0] * b[0] + a[1] * b[1]))


def spawn_yaw(sp, view, pen) -> int:
    """Spawn facing (degrees, any angle) for the first view: the smallest turn from `view` that keeps the pen, the Pod
    Shop and the Puff Bridge mouth within 45 degrees either side of straight ahead (the third-person camera at FOV 70
    shows about 50 either side at 16:9, 56 on a landscape phone). When all three cannot fit (plots 1 to 3: the shop is
    behind them) it frames the pen and the bridge. Returns the layout yaw (rot(yaw) @ (0, 0, -1) = the facing)."""
    v = np.array(view, float)
    tg = [np.array(t, float) - np.array([sp[0], sp[2]]) for t in ((pen[0], pen[2]), BRIDGE_MOUTH_P, SHOP_P)]
    best = None
    for keep in (3, 2):
        angs = [_bearing(v, t) for t in tg[:keep]]
        for off in range(-45, 46, 5):
            m = max(abs(a - off) for a in angs)
            if m <= 45 and (best is None or abs(off) < abs(best)):
                best = off
        if best is not None:
            break
    best = best or 0
    a = math.radians(best)
    d = np.array([v[0] * math.cos(a) - v[1] * math.sin(a), v[0] * math.sin(a) + v[1] * math.cos(a)])
    # rot(yaw) @ (0, 0, -1) = (-sin yaw, 0, -cos yaw)
    return int(round(math.degrees(math.atan2(-d[0], -d[1])))) % 360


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

    # ---- hub2 dressing (12 Dec): every piece below is already uploaded in the palette it is placed with, except the
    # three island-colour textures of D_Flag_A (Candy_A, Crystal_A, Storm_A) ----

    def edge(self):
        """Rim cliffs: 64-stud H24 faces (one mesh per 64 studs instead of four H8 pieces: about 3.4k triangles fewer),
        16-stud H24 fillers and H24 outer corners, tops flush with the lawn. The Puff Bridge opening (x 32 to 48 on
        the north edge) stays where it was."""
        runs = {"N": [(-144, 64), (-80, 64), (-16, 16), (0, 16), (16, 16), (48, 64), (112, 16), (128, 16)]}
        for e in "SWE":
            runs[e] = [(-144, 64), (-80, 64), (-16, 64), (48, 64), (112, 16), (128, 16)]
        for e, (dx, dz) in (("N", (0, -1)), ("S", (0, 1)), ("W", (-1, 0)), ("E", (1, 0))):
            yaw = yaw_for((0, -1), (dx, dz))
            for n, (a0, w) in enumerate(runs[e]):
                a = a0 + w / 2
                px, pz = (dx * 141, a) if dx else (a, dz * 141)
                k = ["T_Cliff_Straight_64_H24_C", "T_Cliff_Straight_64_H24_A"][n % 2] if w == 64 else "T_Cliff_Straight_H24_A"
                self.add(k, px, -24, pz, yaw, cls="border", palette=EDGE_PALETTE)
        for (sx, sz), yaw in (((-1, -1), 0), ((1, -1), 270), ((1, 1), 180), ((-1, 1), 90)):
            self.add("T_Cliff_CornerOut_H24_A", sx * 141, -24, sz * 141, yaw, cls="border", palette=EDGE_PALETTE)

    def rim(self):
        """(silhouette3) The grey stone parapet went (review pass 3: it read as a plain kerb round a tile). The rock
        rim's turf lip is the edge now, the fall barriers (functional.fallBarriers, 12 high on all four sides) keep it
        fall-safe, and short hedge runs stand behind the pens on the south, west and east rims. The north rim stays
        open: it is the view from the plot 1 to 3 spawn pads to the islands."""
        # (hub4: the west and east runs went to pay for the Skill Shrine and Fusion Forge)
        runs = [("S", x) for x in (-100, -4, 92)]
        for e, c in runs:
            dx, dz = {"S": (0, 1), "W": (-1, 0), "E": (1, 0)}[e]
            for o in (-4, 4):
                x, z = (dx * 137.5, c + o) if dx else (c + o, dz * 137.5)
                self.add("N_Hedge_Wall_8_A", x, 0, z, 90 if dx else 0, cls="M", palette="Meadow", note="rim hedge")
            sx, sz = (3, 16) if dx else (16, 3)
            self.slab([dx * 137.5 if dx else c, 2.5, c if dx else dz * 137.5], [sx, 5, sz], "prop", "rim hedge")

    def path(self, x, z, along_x, corner=None, y=0.0):
        """One 16-stud path tile (T_Path_Straight_B, an 8-stud stone strip, 6 tris) or a corner (corner = the two world
        directions its arms open to). Paths sit on the lawn, top half a stud up."""
        if max(abs(x), abs(z)) < 72:
            return None     # (hub5b) on or against the lawn terrace: the terrace steps are the way up
        if corner:
            yaw = yaw_two((0, -1), (1, 0), corner[0], corner[1])
            return self.add("T_Path_Corner_B", x, y, z, yaw, cls="path", palette=PATH_PALETTE)
        return self.add("T_Path_Straight_B", x, y, z, 90 if along_x else 0, cls="path", palette=PATH_PALETTE)

    def plot_path(self, pid, o, R, front, m=1):
        """Stone path from the spawn pad to the plaza. Middle plots: straight on, the last tile running 8 studs onto
        the paving. Corner plots (their front faces along the lane, not the plaza): ahead 16 studs, a corner toward the
        plaza, then along the gap beside the side plot onto the plaza's edge."""
        def w(lx, lz):
            v = R @ np.array([lx, 0, lz], float) + o
            return float(v[0]), float(v[2])
        fx = abs(front[0]) > 0
        # m = -1: a plot turned to face away from the plaza (plots 1 to 3, silhouette3): its spawn pad is on the
        # plaza side of the plot, so the path leaves the pad backwards (local +z)
        if pid % 2 == 0:
            for lz in (-32, -48):
                self.path(*w(0, m * lz), along_x=fx)
            return
        toward = np.array([-np.sign(o[0]), 0, 0])         # the plaza side, across the plot front
        s = 1 if (R.T @ toward)[0] > 0 else -1             # local x sign of that side
        self.path(*w(0, m * -36), along_x=fx)
        back = R @ np.array([0, 0, 1.0 * m])               # toward the pad
        self.path(*w(0, m * -52), along_x=fx, corner=((round(back[0]), round(back[2])), (int(toward[0]), 0)))
        for lx in (16, 32, 48):
            self.path(*w(s * lx, m * -52), along_x=not fx)

    def plaza(self):
        """Fountain garden ring, benches, island banners by each portal, lamps at the Puff Bridge lane, market stalls
        by the egg shop."""
        # garden ring round the fountain basin (x -12..12, z -6..18); the west side is the egg-stand line
        # (hub9c, Studio v139) the south planter (0, 23) stood between the fountain and the board row: a low flower bed
        # there instead, so the boards read from the plaza
        self.add("H_FlowerBed_A", 0, PY, 23, 0, cls="S", note="fountain flower bed (south)")
        for x, z, yaw in ((0, -11, 0), (17, 6, 90)):
            self.box_for(self.add("D_Planter_B", x, PY, z, yaw, cls="M", palette="Meadow_A"), 0.9, "fountain planter")
        # benches facing the fountain
        # (hub4) the third bench (25, 30) made way for the Skill Shrine
        for x, z, face in ((-24, -10, (1, 0)), (24, -10, (-1, 0))):
            self.box_for(self.add("D_Bench_A", x, PY, z, yaw_for((0, -1), face), cls="M"), 0.8, "bench")
        # banners in each island's colours (D_Flag_A in that island's A palette): poles a stud outside each portal's
        # passage, 4 studs out from its face, pennants flying outward across the pillars, so the passage and the
        # Plot2 path between the north portals stay open. D_Flag_A flies toward local +X from a pole 3.75 studs left
        # of its anchor.
        for isl, poles in (("Meadow", ((-24, -33, (-1, 0)), (-12, -33, (1, 0)))),
                           ("Candy", ((12, -33, (-1, 0)), (24, -33, (1, 0)))),
                           ("Crystal", ((-34, -20, (0, -1)), (-34, -8, (0, 1)))),
                           ("Storm", ((34, -20, (0, -1)), (34, -8, (0, 1))))):
            for px, pz, fly in poles[:1]:     # (hub4) one banner a portal, for the triangle budget
                yaw = yaw_for((1, 0), fly)
                a = np.array([px, 0, pz], float) - rot(yaw) @ np.array([-3.75, 0, 0])
                self.add("D_Flag_A", a[0], PY, a[2], yaw, cls="S", palette=f"{isl}_A", note=f"{isl} portal banner")
        # (hub4) the two lane lamps went: their Neon pays for the Skill Shrine's glowing nodes (hub Neon cap 40)
        # market by the egg shop: a stall north of it facing the portals, one south of it facing the lane, crates
        # (hub5: the south stall stood on the dais steps; it went, and pays toward the hero fountain)
        self.box_for(self.add("D_MarketStall_A", -36, PY, 6, 0, cls="M", palette="Meadow_A"), 0.9, "market stall")
        self.box_for(self.add("D_Crates_A", -24, PY, 4, 90, cls="S", palette="Meadow_A"), 0.8, "crates")

    def gardens(self):
        """Hedges and flower beds in the gaps between the plots: hedge, hedge, planter and tree from the rim
        toward the lane in the three free north-south gaps; planters and trees either side of the Puff Bridge lane."""
        # (hub6, review pass 6 item 7) each garden stands on a raised bed (H_GardenBed_A, top 3 over the lawn, a
        # 1-stud stone kerb round it): height changes beyond the plaza
        GB = 3
        for gx, sz in ((-48, -1), (48, 1), (-48, 1)):
            self.add("H_GardenBed_A", gx, 0, sz * 103, 0, cls="ground", note="raised garden bed")
            self.slab([gx, 0.5, sz * 103], [16, 1, 48], "ground", "garden bed kerb")
            self.slab([gx, 1.5, sz * 103], [14, 3, 46], "ground", "garden bed")
            for k, az in (("N_Hedge_Wall_8_A", 120), ("N_Hedge_Wall_8_A", 112), ("D_Planter_B", 99),
                          ("N_Tree_Puff_S_A", 87)):
                pal = {"N_Hedge_Wall_8_A": "Meadow", "D_Planter_B": "Meadow_A"}.get(k)
                pc = self.add(k, gx, GB, sz * az, 90 if k != "N_Tree_Puff_S_A" else 90 * (az % 4), cls="M",
                              **({"palette": pal} if pal else {}))
                if k == "N_Tree_Puff_S_A":
                    self.slab([gx, GB + 4, sz * az], [2, 8, 2], "prop", "garden tree trunk")
                else:
                    self.box_for(pc, 0.9, "garden " + k)
        # (hub4) the Puff Bridge lane's planters and trees went to pay for the Skill Shrine and Fusion Forge

    def islets(self):
        """Mini-islets and low clouds beyond the edge, in the shell (Persistent, no collision): south, east and west,
        where the hub has no island on its skyline; the north stays clear for Puffmeadow and the islands behind it.
        (silhouette3: the east and west sky rocks went to pay for the new rim; the bastions and headlands now break
        those edges.)"""
        for k, x, y, z, pal in (
                ("K_SkyRock_M_A", -70, -40, 205, "Meadow"), ("T_Islet_Step_M_A", 30, -8, 190, "Meadow"),
                ("T_Islet_Step_S_B", 78, 6, 176, "Meadow"), ("K_SkyRock_M_B", 132, -32, 232, "Meadow"),
                ("T_Islet_Step_M_C", -132, -2, 184, "Meadow"),
                ("T_Islet_Step_M_C", 190, -4, -30, "Meadow"),
                ("T_Islet_Step_S_B", 180, 10, 96, "Meadow"),
                ("T_Islet_Step_M_A", -190, -6, 40, "Meadow"),
                ("T_Islet_Step_S_B", -178, 8, -40, "Meadow"),
                ("K_Cloud_S_A", -40, -20, 176, "Meadow_A"), ("K_Cloud_S_C", 160, -12, 18, "Meadow_A"),
                ("K_Cloud_S_C", -160, -16, -100, "Meadow_A"), ("K_Cloud_S_A", 100, -26, 204, "Meadow_A")):
            self.shell.append({"kit": k, "p": [x, y, z], "yaw": 90 * ((x // 8 + z // 8) % 4), "solid": False,
                               "role": "cloud" if k.startswith("K_Cloud") else "islet", "palette": pal})
        # a small tree on two of the islets (islet M top = 10 studs above its anchor)
        for x, y, z in ((30, 2, 190), (-190, 4, 40)):
            self.shell.append({"kit": "N_Tree_Puff_S_A", "p": [x, y, z], "yaw": 0, "solid": False, "role": "islet"})

    # ---- hub9 (pass 9) ----
    def plot_decor(self, P, w, yaw):
        """The plot's decoration tiers (PLOT_DECOR): role decor<n>, n >= 1 hidden until the owner reaches tier n."""
        for tier, k, lx, lz, lyaw in PLOT_DECOR:
            p = w(lx, lz)
            pal = "Meadow" if k.startswith("N_") else ("Meadow_A" if k.startswith("D_") else None)
            kw = {"palette": pal} if pal else {}
            self.add(k, p[0], PLOT_Y, p[2], (yaw + lyaw) % 360, cls="S", plot=P, role=f"decor{tier}" if tier else None,
                     **kw)

    def plot_room(self, P, cx, cz, yaw, R, o):
        """(hub9b) The plot's terrace and hedge ring. Middle plots (2, 4, 6, 8) touch the plaza's lawn terrace: their
        H_PlotTerrace_B runs flush to it on the plaza side (top +3 to +3, no step); corner plots get steps all round
        (A). Collision: one box per step level (the steps' tops at +1, +2, +3). Hedges: H_PlotHedge_24 either side of a
        6-stud gap in the middle of the sides and the far side, H_PlotHedge_12 at the back corners (the Index board and
        the rebirth shrine fill the back between them), corners open; one box each."""
        mid = (cx == 0) != (cz == 0)
        k = "H_PlotTerrace_B" if mid else "H_PlotTerrace_A"
        tyaw = yaw_for((0, -1), (int(-np.sign(cx)), int(-np.sign(cz)))) if mid else 0
        self.add(k, cx, -4, cz, tyaw, cls="ground", plot=P, note="plot terrace, top +3")
        Rt = rot(tyaw)
        for h, top in ((36, 1), (34, 2), (32, 3)):
            z0 = -36 if mid else -h
            c = Rt @ np.array([0, top / 2, (z0 + h) / 2]) + o
            self.slab(c, np.abs(Rt) @ np.array([2 * h, top, h - z0]), "ground", f"{P} terrace step {top}")
        Y = PLOT_Y
        for kit, lx, lz, lyaw, ln in (("H_PlotHedge_24_A", -31, 15, 90, 24), ("H_PlotHedge_24_A", -31, -15, 90, 24),
                                      ("H_PlotHedge_24_A", 31, 15, 90, 24), ("H_PlotHedge_24_A", 31, -15, 90, 24),
                                      ("H_PlotHedge_24_A", -17, -31, 0, 24), ("H_PlotHedge_24_A", 17, -31, 0, 24)):
            c = R @ np.array([lx, 0, lz], float) + o
            self.add(kit, c[0], Y, c[2], (yaw + lyaw) % 360, cls="S", plot=P, note="plot hedge")
            sz = np.abs(R @ rot(lyaw)) @ np.array([ln, 2.5, 1.5])
            self.slab([c[0], Y + 1.25, c[2]], sz, "prop", f"{P} hedge")

    def waypost(self, x, z, upper, lower, dir_upper, same_way=False, y=0.0):
        """H_WayPost at (x, z): the upper board points along dir_upper (a world axis); the lower one the opposite way
        (variant A) or the same way (B). Role waypost:<upper>:<lower>: src/Client/World/HubSigns draws the words
        (WorldCopy.signs) on both faces. A post box for collision."""
        k = "H_WayPost_B" if same_way else "H_WayPost_A"
        yw = yaw_for((1, 0), dir_upper)
        self.add(k, x, y, z, yw, cls="S", role=f"waypost:{upper}:{lower}")
        self.slab([x, y + 5.5, z], [1.4, 11, 1.4], "prop", "signpost")

    def paths9(self):
        """Path network: the Puff Bridge lane (x 48) from the terrace to a crossing on the north promenade (z -136),
        which runs behind plots 1 to 3 from x -96 to 96 with a spur into each plot's far gate; the inward plots' far
        gates open onto spurs to the terrace (laid in the plot loop); the corner plots 5 and 7 turn along the side
        gaps (z 48) to the terrace."""
        for z in (-72, -88, -104, -120):
            self.add("T_Path_Straight_B", 48, 0, z, 0, cls="path", palette=PATH_PALETTE)
        self.add("T_Path_Cross_B", 48, 0, -136, 0, cls="path", palette=PATH_PALETTE)
        for x in range(-80, 96, 16):
            if x == 48:
                continue
            if x == 0:
                self.add("T_Path_Tee_B", 0, 0, -136, yaw_for((1, 0), (0, 1)), cls="path", palette=PATH_PALETTE)
                continue
            self.add("T_Path_Straight_B", x, 0, -136, 90, cls="path", palette=PATH_PALETTE)
        for x, arm in ((-96, (1, 0)), (96, (-1, 0))):
            self.add("T_Path_Corner_B", x, 0, -136, yaw_two((0, -1), (1, 0), (0, 1), arm), cls="path",
                     palette=PATH_PALETTE)
        # corner plots 5 and 7: north out of the far gate (plot loop lays (x, 72)), a corner at (x, 56), along the gap
        for sx in (-1, 1):
            self.add("T_Path_Corner_B", sx * 96, 0, 56, yaw_two((0, -1), (1, 0), (0, 1), (-sx, 0)), cls="path",
                     palette=PATH_PALETTE)
            self.add("T_Path_Straight_B", sx * 80, 0, 56, 90, cls="path", palette=PATH_PALETTE)

    def signs9(self):
        """Signposts at every junction a new player meets: each plot's far gate, the bridge lane's foot, the promenade
        crossing and the corner-plot gap paths."""
        def axis(d):
            return (int(np.sign(d[0])), 0) if abs(d[0]) >= abs(d[1]) else (0, int(np.sign(d[1])))
        for pid, (cx, cz, view) in PLOT_CELLS.items():
            R = rot(yaw_for((0, -1), view))
            q = R @ np.array([8.0, 0, -29.0]) + np.array([cx, 0, cz])
            to_b = np.array(BRIDGE_MOUTH_P, float) - q[[0, 2]]
            if pid in (1, 2, 3):
                # north plots: the promenade to the bridge one way, the plaza (back past the pad) the other
                self.waypost(q[0], q[2], "Bridge", "Plaza", axis(to_b) if pid != 2 else (1, 0), y=PLOT_Y)
            else:
                self.waypost(q[0], q[2], "Bridge", "Shop", tuple(view), same_way=True, y=PLOT_Y)
        self.waypost(57, -70, "Bridge", "Plaza", (0, -1))
        self.waypost(57, -128, "Bridge", "Plots", (0, -1), same_way=False)
        for sx in (-1, 1):
            self.waypost(sx * 74, 49, "Plaza", "Bridge", (-sx, 0), same_way=True)

    def plaza9(self):
        """Hub heart: three reserved leaderboard mounts on the south terrace (the leaderboard builder hangs its boards
        there: markers tagged LeaderboardMount), Kaizen banners and lanterns on the terrace corners and along the
        bridge lane, flower beds round the plaza."""
        mounts = []
        # (hub9b) a tighter row (x -30 to 30, plus the group board at 30): seen from the fountain it spans 72 degrees, so
        # the HUD rails at the screen edges no longer cover its ends
        for n, (x, board) in enumerate(((-30, "TopIncome"), (-13, "TotalTames"), (13, "Rebirths"))):
            pc = self.add("H_BoardMount_A", x, TERRACE, 58, 0, cls="M", role="boardMount")
            self.slab([x, TERRACE + 0.5, 58], [16, 1, 3], "prop", "board mount plinth")
            for sx in (-7, 7):
                self.slab([x + sx, TERRACE + 7.5, 58], [2, 13, 2], "prop", "board mount pillar")
            # tagged Leaderboard with a Board id too, so Social/HubBoards (pass 9) draws its board on the mount's face
            # straight away (Config.Achievements.boards); LeaderboardMount marks the spot for any later board
            mounts.append({"name": f"LeaderboardMount{n + 1}", "p": [x, TERRACE + 1 + 5, 57.4], "size": [12, 10, 0.4],
                           "tags": ["LeaderboardMount", "Leaderboard"],
                           "attributes": {"MountId": f"South{n + 1}", "FaceYaw": 0, "Board": board,
                                          "Note": "board faces -Z (north, the plaza); 12 x 10 studs"}})
        # Kaizen banners: the plaza's south corners and either side of the bridge lane's foot
        for x, z, k in ((-54, 52, "H_Banner_A"), (54, 44, "H_Banner_B"),
                        (40, -68, "H_Banner_A"), (56, -80, "H_Banner_B")):
            y = TERRACE if max(abs(x), abs(z)) < 64 else 0
            self.add(k, x, y, z, 0, cls="S", role="banner")
            self.slab([x, y + 7, z], [1.2, 14, 1.2], "prop", "banner pole")
        # lanterns along the bridge lane and the north promenade (hub9b: the promenade's on its rim side, clear of the
        # plot terraces' steps)
        for x, z in ((41, -96), (57, -100), (57, -124), (24, -141), (-24, -141), (-72, -141), (72, -141)):
            self.add("H_Lantern_A", x, 0, z, 0, cls="S", role="lantern")
            self.slab([x, 5, z], [1.2, 10, 1.2], "prop", "lantern post")
        # (hub9b) the plaza's edge: a ring of lanterns on the lawn terrace round the dais (clear of the portal passages,
        # the plot entrances on the axes and the board row), planters framing the middle plots' entrances, two beds
        ring = [(x, -52) for x in (-40, -30, 30, 40)] + [(x, 52) for x in (-44, 44)]
        ring += [(sx * 52, z) for sx in (-1, 1) for z in (-40, -28, 20, 36)]
        for x, z in ring:
            self.add("H_Lantern_A", x, TERRACE, z, 0, cls="S", role="lantern", note="plaza lantern ring")
            self.slab([x, TERRACE + 5, z], [1.2, 10, 1.2], "prop", "lantern post")
        for x, z, yw in ((-56, 10, 90), (-56, -10, 90), (56, 10, 90), (56, -10, 90), (-10, -56, 0), (10, -56, 0)):
            self.box_for(self.add("D_Planter_B", x, TERRACE, z, yw, cls="S", palette="Meadow_A"), 0.9, "plaza planter")
        for x, z, v in ((-24, -56, "B"), (24, -56, "A")):
            self.add(f"H_FlowerBed_{v}", x, TERRACE, z, (x * 7 + z) % 4 * 90, cls="S", note="terrace flower bed")
        return mounts

    def lawn9(self):
        """No empty lawn (world_spec 2.7): a pond with a bench in the east side gap, trees, bushes and flowers in the
        side gaps and behind the plots, a picnic corner by the west house."""
        self.add("H_Pond_A", 120, 0, 44, 0, cls="M", note="pond")
        self.slab([120, 0.5, 44], [11, 1, 11], "prop", "pond rim")
        self.box_for(self.add("D_Bench_B", 110, 0, 51, 0, cls="S", palette="Meadow_A"), 0.8, "pond bench")
        # (hub9b) height landmarks: one big tree in the west gap (where a cottage stood) and a lookout tower by the
        # Puff Bridge lane
        self.add("N_Tree_Puff_L_A", -122, 0, 48, 0, cls="L", palette="Meadow", role="landmark", note="big tree")
        self.slab([-122, 5, 48], [3, 10, 3], "prop", "big tree trunk")
        self.add("H_Lookout_A", 40, 0, -112, 0, cls="L", role="landmark", note="lookout tower")
        self.slab([40, 1.5, -112], [7, 3, 7], "prop", "lookout base")
        for sx in (-1, 1):
            for sz in (-1, 1):
                self.slab([40 + sx * 2.5, 9, -112 + sz * 2.5], [1, 12, 1], "prop", "lookout leg")
        # flower verges along both sides of the bridge lane
        for z in (-72, -88, -104, -120):
            for x in (42.75, 53.25):
                self.add("H_Verge_16_A", x, 0, z, 90, cls="S", note="lane verge")
        for k, x, z in (("N_Tree_Puff_M_B", 132, -40), ("N_Tree_Puff_S_A", -118, -42),
                        ("N_Tree_Puff_S_C", 138, 24), ("N_Tree_Puff_S_A", 64, 138)):
            self.add(k, x, 0, z, (x + z) % 4 * 90, cls="L", palette="Meadow")
            self.slab([x, 4, z], [2, 8, 2], "prop", "tree trunk")
        for k, x, z in (("N_Bush_M_A", -104, 52), ("N_Bush_M_B", 108, -52), ("N_Bush_S_A", 76, 42),
                        ("N_Bush_S_B", -76, -50)):
            self.add(k, x, 0, z, (x * 3 + z) % 4 * 90, cls="S", palette="Meadow")
        for x, z, v in ((-72, -46, "A"), (72, -44, "B"), (-112, -138, "A"), (112, -138, "B")):
            self.add(f"H_FlowerBed_{v}", x, 0, z, 0, cls="S", note="lawn flower bed")

    def interactables(self) -> list[dict]:
        """(hub4, pass 4) Skill Shrine on the plaza's south-east, in view of the south plots' spawn pads and the
        fountain; Fusion Forge on the lawn by the south-east pens (between Plot6 and Plot5, south of the Plot5 path).
        BuildStages adopts each piece into Functional.<name>, adds an invisible Prompt part as PrimaryPart and tags the
        Model (SkillShrine: stattree4's client adds the ProximityPrompt; FusionForge: pets4-ui opens the Fuse tab)."""
        out = []
        for k, name, role, x, z, yaw, tag, prompt in (
                ("H_SkillShrine_A", "SkillShrine", "skillShrine", 24, 36, 0, "SkillShrine", [12, 10, 12]),
                ("H_FusionForge_A", "FusionForge", "fusionForge", 50, 54, 0, "FusionForge", [12, 8, 10]),
                # (hub9) the Kaizen Games group board (R4 group perk) at the east end of the south terrace's board row,
                # facing the plaza; src/Client/World/GroupBoard adds its ProximityPrompt (PromptKind "GroupBoard")
                ("H_GroupBoard_A", "GroupBoard", "groupBoard", 30, 58, 0, "GroupBoard", [10, 8, 8])):
            y = PY if name == "SkillShrine" else TERRACE      # shrine on the plaza, forge on the lawn terrace by the pens
            pc = self.add(k, x, y, z, yaw, cls="L", role=role)
            self.box_for(pc, 0.85, name)
            out.append({"name": name, "role": role, "p": pc["p"], "yaw": yaw, "promptSize": prompt, "tags": [tag],
                        "attributes": {}})
        return out

    def guide_markers(self) -> list[dict]:
        """(hub4) world onboarding targets (OnboardingTarget, GuideKey): the far end of the Puff Bridge on Meadow_01's
        rim, and the entry gates of Meadow_02 to Meadow_04 (their gateIn, read from the Meadow layouts; the markers live
        in the hub's Persistent Functional, so the Meadow files are untouched)."""
        import json
        out = [{"name": "Guide_Bridge", "p": [48, 3, -240], "size": [8, 6, 4], "tags": ["OnboardingTarget"],
                "attributes": {"GuideKey": "Bridge"}}]
        org = ISLAND_ORIGINS["Meadow"]
        for sid in ("Meadow_02", "Meadow_03", "Meadow_04"):
            L = json.load(open(os.path.join(LAYOUTS, "Meadow", f"{sid}.json")))
            c = L["cell"]
            g = L["functional"]["gateIn"]["p"]
            x = org[0] + c[0] * 128 + 64 + g[0]
            z = org[2] + c[1] * 128 + 64 + g[2]
            y = org[1] + L["floorY"] + 3
            out.append({"name": f"Guide_Gate_{sid}", "p": [x, y, z], "size": [8, 6, 8], "tags": ["OnboardingTarget"],
                        "attributes": {"GuideKey": f"Gate:{sid}"}})
        return out

    def rock_edge(self):
        """Exterior kit rim (shell, hub palette), silhouette3 (13 Dec 2026, art review pass 3 item 13): H32 rock cliffs
        with their face plane on the plaza edge (+-144), top 0.5 under the lawn, turf lips (none across the Puff
        Bridge exit, x 40 to 56 on the north edge), headlands and buttresses breaking every side (seeded, never two
        together, none at the bridge), rounded corner bastions instead of the CornerOuts, H48 lobes under the rim
        set 6 in (no ledge at the cliff foot) and two hanging masses of different sizes and depths under the middle
        (the old single T_Rock_Mass_XL read as one slab)."""
        from .. import exterior as X
        ext = X.preset("meadow")
        H, top, f = 32, -0.5, 0.0
        pick = X.NoRepeat(self.rng)
        fpick = X.NoRepeat(self.rng)
        rng = np.random.default_rng(1313)

        def put(k, x, y, z, yaw, role):
            self.shell.append({"kit": k, "p": [round(x), round(y * 2) / 2, round(z)], "yaw": int(yaw) % 360,
                               "solid": False, "role": role})
        # which 64-stud slots (a = -128, -64, 0, 64 along each side) carry a feature; the north side keeps the bridge
        # slots (0 and 64: the deck lands at x 48) plain, so the Puff Bridge rope spans clear the rock
        # (4 headlands and a buttress: what the hub's rim budget, 31.8k before the pass, pays for; the slots next to
        # the corners stay plain beside the bastions)
        # (hub5b) per side: (start, width, feature); 96-wide headlands (T_Rock_Headland_96, 30 to 34 out) are the big
        # lobes, the north keeps its bridge stretch (x 0 to 128) plain
        plan = {"N": [(-128, 32, None), (-96, 96, "head96"), (0, 64, None), (64, 64, None)],
                "S": [(-128, 32, None), (-96, 96, "head96"), (0, 32, "buttress"), (32, 64, "headland"), (96, 32, None)],
                "W": [(-128, 64, None), (-64, 96, "head96"), (32, 32, "buttress"), (64, 64, None)],
                # (hub6) the east had a plain 64 + 32 at its south end that read as a long straight: three lobes now
                "E": [(-128, 32, None), (-96, 64, "headland"), (-32, 32, "buttress"), (0, 96, "head96"),
                      (96, 32, None)]}
        ext = dict(ext, head96="T_Rock_Headland_96_H{h}_{v}")
        plain_n = [0]

        def plain_v():
            # B is the cheapest H32 face (992 triangles against A 1254, C 1538): B, with an A every fifth plain slot
            plain_n[0] += 1
            return "A" if plain_n[0] % 5 == 3 else "B"
        for e, (dx, dz) in (("N", (0, -1)), ("S", (0, 1)), ("W", (-1, 0)), ("E", (1, 0))):
            out = np.array([dx, dz], float)
            along = np.array([0.0, 1.0]) if dx else np.array([1.0, 0.0])
            yaw = yaw_for((0, -1), (dx, dz))
            for a2, w, ft in plan[e]:
                v = plain_v()
                if True:
                    bp = out * 144 + along * (a2 + w / 2)
                    if ft:
                        # (hub5) headland D: its turf shelf 2 under the lawn, so from above the lawn's edge bulges
                        # out in lobes; boulders on the shelf make the rocky lip (and say "not walkable")
                        k = ext[ft].format(h=H, v={"headland": "D", "head96": "AB"[int(a2 > 0)]}.get(ft) or fpick.pick(["A", "B"]))
                        fw, _, fd = foot(k)
                        fh = meta(k)["footprintStuds"][1]   # grid height: the pivot is the grid bottom
                        pp = bp + out * (fd / 2 - X.BACK)
                        put(k, pp[0], top - fh, pp[1], yaw, "bluff")
                        if ft in ("headland", "head96"):
                            sc = 1.5 if ft == "head96" else 1.0
                            for off, dd, rk in ((-14 * sc, 12 * sc, "N_Rock_L_A"), (12 * sc, 16 * sc, "N_Rock_M_B")):
                                q = out * (144 + dd) + along * (a2 + w / 2 + off)
                                self.shell.append({"kit": rk, "p": [round(q[0]), -2.5, round(q[1])], "yaw": int(off * 7) % 4 * 90,
                                                   "solid": False, "role": "bluff", "palette": "Meadow"})
                    else:
                        p = bp - out * (X.BACK - (X.BACK + X.JUT) / 2)
                        put(ext["cliff"].format(w=w, h=H, v=v), p[0], top - H, p[1], yaw, "bluff")
                        # (hub6) a rocky rim on the plain stretches too: rocks straddling the lip (none near the bridge)
                        for t, rk in ((-w / 4, "N_Rock_L_B"), (w / 4, "N_Rock_M_C")) if w >= 64 else ((0, "N_Rock_M_A"),):
                            q = out * 146 + along * (a2 + w / 2 + t)
                            if e == "N" and 16 < q[0] < 80:
                                continue
                            self.shell.append({"kit": rk, "p": [round(q[0]), -3.5, round(q[1])],
                                               "yaw": int(abs(q[0] + q[1])) % 4 * 90, "solid": False, "role": "bluff",
                                               "palette": "Meadow"})
            for a in (-128, -64, 0, 64):
                lv = "CA"[(a // 64) % 2]                            # lips C and A (456, 484; B is 536)
                lips = [(a, 64)] if not (e == "N" and a == 0) else [(0, 32), (32, 8), (56, 8)]
                if e == "N" and a == 64:
                    lips = [(64, 64)]
                for a2, w in lips:
                    lp = out * 144 + along * (a2 + w / 2) - out * 1.0
                    put(ext["lip"].format(w=w, v=lv), lp[0], f - X.LIP_DROP, lp[1], yaw, "bluff")
        # corners: a bastion (rounded, 20 past the square corner; it carries the corner's cliff top and turf)
        for (sx, sz) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            e1, e2 = (0, sz), (sx, 0)
            cyaw = yaw_two((0, -1), (-1, 0), e1, e2)
            cp = np.array([sx * 144.0, sz * 144.0])
            bk = ext["bastion"].format(h=H, v="C")          # (hub5) shelf 2 under the lawn: a rounded corner lobe
            cin = foot(bk)[0] / 2 - 28
            bpv = cp - (np.array(e1, float) + np.array(e2, float)) * cin
            put(bk, bpv[0], top - meta(bk)["footprintStuds"][1], bpv[1], cyaw, "bluff")
            for d1, d2, rk in ((18, 6, "N_Rock_L_B"), (8, 20, "N_Rock_M_A")):
                q = cp + np.array(e1, float) * d1 + np.array(e2, float) * d2
                self.shell.append({"kit": rk, "p": [round(q[0]), -2.5, round(q[1])], "yaw": (d1 * 3) % 4 * 90,
                                   "solid": False, "role": "bluff", "palette": "Meadow"})
            # no LipOut: the bastion's corner cap is turfed, and its 3k triangles pay for the headlands
        # (kit/under5) under the rim: the hub's own deep body (T_Rock_Body_Hub_*, 2 x 2 cells of 160, yaw 0) from the
        # cliffs' bottoms (-32.5) down to two points about 250 below: a grounded rock mass, not a plate
        import os
        import sys
        d = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "defs",
                         "terrain", "exterior")
        if d not in sys.path:
            sys.path.insert(0, d)
        import _underside_body as UB
        for k, x, y, z in UB.body_layout("Hub"):
            put(k, x, y, z, 0, "underside")

    # ---- Puff Bridge (world/bridges4, 13 Dec 2026; owned by the bridge builder) ----
    def puff_bridge(self):
        """Puff Bridge to Meadow_01 (z -144 to -240 at x = +48): three B_BridgeGrand_32 spans, a lantern each side
        of both ends (a 16-stud mouth that matches the rim lip openings): 20 studs walkable between the rails. Art is solid false; collision is ONE flat deck slab (top y 0, flush with the
        plaza and Meadow_01's floor), a rail box each side and a box per lantern (validate_layout bridge-deck)."""
        y = -10  # the kits' deck top is 10 studs above their anchor
        # onb7: three open spans. The bridgeheads had a lintel with a blank sign 6 studs up: players walked through it
        for z in (-160, -192, -224):
            self.add("B_BridgeGrand_32_A", 48, y, z, 90, cls="detail", role="bridge")
        for sx in (-1, 1):
            for z in (-146, -238):
                self.add("H_Lantern_A", 48 + sx * 10, 0, z, 0, cls="S", role="lantern")
        self.slab([48, -1, -192], [BRIDGE_WALK, 2, 96], "ground", "Puff Bridge deck")
        for sx in (-1, 1):
            self.slab([48 + sx * (BRIDGE_WALK / 2 + 1), 2.5, -192], [2, 5, 96], "prop", "Puff Bridge rail")
            for z in (-146, -238):
                self.slab([48 + sx * 10, 5, z], [3, 10, 3], "prop", "Puff Bridge lantern")

    def build(self):
        HALF, PLAZA = 144, 48
        # ground: plaza paving in the centre cell, 32-stud tiles elsewhere; the edge is an 8-stud grass-lipped cliff
        for i in range(18):
            for j in range(18):
                x, z = -HALF + 8 + 16 * i, -HALF + 8 + 16 * j
                if abs(x) < PLAZA and abs(z) < PLAZA:
                    pass   # (hub5) the plaza dais replaces the 36 paving tiles
        # (hub5b) the lawn: 8 panels of 96 on the shared atlas (H_Lawn_A) instead of 72 T_Ground_Flat_32_D tiles, whose
        # texture bled soil and black along every tile edge (a dark grid across the lawn); the centre cell is the
        # terrace's
        for x in (-96, 0, 96):
            for z in (-96, 0, 96):
                if x or z:
                    self.add("H_Lawn_A", x, -4, z, 0, cls="ground")
        self.slab([0, -2, 0], [288, 4, 288], "ground", "hub floor")
        # the plaza dais: one mesh, and per step two boxes (a cross) that match its notched corners
        self.add("H_LawnTerrace_A", 0, -4, 0, 0, cls="ground", note="inner lawn terrace, top +3")
        for h, top in TERRACE_LEVELS:
            self.slab([0, top / 2, 0], [2 * (h - DAIS_NOTCH), top, 2 * h], "ground", f"lawn terrace step {top}")
            self.slab([0, top / 2, 0], [2 * h, top, 2 * (h - DAIS_NOTCH)], "ground", f"lawn terrace step {top}")
        self.add("H_PlazaDais_A", 0, TERRACE - 2, 0, 0, cls="ground", note="plaza dais, top +6")
        for h, top in DAIS_LEVELS:
            c = TERRACE + top / 2
            self.slab([0, c, 0], [2 * (h - DAIS_NOTCH), top, 2 * h], "ground", f"plaza dais step {top}")
            self.slab([0, c, 0], [2 * h, top, 2 * (h - DAIS_NOTCH)], "ground", f"plaza dais step {top}")
        if HUB_EXTERIOR:
            self.rock_edge()
        else:
            self.edge()

        # plaza
        # (hub5) the hero centrepiece: basin, rock spire with falls, a giant tamed creature on top (40 studs)
        if HERO_FOUNTAIN:
            self.add("H_HeroFountain_A", 0, PY, 6, 0, cls="XL", role="fountain")
            self.slab([0, PY + 1, 6], [23, 2, 23], "prop", "fountain basin")
            self.slab([0, PY + 15, 6], [10, 26, 10], "prop", "fountain spire")
        else:
            self.add("H_Fountain_A", 0, PY, 6, 0, cls="XL", role="fountain", palette="Meadow")
            self.slab([0, PY + 1.5, 6], [22, 3, 22], "prop", "fountain basin")
        portals = [("H_Portal_Meadow", -18, -40, 0, "Meadow"), ("H_Portal_Candy", 18, -40, 0, "Candy"),
                   ("H_Portal_Crystal", -40, -14, 90, "Crystal"), ("H_Portal_Storm", 40, -14, 270, "Storm")]
        pf = []
        for k, x, z, yaw, isl in portals:
            self.add(k, x, PY, z, yaw, cls="XL", role="portal", islandId=isl)
            R = rot(yaw)
            for sx in (-10, 10):
                c = R @ np.array([sx, 14.5, 0]) + np.array([x, PY, z])
                self.slab(c, np.abs(R) @ np.array([4, 29, 6]), "prop", "portal pillar")
            pf.append({"islandId": isl, "p": [x, PY, z], "yaw": yaw, "passage": "10 x 17 studs along local Z"})
        shop = self.add("H_EggShop_A", -32, PY, 26, 270, cls="XL", role="eggShop")
        self.box_for(shop, 0.9, "egg shop")
        egg = []
        for n, z in enumerate((6, 14, 32, 40)):     # (hub5) 2 to 4 studs north, clear of the dais steps
            pc = self.add("O_EggAltar_A", -14, PY, z, 270, cls="M", role="eggStand", slot=n + 1)
            self.box_for(pc, 0.8, "egg stand")
            egg.append({"slot": n + 1, "p": [-14, PY, z], "yaw": 270})
        lb = self.add("H_Leaderboard_A", 40, PY, 22, 90, cls="L", role="leaderboard")
        self.box_for(lb, 1.0, "leaderboard")
        self.plaza()

        # plots (hub9, pass 9): one layout for all 8 plots, seen from the spawn pad looking along `view` (local -z):
        # the spawn pad at the back of the plot, the pen ahead of it (two gates: walk from the pad through your
        # creatures), the upgrade stands either side of the pad, and everything you claim within 20 studs of the pad
        # (gift chest, the reserved Paint Nest and showcase spots; retention9 3.6). Plots 1 to 3 look north (the pen,
        # the Puff Bridge and the islands ahead, the plaza behind); the others look inward over the pen to the plaza,
        # the Pod Shop and the bridge. "front" in the layout is the view direction (validate_layout stand checks).
        plots = {}
        for pid, (cx, cz, view) in PLOT_CELLS.items():
            yaw = yaw_for((0, -1), view)
            R = rot(yaw)
            o = np.array([cx, 0, cz], float)
            P = f"Plot{pid}"

            def w(lx, lz):
                v = R @ np.array([lx, 0, lz], float) + o
                return [round(float(v[0]), 2), 0, round(float(v[2]), 2)]
            info = {"plotId": P, "centre": [cx, 0, cz], "yaw": yaw, "front": list(view)}
            stands = []
            for k, lx, lz, lyaw, role in PLOT_LOCAL:
                p = w(lx, lz)
                extra = {"palette": STAND_PALETTE} if role.startswith("stand") else {}
                pc = self.add(k, p[0], PLOT_Y, p[2], (lyaw + yaw) % 360, cls="M", plot=P, role=role, **extra)
                # the Luck stand is absent until its unlock (StandGate): no collision slab, so no invisible wall
                if role != "spawn" and role != "luckStand":
                    self.box_for(pc, 0.8, f"{P} {role}")
                if role.startswith("stand"):
                    stands.append({"slot": int(role[-1]), "p": pc["p"], "yaw": pc["yaw"], "kit": k,
                                   "note": "O_UpgradeStand: board faces the spawn pad lane"})
                else:
                    info[role] = {"p": pc["p"], "yaw": pc["yaw"]}
            assign_upgrades(stands, info["spawn"]["p"])
            info["stands"] = stands
            # the spawn faces the view, turned (any angle) so the pen, the Pod Shop and the Puff Bridge are all in
            # the first third-person view where they can be (spawn_yaw); the pad art keeps its 90-degree yaw
            info["spawn"]["yaw"] = spawn_yaw(info["spawn"]["p"], view, w(0, PEN_Z))
            # pen fence: the two-gate ring; the open gate toward the pad, the lintel gate (plot sign) along the view
            pen_c = w(0, PEN_Z)
            self.add(PEN_KIT, pen_c[0], PLOT_Y, pen_c[2], yaw, cls="M", plot=P, role="penFence")
            h = PEN_RING / 2
            for sx, sz, sw, sd in ((-(h + 4) / 2, h - 0.5, h - 4, 1), ((h + 4) / 2, h - 0.5, h - 4, 1),
                                   (-(h + 4) / 2, -h + 0.5, h - 4, 1), ((h + 4) / 2, -h + 0.5, h - 4, 1),
                                   (-h + 0.5, 0, 1, PEN_RING), (h - 0.5, 0, 1, PEN_RING)):
                c = R @ np.array([sx, PLOT_Y + 2.5, PEN_Z + sz]) + o
                self.slab(c, np.abs(R) @ np.array([sw, 5, sd]), "prop", f"{P} pen fence")
            info["pen"] = {"p": [round(pen_c[0]), PLOT_Y, round(pen_c[2])], "size": [22, 1, 22],
                           "note": "Pen part: the fenced lawn (pen floor top at y 0); gates toward the pad and the far side"}
            ss = w(17, 8)
            info["startSpawnZone"] = {"p": [round(ss[0]), PLOT_Y + 3, round(ss[2])], "size": [12, 6, 6], "yaw": 0,
                                      "note": "beside the pen gate, 13 studs from the spawn pad, axis-aligned"}
            # the path out of the far gate to the plot edge (and on to the plaza or the north promenade)
            pp = w(0, -24)
            # (hub9b) H_PlotPath: the T_Path tiles' open ends showed as slits at the raised terrace's edge
            self.add("H_PlotPath_A", pp[0], PLOT_Y, pp[2], yaw, cls="path", plot=P)
            self.plot_decor(P, w, yaw)
            self.plot_room(P, cx, cz, yaw, R, o)
            # onboarding targets and the reserved spots (OnboardingTarget, GuideKey, PlotIndex; PlotNestSpot and
            # PlotShowcaseSpot for the R9 Paint Nest and R10 showcase builders: an invisible part on the ground)
            fr = next((st for st in stands if st.get("upgradeId") == "FireRate"), None)
            nest, show = w(*NEST_SPOT), w(*SHOWCASE_SPOT)
            # the Paint Nest pedestal (R9) beside the pad
            self.box_for(self.add("P_NestPedestal_A", nest[0], PLOT_Y, nest[2], yaw, cls="S", plot=P, role="nest"), 0.85,
                         f"{P} nest pedestal")
            info["markers"] = [mk for mk in (
                {"name": "Guide_StandFireRate", "p": [fr["p"][0], PLOT_Y + 3, fr["p"][2]], "size": [4, 6, 4],
                 "tags": ["OnboardingTarget"], "attributes": {"GuideKey": "Stand:FireRate", "PlotIndex": pid}}
                if fr else None,
                {"name": "Guide_Pen", "p": [info["pen"]["p"][0], PLOT_Y + 3, info["pen"]["p"][2]], "size": [6, 6, 6],
                 "tags": ["OnboardingTarget"], "attributes": {"GuideKey": "Pen", "PlotIndex": pid}},
                # the Paint Nest pedestal's top: tag PaintNest is what ui9/nest's NestSpot looks for in each plot
                {"name": "NestSpot", "p": [nest[0], PLOT_Y + 3, nest[2]], "size": [3, 0.5, 3], "tags": ["PlotNestSpot", "PaintNest"],
                 "attributes": {"PlotIndex": pid, "FaceYaw": (yaw + 180) % 360}},
                {"name": "ShowcaseSpot", "p": [show[0], PLOT_Y + 0.5, show[2]], "size": [5, 1, 5], "tags": ["PlotShowcaseSpot"],
                 "attributes": {"PlotIndex": pid, "FaceYaw": (yaw + 180) % 360}}) if mk]
            plots[P] = info

        self.puff_bridge()

        # edge dressing: cottages at the outer corners (hub2: the sky pier went; it stood behind the fall barrier,
        # carried a Neon part and two meshes, and the parapet and islets now dress the south edge)
        for k, x, z, yaw in (("H_House_A", -134, -48, 90), ("H_House_C", 134, -48, 270)):
            pc = self.add(k, x, 0, z, yaw, cls="L")
            self.box_for(pc, 0.8, "house")

        self.gardens()
        inter = self.interactables()
        self.paths9()
        self.signs9()
        mounts = self.plaza9()
        self.lawn9()

        # underside (Persistent): 3 x 3 of 96-stud chunks under the plaza ring, keel under the centre (rock_edge() does
        # the exterior kit's instead)
        for i, x in enumerate((-96, 0, 96) if not HUB_EXTERIOR else ()):
            for j, z in enumerate((-96, 0, 96)):
                centre = (i, j) == (1, 1)
                k = f"T_Underside_Chunk_96_H{'144' if centre else '96'}_{'ABCD'[(i + 2 * j) % 4]}"
                h = 144 if centre else 96
                self.shell.append({"kit": k, "p": [x, -8 - h, z], "yaw": 90 * ((i + j) % 4), "solid": False, "role": "underside"})
        if not HUB_EXTERIOR:
            self.shell.append({"kit": "T_Underside_Keel_B", "p": [0, -8 - 144 - 104 + 6, 0], "yaw": 0, "solid": False,
                               "role": "underside"})
        self.islets()

        return {
            "hubId": "Hub", "palette": "Hub",
            "frame": "hub-local = world: centre (0, 0, 0) at plaza floor, -Z north, studs (Config.Islands.Hub origin (-144, 0, -144), cell 96)",
            "generator": "tools/voxel/compose/islands/hub.py",
            "notes": [
                "Plaza: fountain (Golden Flock ring), four island portals (Meadow and Candy on the north side, Crystal west, Storm east), egg shop with four egg stands on the west, the Highest-stage leaderboard on the east.",
                "Plots (hub9): spawn pad at the back, the two-gate P_PenFence_Duo_A pen ahead of it (walk through your creatures), four O_UpgradeStand_<n>_Lite pieces (one pair level with the pad at the plot sides, one pair behind it), gift chest, Paint Nest pedestal and showcase spot within 13 studs of the pad, rebirth shrine and Index board behind the pad, decoration tiers (role decor1..3, src/Server/World/PlotDecor). front = the view from the pad.",
                "Hub9: path network (bridge lane, north promenade behind plots 1 to 3, a spur out of every pen's far gate), H_WayPost signposts at the junctions (role waypost:<upper>:<lower>, words drawn by src/Client/World/HubSigns), three reserved leaderboard mounts on the south terrace (markers tagged LeaderboardMount), Kaizen banners, lanterns, flower beds, a pond.",
                "The Puff Bridge (bridges4: two B_BridgeGrand_32 spans between B_BridgeGrand_End heads, 20 studs walkable, 16-stud gate mouths, one flat deck slab) leaves the north edge between Plot2 and Plot3 (x = +48) and lands on Meadow_01's south rim.",
                "Dressing (hub2): stone paths from every spawn pad to the plaza (corner plots turn along the gap beside the side plot), hedges, planters and trees in the gaps between plots, a planter ring round the fountain, benches, island-colour banners at each portal, two lamps at the Puff Bridge lane, market stalls by the egg shop, H24 rim cliffs with a low parapet, and mini-islets and clouds beyond the south, east and west edges (shell).",
                "Pieces are art (solid false); collisionSlabs hold the floor, the bridge deck and one box per prop.",
                "BuildStages has no hub builder yet: plots map to Workspace.Plots.PlotN with World.PlotParts names (functional.plots).",
            ],
            "pieces": self.pieces,
            "collisionSlabs": self.slabs,
            "functional": {
                "plots": plots, "portals": pf,
                "eggShop": {"p": shop["p"], "yaw": shop["yaw"], "eggStands": egg},
                "leaderboard": {"p": lb["p"], "yaw": lb["yaw"]},
                "flockRing": {"p": [0, PY, 6], "radius": 22},
                "puffBridge": {"from": [48, 0, -144], "to": [48, 0, -240], "toStage": "Meadow_01", "width": BRIDGE_WALK,
                               "mouth": BRIDGE_MOUTH, "note": "flat deck slab, top y 0; bridge-deck check"},
                "interactables": inter,
                "markers": self.guide_markers() + mounts,
                "fallBarriers": [{"c": [0, 6, -144.5], "s": [288, 12, 1], "gap": {"x": [40, 56]}},
                                 {"c": [0, 6, 144.5], "s": [288, 12, 1]}, {"c": [-144.5, 6, 0], "s": [1, 12, 288]},
                                 {"c": [144.5, 6, 0], "s": [1, 12, 288]}],
            },
            "shell": {"streaming": "Persistent", "pieces": self.shell},
        }


# ---- isle5 (21 Dec, Cameron: "completely redesign the island ... expanding plots, much easier to navigate, too much
# decoration ... hard to tell what anything is"): Main Street ----
# One street down the middle (x -30 to 30), four plots a side facing each other over it, a shop square across its
# middle (z 4 to 40), a travel row of portals by the Puff Bridge at the north end and the leaderboards at the south
# end. Flat lawn, no hedges, no terraces: nothing taller than a player stands between the street and a pet stage.
# The plots' stages are built at run time (src/Server/World/PlotStage, Logic/PetStage): they grow. functional.parts is
# plain coloured ground (paths, kerbs), functional.signs the big name boards (src/Client/World/BigSigns draws them).
STREET = 30          # half width
PLOT_W, PLOT_D = 52, 110
SQUARE_Z = (4, 40)
PLOTS5 = {1: (-1, -22), 2: (1, -22), 3: (-1, 66), 4: (1, 66), 5: (-1, -74), 6: (1, -74), 7: (-1, 118), 8: (1, 118)}
SAND, SAND2, KERB = "E9D7AE", "F6EBCB", "FFFFFF"
PLOT_COLOURS = ["2F9BFF", "FF4FA3", "35C04A", "FF8A1F", "8B5CF6", "FFC21A", "19C7B5", "FF4D5E"]  # = PetStage.PLOT_COLOURS
# plot-local: x across the frontage, z +55 at the street, -55 at the island's edge; the view from the pad is -z
STAGE_FRONT_Z = -2
PLOT5_LOCAL = [("P_SpawnPad_A", 0, 40, 0, "spawn"),
               ("O_UpgradeStand_1_Lite", -20, 40, 90, "stand1"), ("O_UpgradeStand_2_Lite", -20, 29, 90, "stand2"),
               ("O_UpgradeStand_3_Lite", 20, 40, 270, "stand3"), ("O_UpgradeStand_4_Lite", 20, 29, 270, "stand4"),
               ("O_UpgradeStand_2_Lite", -20, 18, 90, "stand5"), ("O_UpgradeStand_1_Lite", 20, 18, 270, "stand6"),
               ("P_GiftChest_A", 11, 49, 0, "dailyGift"), ("P_RebirthShrine_A", 20, 7, 270, "rebirth"),
               ("P_IndexBoard_A", -20, 7, 90, "index"), ("P_PlotTrophy_A", 20, 50, 270, "luckStand")]
NEST5, SHOW5 = (-17, 50), (-9, 52)


class Hub5(Hub):
    def __init__(self):
        super().__init__()
        self.parts, self.signs = [], []

    def part(self, name, c, s, colour, material="SmoothPlastic", shape=None):
        d = {"name": name, "c": [round(float(v), 2) for v in c], "s": [round(float(v), 2) for v in s], "colour": colour,
             "material": material}
        if shape:
            d["shape"] = shape
        self.parts.append(d)

    def sign(self, text, icon, c, face, colour, size=(20, 5)):
        """A big board (functional.signs): text and an Icons7 key on both faces, `face` the world yaw it looks along."""
        self.signs.append({"text": text, "icon": icon, "p": [round(float(v), 2) for v in c], "yaw": face, "colour": colour,
                           "size": list(size)})

    def solid(self, k, x, z, yaw, scale=0.85, **kw):
        pc = self.add(k, x, 0, z, yaw, **kw)
        self.box_for(pc, scale, kw.get("note") or k)
        return pc

    def ground5(self):
        for x in (-96, 0, 96):
            for z in (-96, 0, 96):
                self.add("H_Lawn_A", x, -4, z, 0, cls="ground")
        self.slab([0, -2, 0], [288, 4, 288], "ground", "hub floor")
        # the street, the square's cross street and the travel row's pavement: sand with a pale centre line and kerbs.
        # Thin plates a hair over the lawn, each its own height so no two faces share a plane
        self.part("Street", [0, 0.1, 18], [2 * STREET, 0.2, 244], SAND)
        self.part("StreetLine", [0, 0.16, 18], [14, 0.22, 244], SAND2)
        self.part("Square", [0, 0.12, sum(SQUARE_Z) / 2], [272, 0.24, SQUARE_Z[1] - SQUARE_Z[0]], SAND2)
        self.part("TravelRow", [-22, 0.13, -121], [230, 0.24, 34], SAND2)
        self.part("BridgeLane", [48, 0.15, -141], [20, 0.26, 6], SAND2)
        for sx in (-1, 1):
            for z0, z1 in ((-100, SQUARE_Z[0]), (SQUARE_Z[1], 140)):
                self.part("Kerb", [sx * STREET, 0.25, (z0 + z1) / 2], [1, 0.5, z1 - z0], KERB)

    def plots5(self):
        plots = {}
        for pid, (side, cz) in PLOTS5.items():
            cx = side * (STREET + PLOT_D / 2)
            view = (side, 0)
            yaw = yaw_for((0, -1), view)
            R = rot(yaw)
            o = np.array([cx, 0, cz], float)
            P = f"Plot{pid}"
            col = PLOT_COLOURS[pid - 1]

            def w(lx, lz):
                v = R @ np.array([lx, 0, lz], float) + o
                return [round(float(v[0]), 2), 0, round(float(v[2]), 2)]

            def box(lx, y, lz, sx, sy, sz):
                q = w(lx, lz)
                return [q[0], y, q[2]], np.abs(R) @ np.array([sx, sy, sz], float)
            info = {"plotId": P, "centre": [cx, 0, cz], "yaw": yaw, "front": list(view)}
            # the plot's own colour: a low border and a path from the street to the stage
            for lx in (-25.4, 25.4):
                self.part(f"{P}Border", *box(lx, 0.4, 0, 0.8, 0.8, PLOT_D - 2), col)
            self.part(f"{P}Path", *box(0, 0.14, 27, 12, 0.28, 55), SAND2)
            self.part(f"{P}Mat", *box(0, 0.2, 53, 16, 0.4, 4), col)
            stands = []
            for k, lx, lz, lyaw, role in PLOT5_LOCAL:
                p = w(lx, lz)
                extra = {"palette": STAND_PALETTE} if role.startswith("stand") else {}
                pc = self.add(k, p[0], 0, p[2], (lyaw + yaw) % 360, cls="M", plot=P, role=role, **extra)
                if role not in ("spawn", "luckStand"):
                    self.box_for(pc, 0.8, f"{P} {role}")
                if role.startswith("stand"):
                    stands.append({"slot": int(role[-1]), "p": pc["p"], "yaw": pc["yaw"], "kit": k,
                                   "note": "O_UpgradeStand: board faces the plot path"})
                else:
                    info[role] = {"p": pc["p"], "yaw": pc["yaw"]}
            assign_upgrades(stands, info["spawn"]["p"])
            info["stands"] = stands
            pen = w(0, STAGE_FRONT_Z - 25)
            size = np.abs(R) @ np.array([48, 1, 50], float)
            info["pen"] = {"p": pen, "size": [round(float(v)) for v in size],
                           "note": "the pet stage's ground (Logic/PetStage: 48 across, 50 deep), top at the lawn"}
            ss = w(0, 28)
            sz = np.abs(R) @ np.array([16, 6, 8], float)
            info["startSpawnZone"] = {"p": [ss[0], 3, ss[2]], "size": [round(float(v)) for v in sz], "yaw": 0,
                                      "note": "on the path between the pad and the stage"}
            fr = next((st for st in stands if st.get("upgradeId") == "FireRate"), None)
            nest, show = w(*NEST5), w(*SHOW5)
            self.box_for(self.add("P_NestPedestal_A", nest[0], 0, nest[2], yaw, cls="S", plot=P, role="nest"), 0.85, f"{P} nest pedestal")
            face = (yaw + 180) % 360
            info["markers"] = [mk for mk in (
                {"name": "Guide_StandFireRate", "p": [fr["p"][0], 3, fr["p"][2]], "size": [4, 6, 4], "tags": ["OnboardingTarget"],
                 "attributes": {"GuideKey": "Stand:FireRate", "PlotIndex": pid}} if fr else None,
                {"name": "Guide_Pen", "p": [w(0, 2)[0], 3, w(0, 2)[2]], "size": [6, 6, 6], "tags": ["OnboardingTarget"],
                 "attributes": {"GuideKey": "Pen", "PlotIndex": pid}},
                {"name": "NestSpot", "p": [nest[0], 3, nest[2]], "size": [3, 0.5, 3], "tags": ["PlotNestSpot", "PaintNest"],
                 "attributes": {"PlotIndex": pid, "FaceYaw": face}},
                {"name": "ShowcaseSpot", "p": [show[0], 0.5, show[2]], "size": [5, 1, 5], "tags": ["PlotShowcaseSpot"],
                 "attributes": {"PlotIndex": pid, "FaceYaw": face}}) if mk]
            plots[P] = info
        return plots

    def build(self):
        self.ground5()
        self.rock_edge()
        self.islets()
        self.puff_bridge()
        plots = self.plots5()

        # travel row: the portals in the order the islands open, the bridge to the first island beside them
        pf = []
        for isl, x, name, col in (("Meadow", 16, "PUFFMEADOW", "35C04A"), ("Candy", -20, "SUGAR SHELF", "FF4FA3"),
                                  ("Crystal", -56, "GLASSREACH", "2F9BFF"), ("Storm", -92, "THUNDERHEAD", "8B5CF6")):
            self.add(f"H_Portal_{isl}", x, 0, -130, 0, cls="XL", role="portal", islandId=isl)
            for sx in (-10, 10):
                self.slab([x + sx, 14.5, -130], [4, 29, 6], "prop", "portal pillar")
            pf.append({"islandId": isl, "p": [x, 0, -130], "yaw": 0, "passage": "10 x 17 studs along local Z"})
            self.sign(name, "island", [x, 31.8, -130], 180, col, (24, 5))
        self.sign("CATCH PETS", "arrow_right", [48, 17, -143], 180, "FF8A1F", (22, 6))

        # shop square: the Pod Shop and its pods west, fusing and skills east, the fountain in the middle
        mid = sum(SQUARE_Z) / 2
        self.add("H_HeroFountain_A", 0, 0, mid, 0, cls="XL", role="fountain")
        self.slab([0, 1, mid], [23, 2, 23], "prop", "fountain basin")
        self.slab([0, 15, mid], [10, 26, 10], "prop", "fountain spire")
        shop = self.solid("H_EggShop_A", -84, mid, 270, 0.9, cls="XL", role="eggShop", note="egg shop")
        self.sign("PET PODS", "egg", [-84, 23.8, mid], 90, "FF4FA3", (24, 6))
        egg = []
        for n, z in enumerate((8, 17, 27, 36)):
            self.solid("O_EggAltar_A", -58, z, 270, 0.8, cls="M", role="eggStand", slot=n + 1, note="egg stand")
            egg.append({"slot": n + 1, "p": [-58, 0, z], "yaw": 270})
        inter = []
        for k, name, role, x, z, yaw, prompt, text, icon, col, sy in (
                ("H_FusionForge_A", "FusionForge", "fusionForge", 56, mid, 90, [12, 8, 12], "FUSE PETS", "fuse", "FF8A1F", 16.8),
                ("H_SkillShrine_A", "SkillShrine", "skillShrine", 90, mid, 90, [12, 10, 12], "SKILLS", "skills", "8B5CF6", 30.3),
                ("H_GroupBoard_A", "GroupBoard", "groupBoard", 122, mid, 90, [8, 8, 12], None, None, None, 0)):
            pc = self.solid(k, x, z, yaw, 0.85, cls="L", role=role, note=name)
            inter.append({"name": name, "role": role, "p": pc["p"], "yaw": yaw, "promptSize": prompt, "tags": [name], "attributes": {}})
            if text:
                self.sign(text, icon, [x, sy, z], 270, col, (20, 5))

        # south end: the wall of fame closes the street
        mounts = []
        for n, (x, board) in enumerate(((-20, "TopIncome"), (0, "TotalTames"), (20, "Rebirths"))):
            self.add("H_BoardMount_A", x, 0, 136, 0, cls="M", role="boardMount")
            self.slab([x, 0.5, 136], [16, 1, 3], "prop", "board mount plinth")
            for sx in (-7, 7):
                self.slab([x + sx, 7.5, 136], [2, 13, 2], "prop", "board mount pillar")
            mounts.append({"name": f"LeaderboardMount{n + 1}", "p": [x, 6, 135.4], "size": [12, 10, 0.4],
                           "tags": ["LeaderboardMount", "Leaderboard"],
                           "attributes": {"MountId": f"South{n + 1}", "FaceYaw": 0, "Board": board, "Note": "board faces -Z (north, up the street)"}})
        self.sign("TOP PLAYERS", "leaderboard", [0, 18.4, 136], 0, "FFC21A", (26, 6))
        lb = self.solid("H_Leaderboard_A", 84, -137, 180, 1.0, cls="L", role="leaderboard", note="leaderboard")

        # the only dressing: lamps where two plots meet along the street, and big trees out of every sight line
        for sx in (-1, 1):
            for z in (-100, -48, SQUARE_Z[0], SQUARE_Z[1], 92):
                self.add("H_Lantern_A", sx * STREET, 0, z, 0, cls="S", role="lantern")
                self.slab([sx * STREET, 5, z], [1.2, 10, 1.2], "prop", "lantern post")
        for k, x, z in (("N_Tree_Puff_L_A", -126, 22), ("N_Tree_Puff_L_A", 130, -122), ("N_Tree_Puff_M_B", -130, -122)):
            self.add(k, x, 0, z, 0, cls="L", palette="Meadow", role="landmark")
            self.slab([x, 5, z], [3, 10, 3], "prop", "tree trunk")
        return {
            "hubId": "Hub", "palette": "Hub",
            "frame": "hub-local = world: centre (0, 0, 0), lawn top y 0, -Z north, studs (Config.Islands.Hub origin (-144, 0, -144), cell 96)",
            "generator": "tools/voxel/compose/islands/hub.py",
            "notes": ["isle5 Main Street: street x -30..30, 8 plots of 52 x 110 facing it, shop square z 4..40, travel row z -138..-104, leaderboards z 136.",
                      "Pet stages are built at run time (Server/World/PlotStage) on each plot's Pen part; functional.parts is plain coloured ground.",
                      "Pieces are art (solid false); collisionSlabs hold the floor, the bridge deck and one box per prop."],
            "pieces": self.pieces, "collisionSlabs": self.slabs,
            "functional": {
                "plots": plots, "portals": pf, "eggShop": {"p": shop["p"], "yaw": shop["yaw"], "eggStands": egg},
                "leaderboard": {"p": lb["p"], "yaw": lb["yaw"]}, "flockRing": {"p": [0, 0, mid], "radius": 17},
                "puffBridge": {"from": [48, 0, -144], "to": [48, 0, -240], "toStage": "Meadow_01", "width": BRIDGE_WALK,
                               "mouth": BRIDGE_MOUTH, "note": "flat deck slab, top y 0; bridge-deck check"},
                "interactables": inter, "markers": self.guide_markers() + mounts, "parts": self.parts, "signs": self.signs,
                "fallBarriers": [{"c": [0, 6, -144.5], "s": [288, 12, 1], "gap": {"x": [40, 56]}},
                                 {"c": [0, 6, 144.5], "s": [288, 12, 1]}, {"c": [-144.5, 6, 0], "s": [1, 12, 288]},
                                 {"c": [144.5, 6, 0], "s": [1, 12, 288]}],
            },
            "shell": {"streaming": "Persistent", "pieces": self.shell},
        }


def build():
    h = Hub5()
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
             ("top-down (north up)", (0, 520, 0.6), (0, 0, 0), None, 560)]
    for pid, cap in (("Plot6", "south"), ("Plot2", "north"), ("Plot7", "south-west corner"), ("Plot4", "east")):
        eye, tgt = spawn_view(P[pid])
        views.append((f"first view from the {pid} spawn pad ({cap}, third person)", eye, tgt, 70, None))
    views += [("at the fountain, looking north to the portals and the islands", (12, 7, 42), (0, 50, -400), 70, None),
              ("egg shop and market stalls from the plaza", (12, 11, 56), (-34, 3, 20), 62, None),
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
