"""Stage composer: builds one stage layout (README "Layout format") on the kit, from a recipe.

A recipe gets a Stage, shapes its terrain (levels, water, steps), calls borders(), lays the path, places the
set-piece and functional pieces, dresses it, and calls finish(). Everything the stage needs from its neighbours (wall
heights, outer edges, gate edges) comes from the IslandSpec. Collision goes out as collisionSlabs (axis-aligned
boxes; tag "ground" = WorldGround, "prop" = WorldProp); pieces are art unless marked solid (then BuildStages adds the
kit's boxes). Budgets are tracked as pieces are added (stats()).
"""
from __future__ import annotations

import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from voxkit import kit, noise  # noqa: E402

from .spec import CELL, EDGES, HALF, TILE, IslandSpec  # noqa: E402
from .theme import merged  # noqa: E402

_INDEX: dict | None = None
LIMITS = {"tris": 40000, "meshParts": 350, "uniqueMeshes": 50, "collision": 120, "neon": 20, "transparent": 30}
NONPROP = {"ground", "border", "path", "gate", "func", "detail", "landmark"}


def index() -> dict:
    global _INDEX
    if _INDEX is None:
        _INDEX = kit.all_entries(include_examples=False)
    return _INDEX


def reload_index():
    global _INDEX
    _INDEX = None


def meta(k: str) -> dict:
    m = index().get(k)
    if m is None:
        raise KeyError(f"kit piece not built: {k}")
    return m


def foot(k: str) -> tuple[float, float, float]:
    m = meta(k)
    return m["footprintStuds"][0], m["meshSizeStuds"][1], m["footprintStuds"][2]


def rot(yaw: float) -> np.ndarray:
    a = math.radians(yaw)
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def yaw_for(local, world) -> int:
    """Yaw (0/90/180/270) that turns the local direction (x, z) into the world direction (x, z)."""
    for y in (0, 90, 180, 270):
        v = rot(y) @ np.array([local[0], 0, local[1]], float)
        if abs(v[0] - world[0]) < 1e-6 and abs(v[2] - world[1]) < 1e-6:
            return y
    raise ValueError((local, world))


def yaw_two(la, lb, wa, wb) -> int:
    """Yaw that maps the local pair of directions {la, lb} onto the world pair {wa, wb}."""
    for y in (0, 90, 180, 270):
        R = rot(y)
        A = R @ np.array([la[0], 0, la[1]], float)
        B = R @ np.array([lb[0], 0, lb[1]], float)
        if {(round(A[0]), round(A[2])), (round(B[0]), round(B[2]))} == {tuple(wa), tuple(wb)}:
            return y
    raise ValueError((la, lb, wa, wb))


def piece_stats(pieces: list[dict]) -> dict:
    tris = parts = neon = trans = 0
    uniq = set()
    for p in pieces:
        if p.get("landmarkAssembly"):
            continue
        m = meta(p["kit"])
        tris += m["tris"]
        parts += len(m["parts"])
        for q in m["parts"]:
            uniq.add((p["kit"], q["name"]))
            neon += q.get("material") == "Neon"
            trans += (q.get("transparency") or 0) > 0
    return {"tris": tris, "meshParts": parts, "unique": len(uniq), "neon": neon, "transparent": trans}


SLOT_BACK = 8.0   # a fall slot's rock back stands this far behind the wall's face plane (pass 7)


class Stage:
    def __init__(self, spec: IslandSpec, sid: str, theme: dict | None = None, seed: str = ""):
        self.spec = spec
        self.sid = sid
        self.st = spec.stage(sid)
        self.name = self.st.get("name", sid)
        self.cell = tuple(self.st["cell"])
        self.floor = float(self.st["floorY"])
        self.palette = self.st["palette"]
        self.theme = merged(spec.params.get("theme")) if theme is None else merged(theme)
        self.rng = np.random.default_rng(int.from_bytes((sid + seed).encode(), "little") % (2 ** 32))
        self.pieces: list[dict] = []
        self.slabs: list[dict] = []
        self.occ: list[tuple] = []      # (x, z, r) props placed
        self.keep: list[tuple] = []     # (x, z, r) keep-out circles
        self.rects: list[tuple] = []    # (x0, z0, x1, z1) keep-out rectangles (paths, water, stairs)
        self.h = np.zeros((8, 8))       # tile level relative to floorY
        self.tiles: dict[tuple, tuple] = {}   # (i, j) -> (kit, yaw, y, kind) for special tiles
        self.no_ground: set = set()
        self.func: dict = {"eggAltar": None, "stands": None}
        self.notes: list[str] = []
        prev, nxt = self.st.get("prev"), self.st.get("next")
        self.prev_edge = self.edge_to(spec.stage(prev)["cell"]) if prev else spec.entry_edge
        self.next_edge = self.edge_to(spec.stage(nxt)["cell"]) if nxt else None
        self.outer = {e for e in "NSWE" if spec.is_outer_edge(self.cell, e)}
        if not prev:
            self.outer.add(spec.entry_edge)

    # ---- geometry helpers ------------------------------------------------------------------------------------
    def edge_to(self, cell) -> str | None:
        dx, dz = cell[0] - self.cell[0], cell[1] - self.cell[1]
        for k, v in EDGES.items():
            if (dx, dz) == v:
                return k
        for c in self.spec.summit_cells:  # multi-cell last stage: neighbours of any of its cells
            dx, dz = cell[0] - c[0], cell[1] - c[1]
            for k, v in EDGES.items():
                if (dx, dz) == v:
                    return k
        return None

    @staticmethod
    def tile_centre(i, j):
        return -HALF + TILE / 2 + i * TILE, -HALF + TILE / 2 + j * TILE

    @staticmethod
    def node_xz(c):
        return -48.0 + 16 * c[0], -48.0 + 16 * c[1]

    def tile_ij(self, x, z):
        return int(np.clip((x + HALF) // TILE, 0, 7)), int(np.clip((z + HALF) // TILE, 0, 7))

    def h_at(self, x, z) -> float:
        return float(self.h[self.tile_ij(x, z)])

    def level_ok(self, x, z, r) -> bool:
        hs = set()
        for dx in (-r, 0, r):
            for dz in (-r, 0, r):
                if abs(x + dx) > HALF or abs(z + dz) > HALF:
                    return False
                ij = self.tile_ij(x + dx, z + dz)
                if ij in self.tiles and self.tiles[ij][3] != "ground":
                    return False
                hs.add(self.h[ij])
        return len(hs) == 1

    def free(self, x, z, r, pad=1.0, lim=52) -> bool:
        if abs(x) > lim - r or abs(z) > lim - r:
            return False
        for (ox, oz, orr) in self.occ:
            if math.hypot(x - ox, z - oz) < r + orr + pad:
                return False
        for (ox, oz, orr) in self.keep:
            if math.hypot(x - ox, z - oz) < r + orr:
                return False
        for (x0, z0, x1, z1) in self.rects:
            if x + r > x0 and x - r < x1 and z + r > z0 and z - r < z1:
                return False
        return True

    def in_vista(self, x, z, r) -> bool:
        v = self.func.get("vista")
        if not v:
            return False
        return abs(x - v["c"][0]) < v["size"][0] / 2 + r and abs(z - v["c"][2]) < v["size"][2] / 2 + r

    # ---- pieces and collision --------------------------------------------------------------------------------
    def add(self, k, x, y, z, yaw=0, solid=False, cls=None, role=None, **extra) -> dict:
        m = meta(k)
        step = 0.5 if m.get("voxelSize") == 0.25 else 1.0
        pc = {"kit": k, "p": [round(x / step) * step, round(y * 2) / 2, round(z / step) * step],
              "yaw": int(yaw) % 360, "solid": bool(solid)}
        if cls:
            pc["class"] = cls
        if role:
            pc["role"] = role
        pc.update(extra)
        self.pieces.append(pc)
        return pc

    def slab(self, c, s, tag="ground", note=None):
        d = {"tag": tag, "c": [round(float(v), 2) for v in c], "s": [round(float(v), 2) for v in s]}
        if note:
            d["note"] = note
        self.slabs.append(d)

    def prop(self, k, x, z, yaw=None, solid=None, y=None, cls=None, r=None, force=False, occupy=True, role=None,
             col=None, **extra):
        """A prop on the ground at (x, z). col: None = the kit's own boxes when the kit marks it solid; "trunk",
        "foot" or "low" = one simple prop slab instead; a list of {c, s} boxes (piece-local) = those slabs."""
        w, hh, d = foot(k)
        rr = r if r is not None else max(w, d) / 2
        if not force and not self.free(x, z, rr):
            return None
        if not force and not self.kit_ok(k):
            return None
        if hh > 3 and role != "setPiece" and not force and self.in_vista(x, z, rr):
            return None
        if yaw is None:
            yaw = int(self.rng.integers(0, 4)) * 90
        if y is None:
            y = self.h_at(x, z)
        tags = meta(k).get("tags", [])
        if solid is None:
            solid = ("solid" in tags or "solid-trunk" in tags) and col is None
        if cls is None:
            cls = "XL" if hh >= 20 else "L" if hh >= 8 else "M" if hh >= 2 else "S"
        pc = self.add(k, x, y, z, yaw, solid=bool(solid) and col is None, cls=cls, role=role, **extra)
        if col is not None:
            self.prop_slabs(pc, col)
        if occupy:
            self.occ.append((pc["p"][0], pc["p"][2], rr))
        return pc

    def prop_slabs(self, pc, col):
        w, hh, d = foot(pc["kit"])
        x, y, z = pc["p"]
        if col == "trunk":
            t = 2 if max(w, d) <= 10 else 3 if max(w, d) <= 16 else 4 if max(w, d) <= 24 else 8
            boxes = [{"c": [0, min(hh, 12) / 2, 0], "s": [t, min(hh, 12), t]}]
        elif col == "foot":
            boxes = [{"c": [0, hh / 2, 0], "s": [w * 0.8, hh, d * 0.8]}]
        elif col == "low":
            boxes = [{"c": [0, min(hh, 6) / 2, 0], "s": [w * 0.85, min(hh, 6), d * 0.85]}]
        else:
            boxes = col
        R = rot(pc["yaw"])
        for b in boxes:
            c = R @ np.array(b["c"], float) + np.array([x, y, z])
            s = np.abs(R) @ np.array(b["s"], float)
            self.slab(c, s, b.get("tag", "prop"), b.get("note", pc["kit"]))

    def kit_ok(self, k, cap=48) -> bool:
        """False when k would add new unique meshes past the cap (world_spec 3.4: 50 per stage; 2 kept in hand)."""
        used = {p["kit"] for p in self.pieces}
        if k in used:
            return True
        n = sum(len(meta(q)["parts"]) for q in used)
        return n + len(meta(k)["parts"]) <= cap

    def stats(self) -> dict:
        s = piece_stats(self.pieces)
        s["slabs"] = len(self.slabs)
        s["kitBoxes"] = sum(len(meta(p["kit"]).get("collision") or []) for p in self.pieces if p.get("solid"))
        s["collision"] = s["slabs"] + s["kitBoxes"]
        return s

    def budget_left(self, key="tris") -> float:
        return LIMITS[key] - self.stats()[key if key != "unique" else "unique"]

    # ---- terrain -----------------------------------------------------------------------------------------------
    def raise_rect(self, i0, j0, i1, j1, h=4):
        self.h[i0:i1 + 1, j0:j1 + 1] = h

    def set_tile(self, i, j, k, yaw=0, y=None, kind="special"):
        self.tiles[(i, j)] = (k, yaw, y, kind)

    # ---- ground variation: every choice below is a hash of the island-world position, so a tile looks the same
    # whichever order the stage places things in (and a re-compose never reshuffles the lawn) ----------------------
    def world_xz(self, x, z):
        o = self.spec.stage_origin(self.sid)
        return o[0] + x, o[2] + z

    def pos_hash(self, x, z, salt=0):
        """Deterministic [0,1) value for the island-world position of (x, z) (stage-local studs)."""
        wx, wz = self.world_xz(x, z)
        return float(noise.hash3(int(round(wx * 2)), salt, int(round(wz * 2)), 7919))

    def pos_noise(self, x, z, scale, salt=0, octaves=2):
        """Smooth island-world value noise in [0,1] at (x, z): continuous across tiles and across stage cells."""
        wx, wz = self.world_xz(x, z)
        tot, amp, norm, sc = 0.0, 1.0, 0.0, float(scale)
        for o in range(octaves):
            fx, fz = wx / sc + 37.1 * o, wz / sc + 11.7 * o
            x0, z0 = math.floor(fx), math.floor(fz)
            tx, tz = fx - x0, fz - z0
            tx, tz = tx * tx * (3 - 2 * tx), tz * tz * (3 - 2 * tz)
            c = [float(noise.hash3(x0 + a, salt + o, z0 + b, 4177)) for b in (0, 1) for a in (0, 1)]
            v = (c[0] * (1 - tx) + c[1] * tx) * (1 - tz) + (c[2] * (1 - tx) + c[3] * tx) * tz
            tot += v * amp
            norm += amp
            amp *= 0.5
            sc *= 0.5
        return tot / norm

    def pick(self, pool, x, z, salt=0):
        return pool[min(len(pool) - 1, int(self.pos_hash(x, z, salt) * len(pool)))]

    def yaw_at(self, x, z, salt=1):
        """A ground tile's turn (0/90/180/270), hashed from its position: no run of tiles shares a grain."""
        return 90 * min(3, int(self.pos_hash(x, z, salt) * 4))

    def wet_tiles(self, plain):
        """Tiles of `plain` that take the wet ground: irregular blobs where a low-frequency noise is above a threshold
        picked so the blobs cover theme["ground_wet"]["frac"] of the stage's plain ground. Lone tiles are dropped."""
        gw = self.theme.get("ground_wet")
        if not gw or not plain:
            return set()
        sc = gw.get("scale", 44.0)
        score = {}
        for (i, j) in plain:
            x, z = self.tile_centre(i, j)
            score[(i, j)] = self.pos_noise(x, z, sc, salt=gw.get("salt", 3))
        order = sorted(score.values())
        n_wet = int(round(gw["frac"] * len(order)))
        if n_wet <= 0:
            return set()
        thr = order[len(order) - n_wet]
        wet = {q for q, v in score.items() if v >= thr}
        wet = {(i, j) for (i, j) in wet if any((i + a, j + b) in wet for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)))}
        return wet

    def ground(self, use_32=True):
        """Ground tiles: 32-stud tiles on flat 2 x 2 blocks of plain ground, 16-stud tiles elsewhere, rim tiles on
        outer edges (corner rims where two meet), then terrace edges between tile levels. Variant and turn of every
        plain tile come from the position hash (pos_hash), not from the stage rng stream; the rng is still stepped at
        the old places so nothing placed after the ground moves. A theme "ground_wet" ({"flat": kit, "big": [kits],
        "frac": share, "scale": studs}) lays that tile in noise blobs instead of cell by cell."""
        th = self.theme
        from .exterior import ext_of
        rock_rim = ext_of(th) is not None  # exterior kit: plain tiles to the edge, the shell's cliffs and lips do the rim
        drops = {}
        for i in range(8):
            for j in range(8):
                d = []
                if rock_rim:
                    drops[(i, j)] = d
                    continue
                if i == 0 and "W" in self.outer:
                    d.append((-1, 0))
                if i == 7 and "E" in self.outer:
                    d.append((1, 0))
                if j == 0 and "N" in self.outer:
                    d.append((0, -1))
                if j == 7 and "S" in self.outer:
                    d.append((0, 1))
                drops[(i, j)] = d
        plain = {(i, j) for i in range(8) for j in range(8)
                 if (i, j) not in self.tiles and (i, j) not in self.no_ground and not drops[(i, j)]}
        wet = self.wet_tiles(plain)
        gw = th.get("ground_wet") or {}
        done = set()
        if use_32 and th.get("ground_32"):
            for i in range(0, 8, 2):
                for j in range(0, 8, 2):
                    blk = {(i, j), (i + 1, j), (i, j + 1), (i + 1, j + 1)}
                    if blk <= plain and len({self.h[q] for q in blk}) == 1 and (blk <= wet or not (blk & wet)):
                        x, z = -HALF + 32 * (i // 2) + 16, -HALF + 32 * (j // 2) + 16
                        pool = gw["big"] if blk <= wet and wet else th["ground_32"]
                        self.rng.integers(len(pool)), self.rng.integers(4)
                        self.add(self.pick(pool, x, z), x, self.h[i, j] - 4, z, self.yaw_at(x, z), cls="ground")
                        done |= blk
        for i in range(8):
            for j in range(8):
                if (i, j) in done or (i, j) in self.no_ground:
                    continue
                x, z = self.tile_centre(i, j)
                h = self.h[i, j]
                if (i, j) in self.tiles:
                    k, yaw, y, kind = self.tiles[(i, j)]
                    if k:
                        gy = meta(k).get("groundY") or 0
                        self.add(k, x, (h - gy) if y is None else y, z, yaw, cls="ground", **({"water": True} if kind == "water" else {}))
                    continue
                d = drops[(i, j)]
                if len(d) == 2:
                    self.add(th["rim_corner"], x, h - 14, z, yaw_two((0, -1), (-1, 0), d[0], d[1]), cls="ground", rim=True)
                elif len(d) == 1:
                    self.add(th["rim"][int(self.rng.integers(len(th["rim"])))], x, h - 14, z, yaw_for((0, -1), d[0]),
                             cls="ground", rim=True)
                else:
                    self.rng.random()
                    pool = th["ground_detail"] if self.pos_hash(x, z, 4) < th["ground_detail_frac"] else th["ground_flat"]
                    self.rng.integers(len(pool)), self.rng.integers(4)
                    k = gw["flat"] if (i, j) in wet else self.pick(pool, x, z, salt=2)
                    self.add(k, x, h - 4, z, self.yaw_at(x, z), cls="ground")
        self.terrace_edges()

    def terrace_edges(self):
        """Faces between tiles of different level, in the upper tile (face toward the lower), plus outer corners."""
        h = self.h
        ter = self.theme["terraces"]
        steps = getattr(self, "_steps", set())
        for i in range(8):
            for j in range(8):
                for (di, dj) in ((0, -1), (1, 0), (0, 1), (-1, 0)):
                    ii, jj = i + di, j + dj
                    if not (0 <= ii < 8 and 0 <= jj < 8) or h[i, j] <= h[ii, jj] + 0.1:
                        continue
                    diff = h[i, j] - h[ii, jj]
                    stem = ter.get(int(diff))
                    if not stem:
                        continue
                    x, z = self.tile_centre(i, j)
                    dep = foot(stem[0] + "_A")[2]
                    ex, ez = x + di * (8 - dep / 2), z + dj * (8 - dep / 2)
                    v = self.theme["variants"][(i + 2 * j) % len(self.theme["variants"])]
                    self.add(f"{stem[0]}_{v}", ex, h[ii, jj], ez, yaw_for((0, -1), (di, dj)), cls="border", terrace=True)
                for (a, b) in (((0, -1), (1, 0)), ((1, 0), (0, 1)), ((0, 1), (-1, 0)), ((-1, 0), (0, -1))):
                    ia, ja, ib, jb = i + a[0], j + a[1], i + b[0], j + b[1]
                    if not all(0 <= v < 8 for v in (ia, ja, ib, jb)):
                        continue
                    if h[i, j] > h[ia, ja] and h[i, j] > h[ib, jb] and h[ia, ja] == h[ib, jb]:
                        stem = ter.get(int(h[i, j] - h[ia, ja]))
                        if not stem:
                            continue
                        x, z = self.tile_centre(i, j)
                        c = foot(stem[1] + "_A")[0]
                        cx, cz = x + (a[0] + b[0]) * (8 - c / 2), z + (a[1] + b[1]) * (8 - c / 2)
                        self.add(stem[1] + "_A", cx, h[ia, ja], cz, yaw_two((0, -1), (-1, 0), a, b), cls="border")

    def steps(self, i, j, up, n_up=None):
        """Steps on tile (i, j) climbing toward the neighbour tile in direction up (dx, dz). Rise = level difference
        (4 or 8: O_Stairs_R4/R8 against the terrace face; 12: T_Ramp_Stairs_H15 sunk 3, 16 wide)."""
        h0 = self.h[i, j]
        h1 = self.h[i + up[0], j + up[1]]
        rise = int(h1 - h0)
        x, z = self.tile_centre(i, j)
        bx, bz = x + up[0] * 8, z + up[1] * 8
        if rise in self.theme["steps"]:
            pool = self.theme["steps"][rise]
            k = pool[(i + j) % len(pool)]
            run = foot(k)[0]
            cx, cz = bx - up[0] * run / 2, bz - up[1] * run / 2
            self.add(k, cx, h0, cz, yaw_for((1, 0), up), solid=True, cls="border", role=None, steps=True)
            self.rects.append((cx - run / 2 - 1, cz - run / 2 - 1, cx + run / 2 + 1, cz + run / 2 + 1))
        else:
            k = self.theme["stairs"][15]
            L = foot(k)[2]
            cx, cz = bx - up[0] * L / 2, bz - up[1] * L / 2
            self.add(k, cx, h0 + rise - 15, cz, yaw_for((0, 1), up), solid=True, cls="border", steps=True)
            self.rects.append((cx - 9, cz - 9, cx + 9, cz + 9) if up[0] == 0 else (cx - L / 2, cz - 9, cx + L / 2, cz + 9))

    # ---- walls ---------------------------------------------------------------------------------------------------
    def courses(self, rise: float, heights=None) -> list[tuple[int, float]]:
        """(course height, base y relative to the wall foot) bottom to top; top flush at rise, at most max_sink buried."""
        hs = heights or self.theme["wall_heights"]
        cl = self.theme["cliffs"]
        best = None
        for a in [0] + hs:
            for b in [0] + hs:
                for c in [0] + hs:
                    seq = [v for v in (a, b, c) if v]
                    tot = sum(seq)
                    if not seq or tot < rise - 0.01 or tot - rise > self.theme["max_sink"]:
                        continue
                    tris = sum(meta(cl[v][0] + "_A")["tris"] for v in seq)
                    key = (len(seq), tris)
                    if best is None or key < best[0]:
                        best = (key, sorted(seq, reverse=True))
        if best is None:
            raise ValueError(f"no wall courses for rise {rise}")
        seq = best[1]
        out, y = [], rise - sum(seq)
        for v in seq:
            out.append((v, y))
            y += v
        return out

    def wall(self, e, rise=None, gate=False, waterfall_at=None, base=None):
        """Wall built by this (lower) side on edge e, top flush with the neighbour, per 16-stud segment (massif
        neighbours step). A gate edge keeps the 16-stud passage open; waterfall_at leaves a 16-stud slot there."""
        dx, dz = EDGES[e]
        yaw = yaw_for((0, -1), (-dx, -dz))
        own = self.floor if base is None else base
        own_lv = getattr(self, "levels", None)
        lv = self.spec.neighbour_levels(self.cell, e) if rise is None else [own + rise] * 8
        segs = []
        for k in range(8):
            i, j = ((0 if dx < 0 else 7), k) if dx else (k, (0 if dz < 0 else 7))
            mine = own if own_lv is None else float(own_lv[i][j])
            r = (lv[k] - mine) if lv[k] is not None else 0.0
            if r <= 0.5:
                continue
            a = -56 + 16 * k
            if gate and k in (3, 4):
                a = -16 if k == 3 else 16
            if waterfall_at is not None and abs(a - waterfall_at) < 9:
                a = waterfall_at - 16 if a < waterfall_at else waterfall_at + 16
            segs.append((a, r, mine))
        segs = sorted(set(segs))
        from .exterior import ext_of
        ext = ext_of(self.theme)
        if ext and ext.get("walls", True):
            out = self._rock_wall(e, segs, ext)
            if waterfall_at is not None:
                self._slot_back(e, waterfall_at, lv, own if own_lv is None else None, ext)
            return out
        cl = self.theme["cliffs"]
        vs = self.theme["variants"]
        for n, (a, r, b) in enumerate(segs):
            for li, (hgt, ly) in enumerate(self.courses(r)):
                stem, _, dep = cl[hgt]
                d = HALF - dep / 2
                px, pz = (dx * d, a) if dx else (a, dz * d)
                self.add(f"{stem}_{vs[(n + li) % len(vs)]}", px, b - self.floor + ly, pz, yaw, cls="border")
        # caps where a segment's end is exposed (height change, passage, slot, outer rim)
        tops = {}
        for a, r, b in segs:
            for q in range(int(a) - 7, int(a) + 8):
                tops[q] = max(tops.get(q, -1e9), b + r)
        for a, r, b in segs:
            for side in (-1, 1):
                endp = a + side * 8
                beyond = tops.get(int(endp + side))
                if abs(endp) >= 64:
                    perp = (0, side) if dx else (side, 0)
                    pe = next(q for q, v in EDGES.items() if v == perp)
                    if pe not in self.outer:
                        continue
                    beyond = None
                if beyond is not None and beyond >= b + r - 0.5:
                    continue
                perp = (0, side) if dx else (side, 0)
                cyaw = yaw_two((0, -1), (-1, 0), (-dx, -dz), perp)
                for hgt, ly in self.courses(r):
                    if b + ly + hgt <= (beyond if beyond is not None else b) + 0.5:
                        continue
                    stem, cstem, dep = cl[hgt]
                    c = foot(cstem + "_A")[0]
                    cx, cz = (dx * (HALF - c / 2), endp - side * c / 2) if dx else (endp - side * c / 2, dz * (HALF - c / 2))
                    self.add(cstem + "_A", cx, b - self.floor + ly, cz, cyaw, cls="border")
        # slabs: merge equal-height neighbours; depth 6 against the edge
        runs = []
        for a, r, b in segs:
            if runs and abs(runs[-1][1] - (a - 8)) < 0.5 and runs[-1][2] == r and runs[-1][3] == b:
                runs[-1][1] = a + 8
            else:
                runs.append([a - 8, a + 8, r, b])
        for lo, hi, r, b in runs:
            c_al, l_al = (lo + hi) / 2, hi - lo
            y0 = b - self.floor
            if dx:
                self.slab([dx * 61, y0 + r / 2, c_al], [6, r, l_al], "ground", f"wall {e}")
            else:
                self.slab([c_al, y0 + r / 2, dz * 61], [l_al, r, 6], "ground", f"wall {e}")
        if segs:
            if dx:
                self.rects.append((min(dx * 64, dx * 54), -64, max(dx * 64, dx * 54), 64))
            else:
                self.rects.append((-64, min(dz * 64, dz * 54), 64, max(dz * 64, dz * 54)))
        return segs

    def _rock_wall(self, e, segs, ext):
        """wall() with the exterior kit: runs of equal 16-stud segments become rock cliffs of 64, 32 and 16 (seeded,
        no neighbour repeats), stacked in courses with the top 0.5 under the upper floor, face plane on the cell
        boundary (buttresses jut up to 8 studs into this stage), and a turf lip on the upper edge. One slab per run,
        8 deep, so the jut zone is solid."""
        from .exterior import NoRepeat, partition, wall_courses, JUT, BACK, LIP_DROP
        dx, dz = EDGES[e]
        yaw = yaw_for((0, -1), (-dx, -dz))
        if not hasattr(self, "_rock_pick"):
            self._rock_pick = NoRepeat(self.rng)
            self._lip_pick = NoRepeat(self.rng)
            # a stage uses two of the three variants (seeded): enough for no neighbour repeats, and it keeps the
            # stage under its unique-mesh budget (world_spec 2.7)
            vs = list(ext["variants"])
            n = int(ext.get("wall_variants", 1))
            self._rock_ext = dict(ext, variants=[vs[i] for i in sorted(self.rng.choice(len(vs), min(n, len(vs)),
                                                                                         replace=False))])
        ext = self._rock_ext
        # merge touching or overlapping 16-stud segments into runs (a gate or fall slot shifts its neighbours by 8,
        # so they overlap); a run of another height starts where the previous ends. Runs stay inside the edge, so
        # they never overlap the next stage's wall. Lengths come out in multiples of 8 (partition() adds an 8).
        runs = []
        for a, r, b in segs:
            lo, hi = max(a - 8, -HALF), min(a + 8, HALF)
            if runs and lo <= runs[-1][1] + 0.5 and runs[-1][2] == r and runs[-1][3] == b:
                runs[-1][1] = max(runs[-1][1], hi)
                continue
            if runs:
                lo = max(lo, runs[-1][1])
            if hi - lo >= 8:
                runs.append([lo, hi, r, b])
        inward = np.array([dx, dz], float)        # from this (lower) stage toward the higher neighbour
        for lo, hi, r, b in runs:
            courses = wall_courses(r, ext["heights"], self.theme["max_sink"])
            # a run that reaches the island's outer edge would show its end face over the rim: round it off with
            # outer-corner caps (the rim's own cliff comes up to the same corner from outside)
            caps = []
            for side, at in ((-1, lo), (1, hi)):
                perp = (0, side) if dx else (side, 0)
                pe = next(q for q, v in EDGES.items() if v == perp)
                if (ext.get("wall_caps") and abs(at) >= HALF - 0.5 and pe in self.outer and hi - lo >= 32
                        and r >= ext.get("step_min", 12)):
                    caps.append((side, perp))
            if caps:
                # caps are new meshes: never let them squeeze the stage's props out of its unique-mesh budget
                have = {pc["kit"] for pc in self.pieces}
                need = {ext["corner_out"].format(h=hgt, v=ext["variants"][0]) for hgt, _ in courses} - have
                if len(have) + len(need) > 40:
                    caps = []
            lo2 = lo + (16 if any(c[0] == -1 for c in caps) else 0)
            hi2 = hi - (16 if any(c[0] == 1 for c in caps) else 0)
            for side, perp in caps:
                face = (-dx, -dz)
                cyaw = yaw_two((0, -1), (-1, 0), face, perp)
                cp = (np.array([dx * HALF, side * HALF]) if dx else np.array([side * HALF, dz * HALF]))
                pc_ = cp - np.array(face, float) * 4 - np.array(perp, float) * 4
                v = ext["variants"][0]
                # (no corner lip: the cap stays inside the stage's unique-mesh budget; its top is the rock band)
                for hgt, ly in courses:
                    self.add(ext["corner_out"].format(h=hgt, v=v), pc_[0], b - self.floor + ly, pc_[1], cyaw, cls="border")
            a = lo2
            for w, v in partition(int(round(hi2 - lo2)), ext, self._rock_pick, ext.get("wall_widths")):
                mid = a + w / 2
                bp = np.array([dx * HALF, mid]) if dx else np.array([mid, dz * HALF])
                p = bp + inward * (BACK - (BACK + JUT) / 2)
                for hgt, ly in courses:
                    self.add(ext["cliff"].format(w=w, h=hgt, v=v), p[0], b - self.floor + ly, p[1], yaw, cls="border")
                lw, lv = w, v
                lp = bp + inward * 1.0
                self.add(ext["lip"].format(w=lw, v=lv), lp[0], b + r - LIP_DROP - self.floor, lp[1], yaw, cls="border")
                a += w
            c_al, l_al = (lo + hi) / 2, hi - lo
            y0 = b - self.floor
            if dx:
                self.slab([dx * 60, y0 + r / 2, c_al], [8, r, l_al], "ground", f"wall {e}")
            else:
                self.slab([c_al, y0 + r / 2, dz * 60], [l_al, r, 8], "ground", f"wall {e}")
        if segs:
            if dx:
                self.rects.append((min(dx * 64, dx * 54), -64, max(dx * 64, dx * 54), 64))
            else:
                self.rects.append((-64, min(dz * 64, dz * 54), 64, max(dz * 64, dz * 54)))
        return segs

    def _slot_back(self, e, at, lv, own, ext):
        """(pass 7, holes7) A rock back for a fall slot: wall() leaves 16 studs of the wall out for the falls, and
        behind them was nothing but the higher cell's open side (a massif quarter's closed side, a tile's): through
        the water you saw into the island (holecheck: Meadow_01's north fall). A 16-wide stack of the wall's courses
        stands SLOT_BACK studs back inside the higher cell, so the falls pour down a recessed chute. No rng: the
        stage's first wall variant, so nothing else in the stage moves."""
        from .exterior import wall_courses, JUT, BACK
        if not hasattr(self, "_rock_ext"):
            return
        dx, dz = EDGES[e]
        k = int(min(7, max(0, (at + 64) // 16)))
        mine = self.floor if own is None else own
        if own is None and getattr(self, "levels", None) is not None:
            i, j = ((0 if dx < 0 else 7), k) if dx else (k, (0 if dz < 0 else 7))
            mine = float(self.levels[i][j])
        if lv[k] is None or lv[k] - mine <= 0.5:
            return
        r = lv[k] - mine
        yaw = yaw_for((0, -1), (-dx, -dz))
        inward = np.array([dx, dz], float)
        v = self._rock_ext["variants"][0]
        bp = np.array([dx * HALF, at]) if dx else np.array([at, dz * HALF])
        p = bp + inward * (BACK - (BACK + JUT) / 2 + SLOT_BACK)
        for hgt, ly in wall_courses(r, ext["heights"], self.theme["max_sink"]):
            self.add(ext["cliff"].format(w=16, h=hgt, v=v), p[0], mine - self.floor + ly, p[1], yaw, cls="border",
                     note="fall slot back (holes7)")

    def rim_risers(self, palette=None):
        """Exterior kit: rock risers on outer edges whose tiles stand above the floor (terraces, banks, mounds and
        daises that run to the rim; the shell's rim cliff tops out at the floor, so without them the raised tiles
        float over an open side). Each run of equal height gets outward rock-cliff courses (face plane on the
        boundary, top 1 under the tiles) and a lip; island corners get CornerOut and LipOut; where a run ends mid-edge
        a CornerOut turns the face in along the drop, closing the notch beside the terrace face. Pieces carry `riser`
        (Shell.exterior drops the rim lips they bury). Runs once per stage (an island module may call it again)."""
        from .exterior import ext_of, NoRepeat, partition, wall_courses, end_kind, JUT, BACK, LIP_DROP
        ext = ext_of(self.theme)
        if not ext or not self.outer or getattr(self, "_risers_done", False):
            return
        self._risers_done = True
        rng = np.random.default_rng(int.from_bytes(("riser" + self.sid).encode(), "little") % (2 ** 32))
        if hasattr(self, "_rock_ext"):
            rext = self._rock_ext
        else:
            vs = list(ext["variants"])
            rext = dict(ext, variants=[vs[int(rng.integers(len(vs)))]])
        pick = NoRepeat(rng)
        v0 = rext["variants"][0]
        extra = {"palette": palette} if palette else {}
        done_corner = set()
        for e in sorted(self.outer):
            dx, dz = EDGES[e]
            out = np.array([dx, dz], float)
            yaw = yaw_for((0, -1), (dx, dz))
            hs = []
            for k in range(8):
                i, j = {"W": (0, k), "E": (7, k), "N": (k, 0), "S": (k, 7)}[e]
                hs.append(float(self.h[i, j]))
            runs, k = [], 0
            while k < 8:
                k2 = k
                while k2 + 1 < 8 and hs[k2 + 1] == hs[k]:
                    k2 += 1
                if hs[k] > 0.5:
                    runs.append([-HALF + 16 * k, -HALF + 16 * (k2 + 1), hs[k],
                                 hs[k - 1] if k > 0 else None, hs[k2 + 1] if k2 < 7 else None])
                k = k2 + 1
            for lo, hi, h, before, after in runs:
                courses = wall_courses(h, ext["heights"], self.theme["max_sink"])
                for side, end, nxt in ((-1, lo, before), (1, hi, after)):
                    perp = (0, side) if dx else (side, 0)
                    if abs(end) >= HALF - 0.5:
                        pe = next(q for q, v in EDGES.items() if v == perp)
                        if pe not in self.outer:
                            # (silhouette3, review pass 3 item 6d) the rim steps down to the next cell here: the
                            # shell caps the step with a CornerOut and its straights stop 16 short, so a riser run
                            # to the cell end left its cliff and lip hanging past the cap's rounded corner (Candy_16's
                            # Lip_64 to x 384). Cap the riser the same way, 16 short.
                            if end_kind(self.spec, self.cell, e, side, ext.get("step_min")) != "step":
                                continue
                            pe = ("step", side)
                        key = tuple(sorted((e, str(pe))))
                        if key in done_corner:
                            if side < 0:
                                lo += 16
                            else:
                                hi -= 16
                            continue
                        done_corner.add(key)
                        cpt = out * HALF + np.array(perp, float) * HALF
                        lip = True
                    else:
                        if nxt is not None and nxt >= h:
                            continue
                        if hi - lo < 32:
                            continue
                        # the run drops mid-edge: turn the face in along the drop (the face toward the lower run)
                        cpt = out * HALF + (np.array([0.0, end]) if dx else np.array([end, 0.0]))
                        lip = True
                    if side < 0:
                        lo += 16
                    else:
                        hi -= 16
                    cyaw = yaw_two((0, -1), (-1, 0), (dx, dz), perp)
                    cp = cpt - out * 4 - np.array(perp, float) * 4
                    for hgt, ly in courses:
                        self.add(ext["corner_out"].format(h=hgt, v=v0), cp[0], ly, cp[1], cyaw, cls="border",
                                 riser=True, **extra)
                    if lip:
                        self.add(ext["lip_out"].format(v=v0), cp[0], h - LIP_DROP, cp[1], cyaw, cls="border",
                                 riser=True, **extra)
                a = lo
                for w, v in partition(int(round(hi - lo)), rext, pick, ext.get("wall_widths")):
                    mid = a + w / 2
                    bp = np.array([dx * HALF, mid]) if dx else np.array([mid, dz * HALF])
                    cp = bp - out * (BACK - (BACK + JUT) / 2)
                    for hgt, ly in courses:
                        self.add(ext["cliff"].format(w=w, h=hgt, v=v), cp[0], ly, cp[1], yaw, cls="border",
                                 riser=True, **extra)
                    lp = bp - out * 1.0
                    self.add(ext["lip"].format(w=w, v=v), lp[0], h - LIP_DROP, lp[1], yaw, cls="border",
                             riser=True, **extra)
                    a += w

    def stairs(self, e, rise):
        """Gate-passage stairs on edge e climbing to the neighbour (kit collision: one box per step)."""
        dx, dz = EDGES[e]
        k = self.theme["stairs"][int(rise)]
        L = foot(k)[2]
        c = HALF - L / 2
        self.add(k, dx * c, 0, dz * c, yaw_for((0, 1), (dx, dz)), solid=True, cls="border", role="stairs")
        if dx:
            self.rects.append((min(dx * HALF, dx * (HALF - L)) - 2, -10, max(dx * HALF, dx * (HALF - L)) + 2, 10))
        else:
            self.rects.append((-10, min(dz * HALF, dz * (HALF - L)) - 2, 10, max(dz * HALF, dz * (HALF - L)) + 2))

    def gate_arch(self, e):
        dx, dz = EDGES[e]
        k = self.theme["gate"].format(island=self.spec.island)
        self.add(k, dx * 60, 0, dz * 60, 0 if dz else 90, solid=True, cls="gate", role="gateIn")
        self.keep.append((dx * 60, dz * 60, 14))

    def borders(self, waterfall=None, drop="parapet", drop_gaps=()):
        """Walls toward every higher neighbour (stairs in the exit passage), the entry arch, decor on drop edges,
        gate functional entries."""
        for e in "NSWE":
            kind = self.spec.cell_kind((self.cell[0] + EDGES[e][0], self.cell[1] + EDGES[e][1]))
            wf = waterfall[1] if waterfall and waterfall[0] == e else None
            if kind == "massif":
                self.wall(e, waterfall_at=wf)
            elif kind == "stage":
                nf = self.spec.neighbour_levels(self.cell, e)[0]
                if nf is not None and nf > self.floor and not self.same_stage(e):
                    gate = e == self.next_edge
                    self.wall(e, nf - self.floor, gate=gate, waterfall_at=wf)
                    if gate:
                        self.stairs(e, nf - self.floor)
        if self.st.get("prev"):
            self.gate_arch(self.prev_edge)
        from .exterior import ext_of
        if drop == "parapet" and ext_of(self.theme):
            drop = None  # exterior kit: the lower stage's rock wall carries a turf lip on this edge instead
        if drop:
            self.drop_edges(drop, gaps=drop_gaps)
        if ext_of(self.theme):
            self.rim_risers()
        self.gate_funcs()

    def same_stage(self, e) -> bool:
        dx, dz = EDGES[e]
        return self.spec.by_cell.get((self.cell[0] + dx, self.cell[1] + dz)) == self.sid

    def gate_funcs(self):
        pe = EDGES[self.prev_edge]
        self.func["gateIn"] = {"p": [pe[0] * 60, 0, pe[1] * 60], "yaw": 0 if pe[1] else 90}
        if self.next_edge:
            ne = EDGES[self.next_edge]
            self.func["gateOut"] = {"p": [ne[0] * 60, 0, ne[1] * 60], "yaw": 0 if ne[1] else 90}
        else:
            self.func["gateOut"] = None

    def drop_edges(self, style="parapet", gaps=()):
        """Decor along edges that drop to a lower neighbour (not the entry passage)."""
        for e in "NSWE":
            if e == self.prev_edge or self.same_stage(e):
                continue
            lv = self.spec.neighbour_levels(self.cell, e)
            if lv[0] is None or max(v for v in lv if v is not None) >= self.floor:
                continue
            dx, dz = EDGES[e]
            if style == "parapet":
                yaw = yaw_for((0, -1), (dx, dz))
                pool = self.theme["parapet"]
                for n, along in enumerate(range(-56, 57, 16)):
                    if any(a0 <= along <= a1 for a0, a1 in gaps) or (e == self.next_edge and abs(along) < 16):
                        continue
                    px, pz = (dx * (HALF - 1), along) if dx else (along, dz * (HALF - 1))
                    self.add(pool[n % len(pool)], px, self.h_at(px - dx * 4, pz - dz * 4), pz, yaw, cls="border")
            elif style == "fence":
                if dx:
                    self.fence_run(dx * 62, -56, dx * 62, 56)
                else:
                    self.fence_run(-56, dz * 62, 56, dz * 62)

    def fence_run(self, x0, z0, x1, z1, solid_slab=True, gaps=()):
        k = self.theme["fence"][0]
        horiz = abs(z1 - z0) < 1e-6
        L = abs((x1 - x0) if horiz else (z1 - z0))
        n = int(round(L / 8))
        sgn = 1 if (x1 - x0 if horiz else z1 - z0) > 0 else -1
        for i in range(n):
            if i in gaps:
                continue
            c = (x0 + sgn * (8 * i + 4), z0) if horiz else (x0, z0 + sgn * (8 * i + 4))
            self.add(k, c[0], self.h_at(*c), c[1], 0 if horiz else 90, cls="M")
        if solid_slab:
            cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
            self.slab([cx, self.h_at(cx, cz) + 2, cz], [L, 4, 1] if horiz else [1, 4, L], "prop", "fence")
        self.rects.append((min(x0, x1) - 1.5, min(z0, z1) - 1.5, max(x0, x1) + 1.5, max(z0, z1) + 1.5))

    # ---- water ---------------------------------------------------------------------------------------------------
    def pool(self, i0, j0, i1, j1):
        p = self.theme["pool"]
        for i in range(i0, i1 + 1):
            for j in range(j0, j1 + 1):
                rims = []
                if i == i0:
                    rims.append((-1, 0))
                if i == i1:
                    rims.append((1, 0))
                if j == j0:
                    rims.append((0, -1))
                if j == j1:
                    rims.append((0, 1))
                if len(rims) >= 2:
                    self.set_tile(i, j, p["corner"], yaw_two((0, -1), (-1, 0), rims[0], rims[1]), kind="water")
                elif rims:
                    self.set_tile(i, j, p["edge"], yaw_for((0, -1), rims[0]), kind="water")
                else:
                    self.set_tile(i, j, p["centre"], 0, kind="water")

    def stream(self, cells, into_pool_at_end=False):
        """Stream tiles along consecutive tile cells (straight runs and bends)."""
        st, bend = self.theme["stream"], self.theme["stream_bend"]
        for n, c in enumerate(cells):
            dirs = set()
            for o in (cells[n - 1] if n else None, cells[n + 1] if n + 1 < len(cells) else None):
                if o:
                    dirs.add((o[0] - c[0], o[1] - c[1]))
            if len(dirs) == 1:
                dirs.add(tuple(-v for v in next(iter(dirs))))
            if dirs <= {(0, 1), (0, -1)}:
                self.set_tile(c[0], c[1], st[n % len(st)], 0, kind="water")
            elif dirs <= {(1, 0), (-1, 0)}:
                self.set_tile(c[0], c[1], st[n % len(st)], 90, kind="water")
            else:
                a, b = sorted(dirs)
                self.set_tile(c[0], c[1], bend, yaw_two((0, -1), (1, 0), a, b), kind="water")
        for c in cells:
            x, z = self.tile_centre(*c)
            self.rects.append((x - 8, z - 8, x + 8, z + 8))

    def falls(self, x, y_top, z, yaw, drop, wide=False, cls="border", first_role=None, note=None, end=False):
        """Stacked 32-stud falls from y_top down `drop` studs, face toward yaw's -Z. wide: two side by side. end: the
        fall runs off the island into open air, so its lowest piece is theme["waterfall_end"] (a taper and a spray
        ending that fades out) instead of one with a plunge ledge."""
        ks = self.theme["waterfall"]
        end_k = self.theme.get("waterfall_end") if end else None
        n_total = 0
        yy = y_top - 32
        while yy + 32 > y_top - drop + 0.1:
            n_total += 1
            yy -= 32
        R = rot(yaw)
        offs = [(-4, 0), (4, 0)] if wide else [(0, 0)]
        y = y_top - 32
        n = 0
        while y + 32 > y_top - drop + 0.1:
            for o in offs:
                v = R @ np.array([o[0], 0, 0.0])
                self.add(end_k if (end_k and n == n_total - 1) else ks[(n + len(offs)) % len(ks)], x + v[0], y, z + v[2], yaw, cls=cls,
                         role=first_role if (n == 0 and first_role) else None, **({"note": note} if note else {}))
                first_role = None if n == 0 else first_role
            y -= 32
            n += 1

    # ---- path ----------------------------------------------------------------------------------------------------
    def entry_node(self, e):
        dx, dz = EDGES[e]
        return (0 if dx < 0 else 6, 3) if dx else (3, 0 if dz < 0 else 6)

    def lay_path(self, nodes, variant="A", in_edge=None, out_edge=None):
        """Path tiles on the 7 x 7 node grid (consecutive nodes adjacent). Corner mesh arms are -Z and +X at yaw 0."""
        pth = self.theme["path"]
        straight, corner = pth["straight"].format(v=variant), pth["corner"].format(v=variant)
        for idx, c in enumerate(nodes):
            x, z = self.node_xz(c)
            dirs = set()
            if idx:
                p = nodes[idx - 1]
                dirs.add((p[0] - c[0], p[1] - c[1]))
            elif in_edge:
                dirs.add(EDGES[in_edge])
            if idx + 1 < len(nodes):
                q = nodes[idx + 1]
                dirs.add((q[0] - c[0], q[1] - c[1]))
            elif out_edge:
                dirs.add(EDGES[out_edge])
            if len(dirs) == 1:
                dirs.add(tuple(-v for v in next(iter(dirs))))
            h = self.h_at(x, z)
            if dirs <= {(0, 1), (0, -1)}:
                self.add(straight, x, h, z, 0, cls="path")
            elif dirs <= {(1, 0), (-1, 0)}:
                self.add(straight, x, h, z, 90, cls="path")
            else:
                a, b = sorted(dirs)
                self.add(corner, x, h, z, yaw_two((0, -1), (1, 0), a, b), cls="path")
            self.rects.append((x - 8, z - 8, x + 8, z + 8))

    # ---- functional ------------------------------------------------------------------------------------------
    def waypoint(self, x, z):
        y = self.h_at(x, z)
        self.add(self.theme["waypoint"], x, y, z, 0, cls="func", role="waypoint")
        self.func["waypoint"] = [x, y, z]
        self.keep.append((x, z, 6))

    def chest(self, x, z, yaw, y=None):
        yy = self.h_at(x, z) if y is None else y
        self.add(self.theme["chest"], x, yy, z, yaw, cls="M", role="chest")
        self.slab([x, yy + 1.5, z], [4, 3, 3], "prop", "chest")
        self.func["chest"] = {"p": [x, yy, z], "yaw": yaw}
        self.occ.append((x, z, 3))

    def vista(self, e, along=0, width=32, depth=24):
        dx, dz = EDGES[e]
        c = (dx * (60 - depth / 2), 0, along) if dx else (along, 0, dz * (60 - depth / 2))
        self.func["vista"] = {"edge": e, "c": [c[0], 0, c[2]], "size": [depth, 3, width] if dx else [width, 3, depth],
                              "maxHeight": 3}

    def outpost(self, hut_xz, hut_yaw, stands_xz, altar_xz=None, altar_yaw=0, stand_yaw=0, stand_kit=None):
        th = self.theme
        self.prop(th["outpost"], hut_xz[0], hut_xz[1], hut_yaw, col="foot", force=True, role="outpost")
        stands = []
        for n, (sx, sz) in enumerate(stands_xz):
            k = stand_kit or th["stand"].format(n=n + 1)
            pc = self.prop(k, sx, sz, stand_yaw, col="foot", force=True, role="stand")
            stands.append({"p": pc["p"], "yaw": pc["yaw"], "slot": n + 1})
        self.func["stands"] = stands
        if altar_xz:
            pc = self.prop(th["egg_altar"], altar_xz[0], altar_xz[1], altar_yaw, col="foot", force=True, role="eggAltar")
            self.func["eggAltar"] = {"p": pc["p"], "yaw": pc["yaw"], "eggId": self.st.get("eggId")}

    def bounce_pad(self, x, z, target_xyz, speed_y=92, scale=1.1, apex=None):
        """A pad launching toward target_xyz. apex (studs): aim ballistically instead, so the path tops out `apex`
        above the target floor (target y) and comes down onto it (Roblox gravity 196.2). Without it the old rule
        (speed_y up, horizontal = distance x scale) stands, which only clears about 21 studs of rise."""
        y = self.h_at(x, z)
        self.prop(self.theme["bounce_pad"], x, z, 0, solid=False, force=True, cls="func", role="bouncePad", y=y)
        launch = [round((target_xyz[0] - x) * scale, 1), speed_y, round((target_xyz[2] - z) * scale, 1)]
        if apex is not None:
            g = 196.2
            top = y + float(meta(self.theme["bounce_pad"]).get("groundY") or 1.0)
            dh = target_xyz[1] - top
            vy = math.sqrt(2 * g * (max(dh, 0) + apex))
            t = (vy + math.sqrt(max(vy * vy - 2 * g * dh, 0))) / g
            launch = [round((target_xyz[0] - x) / t, 1), round(vy, 1), round((target_xyz[2] - z) / t, 1)]
        self.func.setdefault("bouncePads", []).append({"p": [x, y, z], "yaw": 0, "launch": launch})

    # ---- placement helpers -----------------------------------------------------------------------------------
    def scatter(self, pool, n, region=None, spacing=0.0, tries=400, solid=None, col=None, y=None, cls=None,
                avoid_vista=True, budget=None):
        x0, z0, x1, z1 = region or (-52, -52, 52, 52)
        placed = []
        for _ in range(tries):
            if len(placed) >= n:
                break
            k = pool[int(self.rng.integers(len(pool)))]
            if budget is not None and self.stats()["tris"] + meta(k)["tris"] > budget:
                break
            w, hh, d = foot(k)
            r = max(w, d) / 2
            x = round(float(self.rng.uniform(x0 + r, x1 - r)))
            z = round(float(self.rng.uniform(z0 + r, z1 - r)))
            if avoid_vista and hh > 3 and self.in_vista(x, z, r):
                continue
            if not self.level_ok(x, z, min(r, 6)) or not self.free(x, z, r, pad=spacing):
                continue
            pc = self.prop(k, x, z, solid=solid, col=col, y=y, cls=cls)
            if pc:
                placed.append(pc)
        return placed

    def walk_points(self):
        xs = np.arange(-55, 56, 2.0)
        out = []
        for x in xs:
            for z in xs:
                ij = self.tile_ij(x, z)
                if abs(self.h[ij]) <= 1 and (ij not in self.tiles or self.tiles[ij][3] in ("ground", "water")):
                    out.append((x, z))
        return np.array(out)

    def open_fraction(self):
        props = [p for p in self.pieces if p.get("class") not in NONPROP and foot(p["kit"])[1] >= 2]
        pts = self.walk_points()
        if not props or not len(pts):
            return 1.0, pts, np.full(len(pts), 99.0)
        pp = np.array([[p["p"][0], p["p"][2]] for p in props])
        rad = np.array([max(foot(p["kit"])[0], foot(p["kit"])[2]) / 2 for p in props])
        d = np.min(np.linalg.norm(pts[:, None, :] - pp[None], axis=2) - rad[None], axis=1)
        return float((d > 12).mean()), pts, d

    def near_functional(self, x, z, r):
        fp = [self.func.get("waypoint")] + [self.func[k]["p"] for k in ("gateIn", "gateOut") if self.func.get(k)]
        return any(q and math.hypot(x - q[0], z - q[2]) < 13 + r for q in fp)

    def groves(self, n, trees, bushes, budget=33000, flowers=None):
        """Clusters (a tree, 2 or 3 bushes round it, sometimes a flower) where the lawn is emptiest."""
        placed = 0
        frac, pts, d = self.open_fraction()
        for _ in range(n * 25):
            if placed >= n or self.stats()["tris"] > budget:
                break
            good = np.where((d > 9) & (np.abs(pts[:, 0]) < 48) & (np.abs(pts[:, 1]) < 48))[0]
            if not len(good):
                break
            cand = pts[good[int(self.rng.integers(len(good)))]]
            x, z = float(round(cand[0])), float(round(cand[1]))
            tk = trees[int(self.rng.integers(len(trees)))]
            fr = max(foot(tk)[0], foot(tk)[2]) / 2
            if not self.level_ok(x, z, 6) or self.in_vista(x, z, 6) or self.near_functional(x, z, fr):
                continue
            if not self.prop(tk, x, z, col="trunk"):
                continue
            placed += 1
            for _a in range(int(self.rng.integers(2, 4))):
                ang = float(self.rng.uniform(0, 6.283))
                r = float(self.rng.uniform(7, 11))
                bx, bz = round(x + r * math.cos(ang)), round(z + r * math.sin(ang))
                pool = bushes if not flowers or self.rng.random() < 0.7 else flowers
                bk = pool[int(self.rng.integers(len(pool)))]
                if self.level_ok(bx, bz, 3) and not self.in_vista(bx, bz, 3):
                    self.prop(bk, bx, bz, solid=False)
            frac, pts, d = self.open_fraction()
        return placed

    def fill_open(self, pool, target=0.12, max_add=40, budget=38500, low=("N_Bush_S_A", "N_Rock_S_A", "N_Stump_A"),
                  water=("N_Reeds_A", "N_Cattail_Cluster_B")):
        """Props into the emptiest spots until at most `target` of the walkable pad is over 12 studs from a 2-stud
        prop (world_spec 2.7); low (2 to 3 stud) props inside the vista opening."""
        added = 0
        used = [p["kit"] for p in self.pieces if p.get("class") in ("L", "M", "S") and 2 <= foot(p["kit"])[1] <= 10]
        pool = [k for k in pool if self.kit_ok(k)] or sorted(set(used)) or list(pool)
        low = [k for k in low if self.kit_ok(k)] or [k for k in sorted(set(used)) if foot(k)[1] <= 3] or list(low)
        water = [k for k in water if self.kit_ok(k)] or None
        while added < max_add:
            frac, pts, d = self.open_fraction()
            if frac <= target or self.stats()["tris"] > budget:
                break
            ok = False
            for i in np.argsort(-d)[:300]:
                x, z = float(round(pts[i][0])), float(round(pts[i][1]))
                k = pool[int(self.rng.integers(len(pool)))]
                w, hh, dd = foot(k)
                r = max(w, dd) / 2
                if hh > 3 and self.in_vista(x, z, r):
                    k = low[int(self.rng.integers(len(low)))]
                    w, hh, dd = foot(k)
                    r = max(w, dd) / 2
                ij = self.tile_ij(x, z)
                if ij in self.tiles and self.tiles[ij][3] == "water" and water:
                    k = water[int(self.rng.integers(len(water)))]
                    if self.free(x, z, 2, pad=0) and self.prop(k, x, z, solid=False, y=self.h[ij] - 1.5, force=True):
                        ok = True
                        added += 1
                        break
                    continue
                if not self.level_ok(x, z, min(r, 4)):
                    continue
                if self.prop(k, x, z, solid=False):
                    ok = True
                    added += 1
                    break
            if not ok:
                break
        return added

    # ---- floor collision and output --------------------------------------------------------------------------
    def floor_slabs(self):
        """Merged floor boxes: greedy rectangles of tiles on one level (water tiles 2 lower)."""
        lv = {}
        for i in range(8):
            for j in range(8):
                t = self.tiles.get((i, j))
                if (i, j) in self.no_ground and not t:
                    lv[(i, j)] = None
                else:
                    lv[(i, j)] = self.h[i, j] - (2 if t and t[3] == "water" else 0)
        done = set()
        for j in range(8):
            for i in range(8):
                if (i, j) in done or lv[(i, j)] is None:
                    continue
                v = lv[(i, j)]
                w = 1
                while i + w < 8 and (i + w, j) not in done and lv[(i + w, j)] == v:
                    w += 1
                d = 1
                while j + d < 8 and all((i + a, j + d) not in done and lv[(i + a, j + d)] == v for a in range(w)):
                    d += 1
                for a in range(w):
                    for b in range(d):
                        done.add((i + a, j + b))
                x0, z0 = -HALF + i * TILE, -HALF + j * TILE
                self.slab([x0 + w * 8, v - 2, z0 + d * 8], [w * 16, 4, d * 16], "ground", "floor")

    def finish(self, spawn=None):
        self.floor_slabs()
        fb = []
        bl = (self.func.get("bridgeLanding") or {}).get("p")
        for e in sorted(self.outer):
            dx, dz = EDGES[e]
            b = ({"c": [dx * 64.5, 6, 0], "s": [1, 12, 128], "edge": e} if dx else
                 {"c": [0, 6, dz * 64.5], "s": [128, 12, 1], "edge": e})
            # the Puff Bridge lands on this rim: an opening as wide as its 16-stud gate mouth (bridges4), centred on it
            if bl and ((dx and abs(bl[0] - dx * 64) <= 2) or (dz and abs(bl[2] - dz * 64) <= 2)):
                b["gap"] = {"z": [bl[2] - 8, bl[2] + 8]} if dx else {"x": [bl[0] - 8, bl[0] + 8]}
            fb.append(b)
        self.func["fallBarriers"] = fb
        self.func["spawnZones"] = spawn or [{"p": [0, 0, 0], "size": [96, 12, 96]}]
        return self

    def to_json(self) -> dict:
        return {"stageId": self.sid, "name": self.name, "palette": self.palette, "cell": list(self.cell),
                "floorY": self.floor, "generator": "tools/voxel/compose (island composer)", "notes": self.notes,
                "pieces": self.pieces, "collisionSlabs": self.slabs, "functional": self.func}

    def write(self) -> str:
        if self.spec.island != "Hub":   # (pass 7) banks meet the tile above them: compose/banks.py
            from .banks import shift_terraces
            shift_terraces(self.pieces, self.slabs)
        out = self.spec.layout_path(self.sid)
        with open(out, "w") as fh:
            json.dump(self.to_json(), fh, indent=1)
            fh.write("\n")
        return out


_TOP: dict = {}


def top_map(k: str) -> tuple[np.ndarray, float, float]:
    """Top surface height of a kit piece on a 1-stud grid (piece-local, yaw 0): (heights, x0, z0); NaN = no art."""
    if k in _TOP:
        return _TOP[k]
    from voxkit import glb
    m = meta(k)
    g = glb.read(os.path.join(kit.REPO, m["files"]["glb"]))
    V = np.concatenate([mm["positions"][mm["indices"].reshape(-1, 3)] for mm in g["meshes"]])
    x0, z0 = math.floor(V[:, :, 0].min()), math.floor(V[:, :, 2].min())
    W = int(math.ceil(V[:, :, 0].max()) - x0)
    D = int(math.ceil(V[:, :, 2].max()) - z0)
    H = np.full((W, D), np.nan)
    flat = V[np.ptp(V[:, :, 1], axis=1) < 1e-6]  # horizontal triangles
    for t in flat:
        y = t[0, 1]
        xs = np.arange(math.floor(t[:, 0].min()), math.ceil(t[:, 0].max()))
        zs = np.arange(math.floor(t[:, 2].min()), math.ceil(t[:, 2].max()))
        for xi in xs:
            for zi in zs:
                px, pz = xi + 0.5, zi + 0.5
                a, b, c = t[:, [0, 2]]
                d1 = (px - b[0]) * (a[1] - b[1]) - (a[0] - b[0]) * (pz - b[1])
                d2 = (px - c[0]) * (b[1] - c[1]) - (b[0] - c[0]) * (pz - c[1])
                d3 = (px - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (pz - a[1])
                if (d1 >= 0 and d2 >= 0 and d3 >= 0) or (d1 <= 0 and d2 <= 0 and d3 <= 0):
                    i, j = int(xi - x0), int(zi - z0)
                    if 0 <= i < W and 0 <= j < D and not (H[i, j] >= y):
                        H[i, j] = y
    _TOP[k] = (H, x0, z0)
    return _TOP[k]


def surface_y(pc: dict, x: float, z: float) -> float | None:
    """Height of the top of placed piece pc at stage point (x, z) (min over a 5 x 5 stud patch, so a trunk sits on
    the lowest voxel under it), or None if the piece has no top there."""
    H, x0, z0 = top_map(pc["kit"])
    R = rot(-pc["yaw"])
    vals = []
    for dx in (-2, 0, 2):
        for dz in (-2, 0, 2):
            v = R @ np.array([x + dx - pc["p"][0], 0, z + dz - pc["p"][2]])
            i, j = int(math.floor(v[0] - x0)), int(math.floor(v[2] - z0))
            if 0 <= i < H.shape[0] and 0 <= j < H.shape[1] and not np.isnan(H[i, j]):
                vals.append(H[i, j])
            else:
                return None
    return pc["p"][1] + min(vals)
