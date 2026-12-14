"""Hub (Skyport): assets/world/layouts/Hub/hub.json. Hub-local = world coordinates (centre (0, 0, 0)), -Z north.
3 x 3 cells of 96 studs: the plaza in the centre cell, 8 plots (64 x 64) in the outer cells, all axis-aligned.

Budget (world_spec 3.4, hub column): 60k tris, 900 MeshParts, 60 unique meshes, 200 collision, 40 Neon, 20
transparent, for the plaza and the 8 plots. The underside (shell) is listed separately, like an island shell.
Dressing (hub2, 12 Dec): see edge(), rim(), plot_path(), plaza(), gardens() and islets(); every dressing piece is
placed in a palette it is already uploaded with, except D_Flag_A's Candy_A, Crystal_A and Storm_A textures.
Plots (hub2): a P_PenFence_A_Lite ring and the four O_UpgradeStand_<n>_Lite stands (no Neon; the full stands
took the hub to 70.7k triangles and 47 Neon), so the 8 plots carry 3 Neon parts each (gift chest, rebirth shrine, Index
board) and the plaza keeps its portals, shop and fountain.
"""
from __future__ import annotations

import json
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

    def path(self, x, z, along_x, corner=None):
        """One 16-stud path tile (T_Path_Straight_B, an 8-stud stone strip, 6 tris) or a corner (corner = the two world
        directions its arms open to). Paths sit on the lawn, top half a stud up."""
        if max(abs(x), abs(z)) < 72:
            return None     # (hub5b) on or against the lawn terrace: the terrace steps are the way up
        if corner:
            yaw = yaw_two((0, -1), (1, 0), corner[0], corner[1])
            return self.add("T_Path_Corner_B", x, 0, z, yaw, cls="path", palette=PATH_PALETTE)
        return self.add("T_Path_Straight_B", x, 0, z, 90 if along_x else 0, cls="path", palette=PATH_PALETTE)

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
        for x, z, yaw in ((0, -11, 0), (0, 23, 0), (17, 6, 90)):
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

    def interactables(self) -> list[dict]:
        """(hub4, pass 4) Skill Shrine on the plaza's south-east, in view of the south plots' spawn pads and the
        fountain; Fusion Forge on the lawn by the south-east pens (between Plot6 and Plot5, south of the Plot5 path).
        BuildStages adopts each piece into Functional.<name>, adds an invisible Prompt part as PrimaryPart and tags the
        Model (SkillShrine: stattree4's client adds the ProximityPrompt; FusionForge: pets4-ui opens the Fuse tab)."""
        out = []
        for k, name, role, x, z, yaw, tag, prompt in (
                ("H_SkillShrine_A", "SkillShrine", "skillShrine", 24, 36, 0, "SkillShrine", [12, 10, 12]),
                ("H_FusionForge_A", "FusionForge", "fusionForge", 50, 54, 0, "FusionForge", [12, 8, 10])):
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
        """Puff Bridge to Meadow_01 (z -144 to -240 at x = +48): B_BridgeGrand_End at both ends (gate posts and
        lanterns, a 16-stud mouth that matches the rim lip openings), two B_BridgeGrand_32 spans between them: 20
        studs walkable between the rails. Art is solid false; collision is ONE flat deck slab (top y 0, flush with the
        plaza and Meadow_01's floor), a rail box each side and a box per gate post (validate_layout bridge-deck)."""
        y = -10  # the kits' deck top is 10 studs above their anchor
        self.add("B_BridgeGrand_End_A", 48, y, -152, 90, cls="detail", role="bridge")
        for z in (-176, -208):
            self.add("B_BridgeGrand_32_A", 48, y, z, 90, cls="detail", role="bridge")
        self.add("B_BridgeGrand_End_A", 48, y, -232, 270, cls="detail", role="bridge")
        self.slab([48, -1, -192], [BRIDGE_WALK, 2, 96], "ground", "Puff Bridge deck")
        for sx in (-1, 1):
            self.slab([48 + sx * (BRIDGE_WALK / 2 + 1), 2.5, -192], [2, 5, 96], "prop", "Puff Bridge rail")
            for z in (-146, -238):
                self.slab([48 + sx * (BRIDGE_MOUTH / 2 + 2), 6, z], [4, 12, 4], "prop", "Puff Bridge gate post")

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

        # bridge lane north from the plaza between Plot2 and Plot3
        for z in (-72, -88, -104, -120, -136):     # (hub5b) from the terrace's foot
            self.add("T_Path_Straight_B", 48, 0, z, 0, cls="path")

        # plaza
        # (hub5) the hero centrepiece: basin, rock spire with falls, a giant tamed creature on top (40 studs)
        f = self.add("H_HeroFountain_A", 0, PY, 6, 0, cls="XL", role="fountain")
        self.slab([0, PY + 1, 6], [23, 2, 23], "prop", "fountain basin")
        self.slab([0, PY + 15, 6], [10, 26, 10], "prop", "fountain spire")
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

        # plots: front faces the plaza (corner plots face along the north-south axis)
        # (silhouette3, review pass 3 item 13) plots 1 to 3 used to face south across the plaza at empty sea; they are
        # turned to face north, to the islands: front (0, -1), and their layout mirrored front to back (TURNED), so
        # the spawn pad stays on the plaza side and the pen lies ahead of it, with the rim and Puffmeadow, Sugar
        # Shelf, Glassreach and Thunderhead beyond. Every plot now has its spawn by the plaza and its pen outward.
        cells = {1: (-96, -96, (0, -1)), 2: (0, -96, (0, -1)), 3: (96, -96, (0, -1)), 4: (96, 0, (-1, 0)),
                 5: (96, 96, (0, -1)), 6: (0, 96, (0, -1)), 7: (-96, 96, (0, -1)), 8: (-96, 0, (1, 0))}
        TURNED = {1, 2, 3}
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
        # the turned plots' local layout, mirrored front to back: the pad on the far (+z) side, the pen ahead of it
        # (its gate turned to face the pad), stands beside the pad with slot 1 and 3 the nearer the front, gift chest
        # and rebirth shrine turned to face the pad
        mirror = {"spawn": (0, 20, 0), "stand1": (-26, 8, 90), "stand2": (-26, 24, 90), "stand3": (26, 8, 270),
                  "stand4": (26, 24, 270), "dailyGift": (-22, -24, 180), "rebirth": (22, -10, 180),
                  "index": (-24, -12, 90)}
        for pid, (cx, cz, front) in cells.items():
            yaw = yaw_for((0, -1), front)
            R = rot(yaw)
            m = -1 if pid in TURNED else 1
            o = np.array([cx, 0, cz], float)
            info = {"plotId": f"Plot{pid}", "centre": [cx, 0, cz], "yaw": yaw, "front": list(front)}
            stands = []
            for k, lx, lz, lyaw, role in local:
                if m < 0:
                    lx, lz, lyaw = mirror[role]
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
            p = R @ np.array([0, 0, 12.0 * m]) + o
            self.add("P_PenFence_A_Lite", p[0], 0, p[2], (yaw + (180 if m < 0 else 0)) % 360, cls="M", plot=f"Plot{pid}",
                     role="penFence", palette=STAND_PALETTE)
            for sx, sz, sw, sd in ((-9, -1, 10, 1), (9, -1, 10, 1), (0, 25, 28, 1), (-13, 12, 1, 26), (13, 12, 1, 26)):
                c = R @ np.array([sx, 2.5, sz * m]) + o
                self.slab(c, np.abs(R) @ np.array([sw, 5, sd]), "prop", f"Plot{pid} pen fence")
            pen = R @ np.array([0, 0, 12.0 * m]) + o
            info["pen"] = {"p": [round(pen[0]), 0, round(pen[2])], "size": [22, 1, 22], "note": "Pen part: the fenced lawn (pen floor top at y 0)"}
            ss = R @ np.array([0, 0, -5.0 * m]) + o
            info["startSpawnZone"] = {"p": [round(ss[0]), 3, round(ss[2])], "size": [12, 6, 6], "yaw": 0,
                                      "note": "15 studs from the spawn pad, axis-aligned (spec 3.3)"}
            # hub2: the white P_PlotBorder kerbs went (they read as blank bars); the gardens between plots and the
            # stone paths now mark the plots
            self.plot_path(pid, o, R, front, m)
            t = R @ np.array([24, 0, 24.0 * m]) + o
            if pid % 2:                      # (hub4) corner plots keep their tree; the middle plots' went for budget
                self.add("N_Tree_Puff_S_A", t[0], 0, t[2], 90 * (pid % 4), cls="L", plot=f"Plot{pid}")
                self.slab([t[0], 4, t[2]], [2, 8, 2], "prop", f"Plot{pid} tree trunk")
            # (hub4) onboarding targets on the plot (OnboardingTarget, GuideKey, PlotIndex): the first-upgrade stand
            # and the pen, built as invisible parts under the plot (BuildStages buildMarkers)
            fr = next((st for st in stands if st.get("upgradeId") == "FireRate"), None)
            info["markers"] = [m for m in (
                {"name": "Guide_StandFireRate", "p": [fr["p"][0], 3, fr["p"][2]], "size": [4, 6, 4],
                 "tags": ["OnboardingTarget"], "attributes": {"GuideKey": "Stand:FireRate", "PlotIndex": pid}}
                if fr else None,
                {"name": "Guide_Pen", "p": [info["pen"]["p"][0], 3, info["pen"]["p"][2]], "size": [6, 6, 6],
                 "tags": ["OnboardingTarget"], "attributes": {"GuideKey": "Pen", "PlotIndex": pid}}) if m]
            plots[f"Plot{pid}"] = info

        self.puff_bridge()

        # edge dressing: cottages at the outer corners (hub2: the sky pier went; it stood behind the fall barrier,
        # carried a Neon part and two meshes, and the parapet and islets now dress the south edge)
        for k, x, z, yaw in (("H_House_A", -132, -56, 90), ("H_House_C", 132, -56, 270), ("H_House_C", -132, 52, 90)):
            pc = self.add(k, x, 0, z, yaw, cls="L")
            self.box_for(pc, 0.8, "house")

        self.gardens()
        self.rim()
        inter = self.interactables()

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
                "Plots: spawn pad at the front, P_PenFence_A_Lite pen behind it (gate gap toward the spawn), four O_UpgradeStand_<n>_Lite pieces in two columns either side of the spawn pad (boards facing inward), gift chest and rebirth shrine beside the pen, Index board beside the pen, border posts.",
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
                "markers": self.guide_markers(),
                "fallBarriers": [{"c": [0, 6, -144.5], "s": [288, 12, 1], "gap": {"x": [40, 56]}},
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
