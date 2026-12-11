#!/usr/bin/env python3
"""Stage layout generator (world_spec 7.3). Writes a first-pass layout JSON for the layout builder's hand pass.

  python3 tools/voxel/layoutgen.py Meadow_07                 # -> assets/world/layouts/Meadow/Meadow_07.json
  python3 tools/voxel/layoutgen.py Meadow_07 --out /tmp/x.json --preview
  python3 tools/voxel/layoutgen.py --example                  # write an example _stages.json to stdout

Reads assets/world/layouts/<Island>/_stages.json (the layout builder keeps it in step with Config/Stages.luau):
  {"island": "Meadow", "massif": [[1,1],[1,2],[1,3],[2,3]],
   "theme": {"XL": [...KitIds], "L": [...], "M": [...], "S": [...], "setPiece": "O_Windmill"},   # island defaults
   "stages": {"Meadow_07": {"order": 7, "cell": [0, 0], "floorY": 30, "palette": "Meadow_B",
                            "prev": "Meadow_06", "next": "Meadow_08", "setPiece": "O_BeehiveTree",
                            "outpost": false, "theme": {...optional overrides...}}}}
Generates, seeded by StageId: an 8 x 8 ground-tile height map with up to 2 terraces (+4 studs, at most 35% of
the pad); border pieces (rim on outer edges, cliffs where a neighbour or the massif is higher, stairs in the gate
passages); an 8-stud path from the entry gate to the exit gate; Poisson-disk props in 4 classes (spacing XL 24,
L 12, M 6, S 3 studs) clear of the path, gates and waypoint, with tall props kept off the massif side and one
32-stud vista opening kept low; the set-piece in the entry gate's 60-degree view cone; waypoint, chest, outpost,
spawn zones. KitIds that are not built yet are written anyway (with an "est" size) so the layout can land first.
Coordinates are stage-local: origin = cell centre at floorY, -Z is north, studs.
"""
from __future__ import annotations

import argparse
import json
import re
import math
import os
import sys
import zlib

import numpy as np


# Builds must not depend on Python's per-process string hashing (a def that used hash(str) once produced different
# textures on every run), so every kit tool re-executes itself with a fixed hash seed.
if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from voxkit import kit, shapes  # noqa: E402

LAYOUTS = os.path.join(kit.REPO, "assets", "world", "layouts")
CELL, PAD, TILE = 128, 112, 16
HALF = CELL / 2
SPACING = {"XL": 24, "L": 12, "M": 6, "S": 3}
TARGET = {"XL": 3, "L": 12, "M": 26, "S": 60}
EST = {"XL": [16, 24, 16], "L": [8, 14, 8], "M": [4, 4, 4], "S": [2, 1, 2]}
EDGES = {"N": (0, -1), "S": (0, 1), "W": (-1, 0), "E": (1, 0)}
# yaw for T_Path_Corner by the two directions it opens to (the mesh opens north and east at yaw 0)
PATH_CORNER_YAW = {frozenset({(0, -1), (1, 0)}): 0, frozenset({(-1, 0), (0, -1)}): 90,
                   frozenset({(0, 1), (-1, 0)}): 180, frozenset({(1, 0), (0, 1)}): 270}
DEFAULT_THEME = {
    "XL": ["N_Tree_Puff_L_A", "N_Tree_Puff_L_B", "N_Tree_Puff_L_C"],
    "L": ["N_Tree_Puff_M_A", "N_Tree_Puff_M_B", "N_Tree_Puff_M_C", "N_Tree_Fruit_M_A", "N_Rock_L_A", "N_Rock_L_B"],
    "M": ["N_Bush_M_A", "N_Bush_M_B", "N_Rock_M_A", "N_Rock_M_B", "N_Mushroom_S_A", "N_Bush_S_A"],
    "S": ["N_GrassTuft_A", "N_GrassTuft_B", "N_GrassTuft_C", "N_Flowers_Patch_A", "N_Flowers_Patch_B", "N_Rock_S_A"],
    "ground": ["T_Ground_Flat_A", "T_Ground_Flat_B", "T_Ground_Flat_C", "T_Ground_Flat_D"],
    "edge": ["T_Ground_Edge_Straight_A", "T_Ground_Edge_Straight_B"],
    "path": "T_Path_Straight_A", "pathCorner": "T_Path_Corner_A",
    "cliff": "T_Cliff_Straight_H8_A", "stairs": "T_Ramp_Stairs_H5_A", "parapet": "T_Rim_Parapet_16_A",
    # wall heights for rises to a higher neighbour: stacked from the neighbour's floor down, so the top is flush
    "cliffs": {"8": "T_Cliff_Straight_H8_A", "16": "T_Cliff_Straight_H16_A", "24": "T_Cliff_Straight_H24_A",
               "32": "T_Cliff_Straight_H32_A", "48": "T_Cliff_Straight_H48_A"},
    "gate": "G_GateArch_{island}", "waypoint": "O_WaypointPad_A", "chest": "O_PaintChest_A", "outpost": "O_OutpostHut_A",
    "setPiece": "O_RuinArch_A",
}


def edge_toward(cell, other) -> str | None:
    dx, dz = other[0] - cell[0], other[1] - cell[1]
    for k, v in EDGES.items():
        if (dx, dz) == v:
            return k
    return None


def gate_pose(edge: str) -> dict:
    dx, dz = EDGES[edge]
    # passage runs across the edge: along Z on N/S edges (yaw 0), along X on E/W edges (yaw 90)
    return {"p": [dx * (HALF - 4), 0, dz * (HALF - 4)], "yaw": 0 if dz else 90, "edge": edge}


def node_xz(c):
    return -48.0 + 16 * c[0], -48.0 + 16 * c[1]


def snap(v, step=1.0):
    return round(v / step) * step


class Gen:
    def __init__(self, island_data: dict, stage_id: str, index: dict):
        self.isl = island_data
        self.sid = stage_id
        self.st = island_data["stages"][stage_id]
        self.theme = dict(DEFAULT_THEME)
        self.theme.update(island_data.get("theme", {}))
        self.theme.update(self.st.get("theme", {}))
        self.rng = np.random.default_rng(zlib.crc32(stage_id.encode()))
        self.index = index
        self.pieces: list[dict] = []
        self.island = island_data.get("island", stage_id.split("_")[0])

    def neighbour(self, edge):
        cx, cz = self.st["cell"]
        dx, dz = EDGES[edge]
        cell = [cx + dx, cz + dz]
        for sid, s in self.isl["stages"].items():
            if list(s["cell"]) == cell:
                return sid, s
        if cell in [list(c) for c in self.isl.get("massif", [])]:
            return "massif", {"floorY": 10 ** 6}
        return None, None

    def add(self, kit_id, p, yaw=0, solid=True, cls=None, **extra):
        meta = self.index.get(kit_id)
        pc = {"kit": kit_id, "p": [snap(p[0]), snap(p[1], 0.5), snap(p[2])], "yaw": int(yaw) % 360, "solid": solid}
        if cls:
            pc["class"] = cls
        est = extra.pop("est", EST.get(cls, [4, 4, 4]))
        if not meta:
            pc["est"] = est
        pc.update(extra)
        self.pieces.append(pc)
        return pc

    def run(self) -> dict:
        st = self.st
        prev_edge = edge_toward(st["cell"], self.isl["stages"][st["prev"]]["cell"]) if st.get("prev") in self.isl["stages"] else st.get("entryEdge", "S")
        next_edge = edge_toward(st["cell"], self.isl["stages"][st["next"]]["cell"]) if st.get("next") in self.isl["stages"] else st.get("exitEdge")
        gate_in = gate_pose(prev_edge)
        gate_out = gate_pose(next_edge) if next_edge else None

        # ---- height map: 8 x 8 tiles, up to 2 terraces of +4, away from gates and the straight path line
        heights = np.zeros((8, 8))
        path_cells = self.route(prev_edge, next_edge)
        blocked = {(c[0] + di, c[1] + dj) for c in path_cells for di in (0, 1) for dj in (0, 1)}
        for e in (prev_edge, next_edge):
            if e:
                blocked |= self.edge_cells(e, width=3)
        n_terr = int(self.rng.integers(0, 3))
        for _ in range(n_terr):
            for _try in range(20):
                cx, cz = self.rng.integers(1, 7, 2)
                rad = float(self.rng.uniform(1.2, 2.2))
                cells = {(i, j) for i in range(8) for j in range(8) if (i - cx) ** 2 + (j - cz) ** 2 <= rad * rad}
                if not cells & blocked and (heights > 0).sum() + len(cells) <= 0.35 * 64 * (PAD / CELL) ** 2:
                    for c in cells:
                        heights[c] = 4
                    blocked |= {(i + di, j + dj) for i, j in cells for di in (-1, 0, 1) for dj in (-1, 0, 1)}
                    break
        ground = self.theme["ground"]
        # outer edges (no stage or massif beyond): the island rim, edge tiles dropping outward plus a parapet
        outer = {e for e in "NSWE" if self.neighbour(e)[0] is None}
        gate_edges = {e for e in (prev_edge, next_edge) if e}
        for i in range(8):
            for j in range(8):
                x, z = -HALF + TILE / 2 + i * TILE, -HALF + TILE / 2 + j * TILE
                h = heights[i, j]
                raised_edge = h > 0 and any(heights[i + di, j + dj] < h for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1))
                                            if 0 <= i + di < 8 and 0 <= j + dj < 8)
                rim = [e for e, on in (("N", j == 0), ("S", j == 7), ("W", i == 0), ("E", i == 7))
                       if on and e in outer and not (e in gate_edges and (i if e in "NS" else j) in (3, 4))]
                if rim and h == 0:
                    yaw = {"N": 0, "E": 270, "S": 180, "W": 90}[rim[0]]  # edge tile front (-Z) is the drop
                    self.add(self.pick(self.theme["edge"]), (x, h - 14, z), yaw, solid=True, cls="ground",
                             est=[16, 14, 16], rim=True)
                elif raised_edge:
                    # terrace rim: an edge tile facing the lower side (front -Z is the drop)
                    for di, dj, yaw in ((0, -1, 0), (1, 0, 270), (0, 1, 180), (-1, 0, 90)):
                        ii, jj = i + di, j + dj
                        if 0 <= ii < 8 and 0 <= jj < 8 and heights[ii, jj] < h:
                            self.add(self.pick(self.theme["edge"]), (x, h - 14, z), yaw, solid=True, cls="ground",
                                     est=[16, 14, 16], terrace=True)
                            break
                else:
                    self.add(self.pick(ground), (x, h - 4, z), 90 * int(self.rng.integers(0, 4)), solid=True,
                             cls="ground", est=[16, 4, 16])
        self.heights = heights

        # ---- borders
        for e in "NSWE":
            nid, ns = self.neighbour(e)
            gate_here = e in (prev_edge, next_edge)
            for k in range(8):
                along = -HALF + TILE / 2 + k * TILE
                dx, dz = EDGES[e]
                x, z = (dx * (HALF - 4), along) if dx else (along, dz * (HALF - 4))
                yaw = {"N": 0, "S": 180, "W": 90, "E": 270}[e]
                in_gate = gate_here and abs(along) < TILE / 2 + 1
                if in_gate:
                    if ns and ns.get("floorY", 0) > st["floorY"]:
                        self.add(self.theme["stairs"], (x, 0, z), (yaw + 180) % 360, solid=True, cls="border",
                                 est=[16, 5, 10])
                    continue
                if nid is None:
                    self.add(self.theme["parapet"], (x, 0, z), yaw, solid=True, cls="border", est=[16, 1.5, 1])
                elif ns["floorY"] > st["floorY"]:
                    rise = ns["floorY"] - st["floorY"]
                    if nid == "massif":
                        rise = min(self.isl.get("massifTopY", st["floorY"] + 48) - st["floorY"], 48)
                    for kit_id, y0, hh in self.wall_stack(rise):
                        self.add(kit_id, (x, y0, z), (yaw + 180) % 360, solid=True, cls="border", est=[16, hh, 3])
        # ---- path
        self.path_pieces(path_cells, prev_edge, next_edge)
        # ---- gates, waypoint, chest, set-piece, outpost
        gate_id = self.theme["gate"].format(island=self.island)
        self.add(gate_id, gate_in["p"], gate_in["yaw"], solid=True, cls="gate", est=[20, 24, 4], role="gateIn")
        inward = -np.array(EDGES[prev_edge], float)
        side = np.array([inward[1], -inward[0]])
        wp = np.array([gate_in["p"][0], gate_in["p"][2]]) + inward * 24 + side * 14
        self.add(self.theme["waypoint"], (wp[0], 0, wp[1]), 0, solid=False, cls="func", est=[8, 1, 8], role="waypoint")
        keep_clear = [(np.array([gate_in["p"][0], gate_in["p"][2]]), 12), (wp, 12)]
        if gate_out:
            keep_clear.append((np.array([gate_out["p"][0], gate_out["p"][2]]), 12))
        sp_id = st.get("setPiece") or self.theme["setPiece"]
        sp_rad = self.radius_of(sp_id)
        sp = self.place_set_piece(gate_in, path_cells, keep_clear, sp_rad)
        self.add(sp_id, (sp[0], self.h_at(sp), sp[1]), self.yaw_toward(sp, gate_in["p"]), solid=True, cls="XL",
                 est=[16, 28, 16], role="setPiece")
        keep_clear.append((sp, sp_rad + 4))
        # keep the sightline from the gate to the set-piece free of tall props
        gxz = np.array([gate_in["p"][0], gate_in["p"][2]], float)
        self.sightline = [(gxz + (sp - gxz) * t, 5.0) for t in np.linspace(0.1, 0.9, 9)]
        self.set_piece_zone = (sp, sp_rad)
        vista = self.vista_zone(prev_edge, next_edge)
        vcen = np.array([vista["c"][0], vista["c"][2]])
        keep_clear.append((vcen, max(vista["size"][0], vista["size"][2]) / 2 + 4))  # nothing big in the vista
        chest = self.far_corner(gate_in, keep_clear)
        self.add(self.theme["chest"], (chest[0], self.h_at(chest), chest[1]), self.yaw_toward(chest, (0, 0, 0)),
                 solid=True, cls="M", est=[3, 2.5, 2], role="chest")
        if st.get("outpost"):
            op = self.far_corner(gate_in, keep_clear + [(chest, 16)], prefer="side")
            self.add(self.theme["outpost"], (op[0], self.h_at(op), op[1]), self.yaw_toward(op, (0, 0, 0)), solid=True,
                     cls="XL", est=[12, 14, 12], role="outpost")
            keep_clear.append((op, 14))
        # ---- scatter
        keep_clear.pop(next(i for i, (c, r) in enumerate(keep_clear) if c is vcen))  # small props may sit in the vista
        self.scatter(path_cells, keep_clear, vista)
        functional = {
            "waypoint": [snap(wp[0]), 0, snap(wp[1])],
            "gateIn": {"p": gate_in["p"], "yaw": gate_in["yaw"]},
            "gateOut": {"p": gate_out["p"], "yaw": gate_out["yaw"]} if gate_out else None,
            "spawnZones": self.spawn_zones(),
            "chest": {"p": [snap(chest[0]), 0, snap(chest[1])], "yaw": 0},
            "eggAltar": None, "stands": None,
            "vista": vista,
            "fallBarriers": self.fall_barriers(outer, gate_edges),
        }
        return {"stageId": self.sid, "palette": st.get("palette", f"{self.island}_A"), "cell": st["cell"],
                "floorY": st["floorY"], "generator": "tools/voxel/layoutgen.py v1", "pieces": self.pieces,
                "functional": functional}

    # ---- helpers ------------------------------------------------------------------------------------------------
    def wall_stack(self, rise: float) -> list[tuple[str, float, float]]:
        """Cliff pieces (kit, base y, height) for a wall up to a neighbour `rise` studs higher, stacked down from the
        neighbour's floor so the top is flush with it (a 5-stud rise is one H8 at y -3, not an H8 sticking 3 up). The
        lowest piece may sink below this floor; that part is hidden."""
        sizes = {int(k): v for k, v in (self.theme.get("cliffs") or {}).items() if v in self.index or not self.index}
        if not sizes:
            m = re.search(r"_H(\d+)", self.theme["cliff"])
            sizes = {int(m.group(1)) if m else 8: self.theme["cliff"]}
        out, top, left = [], float(rise), float(rise)
        while left > 0.01:
            fit = [h for h in sorted(sizes) if h >= left]
            h = fit[0] if fit else max(sizes)
            out.append((sizes[h], top - h, h))
            top -= h
            left -= h
        return out

    def fall_barriers(self, outer, gate_edges) -> list[dict]:
        """Invisible 12-stud walls on the outer rim (spec 3.1), split round a gate passage on that edge."""
        out = []
        for e in sorted(outer):
            dx, dz = EDGES[e]
            spans = [(-HALF, -8), (8, HALF)] if e in gate_edges else [(-HALF, HALF)]
            for a, b in spans:
                mid, length = (a + b) / 2, b - a
                c = [dx * (HALF + 0.5), 6, mid] if dx else [mid, 6, dz * (HALF + 0.5)]
                sz = [1, 12, length] if dx else [length, 12, 1]
                out.append({"c": c, "s": sz, "edge": e})
        return out

    def pick(self, pool):
        return pool[int(self.rng.integers(len(pool)))]

    def edge_cells(self, e, width=2):
        dx, dz = EDGES[e]
        out = set()
        for k in range(3, 5):
            for d in range(width):
                if dx:
                    out.add((0 + d if dx < 0 else 7 - d, k))
                else:
                    out.add((k, 0 + d if dz < 0 else 7 - d))
        return out

    def route(self, a, b):
        """Tile cells of the path: from gate a's edge to gate b's edge (or to the centre if no exit), one bend."""
        # path nodes sit on a 7 x 7 grid offset half a tile from the ground tiles (x, z = -48 .. 48 step 16), so the
        # node line through x = 0 / z = 0 meets the gate passages, which are centred on the cell edge midpoints
        def entry(e):
            dx, dz = EDGES[e]
            return (0 if dx < 0 else 6, 3) if dx else (3, 0 if dz < 0 else 6)
        s = entry(a)
        t = entry(b) if b else (3, 3)
        axis_in = 0 if EDGES[a][0] else 1  # entering from W/E travels along x, from N/S along z
        other = 1 - axis_in
        cur = list(s)
        cells = [tuple(cur)]

        def walk(axis, target):
            while cur[axis] != target:
                cur[axis] += 1 if target > cur[axis] else -1
                cells.append(tuple(cur))

        opposite = b and EDGES[a][0] == -EDGES[b][0] and EDGES[a][1] == -EDGES[b][1]
        if opposite:
            # S-bend: in to a seeded middle lane, across, then on to the far gate
            mid = int(self.rng.integers(1, 6))
            walk(axis_in, mid)
            walk(other, t[other])
            walk(axis_in, t[axis_in])
        else:
            walk(axis_in, t[axis_in])
            walk(other, t[other])
        return cells

    def path_pieces(self, cells, a, b):
        for idx, c in enumerate(cells):
            x, z = node_xz(c)
            prev = cells[idx - 1] if idx else None
            nxt = cells[idx + 1] if idx + 1 < len(cells) else None
            dirs = set()
            for o in (prev, nxt):
                if o:
                    dirs.add((o[0] - c[0], o[1] - c[1]))
            if prev is None:
                dirs.add(tuple(EDGES[a]))
            if nxt is None and b:
                dirs.add(tuple(EDGES[b]))
            h = 0.0
            if dirs <= {(0, 1), (0, -1)}:
                self.add(self.theme["path"], (x, h, z), 0, solid=False, cls="path", est=[16, 0.5, 16])
            elif dirs <= {(1, 0), (-1, 0)}:
                self.add(self.theme["path"], (x, h, z), 90, solid=False, cls="path", est=[16, 0.5, 16])
            else:
                # corner: the T_Path_Corner mesh joins -Z (north) and +X (east) at yaw 0; CFrame.Angles(0, yaw) turns
                # those openings to W+N at 90, S+W at 180 and E+S at 270
                yaw = PATH_CORNER_YAW.get(frozenset(dirs), 0)
                self.add(self.theme["pathCorner"], (x, h, z), yaw, solid=False, cls="path", est=[16, 0.5, 16])

    def h_at(self, xz):
        i = int(np.clip((xz[0] + HALF) // TILE, 0, 7))
        j = int(np.clip((xz[1] + HALF) // TILE, 0, 7))
        return float(self.heights[i, j])

    def yaw_toward(self, pos, target):
        dx, dz = target[0] - pos[0], (target[2] if len(target) == 3 else target[1]) - pos[1]
        ang = math.degrees(math.atan2(-dx, -dz))  # yaw that turns the piece's front (-Z) toward target
        return int(round(ang / 90.0)) * 90 % 360

    def height_of(self, pc):
        meta = self.index.get(pc["kit"])
        return float(meta["meshSizeStuds"][1]) if meta else float(pc.get("est", [4, 4, 4])[1])

    def radius_of(self, kid, default=8.0):
        meta = self.index.get(kid)
        if meta:
            return max(meta["footprintStuds"][0], meta["footprintStuds"][2]) / 2
        return default

    def place_set_piece(self, gate, path_cells, keep, rad=8.0):
        g = np.array([gate["p"][0], gate["p"][2]], float)
        inward = -np.array(EDGES[gate["edge"]], float)
        best = None
        for _ in range(200):
            ang = math.radians(self.rng.uniform(-25, 25))
            dist = self.rng.uniform(44, 70)
            d = np.array([inward[0] * math.cos(ang) - inward[1] * math.sin(ang),
                          inward[0] * math.sin(ang) + inward[1] * math.cos(ang)])
            p = g + d * max(dist, rad + 20)
            if np.abs(p).max() > PAD / 2 - rad:
                continue
            if self.near_path(p, path_cells, rad + 2) or any(np.linalg.norm(p - c) < r + rad for c, r in keep):
                continue
            best = p
            break
        if best is None:
            print(f"  warning: no clear spot for a {2 * rad:.0f}-stud set-piece in the entry cone; placed on the axis, "
                  "move it by hand or pick a smaller set-piece", file=sys.stderr)
            return g + inward * max(50, rad + 20)
        return best

    def near_path(self, p, cells, r):
        for c in cells:
            cx, cz = node_xz(c)
            if abs(p[0] - cx) < TILE / 2 + r - 4 and abs(p[1] - cz) < TILE / 2 + r - 4:
                return True
        return False

    def far_corner(self, gate, keep, prefer="far"):
        g = np.array([gate["p"][0], gate["p"][2]], float)
        corners = [np.array([sx * 42, sz * 42]) for sx in (-1, 1) for sz in (-1, 1)]
        corners.sort(key=lambda c: -np.linalg.norm(c - g))
        for c in corners if prefer == "far" else corners[1:] + corners[:1]:
            if all(np.linalg.norm(c - k) > r + 4 for k, r in keep):
                return c
        return corners[0]

    def vista_zone(self, a, b):
        """A 32-stud opening on an outer (no neighbour) edge if there is one, else the edge opposite the entry."""
        options = [e for e in "NSWE" if e not in (a, b) and self.neighbour(e)[0] is None]
        if not options:
            options = [e for e in "NSWE" if e not in (a, b) and self.neighbour(e)[0] != "massif"] or ["N"]
        sp, sp_rad = getattr(self, "set_piece_zone", (np.zeros(2), 0.0))
        cands = []
        for e in options:
            dx, dz = EDGES[e]
            for off in (-24.0, 0.0, 24.0):
                cx, cz = (dx * (PAD / 2 - 12), off) if dx else (off, dz * (PAD / 2 - 12))
                size = [24, 32] if dx else [32, 24]
                # distance from the set-piece to the zone rectangle
                q = np.maximum(np.abs(sp - [cx, cz]) - np.array(size) / 2, 0)
                if np.linalg.norm(q) > sp_rad + 2:
                    cands.append({"edge": e, "c": [cx, 0, cz], "size": [size[0], 3, size[1]], "maxHeight": 3})
        if not cands:
            e = options[0]
            dx, dz = EDGES[e]
            cands = [{"edge": e, "c": [dx * (PAD / 2 - 12), 0, dz * (PAD / 2 - 12)],
                      "size": [24 if dx else 32, 3, 32 if dx else 24], "maxHeight": 3}]
        return cands[int(self.rng.integers(len(cands)))]

    def massif_dir(self):
        ms = self.isl.get("massif") or [[2, 2]]
        mc = np.mean(np.array(ms, float), 0)
        d = mc - np.array(self.st["cell"], float)
        return d / (np.linalg.norm(d) or 1)

    def tris_of(self, kid, cls):
        meta = self.index.get(kid)
        if meta:
            return meta["tris"]
        best = max((k for k in kit.CONFIG["kitBudgets"] if kid.startswith(k)), key=len, default=None)
        return int(kit.CONFIG["kitBudgets"][best] * 0.8) if best else {"XL": 3000, "L": 1500, "M": 500, "S": 150}.get(cls, 500)

    def scatter(self, path_cells, keep, vista):
        theme = self.theme
        # stay inside the per-stage triangle budget (world_spec 3.4) with 10% headroom for the hand pass;
        # classes are placed big to small, so the cheap small scatter is what gets trimmed
        budget = 40000 * 0.9 - sum(self.tris_of(p["kit"], p.get("class")) for p in self.pieces)
        md = self.massif_dir()
        placed = []
        vc, vs = np.array([vista["c"][0], vista["c"][2]]), np.array([vista["size"][0], vista["size"][2]]) / 2
        for cls in ("XL", "L", "M", "fill", "S"):
            if cls == "fill":  # open-floor rule before the cheap small scatter takes the remaining budget
                budget = self.fill_open_floor(path_cells, keep, vc, vs, budget)
                continue
            pts = shapes.poisson(self.rng, PAD - 8, PAD - 8, SPACING[cls], existing=[(p[0] + PAD / 2 - 4, p[1] + PAD / 2 - 4) for p in placed])
            self.rng.shuffle(pts)
            n = 0
            for px, pz in pts:
                if n >= TARGET[cls]:
                    break
                p = np.array([px - (PAD / 2 - 4), pz - (PAD / 2 - 4)])
                clear = {"XL": 10, "L": 6, "M": 4, "S": 1}[cls]
                if self.near_path(p, path_cells, 4 + clear) and cls != "S":
                    continue
                if cls == "S" and self.near_path(p, path_cells, 4):
                    continue
                if any(np.linalg.norm(p - c) < r + clear for c, r in keep):
                    continue
                if cls != "S" and any(np.linalg.norm(p - c) < r + clear for c, r in getattr(self, "sightline", [])):
                    continue
                in_vista = np.all(np.abs(p - vc) <= vs + clear)
                if in_vista and cls != "S":
                    continue
                if cls in ("XL", "L") and float(p @ md) > PAD / 2 - 28:
                    continue  # keep tall props off the massif side so the landmark stays in view
                kid = self.pick(theme[cls])
                cost = self.tris_of(kid, cls)
                if cost > budget:
                    continue
                budget -= cost
                self.add(kid, (p[0], self.h_at(p), p[1]), 90 * int(self.rng.integers(0, 4)),
                         solid=cls in ("XL", "L", "M"), cls=cls)
                placed.append(p)
                n += 1

    def fill_open_floor(self, path_cells, keep, vc, vs, budget):
        """Spec 2.7: at most 20% of the pad more than 12 studs from a prop of 2 studs or more. Drop M props into the
        emptiest spots until that holds (or the budget runs out)."""
        pool = [k for k in self.theme["M"] if not self.index.get(k) or self.index[k]["meshSizeStuds"][1] >= 2] or self.theme["M"]
        xs = np.arange(-PAD / 2 + 1, PAD / 2, 2.0)  # same sampling as validate_layout
        pts = np.array([(x, z) for x in xs for z in xs])
        for _ in range(60):
            props = [q for q in self.pieces if q.get("class") not in ("ground", "border", "path", "gate", "func")
                     and self.height_of(q) >= 2]
            if not props:
                return budget
            pp = np.array([[q["p"][0], q["p"][2]] for q in props])
            rad = np.array([self.radius_of(q["kit"], 2.0) for q in props])
            d = np.min(np.linalg.norm(pts[:, None, :] - pp[None], axis=2) - rad[None], axis=1)
            far = d > 12
            if far.mean() <= 0.16:
                return budget
            order = np.argsort(-d)
            placed = False
            for i in order[:200]:
                p = np.round(pts[i])
                if self.near_path(p, path_cells, 5) or any(np.linalg.norm(p - c) < r + 2 for c, r in keep):
                    continue
                in_vista = np.all(np.abs(p - vc) <= vs + 4)
                low = [k for k in pool if self.index.get(k) and self.index[k]["meshSizeStuds"][1] <= 3]
                if in_vista and not low:
                    continue
                kid = self.pick(low if in_vista else pool)
                cost = self.tris_of(kid, "M")
                if cost > budget:
                    return budget
                budget -= cost
                self.add(kid, (p[0], self.h_at(p), p[1]), 90 * int(self.rng.integers(0, 4)), solid=True, cls="M")
                placed = True
                break
            if not placed:
                return budget
        return budget

    def spawn_zones(self):
        return [{"p": [0, 0, 0], "size": [96, 12, 96]}]


def example_stages() -> dict:
    return {
        "island": "Meadow",
        "massif": [[1, 1], [1, 2], [1, 3], [2, 3]],
        "theme": {"setPiece": "O_RuinArch_A"},
        "stages": {
            "Meadow_01": {"order": 1, "cell": [2, 4], "floorY": 0, "palette": "Meadow_A", "prev": None,
                          "entryEdge": "S", "next": "Meadow_02", "outpost": True, "setPiece": "N_Mushroom_XL_A"},
            "Meadow_02": {"order": 2, "cell": [1, 4], "floorY": 5, "palette": "Meadow_Ab", "prev": "Meadow_01",
                          "next": "Meadow_03"},
            "Meadow_03": {"order": 3, "cell": [0, 4], "floorY": 10, "palette": "Meadow_A", "prev": "Meadow_02",
                          "next": "Meadow_04", "setPiece": "N_Tree_Oak_XL_A"},
            "Meadow_04": {"order": 4, "cell": [0, 3], "floorY": 15, "palette": "Meadow_Ab", "prev": "Meadow_03",
                          "next": "Meadow_05"},
        },
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("stage", nargs="?")
    ap.add_argument("--stages", default=None, help="path to _stages.json (default assets/world/layouts/<Island>/)")
    ap.add_argument("--out", default=None)
    ap.add_argument("--preview", action="store_true", help="also write the stage preview PNGs")
    ap.add_argument("--example", action="store_true", help="print an example _stages.json")
    a = ap.parse_args()
    if a.example:
        print(json.dumps(example_stages(), indent=2))
        return
    if not a.stage:
        sys.exit(__doc__)
    island = a.stage.split("_")[0]
    sp = a.stages or os.path.join(LAYOUTS, island, "_stages.json")
    data = json.load(open(sp))
    index = kit.all_entries(include_examples=True)
    layout = Gen(data, a.stage, index).run()
    out = a.out or os.path.join(LAYOUTS, island, f"{a.stage}.json")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w") as f:
        json.dump(layout, f, indent=1)
        f.write("\n")
    missing = sorted({p["kit"] for p in layout["pieces"] if "est" in p})
    print(f"{a.stage}: {len(layout['pieces'])} pieces -> {os.path.relpath(out, kit.REPO)}")
    if missing:
        print(f"  not built yet ({len(missing)}): {', '.join(missing)}")
    if a.preview:
        import preview
        preview.stage(out)


if __name__ == "__main__":
    main()
