"""Island shell: _island.json pieces (island-local, origin = the island's NW corner at its origin y).

- Bluffs (role "bluff"): every outer edge of every stage cell gets one cliff course (H32 or H48) from under its rim
  tile down to the cell's underside top T = floorY - 14 - bluff; set 8 studs back so it continues the rim taper.
  Low cells (floor < 16) need none. Built into the per-cell Shell chunks (Atomic) with no collision.
- Underside (role "underside", Persistent): a 10 x 10 grid of 64-stud chunks inset 8 studs from the island edge.
  The outer ring hangs from each cell's T and is deep enough that its border wall (depth / 3) closes any step to the
  neighbouring rim chunk; the inner chunks hang from a common core top, deeper toward the centre, with keels under
  the middle. Every piece carries the palette of the cell above it.
- Massif (role "massif"): each massif cell is a 2 x 2 of 64-stud masses at its level map, cliffs up to higher
  neighbours, and woods and boulders, from a recipe function.
- Exterior (opt-in, theme["exterior"], compose/exterior.py): exterior() replaces bluffs() and underside() with the
  rock1 kit: rim cliffs, lips and corners round the whole perimeter (role "bluff"), lobes under the rim, the 4 x 4
  core dome, hero pinnacles, stalactites, dressing and fragments (role "underside").
"""
from __future__ import annotations

import json
import math
import os

import numpy as np

from . import exterior as ext_mod
from .core import meta, foot, yaw_for, yaw_two, piece_stats
from .spec import CELL, EDGES, HALF, IslandSpec


def piece(k, x, y, z, yaw=0, role=None, palette=None, solid=False, own_palette=None, **kw) -> dict:
    # BuildStages skins the shell with the island palette (_island.json "palette") unless a piece names its own;
    # only an island's explicit layer palettes (own_palette) are written
    palette = own_palette
    meta(k)
    d = {"kit": k, "p": [round(x), round(y * 2) / 2, round(z)], "yaw": int(yaw) % 360, "solid": solid}
    if role:
        d["role"] = role
    if palette:
        d["palette"] = palette
    d.update(kw)
    return d


def bluff_height(floor: float) -> int:
    return 0 if floor < 16 else 32 if floor < 40 else 48


class Shell:
    def __init__(self, spec: IslandSpec, theme: dict, core_top: float = -30.0, seed: int = 20):
        self.spec = spec
        self.theme = theme
        self.core_top = core_top
        self.rng = np.random.default_rng(seed)
        self.pieces: list[dict] = []

    def cell_of(self, x, z):
        return (int(x // CELL), int(z // CELL))

    def pal_at(self, x, z):
        c = self.cell_of(x, z)
        sid = self.spec.by_cell.get(c)
        if sid:
            return self.spec.stage(sid)["palette"]
        return self.spec.params.get("massif_palette") or self.spec.stage(self.spec.stage_ids[0])["palette"]

    def top_of(self, c) -> float:
        f = self.spec.cell_floor(c)
        if f is None:
            return self.core_top
        return f - 14 - bluff_height(f)

    # ---- bluffs ----------------------------------------------------------------------------------------------
    def bluffs(self):
        th = self.theme
        cl = th["cliffs"]
        for sid in self.spec.stage_ids:
            cells = [tuple(self.spec.stage(sid)["cell"])] + ([c for c in self.spec.summit_cells]
                                                             if sid == self.spec.stage_ids[-1] else [])
            for cell in cells:
                f = self.spec.floor(sid)
                B = bluff_height(f)
                if not B:
                    continue
                stem, cstem, dep = cl[B]
                ox, oz = cell[0] * CELL + HALF, cell[1] * CELL + HALF
                outer = {e for e in "NSWE" if self.spec.is_outer_edge(cell, e)}
                pal = self.spec.stage(sid)["palette"]
                for e in sorted(outer):
                    dx, dz = EDGES[e]
                    yaw = yaw_for((0, -1), (dx, dz))
                    d = HALF - 8 - dep / 2
                    ends = {}
                    for end in (-1, 1):
                        perp = (0, end) if dx else (end, 0)
                        ends[end] = next(q for q, v in EDGES.items() if v == perp) in outer
                    lo = -(HALF - 8 - 8) if ends[-1] else -56
                    hi = (HALF - 8 - 8) if ends[1] else 56
                    cs = sorted({c for c in range(-48, 49, 16) if lo <= c <= hi} | {lo, hi})
                    for n, a in enumerate(cs):
                        v = th["variants"][n % len(th["variants"])]
                        px, pz = (dx * d, a) if dx else (a, dz * d)
                        self.pieces.append(piece(f"{stem}_{v}", ox + px, f - 14 - B, oz + pz, yaw, "bluff", pal))
                        if n % 3 == 1:  # vines off the rim lip, rocks on the foot ledge
                            vk = th["bluff_vine"]
                            vx, vz = (dx * (d + dep / 2 + 1), a + 4) if dx else (a + 4, dz * (d + dep / 2 + 1))
                            self.pieces.append(piece(vk, ox + vx, f - 14 - foot(vk)[1], oz + vz, yaw, "bluff", pal))
                    for end in (-1, 1):
                        if ends[end]:
                            perp = (0, end) if dx else (end, 0)
                            if (dx, dz) < perp:
                                c = foot(cstem + "_A")[0]
                                cd = HALF - 8 - c / 2
                                self.pieces.append(piece(cstem + "_A", ox + dx * cd + perp[0] * cd, f - 14 - B,
                                                         oz + dz * cd + perp[1] * cd,
                                                         yaw_two((0, -1), (-1, 0), (dx, dz), perp), "bluff", pal))

    # ---- exterior (rock1 kit) --------------------------------------------------------------------------------
    def exterior(self, seed: int | None = None) -> dict:
        """Rim, underside and extras from theme["exterior"] (compose/exterior.py). Deterministic per island (seed
        defaults to the island name). Returns per-part triangle counts."""
        ext = ext_mod.ext_of(self.theme)
        if not ext:
            raise ValueError("theme has no 'exterior': use bluffs() and underside()")
        rng = np.random.default_rng(seed if seed is not None else
                                    int.from_bytes(self.spec.island.encode(), "little") % (2 ** 32))
        start = len(self.pieces)

        def place(k, x, y, z, yaw, role):
            self.pieces.append(piece(k, x, y, z, yaw, role))

        # the rim draws from its own stream (silhouette3), so its features never shift the underside and extras
        rim_rng = np.random.default_rng([int(rng.integers(2 ** 31)), 3])
        feats: list = []
        bottoms = ext_mod.rim_layout(self.spec, ext, rim_rng, place, feats)
        ext["_features"] = feats
        # rim lips under the stages' rim risers (Stage.rim_risers) would poke out between the riser's buttresses
        self.pieces[start:] = ext_mod.drop_buried_lips(self.pieces[start:], self.spec)
        rim = self.pieces[start:]
        size = int(round(self.spec.params.get("grid", 5))) * 128
        before = piece_stats(rim)["tris"]
        if ext_mod.strata_variants(rim, self.spec.island, size):
            ext_mod.trim_rim(rim, before)          # the strata ramps cost a little: rim hangs pay it back
        ext_mod.trim_rim(rim, ext.get("rim_budget", ext_mod.RIM_BUDGET.get(self.spec.island)))
        self.pieces[start:] = rim
        n_rim = len(self.pieces)
        ext_mod.under_layout(self.spec, ext, rng, place, bottoms, self.core_top)
        ext_mod.strata_variants(self.pieces[n_rim:], self.spec.island, size)
        n_under = len(self.pieces)
        surface = ext_mod.make_surface(self.pieces[start:])
        ext_mod.extras_layout(self.spec, ext, rng, place, bottoms, self.core_top, surface)
        parts = {"rim": self.pieces[start:n_rim], "underside": self.pieces[n_rim:n_under],
                 "extras": self.pieces[n_under:]}
        return {k: {"pieces": len(v), **piece_stats(v)} for k, v in parts.items()}

    # ---- underside -------------------------------------------------------------------------------------------
    def underside(self, keels=((288, 288), (352, 352), (288, 352), (352, 288))):
        th = self.theme
        und = th["underside"]
        vs = th["underside_variants"]
        # optional layer colours by ring (0 rim, 1, 2 and in) and for the keels: PARAMS["underside_layers"]
        layers = self.spec.params.get("underside_layers") or {}
        n = 10
        cs = [round(40 + k * 560 / 9) for k in range(n)]
        tops = {}
        for a, x in enumerate(cs):
            for b, z in enumerate(cs):
                rimc = a in (0, n - 1) or b in (0, n - 1)
                tops[(a, b)] = self.top_of(self.cell_of(x, z)) if rimc else self.core_top
        for a, x in enumerate(cs):
            for b, z in enumerate(cs):
                rimc = a in (0, n - 1) or b in (0, n - 1)
                T = tops[(a, b)]
                ring = min(a, b, n - 1 - a, n - 1 - b)
                if rimc:
                    nb = [tops[q] for q in ((a - 1, b), (a + 1, b), (a, b - 1), (a, b + 1)) if q in tops]
                    need = T - min(nb + [T])
                    depth = 48 if need <= 16 else 96 if need <= 32 else 144
                else:
                    depth = 96 if ring == 1 else 144
                k = und[depth].format(v=vs[int(self.rng.integers(len(vs)))])
                self.pieces.append(piece(k, x, T - depth, z, 90 * int(self.rng.integers(4)), "underside",
                                         self.pal_at(x, z), ring=ring, own_palette=layers.get(min(ring, 2))))
        for i, (x, z) in enumerate(keels):
            k = th["keel"][i % len(th["keel"])]
            self.pieces.append(piece(k, x, self.core_top - 144 - foot(k)[1] + 6, z, 90 * i, "underside", self.pal_at(x, z),
                                     own_palette=layers.get("keel")))

    # ---- massif ----------------------------------------------------------------------------------------------
    def massif(self, recipe):
        """recipe(stage_like) -> fills a composer Stage for one massif cell (levels already set)."""
        from .core import Stage
        for cell, L in self.spec.massif_levels.items():
            s = Stage.__new__(Stage)
            L = np.array(L, float)
            base = float(L.min())
            s.spec, s.theme = self.spec, self.theme
            s.sid, s.cell, s.floor, s.name = f"{self.spec.island}_Massif_{cell[0]}{cell[1]}", tuple(cell), base, "massif"
            s.st, s.palette = {}, self.spec.params.get("massif_palette")
            s.rng = self.rng
            s.pieces, s.slabs, s.occ, s.keep, s.rects = [], [], [], [], []
            s.h, s.levels = L - base, L
            s.tiles, s.no_ground, s.func, s.notes = {}, set(), {}, []
            s.prev_edge = s.next_edge = None
            s.outer = set()
            ext = ext_mod.ext_of(self.theme)
            if ext and ext.get("massif_top"):
                # exterior islands: rock-walled turf tops instead of the flat-bordered masses, rock walls between
                # quarters at different levels
                s.theme = dict(self.theme, massif_mass=ext["massif_top"])
            recipe(s)
            if ext and ext.get("massif_top"):
                ext_mod.massif_joins(s, ext)
            if ext and ext.get("massif_chips", self.spec.island == "Storm"):
                # (hub5) chipped crowns and rounded corners on the flat massif blocks (Storm's read as boxes)
                ext_mod.chip_massif(s, ext, "Storm" if self.spec.island == "Storm" else None)
            ox, oz = cell[0] * CELL + HALF, cell[1] * CELL + HALF
            for pc in s.pieces:
                q = dict(pc)
                q["p"] = [pc["p"][0] + ox, pc["p"][1] + base, pc["p"][2] + oz]
                q["role"] = "massif"
                if pc.get("class") not in ("massif",):
                    q["solid"] = bool(pc.get("solid"))
                self.pieces.append(q)

    def stats(self) -> dict:
        out = {}
        for role in ("underside", "bluff", "massif"):
            pcs = [p for p in self.pieces if p.get("role") == role]
            out[role] = {"pieces": len(pcs), **piece_stats(pcs)}
        return out

    def write(self, extra: dict | None = None) -> str:
        data = {"island": self.spec.island,
                "frame": "island-local: origin = Config.Islands.<Island>.origin (NW corner of the 5 x 5 grid at stage 1 floor level), +X east, -Z north, studs",
                "palette": self.spec.params.get("massif_palette"),
                "generator": "tools/voxel/compose/shell.py",
                "pieces": self.pieces}
        data.update(extra or {})
        out = os.path.join(self.spec.dir, "_island.json")
        with open(out, "w") as fh:
            json.dump(data, fh, indent=1)
            fh.write("\n")
        return out
