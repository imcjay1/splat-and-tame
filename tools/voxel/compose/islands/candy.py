"""Sugar Shelf (island 2): composer parameters, the 20 stage recipes and the massif recipe.

Run: python3 tools/voxel/compose/cli.py Candy [--stages Candy_01 ...] [--shell] [--review out.png]

Terrain ideas, one per stage (the kit is palette-skinned, so Candy_A..E recolour everything):
  01 Sprinkle Landing   sprinkle beach, a frosted dune and a sherbet fall from the massif
  02 Gumdrop Garden     a tiered gumdrop mound ringed by raised beds
  03 Wafer Walk         a wafer ziggurat (+4/+8/+12) in the south-west corner
  04 Lemonade Lagoon    a big fizzy lagoon, lemon-slice rafts out to a fountain islet
  05 Cupcake Hill      an iced hill (+8 with a +12 crown) under the cupcake tower, outpost on the lawn
  06 Licorice Thicket   dark licorice ground, hummocks and reed thickets round a gingerbread house
  07 Marshmallow Meadow soft pillow mounds and the marshmallow gate across the path
  08 Candy Cane Forest  a sunken valley path between two terraced banks of tall canes
  09 Taffy Works        a taffy factory floor, a +12 gantry reached by bounce pads
  10 Jelly Bay          a bay of jelly cubes with a lighthouse windmill on a pier
  11 Cocoa Canyon       chocolate canyon walls, a plateau fountain and a river with a licorice bridge
  12 Rock Candy Caves   crystal-sugar cave mouths in open-roofed terraces round the sphinx
  13 Toffee Falls       toffee fall into a plunge pool at golden hour, cascade terraces
  14 Sorbet Slopes      pastel stepped slopes (+4 to +12) climbing to a donut stack
  15 Fizz Springs       soda geysers on a stepped spring bowl; outpost
  16 Bonbon Bazaar      a paved market square with stalls, marshmallow gate and bunting
  17 Caramel Dunes      caramel dunes, a sphinx plinth and a dry rock-candy wash
  18 Frosting Cliffs    iced cliff plateaus joined by a rope bridge, frosting drips
  19 Lollipop Spires    a forest of 30-stud lollipops on spiral terraces
  20 Sugarloaf Crown    the summit plaza under the Sugarloaf Spire (cells (2,1) and (2,2))
"""
from __future__ import annotations

import json
import math
import os

import numpy as np

from .. import exterior
from ..core import Stage, foot, meta, surface_y, yaw_for, yaw_two  # noqa: F401
from ..spec import EDGES, HALF, REPO, bands  # noqa: F401


def quarters(nw, ne, sw, se):
    out = []
    for i in range(8):
        col = []
        for j in range(8):
            west, north = i < 4, j < 4
            col.append(float(nw if west and north else ne if north else sw if west else se))
        out.append(col)
    return out


GROUNDS = {
    # free flat tiles (4 tris) carry the lawn; textured grounds are used as accent patches (32-stud tiles, ~1k tris)
    "sprinkle": {"ground_flat": ["C_Ground_Sprinkle_16_A", "C_Ground_Sprinkle_16_B"],
                 "ground_32": ["C_Ground_Sprinkle_32_A", "C_Ground_Sprinkle_32_B"],
                 "ground_detail": ["C_Ground_Sprinkle_16_B"], "ground_detail_frac": 0.0},
    "licorice": {"ground_flat": ["C_Ground_Licorice_16_A", "C_Ground_Licorice_16_B"],
                 "ground_32": ["C_Ground_Licorice_32_A", "C_Ground_Licorice_32_B"],
                 "ground_detail": ["C_Ground_Licorice_16_B"], "ground_detail_frac": 0.0},
    "wafer": {"ground_flat": ["C_WaferTile_A", "C_WaferTile_B", "C_WaferTile_C"],
              "ground_32": [], "ground_detail": ["C_WaferTile_B"], "ground_detail_frac": 0.0},
}

PARAMS = {
    # massif top levels per cell (a 2 x 2 of 64-stud masses): stepping up toward the summit (125)
    "massif_levels": {
        (1, 3): quarters(24, 24, 24, 24),
        (2, 3): quarters(40, 40, 40, 40),
        (1, 2): quarters(56, 56, 56, 56),
        (1, 1): quarters(72, 72, 72, 72),
    },
    "massif_palette": "Candy_A",
    # (v4) the underside reads as a Neapolitan cake: strawberry rim, chocolate middle ring, vanilla core and keels
    "underside_layers": {1: "Candy_C", 2: "Candy_E", "keel": "Candy_E"},
    "summit_cells": [(2, 2)],
    "entry_edge": "S",
    "landmark_palette": "candy_eb",
    "theme": {
        **GROUNDS["sprinkle"],
        "rim": ["C_Ground_IcingRim_A", "C_Ground_IcingRim_B"],
        "outpost": "C_CupcakeHouse_House_A",
        "gate": "G_GateArch_{island}",
        "bluff_vine": "C_FrostingDrip_A",
        "bluff_ledge": "C_ChocolateRock_S_A",
        # (13 Dec, exterior) rock1 floating-island rim and underside, candy family (icing lips, toffee drips). Every
        # stage theme is a copy of this one (T(), Candy_20, massif cells), so the key reaches all 20 stages.
        "exterior": exterior.preset(
            "candy",
            # glide lanes kept clear of fragments (island-local x, z, r): Meadow summit pad -> Candy_01 beach over the
            # south-west rim, and Candy_20's pad -> Crystal_01 out over the west rim
            keepout=[(300, 660, 44), (200, 700, 44), (90, 740, 44), (-20, 780, 44),
                     (20, 400, 40), (-40, 408, 40)],
            # toffee drips under the lips about every third rim piece (140 triangles each); six plain fragments,
            # since candy_extras adds six iced islets carrying candy
            rim_hang_every=3, n_fragments=6,
        ),
    },
}

TREES = ["C_CottonCandyTree_M_A", "C_CottonCandyTree_M_B", "C_CottonCandyTree_M_C"]
POPS_M = ["C_Lollipop_M_A", "C_Lollipop_M_B", "C_Lollipop_M_C"]
POPS_L = ["C_Lollipop_L_A", "C_Lollipop_L_B", "C_Lollipop_L_C"]
CANES_M = ["C_CandyCane_M_A", "C_CandyCane_M_B"]
CANES_L = ["C_CandyCane_L_A", "C_CandyCane_L_B"]
BUSH_S = ["C_GumdropBush_S_A", "C_GumdropBush_S_B", "C_GumdropBush_S_C"]
BUSH_M = ["C_GumdropBush_M_A", "C_GumdropBush_M_B", "C_GumdropBush_M_C"]
BUSH_L = ["C_GumdropBush_L_A", "C_GumdropBush_L_B"]
SPRINKLES = ["C_SprinkleScatter_A", "C_SprinkleScatter_B", "C_SprinkleScatter_C"]
ROCKS = ["C_ChocolateRock_M_A", "C_ChocolateRock_S_A", "C_ChocolateRock_S_B"]
WAFERS = ["C_WaferBlock_A", "C_WaferBlock_B"]
MALLOW = ["C_MarshmallowStack_A", "C_MarshmallowStack_B", "C_MarshmallowStack_C"]
REEDS = ["C_LicoriceReeds_A", "C_LicoriceReeds_B", "C_LicoriceReeds_C"]


# ---------------------------------------------------------------------------------------------------------------------
# cheaper walls and falls: whole 64-stud blocks of an edge use the 64-wide H24/H48 cliffs (about a tenth of the
# triangles of four 16-wide pieces), wide falls use the 16-wide H16/H32/H48 pieces
BIG = {24: "T_Cliff_Straight_64_H24", 48: "T_Cliff_Straight_64_H48"}
BLOCKS = ((-56, -40, -24, -8), (8, 24, 40, 56))


def _tris(k):
    return meta(k)["tris"]


def courses64(self, rise: float) -> list[tuple[int, float]]:
    """Cheapest courses for a whole 64-stud block (24 and 48 are 64 wide)."""
    from itertools import product
    cl = self.theme["cliffs"]
    hs = self.theme["wall_heights"]
    best = None
    for combo in product([0] + hs, repeat=3):
        seq = [v for v in combo if v]
        tot = sum(seq)
        if not seq or tot < rise - 0.01 or tot - rise > self.theme["max_sink"]:
            continue
        cost = sum(_tris(BIG[v] + "_A") if v in BIG else 4 * _tris(cl[v][0] + "_A") for v in seq)
        if best is None or (cost, len(seq)) < best[0]:
            best = ((cost, len(seq)), sorted(seq, reverse=True))
    if best is None:
        raise ValueError(f"no wall courses for rise {rise}")
    out, y = [], rise - sum(best[1])
    for v in best[1]:
        out.append((v, y))
        y += v
    return out


def wall64(self, e, rise=None, gate=False, waterfall_at=None, base=None):
    """core.Stage.wall with 64-wide cliff blocks where four equal segments sit side by side."""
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
    cl = self.theme["cliffs"]
    vs = self.theme["variants"]
    bigdone = set()
    for bn, blk in enumerate(BLOCKS):
        mem = [sg for sg in segs if sg[0] in blk]
        if len(mem) == 4 and len({(sg[1], sg[2]) for sg in mem}) == 1:
            r, b = mem[0][1], mem[0][2]
            ac = (blk[0] + blk[-1]) / 2
            for li, (hgt, ly) in enumerate(courses64(self, r)):
                if hgt in BIG:
                    dep = foot(BIG[hgt] + "_A")[2]
                    d = HALF - dep / 2
                    px, pz = (dx * d, ac) if dx else (ac, dz * d)
                    v = "ABCD"[(bn + li + self.cell[0] + self.cell[1]) % 4]
                    self.add(f"{BIG[hgt]}_{v}", px, b - self.floor + ly, pz, yaw, cls="border")
                else:
                    stem, _, dep = cl[hgt]
                    d = HALF - dep / 2
                    for n, a in enumerate(blk):
                        px, pz = (dx * d, a) if dx else (a, dz * d)
                        self.add(f"{stem}_{vs[(n + li) % len(vs)]}", px, b - self.floor + ly, pz, yaw, cls="border")
            bigdone |= set(mem)
    for n, (a, r, b) in enumerate(segs):
        if (a, r, b) in bigdone:
            continue
        for li, (hgt, ly) in enumerate(self.courses(r)):
            stem, _, dep = cl[hgt]
            d = HALF - dep / 2
            px, pz = (dx * d, a) if dx else (a, dz * d)
            self.add(f"{stem}_{vs[(n + li) % len(vs)]}", px, b - self.floor + ly, pz, yaw, cls="border")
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


# ---------------------------------------------------------------------------------------------------------------------
# exterior colours (13 Dec): the rock1 pieces are skinned by area palettes. Candy_A and Candy_Ab have rose rock under rose
# icing, so a rim in them reads as one pink mass; those areas take the caramel Candy_C rock (dusky rose icing) instead.
# The rim takes the colours of the cell above it, so it changes round the island with the areas (caramel, peach,
# lemon, vanilla); under it the cake is Neapolitan as in v4: chocolate lobes, vanilla core, pinnacles and stalactites.
# The b variants share their main area's rock and nearly its icing, so they take the main palette: every T_Rock piece
# is a unique 256 to 1024 px texture per palette, and this keeps Candy at 4 rock palettes instead of 8.
ROCK_PAL = {"Candy_A": "Candy_C", "Candy_Ab": "Candy_C", "Candy_Bb": "Candy_B", "Candy_Cb": "Candy_C",
            "Candy_Db": "Candy_D", "Candy_Eb": "Candy_E"}
LOBE_PAL = "Candy_C"
CORE_PAL = "Candy_E"


def rock_pal(pal: str) -> str:
    return ROCK_PAL.get(pal, pal)


def cell_pal(spec, c) -> str | None:
    sid = spec.by_cell.get(tuple(c))
    if sid:
        return spec.stage(sid)["palette"]
    if spec.cell_kind(tuple(c)) == "massif":
        return spec.params["massif_palette"]
    return None


def wall_any(self, e, rise=None, gate=False, waterfall_at=None, base=None):
    """Rock-cliff walls with lips (core.Stage.wall) when the theme opts in to the rock1 exterior, else the 64-wide
    candy cliff blocks (wall64). Rock walls take the colours of the higher side, whose floor the lip edges."""
    ext = exterior.ext_of(self.theme)
    if not (ext and ext.get("walls", True)):
        return wall64(self, e, rise, gate=gate, waterfall_at=waterfall_at, base=base)
    n0 = len(self.pieces)
    segs = Stage.wall(self, e, rise, gate=gate, waterfall_at=waterfall_at, base=base)
    dx, dz = EDGES[e]
    up = cell_pal(self.spec, (self.cell[0] + dx, self.cell[1] + dz))
    own = getattr(self, "palette", None) or (self.st or {}).get("palette") or self.spec.params["massif_palette"]
    for pc in self.pieces[n0:]:
        if pc["kit"].startswith("T_Rock_"):
            pc["palette"] = rock_pal(up or own)
    return segs


def rim_risers(self):
    """Rock risers on outer edges whose tiles stand above the floor (the Candy_03 ziggurat, Candy_08 and Candy_11
    banks, mounds and daises that run to the rim). The shell's rim cliff tops out at the floor, so without them the
    raised tiles float over an open side. Each run of equal height gets rock-cliff courses facing out, face plane on
    the boundary, the top 1 under the tiles and a lip; island corners get CornerOut and LipOut. Pieces carry
    `riser`, which shell_post reads to drop the rim lips they bury."""
    ext = exterior.ext_of(self.theme)
    if not ext or not self.outer or getattr(self, "_risers_done", False):
        return
    # (v2) core.Stage.rim_risers does this for every island now; Stage.borders calls self.rim_risers(), which is this
    # function on Candy stages (it keeps the candy rock palettes), and the flag stops a second run
    self._risers_done = True
    from ..core import yaw_two as _y2
    rng = np.random.default_rng(int.from_bytes(self.sid.encode(), "little") % (2 ** 32))
    if hasattr(self, "_rock_ext"):
        rext = self._rock_ext
    else:
        vs = list(ext["variants"])
        rext = dict(ext, variants=[vs[int(rng.integers(len(vs)))]])
    pick = exterior.NoRepeat(rng)
    pal = rock_pal(self.palette)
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
                runs.append([-HALF + 16 * k, -HALF + 16 * (k2 + 1), hs[k]])
            k = k2 + 1
        for lo, hi, h in runs:
            courses = exterior.wall_courses(h, ext["heights"], self.theme["max_sink"])
            for side, end in ((-1, lo), (1, hi)):
                if abs(end) < HALF - 0.5:
                    continue
                perp = (0, side) if dx else (side, 0)
                pe = next(q for q, v in EDGES.items() if v == perp)
                if pe not in self.outer:
                    # (silhouette3, review pass 3 item 6d) a rim step down to the next cell: the shell caps it with a
                    # CornerOut and stops its straights 16 short; a riser run to the cell end hung its cliff and lip
                    # past the cap over the drop (Candy_16's Lip_64 to x 384). Cap the riser there too, 16 short.
                    if exterior.end_kind(self.spec, self.cell, e, side, ext.get("step_min")) != "step":
                        continue
                    pe = "step%+d" % side
                if side < 0:
                    lo += 16
                else:
                    hi -= 16
                key = (e, pe) if e < pe else (pe, e)
                if key in done_corner:
                    continue
                done_corner.add(key)
                cpt = out * HALF + np.array(perp, float) * HALF
                cyaw = _y2((0, -1), (-1, 0), (dx, dz), perp)
                cp = cpt - out * 4 - np.array(perp, float) * 4
                v = rext["variants"][0]
                for hgt, ly in courses:
                    self.add(ext["corner_out"].format(h=hgt, v=v), cp[0], ly, cp[1], cyaw, cls="border", riser=True,
                             palette=pal)
                self.add(ext["lip_out"].format(v=v), cp[0], h - exterior.LIP_DROP, cp[1], cyaw, cls="border",
                         riser=True, palette=pal)
            a = lo
            for w, v in exterior.partition(int(round(hi - lo)), rext, pick, ext.get("wall_widths")):
                mid = a + w / 2
                bp = np.array([dx * HALF, mid]) if dx else np.array([mid, dz * HALF])
                cp = bp - out * (exterior.BACK - (exterior.BACK + exterior.JUT) / 2)
                for hgt, ly in courses:
                    self.add(ext["cliff"].format(w=w, h=hgt, v=v), cp[0], ly, cp[1], yaw, cls="border", riser=True,
                             palette=pal)
                lp = bp - out * 1.0
                self.add(ext["lip"].format(w=w, v=v), lp[0], h - exterior.LIP_DROP, lp[1], yaw, cls="border",
                         riser=True, palette=pal)
                a += w


def _nearest_cell(spec, x, z):
    """The stage or massif cell nearest an island-local point (rim pieces sit on or just outside the boundary)."""
    best = None
    for c in list(spec.by_cell) + list(spec.massif_levels):
        x0, z0 = c[0] * 128, c[1] * 128
        d = math.hypot(max(x0 - x, 0, x - x0 - 128), max(z0 - z, 0, z - z0 - 128))
        if best is None or d < best[0] - 1e-6:
            best = (d, tuple(c))
    return best[1]


def _riser_lips(spec):
    """Island-local riser lips from the stage files on disk: [(yaw, perpendicular coordinate, lo, hi)] for straight
    lips and [(x, z)] for corner lips."""
    straight, corners = [], []
    for sid in spec.stage_ids:
        path = os.path.join(spec.dir, sid + ".json")
        if not os.path.exists(path):
            continue
        st = json.load(open(path))
        c = st["cell"]
        ox, oz = c[0] * 128 + HALF, c[1] * 128 + HALF
        for pc in st["pieces"]:
            if not pc.get("riser"):
                continue
            x, z = pc["p"][0] + ox, pc["p"][2] + oz
            if pc["kit"].startswith("T_Rock_LipOut"):
                corners.append((x, z))
            elif pc["kit"].startswith("T_Rock_Lip_"):
                w = foot(pc["kit"])[0]
                horiz = pc["yaw"] in (0, 180)   # an N or S edge: the lip runs along x
                straight.append((pc["yaw"], z if horiz else x, (x if horiz else z) - w / 2, (x if horiz else z) + w / 2))
    return straight, corners


def shell_post(sh):
    """cli.build_shell hook: per-piece palettes on the exterior (see ROCK_PAL), and no rim lip where a stage's rim
    riser stands on it (the riser carries its own lip at the raised floor; the buried one poked out between its
    buttresses)."""
    spec = sh.spec
    straight, corners = _riser_lips(spec)
    keep = []
    for pc in sh.pieces:
        k = pc["kit"]
        if pc.get("role") == "bluff" and k.startswith("T_Rock_LipOut"):
            if any(abs(pc["p"][0] - x) < 1.5 and abs(pc["p"][2] - z) < 1.5 for x, z in corners):
                continue
        elif pc.get("role") == "bluff" and k.startswith("T_Rock_Lip_"):
            w = foot(k)[0]
            horiz = pc["yaw"] in (0, 180)
            perp = pc["p"][2] if horiz else pc["p"][0]
            a0 = (pc["p"][0] if horiz else pc["p"][2]) - w / 2
            spans = sorted((lo, hi) for y, q, lo, hi in straight if y == pc["yaw"] and abs(q - perp) < 1.0)
            reach = a0
            for lo, hi in spans:
                if lo <= reach + 0.5:
                    reach = max(reach, hi)
            if reach >= a0 + w - 0.5:
                continue
        keep.append(pc)
    sh.pieces[:] = keep
    candy_extras(sh)


# floating candy islets (island-local x, z; prop on top): a rock fragment iced in the area's colours carrying one
# candy prop, round the rim where the glide from Puffmeadow, the hub and the gate views see them; clear of the
# glide keepouts
ISLETS = [(560, 704, "T_Rock_Fragment_M_A", "C_Lollipop_L_A"), (424, 698, "T_Rock_Fragment_M_B", "C_GumdropBush_M_B"),
          (-66, 296, "T_Rock_Fragment_M_B", "C_CandyCane_L_A"), (-64, 488, "T_Rock_Fragment_M_A", "C_Lollipop_M_B"),
          (702, 296, "T_Rock_Fragment_M_A", "C_Lollipop_L_B"), (296, -60, "T_Rock_Fragment_M_B", "C_GumdropBush_M_A")]
ISLET_DROP = (34, 26, 30, 22, 38, 28)      # below the nearest cell's floor
# (pass 3) three islets moved out (424, 692 -> 698; -46 -> -66, 296; 296, -52 -> -60): 40 clear of the rim art
# stalactite clusters and toffee drips on the core's shallow rim ring (64 to 110 studs in from the edge), whose
# flat underside showed between the lobes and the dome from below
RING_PICKS = ["T_Rock_Stalactites_S_A", "T_Rock_UnderHangDrips_A", "T_Rock_Stalactites_S_C", "T_Rock_UnderHangDrips_B",
              "T_Rock_Stalactites_S_B"]


def candy_extras(sh):
    from ..shell import piece
    spec = sh.spec
    surface = exterior.make_surface(sh.pieces)
    taken = [(p["p"][0], p["p"][2], foot(p["kit"])[0] / 2) for p in sh.pieces
             if p.get("role") == "underside" and ("Stalactites" in p["kit"] or "UnderHang" in p["kit"]
                                                  or "Pinnacle" in p["kit"])]
    spots = []
    for t in (192, 448):
        for side in range(4):
            d = 84 + 10 * ((t // 128 + side) % 3)
            spots.append([(t, d), (640 - d, t), (t, 640 - d), (d, t)][side])
    for c in ((92, 92), (548, 92), (92, 548), (548, 548)):
        spots.append(c)
    n = 0
    for x, z in spots:
        k = RING_PICKS[n % len(RING_PICKS)]
        r = foot(k)[0] / 2
        if any(math.hypot(x - a, z - b) < r + c + 6 for a, b, c in taken):
            continue
        y = surface(x, z)
        if y is None:
            continue
        sh.pieces.append(piece(k, x, y + 3.5 - exterior.grid_h(k), z, 90 * (n % 4), "underside",
                               own_palette=LOBE_PAL if "UnderHang" in k else CORE_PAL))
        taken.append((x, z, r))
        n += 1
    for (x, z, fk, prop), drop in zip(ISLETS, ISLET_DROP):
        c = _nearest_cell(spec, x, z)
        pal = cell_pal(spec, c)
        fy = spec.cell_floor(c) - drop - exterior.grid_h(fk)
        sh.pieces.append(piece(fk, x, fy, z, 90 * (len(sh.pieces) % 4), "underside", own_palette=rock_pal(pal)))
        top = fy + meta(fk)["meshSizeStuds"][1]
        sh.pieces.append(piece(prop, x, top - 1.0, z, 90 * ((x + z) // 64 % 4), "underside", own_palette=pal))
    for pc in sh.pieces:
        k = pc["kit"]
        if not k.startswith("T_Rock_") or pc.get("role") == "massif":
            continue
        rim = rock_pal(cell_pal(spec, _nearest_cell(spec, pc["p"][0], pc["p"][2])))
        if pc.get("role") == "bluff" or "Fragment" in k:
            pc["palette"] = rim
        elif "UnderRim" in k or "UnderHang" in k:
            pc["palette"] = LOBE_PAL
        else:   # core dome, pinnacles, stalactites
            pc["palette"] = CORE_PAL


def falls16(self, x, y_top, z, yaw, drop, cls="border", first_role=None, note=None):
    """A 16-wide fall (T_Waterfall_Wide H48/H32/H16 stacked, top flush with y_top) down `drop` studs; the face looks
    toward yaw's -Z. The last piece may sink into the pool below."""
    y, left, n = y_top, drop, 0
    while left > 0.1:
        h = 48 if left > 32 else 32 if left > 16 else 16
        self.add(f"T_Waterfall_Wide_H{h}_{'AB'[n % 2]}", x, y - h, z, yaw, cls=cls,
                 role=first_role if n == 0 else None, **({"note": note} if note and n == 0 else {}))
        y -= h
        left -= h
        n += 1


def fill_open(self, pool, target=0.12, max_add=90, budget=38500, low=("C_GumdropBush_S_A",), water=("C_LicoriceReeds_B", "C_LicoriceReeds_C")):
    """core.Stage.fill_open, but candidates are pulled inside the free-placement limit (52) so rim corners get covered
    too (the core version tries the 300 emptiest points, which are all in the rim strip on small-prop themes)."""
    added = 0
    used = [p["kit"] for p in self.pieces if p.get("class") in ("L", "M", "S") and 2 <= foot(p["kit"])[1] <= 12]
    pool = [k for k in pool if self.kit_ok(k) and foot(k)[1] >= 2] or sorted(set(used)) or list(pool)
    low = [k for k in low if self.kit_ok(k) and foot(k)[1] >= 2] or [k for k in sorted(set(used)) if foot(k)[1] <= 3] or list(low)
    while added < max_add:
        frac, pts, d = self.open_fraction()
        if frac <= target or self.stats()["tris"] > budget:
            break
        ok = False
        offs = [(0, 0), (7, 0), (-7, 0), (0, 7), (0, -7), (11, 11), (-11, 11), (11, -11), (-11, -11), (14, 0), (-14, 0), (0, 14), (0, -14)]
        for i in np.argsort(-d)[:2500]:
            if d[i] <= 12:
                break
            k = pool[int(self.rng.integers(len(pool)))]
            w, hh, dd = foot(k)
            r = max(w, dd) / 2
            for ox, oz in offs:
                x, z = float(round(pts[i][0])) + ox, float(round(pts[i][1])) + oz
                lim = 51 - r
                x, z = float(np.clip(x, -lim, lim)), float(np.clip(z, -lim, lim))
                kk = k
                if hh > 3 and self.in_vista(x, z, r):
                    kk = low[int(self.rng.integers(len(low)))]
                ij = self.tile_ij(x, z)
                if ij in self.tiles and self.tiles[ij][3] == "water":
                    if self.free(x, z, 2, pad=0) and self.prop(water[int(self.rng.integers(len(water)))], x, z, solid=False, y=self.h[ij] - 2.0, force=True):
                        ok = True
                        break
                    continue
                if not self.level_ok(x, z, min(r, 4)):
                    continue
                if self.prop(kk, x, z, solid=False):
                    if kk == k and foot(k)[1] >= 6 and getattr(self, "_clump", True):
                        self.satellites(x, z, r)
                    ok = True
                    break
            if ok:
                added += 1
                break
        if not ok:
            break
    return added


ACCENT = "C_GroundAccent_"
SAT = ("C_GumdropBush_S_A", "C_GumdropBush_S_B", "C_GumdropBush_S_C", "C_ChocolateRock_S_A")


class CandyStage(Stage):
    zones: list = None
    nodes: list = None

    def lay_path(self, nodes, variant="A", in_edge=None, out_edge=None):
        self.nodes = list(nodes)
        return Stage.lay_path(self, nodes, variant, in_edge, out_edge)

    lawns: list = None

    def ground(self, use_32=False):
        """16-stud tiles only (the 32-stud sprinkle block would hide the accents); accent zones first, then the second
        lawns, then dapple. A zone or lawn may name a palette (Config spelling, e.g. Candy_Bb): its tiles carry it as
        their own `palette`, so a pink stage can hold a mint lawn or a caramel floor without new pieces."""
        pal_of = {}

        def outer(i, j):   # rim tiles stay rims: a zone or lawn never replaces the island edge
            return ((i == 0 and "W" in self.outer) or (i == 7 and "E" in self.outer) or (j == 0 and "N" in self.outer)
                    or (j == 7 and "S" in self.outer))
        for zn in (self.zones or []):
            x, z, r, style = zn[:4]
            for i in range(8):
                for j in range(8):
                    cx, cz = self.tile_centre(i, j)
                    if (max(abs(cx - x), abs(cz - z)) <= r and (i, j) not in self.tiles and (i, j) not in self.no_ground
                            and not outer(i, j)):
                        kit = style if style.startswith("C_") else ACCENT + style
                        self.tiles[(i, j)] = (kit, 90 * int(self.rng.integers(4)), None, "ground")
                        if len(zn) > 4:
                            pal_of[(i, j)] = zn[4]
        for (cells, kits, pal) in (self.lawns or []):
            for n, (i, j) in enumerate(sorted(cells)):
                if (i, j) in self.tiles or (i, j) in self.no_ground or not (0 <= i < 8 and 0 <= j < 8) or outer(i, j):
                    continue
                self.tiles[(i, j)] = (kits[(3 * i + 5 * j + n) % len(kits)], 90 * int(self.rng.integers(4)), None, "ground")
                pal_of[(i, j)] = pal
        n0 = len(self.pieces)
        Stage.ground(self, use_32=False)
        for pc in self.pieces[n0:]:
            if pc.get("class") != "ground" or pc.get("rim"):
                continue
            ij = self.tile_ij(pc["p"][0], pc["p"][2])
            if ij in pal_of and self.tile_centre(*ij) == (pc["p"][0], pc["p"][2]):
                pc["palette"] = pal_of[ij]

    def satellites(self, x, z, r, pool=SAT, n=None):
        """A few low props round a placed centrepiece, so the fill reads as clumps rather than single props."""
        n = int(self.rng.integers(3, 5)) if n is None else n
        a0 = float(self.rng.uniform(0, 6.283))
        for q in range(n):
            ang = a0 + q * 6.283 / n
            rr = r + 4.5
            bx, bz = round(x + rr * math.cos(ang)), round(z + rr * math.sin(ang))
            if self.level_ok(bx, bz, 3) and not self.in_vista(bx, bz, 4):
                self.prop(pool[int(self.rng.integers(len(pool)))], bx, bz, solid=False)

    def prop(self, k, x, z, *a, **kw):
        # props under 2 studs do not count toward open-floor cover: do not let them crowd out the ones that do
        if foot(k)[1] < 2:
            kw["occupy"] = False
        return Stage.prop(self, k, x, z, *a, **kw)

    wall = wall_any
    rim_risers = rim_risers

    def borders(self, *a, **kw):
        Stage.borders(self, *a, **kw)
        rim_risers(self)
    falls16 = falls16
    fill_open = fill_open


# ---------------------------------------------------------------------------------------------------------------------
# helpers
ZONES = {
 1: [(-40, -40, 16, 'Icing_A'), (40, 32, 16, 'C_WaferTile_A'), (8, -28, 8, 'Cookie_A')],
  2: [(0, -32, 16, 'Icing_B'), (40, 32, 16, 'C_WaferTile_B'), (48, -40, 16, 'Drift_B')],
  3: [(-48, 48, 16, 'Picnic_B'), (40, -40, 16, 'Cookie_B')],
  4: [(-40, -40, 16, 'Picnic_A'), (24, 48, 16, 'C_WaferTile_A')],
  5: [(32, -24, 16, 'Cookie_B'), (48, 48, 16, 'Picnic_A'), (-40, -24, 16, 'Icing_A')],
  6: [(24, -40, 16, 'Humbug_A'), (48, 48, 16, 'Humbug_B')],
  7: [(-40, -40, 16, 'Drift_B'), (40, 40, 16, 'Icing_A'), (0, 32, 16, 'Picnic_A')],
  8: [(30, -40, 16, 'Humbug_A'), (-40, 40, 16, 'Drift_A')],
  9: [(16, -24, 16, 'C_WaferTile_A'), (-40, -40, 16, 'C_WaferTile_B', 'Candy_B'), (-40, 40, 8, 'Cookie_B')],
  10: [(16, 40, 16, 'Picnic_B'), (-40, -40, 16, 'Cookie_A'), (40, -24, 16, 'Drift_A')],
  11: [(40, -48, 16, 'Humbug_A'), (-40, 40, 16, 'Drift_B')],
  12: [(24, 10, 16, 'Cookie_A'), (40, -40, 16, 'Icing_B')],
  13: [(32, 8, 16, 'Cookie_B'), (-40, 40, 16, 'Drift_A')],
  14: [(24, 0, 16, 'Icing_A'), (-40, -40, 16, 'Picnic_B')],
  15: [(-40, -40, 16, 'Picnic_A'), (40, -40, 16, 'Drift_B')],
  16: [(-40, 40, 16, 'Cookie_B'), (28, 0, 16, 'Picnic_B')],
  17: [(-32, -16, 16, 'Cookie_B'), (40, 40, 16, 'Drift_A')],
  18: [(-40, -24, 16, 'Icing_B'), (40, -24, 16, 'Icing_A'), (0, 40, 16, 'Humbug_A')],
  19: [(48, -40, 16, 'Humbug_B'), (-40, 40, 16, 'Drift_A')]}


def T(spec, sid, ground="sprinkle", accents=(), frac=0.3, **over):
    th = dict(spec.params["theme"])
    th.update(GROUNDS[ground])
    if accents:
        th["ground_detail"] = [ACCENT + a for a in accents]
        th["ground_detail_frac"] = frac
    th.update(over)
    s = CandyStage(spec, sid, theme=th)
    # ZONES is keyed by stage number; v3 looked it up by StageId, so only patch() zones were ever laid
    s.zones = list(ZONES.get(int(sid.split("_")[1]), []))
    s.heroes = []
    return s


def blob(cx, cz, rx, rz, cut=(), wob=10.0):
    """Tiles whose centres fall inside a wobbled ellipse (stage-local studs): each row and column shifts the centre a
    little, so the lawn edge steps in and out on the 16-stud grid instead of making a rectangle."""
    out = []
    for i in range(8):
        for j in range(8):
            x, z = -56 + 16 * i, -56 + 16 * j
            ex, ez = cx + wob * math.sin(1.9 * j + cx), cz + 0.7 * wob * math.cos(1.7 * i + cz)
            if ((x - ex) / rx) ** 2 + ((z - ez) / rz) ** 2 <= 1.0 and (i, j) not in cut:
                out.append((i, j))
    return out


def lawn(s, cells, pal, kits=("C_Ground_Sprinkle_16_A", "C_Ground_Sprinkle_16_B", "C_GroundAccent_Drift_A")):
    """A second lawn tone: plain lawn tiles in another area palette over the given tiles (before s.ground())."""
    s.lawns = (s.lawns or []) + [(list(cells), list(kits), pal)]


def stones(s, pts, y=None):
    """A cookie stepping-stone walk along the given points (side paths to an outpost or a set-piece)."""
    for n, (x, z) in enumerate(pts):
        s.add("C_CookieStone_" + "ABC"[n % 3], x, s.h_at(x, z) if y is None else y, z, 90 * (n % 4), cls="S",
              note="stepping stones")
        s.rects.append((x - 4.5, z - 4.5, x + 4.5, z + 4.5))


def toward(x, z, tx, tz) -> int:
    """Yaw (90 steps) that turns a front-is-north piece at (x, z) to face (tx, tz)."""
    dx, dz = tx - x, tz - z
    d = (int(np.sign(dx)), 0) if abs(dx) > abs(dz) else (0, int(np.sign(dz)))
    return yaw_for((0, -1), d)


def patch(s, kit, bi, bj, yaw=None):
    """An accent plaza on a 2 x 2 block of tiles (bi, bj in 0..3); kept for the v2 call sites (cookie, icing, sprinkle styles)."""
    style = "Cookie_A" if "Cookie" in kit else "Icing_B" if "Icing" in kit else "Drift_A"
    s.zones.append((-48 + 32 * bi, -48 + 32 * bj, 16, style))


def tile16(s, kit, i, j, yaw=None):
    s.set_tile(i, j, kit, 90 * int(s.rng.integers(4)) if yaw is None else yaw, kind="ground")


def hero(s, kit, x, z, yaw=None, y=None, col=None):
    s.heroes.append((x, z, kit))
    return s.prop(kit, x, z, yaw, role="setPiece", force=True, y=y, col=col, cls="XL")


def dress(s, items, force=False, occupy=True, solid=False):
    for it in items:
        s.prop(it[0], it[1], it[2], it[3] if len(it) > 3 else None, solid=solid, force=force, occupy=occupy,
               **({"y": it[4]} if len(it) > 4 else {}))


def trees(s, kits, spots, col="trunk", force=True):
    for n, sp in enumerate(spots):
        if s.in_vista(sp[0], sp[1], 8):
            continue
        s.prop(kits[n % len(kits)], sp[0], sp[1], None, col=col, force=force, **({"y": sp[2]} if len(sp) > 2 else {}))


def avenue(s, pool, off=12, every=1, skip=()):
    """A row of matched props down both sides of the path (the stage's signature planting)."""
    nodes = s.nodes or []
    for n, c in enumerate(nodes):
        if n % every or n in skip:
            continue
        x, z = s.node_xz(c)
        a = nodes[max(n - 1, 0)]
        b = nodes[min(n + 1, len(nodes) - 1)]
        horiz = a[1] == b[1]
        for side in (-1, 1):
            px, pz = (x, z + side * off) if horiz else (x + side * off, z)
            k = pool[(n + (side > 0)) % len(pool)]
            if s.in_vista(px, pz, 6) and foot(k)[1] > 3:
                continue
            if s.level_ok(px, pz, 4):
                s.prop(k, px, pz, None, solid=False)


def ring_round(s, x, z, r, pool, n=6, y=None):
    """A bed of low props round a set-piece."""
    for q in range(n):
        ang = 6.283 * q / n + 0.4
        px, pz = round(x + r * math.cos(ang)), round(z + r * math.sin(ang))
        if s.level_ok(px, pz, 3):
            s.prop(pool[q % len(pool)], px, pz, None, solid=False, **({"y": y} if y is not None else {}))


def finish(s, groves=None, small=SPRINKLES, n_small=10, patches=None, n_patches=0, fill=("C_GumdropBush_M_A", "C_ChocolateRock_M_A"),
           spawn=None, budget=37500, target=0.10, tufts=None, lane=None, bed=BUSH_S, lane_off=12, lane_skip=(),
           low=("C_WaferCap_A", "C_WaferCap_B", "C_WaferCap_C")):
    if lane:
        avenue(s, lane, off=lane_off, skip=lane_skip)
    for (hx, hz, hk) in s.heroes[:1]:
        w, h_, d = foot(hk)
        ring_round(s, hx, hz, max(w, d) / 2 + 6, bed, n=6, y=s.h_at(hx, hz))
    if groves:
        s.groves(groves[0], groves[1], groves[2], budget=budget - 4000)
    if patches and n_patches:
        s.scatter(list(patches), n_patches, spacing=6, budget=budget, solid=False)
    if small:
        s.scatter(list(small), n_small, spacing=2, budget=budget, solid=False)
    s.fill_open(list(fill), target=target, budget=budget + 1000, max_add=90,
                low=low, water=("C_LicoriceReeds_B", "C_LicoriceReeds_C"))
    return s.finish(spawn)


def licorice_fence(s, x0, z0, x1, z1, gaps=()):
    """Licorice fence runs (16 long) along an axis-aligned line, one prop slab for the whole run."""
    k = "C_LicoriceFence_Run_" + "AB"[int(s.rng.integers(2))]
    horiz = abs(z1 - z0) < 1e-6
    L = abs((x1 - x0) if horiz else (z1 - z0))
    n = int(L // 16)
    sg = 1 if (x1 - x0 if horiz else z1 - z0) > 0 else -1
    for i in range(n):
        if i in gaps:
            continue
        c = (x0 + sg * (16 * i + 8), z0) if horiz else (x0, z0 + sg * (16 * i + 8))
        s.add("C_LicoriceFence_Run_" + "AB"[i % 2], c[0], s.h_at(*c), c[1], 0 if horiz else 90, cls="M")
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    s.slab([cx, s.h_at(cx, cz) + 3, cz], [L, 6, 1.5] if horiz else [1.5, 6, L], "prop", "licorice fence")
    s.rects.append((min(x0, x1) - 1.5, min(z0, z1) - 1.5, max(x0, x1) + 1.5, max(z0, z1) + 1.5))


# ---------------------------------------------------------------------------------------------------------------------
def candy_01(spec):
    s = T(spec, "Candy_01", "sprinkle", accents=('Drift_A', 'Icing_A'))
    s.notes = ["Sprinkle Landing: arrival by glider onto a sprinkle beach (south rim). A frosted dune (+8) in the entry cone carries",
               "the giant ice-cream cone; Sherbet Falls pour off the massif (40 studs) into a pool beside it. Outpost on the east beach."]
    s.raise_rect(0, 0, 2, 2, 8)
    s.pool(4, 0, 6, 1)
    s.steps(1, 3, (0, -1))
    patch(s, "C_Ground_Cookie_32_A", 3, 3)
    # second lawn tone (v4): mint meadows in the Candy_Bb colours break up the strawberry lawn
    lawn(s, blob(-30, 46, 36, 22), "Candy_Bb")
    lawn(s, blob(36, -10, 26, 12), "Candy_Bb", kits=("C_Ground_Sprinkle_16_B", "C_GroundAccent_Humbug_A"))
    s.ground()
    s.borders(waterfall=("N", 24))
    s.falls16(24, 40, -60, 180, 48, cls="XL", note="Sherbet Falls")
    s.keep.append((24, -50, 14))
    s.add(s.theme["welcome_arch"], 0, 0, 60, 0, solid=True, cls="gate", role="gateIn")
    s.keep.append((0, 58, 14))
    s.lay_path([(3, 6), (3, 5), (3, 4), (2, 4), (1, 4), (0, 4), (0, 3)], "A", "S", "W")
    hero(s, "C_IceCreamCone_A", -38, -38, toward(-38, -38, 0, 60), y=8)
    s.waypoint(-28, 44)
    s.vista("S", along=-36, width=36)
    s.chest(-54, -22, 90, y=8)
    s.outpost((46, 30), 90, [(24, 4), (24, 20), (24, 36), (24, 52)], altar_xz=(36, 20), altar_yaw=90, stand_yaw=90)
    s.func["gliderLanding"] = {"p": [0, 0, 44], "note": "arrival by glider from Puffmeadow summit; land on the beach south of the welcome arch"}
    dress(s, [("C_LicoriceReeds_A", 8, -34), ("C_ChocolateRock_M_A", 6, -46), ("C_GumdropBush_L_A", -10, -8),
              ("C_GumdropBush_M_B", 58, 8), ("C_GumdropBush_M_C", 52, 56)])
    trees(s, TREES, [(-52, 30, 0), (-52, 56, 0), (52, -22, 0), (-20, -50, 8), (-56, -50, 8)])
    # pass 11 island11: the way back to the Puffmeadow summit portal
    s.func["islandPortal"] = {"p": [-24, 0, 24], "yaw": 180, "to": "Meadow_20", "back": True}
    return finish(s, lane=POPS_M, groves=(3, POPS_L, BUSH_M), fill=("C_GumdropBush_M_A", "C_ChocolateRock_M_A"),
                  spawn=[{"p": [0, 0, 32], "size": [96, 12, 56]}, {"p": [-30, 0, -4], "size": [40, 12, 24]}])


def candy_02(spec):
    s = T(spec, "Candy_02", "sprinkle", accents=('Cookie_A', 'Drift_B'))
    s.notes = ["Gumdrop Garden: a three-tier gumdrop mound (+4, +8) in the entry cone with the Gumdrop Tower on top, ringed by",
               "gumdrop beds; the path loops round the south of the mound; mint lawns."]
    s.raise_rect(2, 0, 5, 3, 4)
    s.raise_rect(3, 1, 4, 2, 8)
    s.steps(3, 4, (0, -1))
    s.steps(3, 3, (0, -1))
    patch(s, "C_Ground_Icing_32_A", 0, 0)
    lawn(s, blob(-8, 44, 52, 14), "Candy_Bb", kits=("C_Ground_Sprinkle_16_A", "C_GroundAccent_Icing_A", "C_Ground_Sprinkle_16_B"))
    lawn(s, blob(-52, -24, 12, 20), "Candy_Bb")
    s.ground()
    s.borders()
    s.lay_path([(6, 3), (6, 4), (5, 4), (4, 4), (3, 4), (2, 4), (1, 4), (0, 4), (0, 3)], "B", "E", "W")
    stones(s, [(-8, 30), (-14, 40), (-22, 48)])
    hero(s, "C_GumdropTower_A", 0, -28, toward(0, -28, 60, 0), y=8)
    s.waypoint(44, 28)
    s.vista("S", along=-8, width=40)
    s.chest(48, -44, 180, y=4)
    for x, z in ((-40, -34), (-48, -10), (40, 24), (-42, 44), (30, 50)):
        s.prop(BUSH_L[(x + z) % 2], x, z, None, solid=False, force=True)
    dress(s, [("C_GumdropBush_M_A", -8, -50, None, 4), ("C_GumdropBush_M_B", 16, -52, None, 4), ("C_GumdropBush_M_C", -26, -42, None, 4),
              ("C_GumdropBush_M_B", 32, -40, None, 4), ("C_Lollipop_M_A", -44, 30), ("C_Lollipop_M_B", -48, 56),
              ("C_CandyCane_Post_A", 14, 28), ("C_CandyCane_Post_B", -14, 28)])
    trees(s, TREES, [(-52, -48), (52, -52), (54, 6), (-56, 24)])
    return finish(s, lane=("C_Lollipop_M_A", "C_CandyCane_Post_A"), groves=(4, POPS_L, BUSH_M), fill=("C_GumdropBush_M_B", "C_GumdropBush_S_A"))


def candy_03(spec):
    s = T(spec, "Candy_03", "wafer")
    s.notes = ["Wafer Walk: wafer-tile terraces. A wafer ziggurat (+4, +8, +12) fills the south-west corner and carries the Wafer",
               "Castle on its crown; wafer blocks pave a plaza beside the path."]
    s.raise_rect(0, 4, 4, 7, 4)
    s.raise_rect(0, 5, 3, 7, 8)
    s.raise_rect(0, 6, 1, 7, 12)
    s.steps(4, 4, (-1, 0))
    s.steps(3, 5, (0, -1))
    s.steps(2, 6, (0, -1))
    s.ground()
    s.borders()
    s.lay_path([(6, 3), (5, 3), (4, 3), (3, 3), (3, 2), (3, 1), (3, 0)], "A", "E", "N")
    hero(s, "C_WaferCastle_A", -48, 48, toward(-48, 48, 60, 0), y=12)
    s.waypoint(40, 28)
    s.vista("N", along=-40, width=36)
    s.chest(-52, 8, 90)
    dress(s, [("C_WaferBlock_A", -20, 40, 0, 8), ("C_WaferBlock_B", -20, 52, 0, 8), ("C_Lollipop_L_A", -20, 20, 0, 4),
              ("C_WaferBlock_B", 30, -30), ("C_WaferBlock_A", 38, -44), ("C_WaferBlock_C", 50, -20), ("C_Lollipop_M_B", 50, 44)])
    trees(s, TREES, [(-52, -48), (-20, -52), (24, -46), (54, -56)])
    return finish(s, lane=("C_WaferBlock_B", "C_CandyCane_Post_A"), groves=(3, POPS_M, BUSH_M), fill=("C_WaferBlock_A", "C_GumdropBush_M_A"))



def windmill(s, x, z, yaw=0, v="A", y=None, role=None):
    """C_CandyWindmill with its sails on the front hub (15 up, 8.5 forward; the sails mesh spins about its centre)."""
    pc = s.prop(f"C_CandyWindmill_{v}", x, z, yaw, role=role, force=True, y=y, cls="XL")
    fx, fz = {0: (0, -1), 90: (-1, 0), 180: (0, 1), 270: (1, 0)}[yaw]
    base = pc["p"][1]
    s.add(f"C_CandyWindmill_Sails_{v if v != 'A' else 'A'}", x + fx * 8.5, base + 3, z + fz * 8.5, yaw, cls="detail",
          note="spins about local Z; hub at local (0, 12, 0)")
    return pc


# ---------------------------------------------------------------------------------------------------------------------
def candy_04(spec):
    s = T(spec, "Candy_04", "sprinkle", accents=('Drift_B', 'Picnic_A'))
    s.notes = ["Lemonade Lagoon: a 20-tile fizzy lagoon fills the east of the cell; the Lemonade Fountain stands in it, reached by lemon-slice",
               "rafts (walkable) from the shore; the chest is on the last raft. The path walks the west shore."]
    s.pool(4, 1, 7, 5)
    patch(s, "C_Ground_Icing_32_A", 0, 3)
    lawn(s, blob(-12, 0, 18, 44), "Candy_Bb")
    lawn(s, blob(-44, -40, 12, 10), "Candy_Bb", kits=("C_GroundAccent_Humbug_B",))
    s.ground()
    s.borders()
    s.lay_path([(3, 6), (2, 6), (1, 6), (1, 5), (1, 4), (1, 3), (1, 2), (1, 1), (1, 0), (2, 0), (3, 0)], "A", "S", "N")
    hero(s, "C_LemonadeFountain_A", 26, -8, toward(26, -8, 0, 60), y=-2)
    s.slab([26, 6, -8], [18, 14, 18], "prop", "fountain")
    for n, (x, z) in enumerate(((-4, 22), (8, 14), (20, 14), (34, 8), (40, -10), (38, -26))):
        s.add("C_LemonSliceRaft_" + "AB"[n % 2], x, -1, z, 90 * (n % 4), cls="M", note="lemon-slice raft, walkable")
        # a raft whose slab reaches the shore (floor 0) tops out flush with it: a 0.25 lip there made the walk hitch
        # (validate_layout walk-steps)
        top = 0.0 if x - 5 < 0 else -0.25
        s.slab([x, (top - 1.75) / 2, z], [10, top + 1.75, 10], "ground", "raft")
        s.rects.append((x - 6, z - 6, x + 6, z + 6))
    s.chest(38, -26, 270, y=0.5)
    # (v4) two reed beds that stood 18 and 23 studs from the gate eye moved out into the lagoon
    for n, (x, z) in enumerate(((16, -34), (50, -8), (52, 6), (56, 24), (30, 26), (50, 40), (22, -22), (52, -44), (40, 14))):
        s.prop("C_LicoriceReeds_" + "ABC"[n % 3], x, z, 90 * (n % 4), solid=False, force=True, y=-2)
    s.waypoint(-14, 44)
    s.vista("W", along=-8, width=36)
    s.occ.append((26, -8, 12))
    dress(s, [("C_LicoriceReeds_B", 58, 36, None, -2), ("C_LicoriceReeds_A", 52, -40, None, -2), ("C_LicoriceReeds_C", 36, -40, None, -2),
              ("C_LemonSliceRaft_C", 50, 20, None, -1), ("C_LemonSliceRaft_B", 10, -30, None, -1),
              ("C_CandyCane_Post_A", -14, 14), ("C_CandyCane_Post_B", -14, -14), ("C_Lollipop_M_A", -22, 30),
              ("D_Bench_A", -22, -22, 90), ("D_BalloonCluster_A", -22, 8), ("C_GumdropBush_L_A", -44, 30)])
    trees(s, TREES, [(-52, -48), (-52, 54), (-16, -50), (-24, 52)])
    # the avenue's first pair would put a lollipop 18 studs in front of the gate eye
    return finish(s, lane=POPS_M, groves=(3, POPS_L, BUSH_M), fill=("C_GumdropBush_M_A", "C_ChocolateRock_M_A"), n_small=6,
                  lane_skip=(0,))


def candy_05(spec):
    s = T(spec, "Candy_05", "sprinkle", accents=('Cookie_B', 'Icing_A'))
    s.notes = ["Cupcake Hill: an iced hill (+8, +12 crown) in the east carries the Cupcake Tower; the outpost (cupcake house, stands, altar)",
               "sits on the south lawn; the path loops the west side of the hill."]
    s.raise_rect(4, 1, 7, 4, 8)
    s.raise_rect(5, 2, 6, 3, 12)
    s.steps(3, 3, (1, 0))
    s.steps(4, 2, (1, 0))
    s.steps(5, 5, (0, -1))
    patch(s, "C_Ground_Icing_32_A", 0, 0)
    s.ground()
    s.borders()
    s.lay_path([(3, 6), (2, 6), (1, 6), (1, 5), (1, 4), (1, 3), (1, 2), (1, 1), (1, 0), (2, 0), (3, 0)], "B", "S", "N")
    hero(s, "C_CupcakeTower_A", 32, -16, toward(32, -16, 0, 60), y=12)
    s.outpost((50, 44), 90, [(0, 22), (16, 22), (32, 22), (48, 22)], altar_xz=(28, 42), altar_yaw=270, stand_yaw=0)
    s.waypoint(-14, 44)
    s.vista("W", along=-8, width=36)
    s.chest(44, -26, 180, y=12)
    dress(s, [("C_Lollipop_L_B", 20, -50, None, 8), ("C_Lollipop_M_B", 52, -42, None, 8), ("C_CandyCane_L_A", 6, -8, None, 0),
              ("C_GumdropBush_L_A", 10, 10), ("C_GumdropBush_M_B", 58, 8), ("D_Bunting_A", -14, 52, 0),
              ("C_CandyCane_Post_A", -14, 34), ("C_CandyCane_Post_B", -14, 10)])
    trees(s, TREES, [(-52, -46), (-52, 22), (-52, 50), (-8, -52)])
    return finish(s, lane=("C_Lollipop_M_C", "C_CandyCane_Post_B"), groves=(2, ["C_Lollipop_L_B"], BUSH_M), fill=("C_Lollipop_M_A", "C_MarshmallowStack_A", "C_GumdropBush_S_A"), n_small=6,
                  spawn=[{"p": [-20, 0, 8], "size": [70, 12, 96]}, {"p": [30, 0, 40], "size": [60, 12, 40]}])


def candy_06(spec):
    s = T(spec, "Candy_06", "licorice")
    s.notes = ["Licorice Thicket: the dark stage. Licorice ground, reed thickets the path threads through, hummocks (+4) in the north-east",
               "with the Gingerbread House (the set-piece) on the biggest, licorice fences and pink sprinkle patches for contrast."]
    s.raise_rect(4, 0, 6, 2, 4)
    s.raise_rect(5, 5, 7, 6, 4)
    s.steps(5, 3, (0, -1))
    s.steps(6, 4, (0, 1))
    patch(s, "C_Ground_Sprinkle_32_A", 0, 0)
    patch(s, "C_Ground_Sprinkle_32_B", 1, 3)
    s.ground()
    s.borders()
    s.lay_path([(3, 6), (3, 5), (3, 4), (2, 4), (1, 4), (1, 3), (1, 2), (2, 2), (3, 2), (3, 1), (3, 0)], "B", "S", "N")
    hero(s, "C_GingerbreadHouse_A", 24, -40, 180, y=4)
    licorice_fence(s, 8, -14, 56, -14, gaps=(1,))
    s.waypoint(-24, 44)
    s.vista("W", along=-30, width=36)
    s.chest(50, 56, 0, y=4)
    rng = s.rng
    for _ in range(46):
        x, z = [round(float(v)) for v in rng.uniform(-54, 54, 2)]
        if s.free(x, z, 4, pad=1) and s.level_ok(x, z, 4) and not s.in_vista(x, z, 4) and not s.near_functional(x, z, 4):
            s.prop(REEDS[int(rng.integers(3))], x, z, None, solid=False)
    dress(s, [("C_Lollipop_L_A", -20, -8), ("C_Lollipop_M_C", 14, 30), ("C_ChocolateRock_L_A", -44, 6), ("C_ChocolateRock_M_A", 40, 26),
              ("C_CandyCane_M_A", -8, 24), ("C_GumdropBush_M_A", 52, 8)])
    trees(s, TREES[:2], [(-52, -50), (-8, -52), (46, 40)])
    return finish(s, lane=CANES_M, groves=(2, POPS_L, BUSH_M), small=SPRINKLES, n_small=6, fill=("C_LicoriceReeds_A", "C_ChocolateRock_M_A"),
                  spawn=[{"p": [-14, 0, 0], "size": [84, 12, 100]}])


def candy_07(spec):
    s = T(spec, "Candy_07", "sprinkle", accents=('Drift_A', 'Icing_B'))
    s.notes = ["Marshmallow Meadow: four soft pillow mounds (+4) at the corners, marshmallow stacks and the Marshmallow Gate across the path;",
               "FlockNest on the north-west pillow."]
    s.raise_rect(0, 1, 2, 2, 4)
    s.raise_rect(5, 0, 7, 1, 4)
    s.raise_rect(0, 5, 1, 6, 4)
    s.raise_rect(5, 5, 7, 6, 4)
    s.steps(1, 3, (0, -1))
    s.steps(6, 2, (0, -1))
    s.steps(2, 5, (-1, 0))
    s.steps(6, 4, (0, 1))
    s.ground()
    s.borders()
    s.lay_path([(3, 6), (3, 5), (3, 4), (3, 3), (4, 3), (5, 3), (6, 3)], "A", "S", "E")
    # (v4) the Marshmallow Gate stands free past the turn, facing the entry and framing the north vista, about 80 studs
    # from the gate eye: astride the path 38 studs in, its legs filled the first view
    hero(s, "C_MarshmallowGate_A", 0, -26, 0, col=[{"c": [-11, 17, 0], "s": [6, 34, 8]}, {"c": [11, 17, 0], "s": [6, 34, 8]}])
    s.func["flockNest"] = {"p": [-40, 4, -24]}
    s.waypoint(24, 40)
    s.vista("N", along=-4, width=40)
    s.chest(54, -40, 180, y=4)
    for k, x, z in (("C_MarshmallowStack_A", -40, -24), ("C_MarshmallowStack_B", -32, -32), ("C_MarshmallowStack_C", -48, -32),
                    ("C_MarshmallowStack_B", -26, -20)):
        s.prop(k, x, z, None, solid=False, force=True, y=4)
    s.scatter(MALLOW, 12, spacing=3, solid=False)
    dress(s, [("C_Lollipop_M_A", -16, 40), ("C_Lollipop_M_B", 14, 40), ("D_Bunting_A", 0, 30, 0), ("C_CandyCane_Post_A", 20, 8),
              ("C_GumdropBush_L_A", 34, 20), ("D_PicnicBlanket_A", -30, 14)])
    trees(s, TREES, [(-52, -52), (-20, -52), (30, -50), (52, 46)])
    return finish(s, lane=MALLOW, groves=(2, POPS_L, BUSH_M), fill=("C_MarshmallowStack_A", "C_GumdropBush_S_A"), n_small=6)


def candy_08(spec):
    s = T(spec, "Candy_08", "sprinkle", accents=('Humbug_B', 'Drift_B'))
    s.notes = ["Candy Cane Forest: a two-tier escarpment (+4, +8) of 20 to 33-stud candy canes along the north, the path in the valley;",
               "the tall cane (the set-piece) stands on the north bank by the exit."]
    s.raise_rect(0, 0, 7, 1, 8)
    s.raise_rect(0, 2, 7, 2, 4)
    s.steps(1, 3, (0, -1))
    s.steps(1, 2, (0, -1))
    s.steps(6, 3, (0, -1))
    s.ground()
    s.borders()
    s.lay_path([(0, 3), (1, 3), (2, 3), (2, 4), (3, 4), (4, 4), (4, 3), (5, 3), (6, 3)], "A", "W", "E")
    hero(s, "C_CandyCane_XL_A", 30, -44, 0, y=8, col="trunk")
    s.waypoint(-40, 24)
    s.vista("N", along=-18, width=36)
    s.chest(-50, -50, 90, y=8)
    n = 0
    for (x, z, y) in ((-50, -40, 8), (14, -50, 8), (50, -50, 8), (54, -36, 8), (-36, -22, 4), (-4, -24, 4),
                      (36, -24, 4), (-44, 40, 8), (-20, 52, 8), (6, 42, 8), (30, 52, 8), (52, 40, 8), (-52, 26, 4), (18, 26, 4)):
        k = (CANES_L if n % 2 == 0 else CANES_M)[(n // 2) % 2]
        s.prop(k, x, z, None, col="trunk", force=True, y=y)
        n += 1
    s.scatter(["C_CandyCane_Post_A", "C_CandyCane_Post_B"] + POPS_M, 10, spacing=3, solid=False)
    return finish(s, lane=CANES_M, groves=(4, CANES_L + POPS_L, BUSH_M), fill=("C_GumdropBush_M_B", "C_CandyCane_Post_A"), n_small=6)

def candy_09(spec):
    s = T(spec, "Candy_09", "licorice")
    s.notes = ["Taffy Works: a licorice factory floor with taffy machines on the north side; a +12 gantry platform in the south-east is",
               "reached by four bounce pads (the stage mechanic), with the chest on top."]
    s.raise_rect(4, 5, 7, 7, 12)
    # (v4) the gantry deck is wafer plate like the machine floor; a mint lawn by the bounce pads is the second tone
    lawn(s, [(i, j) for i in range(4, 8) for j in range(5, 8)], "Candy_C", kits=("C_WaferTile_A", "C_WaferTile_B"))
    lawn(s, blob(-34, 34, 22, 18), "Candy_Bb", kits=("C_Ground_Sprinkle_16_A", "C_Ground_Sprinkle_16_B", "C_GroundAccent_Drift_B"))
    s.ground()
    s.borders()
    s.lay_path([(0, 3), (1, 3), (2, 3), (3, 3), (4, 3), (5, 3), (6, 3)], "A", "W", "E")
    hero(s, "C_TaffyMachine_A", 16, -26, toward(16, -26, -60, 0))
    s.waypoint(-30, 30)
    s.vista("N", along=-34, width=40)
    for x, z in ((-10, 26), (-10, 40), (-10, 54)):
        s.bounce_pad(x, z, (30, 12, 40))
    # ballistic launch (gravity 196.2, a root 3 studs above its feet): land on the +12 platform at (28, z) after t seconds
    for bp in s.func["bouncePads"]:
        px, py, pz = bp["p"]
        t_air = (92 + math.sqrt(92 ** 2 - 2 * 196.2 * 12)) / 196.2
        bp["launch"] = [round((28 - px) / t_air, 1), 92, 0.0]
    s.chest(44, 44, 270, y=12)
    s.prop("C_TaffyMachine_B", 40, 30, 180, solid=True, force=True, y=12, cls="L")
    dress(s, [("C_CandyJar_A", -44, -30), ("C_CandyJar_B", -40, -20), ("C_CandyJar_C", 38, -40), ("D_Crates_A", -20, -40),
              ("D_Barrels_A", -30, -44), ("D_Barrels_B", 40, -20), ("D_Crates_B", 52, -10), ("C_LicoriceFence_Post_A", -50, 10),
              ("D_Pinwheel_A", 20, 50, 0, 12), ("D_LampString_A", 30, 22, 0, 12), ("C_JellyCube_L_A", 52, 20)])
    trees(s, TREES, [(-52, -52), (-52, 52), (-22, 52), (52, -52)])
    return finish(s, lane=("C_CandyJar_A", "C_LicoriceFence_Post_A"), groves=(3, POPS_L, BUSH_M), fill=("C_JellyCube_M_A", "C_ChocolateRock_M_A"), n_small=6)


def candy_10(spec):
    s = T(spec, "Candy_10", "sprinkle", accents=('Icing_A', 'Drift_B'))
    s.notes = ["Jelly Bay: a jelly-blue bay laps the south of the cell; a wafer peninsula carries the Candy Windmill out over the water.",
               "Outpost (Jelly Pod, Alpha Taffycat) in the north-west corner."]
    s.pool(1, 5, 3, 7)
    s.pool(5, 5, 7, 7)
    patch(s, "C_Ground_Icing_32_A", 3, 0)
    s.ground()
    s.borders()
    s.lay_path([(0, 3), (1, 3), (2, 3), (3, 3), (4, 3), (5, 3), (6, 3)], "B", "W", "E")
    windmill(s, 16, 32, toward(16, 32, -60, 0), role="setPiece")
    s.occ.append((16, 32, 12))
    s.outpost((-44, -38), 90, [(-24, -36), (-8, -36), (-24, -20), (-8, -20)], altar_xz=(-44, -18), altar_yaw=90, stand_yaw=90)
    s.func["alphaSpot"] = {"p": [44, 0, -28], "ring": 18}
    s.waypoint(-30, 26)
    s.vista("N", along=30, width=36)
    s.chest(16, 56, 0)
    for n, (x, z) in enumerate(((-40, 36), (-30, 52), (-48, 52), (40, 36), (52, 56), (30, 54), (-20, 56), (56, 44))):
        s.prop(["C_JellyCube_L_A", "C_LicoriceReeds_C", "C_JellyCube_L_B", "C_LicoriceReeds_B"][n % 4], x, z, None, solid=False, force=True, y=-2)
    dress(s, [("C_LicoriceReeds_A", -52, 24, None, -2), ("C_LicoriceReeds_B", 56, 24), ("C_LemonSliceRaft_A", -20, 40, None, -2),
              ("D_Bench_A", 34, -10, 270), ("D_BalloonCluster_A", 20, -40), ("C_CandyJar_A", 44, -44)])
    trees(s, TREES, [(52, -54), (-20, -54), (24, -52)])
    return finish(s, lane=POPS_M, groves=(3, POPS_L, BUSH_M), fill=("C_GumdropBush_M_A", "C_JellyCube_M_A"), n_small=6)


def candy_11(spec):
    s = T(spec, "Candy_11", "licorice", terraces={4: ("T_Terrace_Edge_Straight", "T_Terrace_CornerOut"),
                                                  8: ("T_Terrace8_Edge_Straight", "T_Terrace8_CornerOut")})
    s.notes = ["Cocoa Canyon: a +12 chocolate plateau runs the whole north; its south face is canyon wall. Chocolate Fountain on the",
               "plateau pours a fall into a canyon river that runs west into a plunge pool."]
    s.raise_rect(0, 0, 7, 1, 12)
    s.pool(1, 2, 2, 2)
    s.stream([(5, 2), (4, 2), (3, 2)])
    s.steps(7, 2, (0, -1))
    s.ground()
    s.borders()
    for x in range(-56, 57, 16):
        if x == 56:
            continue
        s.add("C_ChocCanyonWall_" + "ABC"[(x // 16) % 3], x, -8, -32, 180, cls="border", note="canyon wall")
    s.slab([-4, 6, -33], [112, 12, 3], "wall", "canyon wall")
    s.falls16(24, 12, -32, 180, 12, cls="border", note="canyon fall")
    s.lay_path([(0, 3), (1, 3), (2, 3), (3, 3), (3, 4), (3, 5), (3, 6)], "A", "W", "S")
    hero(s, "C_ChocFountain_A", 40, -46, toward(40, -46, -60, 0), y=12)
    s.slab([40, 18, -46], [14, 12, 14], "prop", "fountain")
    s.waypoint(-30, 28)
    s.vista("E", along=20, width=36)
    s.chest(-48, -50, 90, y=12)
    dress(s, [("C_ChocolateRock_L_A", -40, -44, None, 12), ("C_ChocolateRock_M_B", -20, -50, None, 12), ("C_CookieStone_A", 10, -46, None, 12),
              ("C_ChocolateRock_L_B", 56, 44), ("C_ChocolateRock_M_A", 40, 30), ("C_CookieStone_B", 30, 52), ("C_LicoriceReeds_A", -16, -20),
              ("C_ChocolateRock_M_C", -50, 40), ("D_Cairn_A", 52, 10)])
    trees(s, TREES, [(-54, 54), (-20, 54), (54, 54)])
    return finish(s, lane=("C_CandyCane_Post_A", "C_ChocolateRock_M_B"), groves=(2, POPS_L, BUSH_M), fill=("C_Lollipop_M_A", "C_MarshmallowStack_A", "C_LicoriceReeds_A"), n_small=6)


def candy_12(spec):
    s = T(spec, "Candy_12", "sprinkle", accents=('Cookie_A', 'Drift_A'))
    s.notes = ["Rock Candy Caves: a rock-candy terrace (+8) in the north-east with cave mouths in the west wall; the Sphinx guards",
               "the S-bend path. FlockNest on the terrace."]
    s.raise_rect(5, 0, 7, 2, 8)
    s.steps(5, 3, (0, -1))
    s.ground()
    s.borders()
    s.lay_path([(3, 0), (3, 1), (3, 2), (2, 2), (1, 2), (1, 3), (1, 4), (2, 4), (3, 4), (3, 5), (3, 6)], "B", "N", "S")
    hero(s, "C_SphinxStatue_B", 24, 10, toward(24, 10, 0, -60))
    s.func["flockNest"] = {"p": [44, 8, -40]}
    s.waypoint(-30, 44)
    s.vista("E", along=36, width=36)
    s.chest(-52, -40, 90)
    for z in (-34, 34):
        s.add("T_Cliff_CaveMouth_H16_" + "AB"[(z > 0) * 1], -50, 0, z, yaw_for((0, -1), (1, 0)), cls="detail", note="cave mouth in the west wall")
        s.occ.append((-48, z, 8))
    dress(s, [("C_RockCandy_Cluster_A", 36, -40, None, 8), ("C_RockCandy_Cluster_B", 52, -30, None, 8), ("C_RockCandy_Base_A", 50, -46, None, 8),
              ("C_RockCandyWall_A", 30, -20, 0, 8), ("C_RockCandy_Cluster_C", -24, 18), ("C_RockCandy_Cluster_A", -36, -10),
              ("C_RockCandyWall_B", 40, 40, 90), ("C_RockCandy_Cluster_B", 54, 52), ("D_CrystalShards_A", -16, 40)])
    trees(s, TREES, [(-54, 54), (-30, -54), (20, 54)])
    return finish(s, lane=("C_ChocolateRock_M_B", "C_Lollipop_M_A"), groves=(2, POPS_M, BUSH_M), fill=("C_RockCandy_Cluster_A", "C_GumdropBush_M_A"), n_small=6)


def candy_13(spec):
    s = T(spec, "Candy_13", "sprinkle", accents=('Cookie_B', 'Icing_B'))
    s.notes = ["Toffee Falls: a 40-stud fall pours off the west wall into a plunge pool; the Toffee Fall set-piece stands east of the",
               "path. Weather stage."]
    s.pool(0, 2, 1, 3)
    s.stream([(2, 2), (3, 2)])
    patch(s, "C_Ground_Cookie_32_A", 3, 3)
    s.ground()
    s.borders(waterfall=("W", -24))
    s.falls16(-60, 40, -24, yaw_for((0, -1), (1, 0)), 40, cls="XL", note="Toffee Falls")
    s.keep.append((-50, -24, 12))
    s.lay_path([(3, 0), (3, 1), (3, 2), (3, 3), (3, 4), (3, 5), (3, 6)], "A", "N", "S")
    hero(s, "C_ToffeeFall_A", 32, 8, toward(32, 8, 0, -60))
    s.waypoint(-30, 30)
    s.vista("E", along=-30, width=36)
    s.chest(-48, 44, 90)
    dress(s, [("C_ChocolateRock_M_A", -44, 8), ("C_LicoriceReeds_A", -20, -10, None, -2), ("C_LicoriceReeds_B", -40, -8, None, -2),
              ("C_CookieStone_A", 20, -40), ("C_CandyCane_Post_A", 14, -20), ("C_CandyCane_Post_B", -14, -20), ("C_Lollipop_L_A", 52, 30),
              ("D_Windchime_A", 50, -20), ("D_Signpost_A", -14, 52)])
    trees(s, TREES, [(-54, 54), (54, -54), (52, 54), (-20, -54)])
    return finish(s, lane=("C_CandyCane_Post_A", "C_Lollipop_M_B"), groves=(3, POPS_L, BUSH_M), fill=("C_ChocolateRock_M_A", "C_GumdropBush_M_A"), n_small=6)


def candy_14(spec):
    s = T(spec, "Candy_14", "sprinkle", accents=('Picnic_B', 'Icing_A'))
    s.notes = ["Sorbet Slopes: a stepped sorbet hill (+4, +8, +12) east of the path carries the Donut Stack on its crown; sorbet",
               "mounds roll across the lawn."]
    s.raise_rect(5, 1, 7, 6, 4)
    s.raise_rect(5, 2, 7, 5, 8)
    s.raise_rect(5, 3, 6, 4, 12)
    s.steps(5, 7, (0, -1))
    s.steps(5, 6, (0, -1))
    s.steps(5, 5, (0, -1))
    patch(s, "C_Ground_Icing_32_A", 0, 0)
    s.ground()
    s.borders()
    s.lay_path([(3, 0), (3, 1), (3, 2), (3, 3), (3, 4), (3, 5), (3, 6)], "B", "N", "S")
    hero(s, "C_DonutStack_A", 24, 0, toward(24, 0, 0, -60), y=12)
    s.waypoint(-30, 26)
    s.vista("W", along=-20, width=40)
    s.chest(-46, 46, 90)
    dress(s, [("C_SorbetMound_A", -30, -36), ("C_SorbetMound_B", -44, 10), ("C_SorbetMound_A", -26, 44), ("C_SorbetMound_B", 34, 26, None, 8),
              ("C_SorbetMound_A", 52, -30, None, 4), ("C_Lollipop_M_A", 44, 46, None, 4), ("C_Lollipop_M_B", 52, 14, None, 8),
              ("D_Flag_A", 40, 0, 0, 12)])
    trees(s, TREES, [(-54, -54), (-20, -50), (-54, 54)])
    return finish(s, lane=POPS_M, groves=(2, POPS_M, BUSH_M), fill=("C_SorbetMound_B", "C_GumdropBush_M_A"), n_small=6)


def candy_15(spec):
    s = T(spec, "Candy_15", "sprinkle", accents=('Drift_B', 'Picnic_A'))
    s.notes = ["Fizz Springs: three bubbling spring pools, each with a geyser; the big Soda Geyser stands in the east pool. Fizz Pod",
               "outpost in the north-west."]
    s.pool(5, 4, 6, 5)
    s.pool(5, 0, 6, 1)
    s.pool(1, 5, 2, 6)
    s.ground()
    s.borders()
    s.lay_path([(3, 0), (3, 1), (3, 2), (3, 3), (2, 3), (1, 3), (0, 3)], "A", "N", "W")
    hero(s, "C_SodaGeyser_A", 32, 16, toward(32, 16, 0, -60), y=-2)
    s.slab([32, 6, 16], [18, 12, 18], "prop", "geyser")
    s.prop("C_SodaGeyser_B", 32, -48, 0, solid=False, force=True, y=-2)
    s.outpost((-46, -40), 90, [(-30, -36), (-34, -52), (-18, -48), (-38, -22)], altar_xz=(-46, -20), altar_yaw=90, stand_yaw=90)
    s.waypoint(-30, 22)
    s.vista("S", along=34, width=34)
    s.chest(52, -20, 270)
    for n, (x, z) in enumerate(((-40, 44), (-24, 52), (-52, 40), (24, 28), (40, 28), (46, 10), (20, 8), (20, -44), (44, -44))):
        s.prop(REEDS[n % 3] if n < 5 else "C_JellyCube_M_C", x, z, None, solid=False, force=True, y=-2)
    dress(s, [("D_Bench_A", -12, 24, 90), ("C_Lollipop_M_C", -10, -30), ("C_CandyCane_Post_A", 12, 30), ("C_GumdropBush_L_B", -52, -4)])
    trees(s, TREES, [(52, 54), (-54, 20), (-54, 56)])
    # (12 Dec) pools held to pieces already uploaded in candy_d after the outpost moved
    return finish(s, lane=("C_CandyCane_Post_B", "C_Lollipop_M_C"), groves=(2, POPS_L, BUSH_M), fill=("C_Lollipop_M_B", "C_JellyCube_M_C", "C_GumdropBush_M_B"), n_small=6,
                  low=("C_WaferCap_A", "C_WaferCap_C"))


def candy_16(spec):
    s = T(spec, "Candy_16", "wafer")
    s.notes = ["Bonbon Bazaar: a wafer market. A raised dais (+4) in the south-west carries the stalls; the Marshmallow Gate arches the",
               "path from the east; bunting strings the way north."]
    s.raise_rect(0, 5, 3, 7, 4)
    s.steps(2, 4, (0, 1))
    s.ground()
    s.borders()
    s.lay_path([(6, 3), (5, 3), (4, 3), (3, 3), (3, 2), (3, 1), (3, 0)], "A", "E", "N")
    # (v4) the Marshmallow Gate stands free past the turn, facing the entry and framing the west of the market, about
    # 88 studs from the gate eye: astride the path 28 studs in, only its legs showed
    hero(s, "C_MarshmallowGate_B", -34, 0, 90, col=[{"c": [0, 17, -11], "s": [8, 34, 6]}, {"c": [0, 17, 11], "s": [8, 34, 6]}])
    s.waypoint(-30, -22)
    s.vista("S", along=34, width=36)
    s.chest(-52, 52, 90, y=4)
    for n, (x, z) in enumerate(((-40, 44), (-16, 44), (-44, 24), (-16, 56))):
        s.prop(["C_BonbonStall_A", "C_BonbonStall_B", "C_BonbonStall_C", "C_BonbonStall_A"][n], x, z, 180 if n < 2 else 90, force=True, y=4, cls="L")
    dress(s, [("D_MarketStall_A", 40, -34), ("D_MarketStall_B", 40, 30, 180),
              ("D_MarketCart_A", -30, -30), ("D_Barrels_A", -50, -20), ("D_Crates_A", 14, 40), ("C_MacaronStool_Table_A", 54, 12),
              ("C_MacaronStool_Stool_A", 50, 4), ("C_MacaronStool_Stool_B", 50, 22), ("C_CandyJar_B", -40, -44)])
    trees(s, TREES, [(52, -52), (-54, -54), (-20, -54)])
    return finish(s, lane=("C_CandyJar_B", "C_Lollipop_M_A"), groves=(2, POPS_M, BUSH_M), fill=("D_Crates_A", "C_GumdropBush_M_A"), n_small=4)


def candy_17(spec):
    s = T(spec, "Candy_17", "sprinkle", accents=('Cookie_A', 'Drift_B'))
    s.notes = ["Caramel Dunes: rolling caramel dunes on two +4 shelves; the Sphinx sits on a raised plinth at the west and looks down",
               "the path. Cookie patches show through like cracked crust."]
    s.raise_rect(1, 2, 2, 3, 4)
    s.raise_rect(5, 4, 7, 7, 4)
    s.steps(0, 2, (1, 0))
    s.steps(4, 5, (1, 0))
    patch(s, "C_Ground_Cookie_32_A", 0, 0)
    patch(s, "C_Ground_Cookie_32_B", 3, 0)
    s.ground()
    s.borders()
    s.lay_path([(3, 6), (3, 5), (3, 4), (3, 3), (3, 2), (3, 1), (3, 0)], "A", "S", "N")
    hero(s, "C_SphinxStatue_A", -32, -16, toward(-32, -16, 0, 60), y=4)
    s.waypoint(26, 40)
    s.vista("W", along=36, width=36)
    s.chest(54, -44, 180)
    dress(s, [("C_CaramelDune_A", 40, 40, 0, 4), ("C_CaramelDune_B", 54, 54, 90, 4), ("C_CaramelDune_C", 30, -30), ("C_CaramelDune_A", 50, -14, 90),
              ("C_CaramelDune_B", -30, 40), ("C_CaramelDune_C", -48, -44), ("C_CookieStone_A", 20, 18), ("C_CookieStone_C", -14, 20),
              ("C_Lollipop_M_A", 22, -20), ("D_Cairn_B", 34, 16)])
    trees(s, TREES, [(-54, 54), (-20, -54), (30, -54)])
    return finish(s, lane=("C_Lollipop_M_C", "C_CandyCane_Post_A"), groves=(2, POPS_M, BUSH_M), fill=("C_Lollipop_M_C", "C_MarshmallowStack_C", "C_WaferBlock_A"), n_small=6)


def stage_bridge(s, kit, x, z, deck, note, walk=12, length=32):
    """bridges4 (13 Dec 2026): a 32-stud stage bridge along X between two plateaus whose tops are at `deck`. The kit
    (C_WaferBridge_32, X_GlassBridge_32: deck top 5 studs above its anchor, 12 walkable) is art only; collision is one
    flat deck slab flush with both plateau tops and a rail box each side (validate_layout bridge-deck)."""
    s.add(kit, x, deck - 5, z, 0, solid=False, cls="XL", note=note)
    s.slab([x, deck - 1, z], [length, 2, walk], "ground", f"{note}: deck")
    for sz in (-1, 1):
        s.slab([x, deck + 2.5, z + sz * (walk / 2 + 0.75)], [length, 5, 1.5], "prop", f"{note}: rail")
    s.func.setdefault("bridges", []).append({"from": [x - length / 2, deck, z], "to": [x + length / 2, deck, z],
                                             "width": walk, "kit": kit})


def candy_18(spec):
    s = T(spec, "Candy_18", "sprinkle", accents=('Icing_B', 'Drift_A'))
    s.notes = ["Frosting Cliffs: two +12 frosted plateaus either side of a gully; a rope bridge crosses above the path and the",
               "Cupcake Tower crowns the west plateau. Frosting drips hang from the cliff faces."]
    s.raise_rect(0, 1, 2, 3, 12)
    s.raise_rect(5, 1, 7, 3, 12)
    s.steps(1, 4, (0, -1))
    s.steps(6, 4, (0, -1))
    s.ground()
    s.borders()
    s.lay_path([(3, 6), (3, 5), (3, 4), (3, 3), (3, 2), (3, 1), (3, 0)], "B", "S", "N")
    stage_bridge(s, "C_WaferBridge_32_A", 0, -24, 12, "wafer bridge over the path")
    hero(s, "C_CupcakeTower_B", -40, -24, toward(-40, -24, 0, 60), y=12)
    s.waypoint(-30, 40)
    s.vista("W", along=40, width=34)
    s.chest(48, -40, 270, y=12)
    for z in (-40, -24, -8):
        s.add("C_FrostingDrip_" + "ABC"[(z // 16) % 3], -18, 5, z, 90, cls="detail", note="frosting drip")
        s.add("C_FrostingDrip_" + "ABC"[(z // 16) % 3], 18, 5, z, 270, cls="detail", note="frosting drip")
    dress(s, [("C_Lollipop_L_B", -52, -44, None, 12), ("C_GumdropBush_M_A", 40, -20, None, 12), ("C_GumdropBush_L_A", 52, -4, None, 12),
              ("C_CandyCane_L_A", -50, -4, None, 12), ("C_Lollipop_M_A", 30, 40), ("C_GumdropBush_M_B", -44, 36), ("D_Bench_A", 20, 50, 0)])
    trees(s, TREES, [(-54, 54), (54, 54), (-30, 56)])
    return finish(s, lane=POPS_M, groves=(2, POPS_L, BUSH_M), fill=("C_GumdropBush_M_C", "C_Lollipop_M_A"), n_small=6)


def candy_19(spec):
    s = T(spec, "Candy_19", "sprinkle", accents=('Humbug_A', 'Drift_A'))
    s.notes = ["Lollipop Spires: terraces spiral up the north-east (+4, +8, +12) to the giant lollipop, with a lollipop forest on every",
               "level; the path runs west to the Crown."]
    s.raise_rect(4, 0, 7, 3, 4)
    s.raise_rect(5, 0, 7, 2, 8)
    s.raise_rect(6, 0, 7, 1, 12)
    s.steps(5, 4, (0, -1))
    s.steps(5, 3, (0, -1))
    s.steps(6, 2, (0, -1))
    s.ground()
    s.borders()
    s.lay_path([(3, 6), (3, 5), (3, 4), (3, 3), (2, 3), (1, 3), (0, 3)], "A", "S", "W")
    hero(s, "C_Lollipop_XL_A", 48, -40, toward(48, -40, 0, 60), y=12)
    s.waypoint(-30, 40)
    s.vista("S", along=-34, width=36)
    s.chest(36, -50, 180, y=8)
    dress(s, [("C_Lollipop_L_A", 20, -44, None, 4), ("C_Lollipop_L_B", 28, -10, None, 4), ("C_Lollipop_M_A", 40, -22, None, 8),
              ("C_Lollipop_L_C", 54, -8, None, 8), ("C_Lollipop_M_B", 56, -24, None, 12), ("C_Lollipop_M_C", 38, -52, None, 8),
              ("C_Lollipop_L_A", -30, 20), ("C_Lollipop_L_B", -40, -40), ("C_Lollipop_M_C", -20, -30), ("C_CandyCane_Post_A", 14, 28)])
    trees(s, TREES, [(-54, 54), (-54, -54), (54, 54)])
    return finish(s, lane=POPS_M, groves=(2, POPS_L, BUSH_M), fill=("C_Lollipop_M_A", "C_GumdropBush_M_A"), n_small=6)


def candy_20(spec):
    """Sugarloaf Crown over cells (2,1) and (2,2): origin is the centre of (2,1); (2,2) is z = +64..+192."""
    import json
    import os
    from ..core import yaw_two
    from ..spec import REPO
    s = Stage(spec, "Candy_20", theme=spec.params["theme"])
    s.notes = ["Sugarloaf Crown: summit plaza under the Sugarloaf Spire (its pieces here are landmarkAssembly references for previews",
               "and validation; Islands.Candy.Landmark is built from the assembly). Gate east, path east then south to the plaza in",
               "cell (2,2): outpost, Sugarloaf Pod altar, Alpha spot, FlockNest and the glider pad."]
    s.outer = set()
    plaza = {(i, j) for i in range(2, 6) for j in range(10, 14)}
    for i in range(0, 8, 2):
        for j in range(0, 16, 2):
            blk = {(i, j), (i + 1, j), (i, j + 1), (i + 1, j + 1)}
            for (a, b) in blk:
                xx, zz = -56 + 16 * a, -56 + 16 * b
                if blk & plaza:
                    s.add("C_WaferTile_" + "ABC"[(a + b) % 3], xx, -2, zz, 90 * ((a * b) % 4), cls="ground")
                    s.add("C_Ground_Sprinkle_16_A", xx, -6, zz, 0, cls="detail", note="under the plaza paving")
                else:
                    s.add(["C_Ground_Sprinkle_16_A", "C_GroundAccent_Drift_A", "C_Ground_Sprinkle_16_B", "C_GroundAccent_Icing_A", "C_GroundAccent_Picnic_A"][(3 * a + 5 * b + a * b) % 5], xx, -4, zz, 90 * ((a + 2 * b) % 4), cls="ground")
    s.slab([0, -2, 64], [128, 4, 256], "ground", "floor, both cells")
    a = json.load(open(os.path.join(REPO, "assets", "kit", "assemblies", "L_SugarloafSpire.json")))
    for p in a["pieces"]:
        s.add(p["kit"], 0, 0, 0, 0, cls="landmark", role="setPiece" if "Drum" in p["kit"] else None, landmarkAssembly=True)
    s.gate_arch("E")
    path = [(48, 0), (48, 16), (48, 32), (48, 48), (48, 64), (48, 80), (32, 80), (16, 80), (0, 80), (0, 96)]
    for n, (x, z) in enumerate(path):
        prev = path[n - 1] if n else (64, 0)
        nxt = path[n + 1] if n + 1 < len(path) else (0, 112)
        a1 = (max(-1, min(1, int((prev[0] - x) / 16))), max(-1, min(1, int((prev[1] - z) / 16))))
        a2 = (max(-1, min(1, int((nxt[0] - x) / 16))), max(-1, min(1, int((nxt[1] - z) / 16))))
        if a1[0] == -a2[0] and a1[1] == -a2[1]:
            s.add("T_Path_Straight_B", x, 0, z, 0 if a1[0] == 0 else 90, cls="path")
        else:
            s.add("T_Path_Corner_B", x, 0, z, yaw_two((0, -1), (1, 0), a1, a2), cls="path")
        s.rects.append((x - 8, z - 8, x + 8, z + 8))
    # QA4 (21 Dec): no O_GliderPad_A art under the island portal (the pad was a leftover prop there)
    s.func["gliderPad"] = {"p": [44, 0, 168], "yaw": 270, "to": "Crystal_01"}
    # pass 11 island11: the island portal (replaces the glider; BuildStages builds the arch, World/Portals buys and travels)
    s.func["islandPortal"] = {"p": [44, 0, 168], "yaw": 0, "to": "Crystal_01"}
    s.occ += [(44, 168, 9)]
    s.keep += [(0, 128, 16)]
    s.outpost((-40, 160), 90, [(-42, 98), (-42, 114), (-42, 130), (-42, 146)], altar_xz=(-24, 160), altar_yaw=90, stand_yaw=90)
    s.func["alphaSpot"] = {"p": [0, 0, 128], "ring": 18}
    s.func["flockNest"] = {"p": [40, 0, 90]}
    s.func["summit"] = {"badge": "SummitCandy", "p": [0, 0, 128]}
    s.chest(-22, 0, 270)
    s.waypoint(36, 14)
    s.func["vista"] = {"edge": "S", "c": [0, 0, 180], "size": [40, 3, 24], "maxHeight": 3}
    for k, x, z, yaw in (("D_Flag_A", -12, 112, 0), ("D_Flag_A", 12, 112, 0), ("D_Flag_A", -12, 144, 0), ("D_Flag_A", 12, 144, 0),
                         ("D_StatueCreature_B", -28, 100, 90), ("D_StatueCreature_B", 28, 100, 270), ("D_CosyBench_A", 52, 120, 270),
                         ("D_BirdhousePole_A", 40, 90, 0)):
        s.prop(k, x, z, yaw, solid=False, force=True)
    for x, z in ((-52, 80), (52, 92), (-52, 176), (30, 184), (54, 40), (-52, 30)):
        s.prop(TREES[(x + z) % 3], x, z, col="trunk", force=True)
    for k, x, z in (("C_GumdropBush_L_A", -24, 64), ("C_GumdropBush_M_A", 24, 56), ("C_GumdropBush_L_B", -56, 140), ("C_GumdropBush_M_B", 56, 140),
                    ("C_GumdropBush_M_C", -8, 64), ("C_ChocolateRock_L_B", 30, -52), ("C_Lollipop_L_A", -46, -40), ("C_Lollipop_L_B", -40, 46)):
        s.prop(k, x, z, solid=False, force=True)
    for along in range(-56, 57, 16):
        if abs(along) > 8:
            s.add("T_Rim_Parapet_16_A", along, 0, -63, 0, cls="border")
        if abs(along) > 24:
            s.add("T_Rim_Parapet_16_C", along, 0, 191, 180, cls="border")
    for z in range(-56, 185, 16):
        s.add("T_Rim_Parapet_16_A", -63, 0, z, 90, cls="border")
        if z > 64:
            s.add("T_Rim_Parapet_16_C", 63, 0, z, 270, cls="border")
    s.scatter(SPRINKLES, 24, region=(-60, 60, 60, 190), spacing=2)
    s.gate_funcs()
    s.func["spawnZones"] = [{"p": [0, 0, 124], "size": [104, 12, 100]}]
    s.func["stageZone"] = {"p": [0, -10, 64], "size": [112, 60, 240]}
    return s



# ---------------------------------------------------------------------------------------------------------------------
def massif(s: Stage):
    """Massif cell: 2 x 2 masses (64 studs) at the cell's level, walls up to higher neighbours, a sugar wood on top."""
    th = s.theme
    L = s.levels
    for qi in (0, 1):
        for qj in (0, 1):
            top = L[qi * 4][qj * 4]
            hb = th["massif_border"]["low"]
            k = th["massif_mass"]["low"][(qi + 2 * qj + s.cell[0]) % 2]
            s.add(k, -32 + 64 * qi, top - hb - s.floor, -32 + 64 * qj, 90 * ((qi * 3 + qj + s.cell[1]) % 4), solid=True,
                  cls="massif")
    for e in "NSWE":
        wall_any(s, e)
    woods = POPS_L + TREES + CANES_L + BUSH_L
    n = 0
    for _ in range(120):
        if n >= 10:
            break
        x, z = [round(float(v)) for v in s.rng.uniform(-50, 50, 2)]
        qi, qj = int(x > 0), int(z > 0)
        top = L[qi * 4][qj * 4]
        if abs(x) < 6 or abs(z) < 6 or abs(x) > 54 or abs(z) > 54:
            continue
        if any(abs(x - ox) < 10 and abs(z - oz) < 10 for ox, oz, _r in s.occ):
            continue
        mass = next(p for p in s.pieces if p.get("class") == "massif" and (p["p"][0] > 0) == (x > 0) and (p["p"][2] > 0) == (z > 0))
        y = surface_y(mass, x, z)
        if y is None:
            continue
        s.add(woods[n % len(woods)], x, y, z, 90 * (n % 4), cls="L")
        s.occ.append((x, z, 6))
        n += 1


SHEET_INFO = {}
