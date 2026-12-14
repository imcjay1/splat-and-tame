"""Floating-island exterior (kit rock1, tools/voxel/defs/terrain/exterior): rim cliffs with turf lips, hanging
undersides, hero pinnacles, stalactites, fragments and per-island dressing, laid out from an IslandSpec.

Islands opt in through their theme: theme["exterior"] = exterior.preset("meadow") (or a dict that overrides keys
of it). Then:
- Stage.ground() lays plain ground tiles to the cell edge on outer edges (no T_Ground_Edge rim tiles);
- Stage.wall() builds walls from the rock cliffs with lips (theme["exterior"]["walls"], default True);
- cli.build_shell() calls Shell.exterior() instead of bluffs() and underside().
Without theme["exterior"] nothing changes.

Geometry contract (see _exterior.py in the kit folder): the cliffs' face plane sits on the cell boundary, the top
0.5 below the floor; lips top out 1 above the floor and overhang the plane by 1.5 to 3 studs; lobes hang from
each rim cell's cliff bottom and reach the core's rim depth; core masses hang from PARAMS core_top.
"""
from __future__ import annotations

import math

import numpy as np

from .core import foot, meta, rot, yaw_for, yaw_two
from .spec import CELL, EDGES, HALF

JUT, BACK = 8, 12          # rock cliff: jut space in front of the face plane, rock behind it (studs)
LIP_DROP = 5.0             # lip pivot below the floor: its top 1 stud above it (see _exterior.py, lips)
CORE_EDGE_DEPTH = 40       # T_Rock_Core_* depth below the core top at the core rim (_exterior.CORE_DEPTH["edge"])
LOBE_SHALLOW = -4          # lobes end at least this much below the core rim, so the step between them faces inward
                           # (hidden from outside); the core rim itself has no relief

BASE = {
    "cliff": "T_Rock_Cliff_{w}_H{h}_{v}",
    "corner_out": "T_Rock_CornerOut_H{h}_{v}",
    "corner_in": "T_Rock_CornerIn_H{h}_{v}",
    "lip": "T_Rock_Lip_{w}_{v}",
    "lip_out": "T_Rock_LipOut_{v}",
    "lip_in": "T_Rock_LipIn_{v}",
    "variants": ["A", "B", "C"],
    # width weights for the no-repeat picker (silhouette3: mostly 64s, about 30% fewer triangles per stud than 32s and
    # 16s, which pays for the headlands, buttresses and corner bastions below)
    "widths": {64: 0.85, 32: 0.15},
    "heights": [48, 32, 24, 16, 8],                 # cliff course heights (walls stack them)
    "bluff_height": [(56, 48), (20, 32), (-1e9, 24)],  # (floor at least, cliff height) for the outer rim
    "under_rim": "T_Rock_UnderRim_64_H{h}_{v}",
    "under_rim_out": "T_Rock_UnderRimOut_H{h}_{v}",
    "under_heights": [48, 72, 96, 120],
    "core": "T_Rock_Core_{kind}_{v}",
    "pinnacles": ["T_Rock_Pinnacle_XL_A", "T_Rock_Pinnacle_L_B", "T_Rock_Pinnacle_L_C", "T_Rock_Pinnacle_XL_C"],
    "n_pinnacles": 2,
    # 3 to 5 major hanging masses of different sizes and depths under the core: the floating-mountain silhouette
    "masses": ["T_Rock_Mass_L_A", "T_Rock_Mass_M_B", "T_Rock_Mass_M_C", "T_Rock_Mass_L_C", "T_Rock_Mass_M_A"],
    "n_masses": 3,
    "step_min": 12,                 # a rim cell this much above its neighbour along the edge gets a step cap
    # massif quarters: rock-walled turf tops instead of T_Massif_Mass (no flat border walls); Shell.massif swaps them
    "massif_top": {"low": ["T_Rock_MassifTop_64_A", "T_Rock_MassifTop_64_B"],
                   "high": ["T_Rock_MassifTop_64_C", "T_Rock_MassifTop_64_D"]},
    "stalactites": ["T_Rock_Stalactites_M_A", "T_Rock_Stalactites_S_A", "T_Rock_Stalactites_S_B",
                    "T_Rock_Stalactites_S_C", "T_Rock_Stalactites_M_C", "T_Rock_Stalactites_S_A"],
    "n_stalactites": 3,
    # (kit/under3) four shapes (cone, twin point, broken slab, leaning shard) in three sizes
    # (kit/under5) no C (broken slab): thin and dark, it read as loose plates in Storm's sky
    # (pass 6) no D (leaning shard) either: from Meadow it read as a loose pillar under Storm
    "fragments": ["T_Rock_Fragment_S_A", "T_Rock_Fragment_M_B", "T_Rock_Fragment_M_A", "T_Rock_Fragment_S_B",
                  "T_Rock_Fragment_L_B", "T_Rock_Fragment_L_A", "T_Rock_Fragment_S_A", "T_Rock_Fragment_M_B"],
    "n_fragments": 8,
    # (kit/under3) the island's own belly (T_Rock_Belly_<Island>_*: family shape, its own seed) replaces the core dome,
    # the hanging masses, the pinnacles and the inner stalactites, when it is built; False keeps the old recipe
    "belly": True,
    # (kit/under5) one deep body per island (T_Rock_Body_<Island>_*, _underside_body.py) from the cliff foot to 2 or 3
    # points about the island's width down; replaces the lobes, belly, stalactites and under-hangs when built
    "body": True,
    "rim_hang": [],                 # family dressing under the lips (preset fills it)
    "rim_hang_every": 6,            # about one hang per this many rim pieces
    "under_hang": [],
    "n_under_hang": 4,
    "walls": True,                  # Stage.wall() uses the rock cliffs
    "wall_variants": 1,             # variants one stage's walls draw from (unique-mesh budget; widths still alternate)
    "wall_widths": {64: 0.6, 32: 0.4},  # widths stage walls draw from (fillers of 16 and 8 close the runs)
    "wall_caps": False,             # CornerOut caps where a tall stage wall meets the outer rim (new meshes in the
                                    # stage: off by default, the shell's step cap and step lobe cover the drop)
    "keepout": [],                  # [(x, z, r)] island-local columns kept clear of fragments (bridges, glide lanes)
    "floor": -255,                  # nothing hangs below this (Config.Islands bounds: 260 below the origin)
    # silhouette3 (13 Dec 2026, art review pass 3 item 5): the rim outline breaks every 64 to 128 studs. A 64-wide rim
    # cliff becomes a headland (T_Rock_Headland_64: a rounded nose 20 to 26 out of the face plane, turf shelf under the
    # rim, sweeping back in below the cliff foot), a 32-wide one a buttress (T_Rock_Buttress_32: a rib about 20 out);
    # the plain runs between read as coves. Convex island corners get a bastion (T_Rock_Bastion: radius 40, 20 past the
    # square corner). Seeded per island (Shell.exterior's seed), so no two islands share an outline.
    "headland": "T_Rock_Headland_64_H{h}_{v}",
    "buttress": "T_Rock_Buttress_32_H{h}_{v}",
    "bastion": "T_Rock_Bastion_H{h}_{v}",
    "feature_heights": {48: 48, 32: 32, 24: 32},   # rim cliff height -> feature piece height (H24 rims take H32)
    "p_headland": 0.8,              # chance a 64-wide rim piece after a plain stretch is a headland
    "p_buttress": 0.85,            # chance a 32-wide one is a buttress
    "bastions": True,
    "feature_clear": 40,            # features keep this far (studs, from the jut zone) from keepouts and outside props
    "lobe_in": 6,                   # lobes sit this much further in: their top bulge (up to +7) ends on the face plane,
                                    # so the face runs straight into the sweep with no ledge at the cliff foot
    "fragment_clear": 40,           # fragments keep at least this far outside the rim outline (features included)
}

FAMILY = {
    "meadow": {"rim_hang": ["T_Rock_HangRoots_A", "T_Rock_HangRoots_B"],
               "under_hang": ["T_Rock_UnderHangRoots_A", "T_Rock_UnderHangRoots_B"]},
    "candy": {"rim_hang": ["T_Rock_HangDrips_A", "T_Rock_HangDrips_B"],
              "under_hang": ["T_Rock_UnderHangDrips_A", "T_Rock_UnderHangDrips_B"]},
    "crystal": {"rim_hang": ["T_Rock_HangIcicles_A", "T_Rock_HangIcicles_B"],
                "under_hang": ["T_Rock_UnderHangCrystals_A", "T_Rock_UnderHangCrystals_B"]},
    "storm": {"rim_hang": ["T_Rock_HangStorm_A", "T_Rock_HangStorm_B"],
              "under_hang": ["T_Rock_UnderHangStorm_A", "T_Rock_UnderHangStorm_B"]},
}


# a cheaper rim and fewer extras, for an island whose shell budget is tight (Storm: README "Exterior kit")
LITE = {"bluff_height": [(16, 32), (-1e9, 24)], "n_pinnacles": 1, "n_masses": 2, "n_stalactites": 3,
        "n_fragments": 6, "rim_hang_every": 8, "n_under_hang": 3}


def preset(family: str, lite: bool = False, **over) -> dict:
    """The exterior theme for an island family ("meadow", "candy", "crystal", "storm"), with overrides; lite=True
    takes LITE first (about 15k triangles fewer)."""
    d = dict(BASE)
    d.update(FAMILY[family])
    if lite:
        d.update(LITE)
    d.update(over)
    return d


def grid_h(k: str) -> float:
    """Grid height of a kit piece: its pivot is the bottom of the grid, wherever the art ends (hanging pieces' art
    rarely reaches the bottom row, so the mesh height is not the place to measure from)."""
    return float(meta(k)["footprintStuds"][1])


def ext_of(theme: dict) -> dict | None:
    e = theme.get("exterior")
    if not e:
        return None
    if isinstance(e, str):
        return preset(e)
    out = dict(BASE)
    out.update(e)
    return out


class NoRepeat:
    """Seeded picker that never repeats either of the last two picks (so no two neighbours, and no A-B-A rhythm of
    the same piece), weighted by option."""

    def __init__(self, rng, memory: int = 2):
        self.rng = rng
        self.hist: list = []
        self.memory = memory

    def pick(self, options, weights=None):
        opts = list(options)
        w = np.array(weights if weights is not None else [1.0] * len(opts), float)
        ok = np.array([o not in self.hist[-self.memory:] for o in opts])
        if ok.any():
            w = np.where(ok, w, 0.0)
        o = opts[int(self.rng.choice(len(opts), p=w / w.sum()))]
        self.hist.append(o)
        return o

    def reset(self):
        self.hist = []


def partition(length: int, ext: dict, picker: NoRepeat, widths: dict | None = None) -> list[tuple[int, str]]:
    """Split a run of `length` studs (a multiple of 8) into (width, variant) pieces with no neighbour repeats, drawing
    widths from `widths` (default ext["widths"]); what those cannot cover becomes fillers of 32, 16 or 8 at the end of
    the run (a wall beside a 16-stud gate passage is 56 long), so pieces never overlap (overlapping copies of a piece
    are coplanar everywhere: z-fighting)."""
    ws = widths or ext["widths"]
    out = []
    left = int(length)
    small = min(ws)
    while left >= small:
        cands = [(w, v) for w in ws for v in ext["variants"] if w <= left and (left - w) % 8 == 0]
        if not cands:
            break
        wts = [ws[w] for w, v in cands]
        out.append(picker.pick(cands, wts))
        left -= out[-1][0]
    for f in (32, 16, 8):
        while left >= f:
            out.append((f, ext["variants"][int(picker.rng.integers(len(ext["variants"])))]))
            left -= f
    return out


def bluff_height(ext: dict, floor: float) -> int:
    for lo, h in ext["bluff_height"]:
        if floor >= lo:
            return int(h)
    return int(ext["bluff_height"][-1][1])


WALL_TOP_DROP = 1.0  # wall tops sit 1 below the upper floor: never coplanar with a rim cliff top (0.5 below)


def wall_courses(rise: float, heights, max_sink: float) -> list[tuple[int, float]]:
    """Fewest rock-cliff courses that cover `rise` with the top WALL_TOP_DROP below the upper floor (the lip's roll
    covers the joint), sinking at most max_sink into the lower ground. [(height, base y relative to the wall foot)],
    bottom first."""
    target = rise - WALL_TOP_DROP
    best = None
    hs = sorted(set(heights), reverse=True)
    for a in [0] + hs:
        for b in [0] + hs:
            for c in [0] + hs:
                seq = sorted([v for v in (a, b, c) if v], reverse=True)
                tot = sum(seq)
                if not seq or tot < target - 0.01 or tot - target > max_sink:
                    continue
                key = (len(seq), tot)
                if best is None or key < best[0]:
                    best = (key, seq)
    if best is None:
        seq = [hs[-1]]
        while sum(seq) < target:
            seq.append(hs[-1])
        best = ((0, 0), seq)
    out, y = [], target - sum(best[1])
    for v in best[1]:
        out.append((v, y))
        y += v
    return out


# ---- the island-level layout ------------------------------------------------------------------------------------------
def perimeter(spec):
    """Outer edges of every stage or massif cell: [(cell, edge, floor)]; floor is the walk level on that edge."""
    out = []
    for c in sorted(set(spec.by_cell) | set(spec.massif_levels)):
        f = spec.cell_floor(c)
        for e in "NESW":
            if spec.is_outer_edge(c, e):
                out.append((c, e, f))
    return out


def end_kind(spec, cell, e, side, step_min: float | None = None) -> str:
    """At the end of cell's outer edge e on `side` (-1 or +1 along the edge): convex, concave, step (the rim carries
    on into a neighbour at least step_min lower: this end gets a rounded cap like a convex corner, so no flat end
    face shows across the drop) or continue."""
    dx, dz = EDGES[e]
    perp = (0, side) if dx else (side, 0)
    nb = (cell[0] + perp[0], cell[1] + perp[1])
    if spec.cell_kind(nb) == "outer":
        return "convex"
    diag = (nb[0] + dx, nb[1] + dz)
    if spec.cell_kind(diag) != "outer":
        return "concave"
    if step_min is not None:
        f, fn = spec.cell_floor(cell), spec.cell_floor(nb)
        if f is not None and fn is not None and f - fn >= step_min:
            return "step"
    return "continue"


def outside_points(spec) -> list[tuple[float, float]]:
    """Island-local (x, z) of stage pieces that stand on or outside the island's outer boundary (rim waterfalls, sky
    jetties, view platforms, glider pads by the rim): rim features keep clear of them."""
    import json
    import os
    n = int(round(spec.params.get("grid", 5)))
    size = n * CELL
    out = []
    for sid in spec.stage_ids:
        path = spec.layout_path(sid)
        if not os.path.exists(path):
            continue
        st = json.load(open(path))
        o = spec.stage_origin(sid)
        for pc in st["pieces"]:
            if pc.get("riser") or pc["kit"].startswith("T_Rock_"):
                continue
            x, z = o[0] + pc["p"][0], o[2] + pc["p"][2]
            if min(x, z, size - x, size - z) < 2:
                out.append((x, z))
        for key in ("gliderPad", "gliderLanding"):
            g = (st.get("functional") or {}).get(key)
            if g and g.get("p"):
                out.append((o[0] + g["p"][0], o[2] + g["p"][2]))
    return out


# Shell.Rim triangle ceilings (always loaded): the rims on main 4fa96fbc before the silhouette pass. Shell.exterior()
# drops rim hangs, last first, until the rim fits (phones: the rim must never cost more than it did).
RIM_BUDGET = {"Meadow": 89502, "Candy": 80846, "Crystal": 73300, "Storm": 82670}


def trim_rim(pieces: list, budget: int | None) -> int:
    """Drop rim hangs (last first) from a rim piece list until its triangles fit `budget`; returns how many went."""
    from .core import piece_stats
    if not budget:
        return 0
    n = 0
    while piece_stats(pieces)["tris"] > budget:
        idx = [i for i, p in enumerate(pieces) if "_Hang" in p["kit"]]
        if not idx:
            print(f"rim over budget: {piece_stats(pieces)['tris']} > {budget} with no hangs left")
            break
        pieces.pop(idx[len(idx) // 2] if len(idx) > 2 else idx[-1])
        n += 1
    return n


def hand_fragments(spec) -> list[tuple[float, float]]:
    """Island-local (x, z) of the fragments an island module places by hand round its rim (Candy ISLETS, Storm
    HERO_FRAGMENTS, Meadow meadow_ext.HERO): rim features keep 40 clear of them, as the kit's fragments keep clear of
    the features."""
    import importlib
    out = []
    for mod in (f"compose.islands.{spec.island.lower()}", f"compose.islands.{spec.island.lower()}_ext"):
        try:
            m = importlib.import_module(mod)
        except ImportError:
            continue
        for name in ("ISLETS", "HERO_FRAGMENTS", "HERO"):
            for row in m.__dict__.get(name) or []:
                nums = [v for v in row if isinstance(v, (int, float))]
                if len(nums) >= 3 and name != "ISLETS":
                    out.append((float(nums[0]), float(nums[2])))
                elif len(nums) >= 2:
                    out.append((float(nums[0]), float(nums[1])))
    return out


def feature_ok(x, z, ext: dict, blockers) -> bool:
    """A rim feature whose jut zone is centred at island-local (x, z) is clear of keepouts and outside props."""
    clear = ext.get("feature_clear", 40)
    for k in ext.get("keepout") or []:
        if math.hypot(x - k[0], z - k[1]) < k[2] + 16:
            return False
    # the nose reaches about 12 past the jut-zone centre, a fragment about 8 round its own: 20 on top of the clearance
    return all(math.hypot(x - a, z - b) >= clear + 20 for a, b in blockers)


# ---- strata dip and warp (pass 5) ---------------------------------------------------------------------------------------
# The rim pieces are instanced, so their strata cannot follow world XZ inside a mesh. Instead the rim cliffs, corners and
# lobes come in level variants (_exterior.band_levels: A/B/C at 0, F6 and F12 flat, U0/U6/D6/D12 ramps of 6 studs over 64,
# about 5 degrees) and strata_variants() picks them from one island-wide field: a dipping plane plus a slow warp,
# quantised to 0/6/12 at each piece's ends. Neighbours share their joint point, so they share its level, and the bands
# step and tilt across the island instead of lining up. Per island: dip direction (degrees), rise across the island
# (studs), warp amplitude (studs) and wavelength.
STRATA = {"meadow": dict(dir=25.0, rise=13.0, warp=5.0, wave=300.0, ph=0.3),
          "candy": dict(dir=140.0, rise=11.0, warp=6.0, wave=220.0, ph=1.1),
          "crystal": dict(dir=70.0, rise=14.0, warp=4.0, wave=340.0, ph=2.0),
          "storm": dict(dir=205.0, rise=12.0, warp=7.0, wave=200.0, ph=2.7)}
LEVEL_STEP = 6
LEVEL_NAMES = {(6, 6): "F6", (12, 12): "F12", (0, 6): "U0", (6, 12): "U6", (6, 0): "D6", (12, 6): "D12"}
STRATA_KITS = ("T_Rock_Cliff_", "T_Rock_CornerOut_", "T_Rock_CornerIn_", "T_Rock_UnderRim_", "T_Rock_UnderRimOut_")


def strata_level(island: str, n: float, x: float, z: float) -> int:
    """Strata level (0, 6 or 12 studs) of the island's field at island-local (x, z); n = island size in studs."""
    st = STRATA.get(island.lower())
    if not st:
        return 0
    th = math.radians(st["dir"])
    u = ((x - n / 2) * math.cos(th) + (z - n / 2) * math.sin(th)) / n + 0.5          # 0..1 across the island
    w = math.sin(2 * math.pi * x / st["wave"] + st["ph"]) * math.cos(2 * math.pi * z / (st["wave"] * 1.3) - st["ph"])
    return int(min(12, max(0, round((st["rise"] * u + st["warp"] * w) / LEVEL_STEP) * LEVEL_STEP)))


def strata_variants(pieces: list, island: str, n: float) -> int:
    """Rename the level-0 A/B/C rim cliffs, corners and lobes in `pieces` (island-local, role bluff or underside) to the
    variant of their strata levels: a straight's start and end come from the field at its two joint points (64-wide
    pieces ramp by 6; narrower ones stay flat at their start level), corners and corner lobes take the level at their
    pivot. Returns how many changed. Placement is untouched."""
    changed = 0
    for p in pieces:
        k = p["kit"]
        if p.get("role") not in ("bluff", "underside") or not k.startswith(STRATA_KITS) or k[-2:] not in ("_A", "_B", "_C"):
            continue
        stem, v = k[:-2], k[-1]
        x, _, z = p["p"]
        if k.startswith(("T_Rock_Cliff_", "T_Rock_UnderRim_")):
            w = foot(k)[0]
            lx = rot(p["yaw"]) @ np.array([1.0, 0.0, 0.0])
            a = strata_level(island, n, x - lx[0] * w / 2, z - lx[2] * w / 2)
            b = strata_level(island, n, x + lx[0] * w / 2, z + lx[2] * w / 2)
            if w != 64 or abs(b - a) != LEVEL_STEP:
                b = a
        else:
            a = b = strata_level(island, n, x, z)
        nv = LEVEL_NAMES.get((a, b))
        if nv:
            p["kit"] = f"{stem}_{nv}"
            changed += 1
    return changed


def rim_layout(spec, ext: dict, rng, place, features: list | None = None):
    """Rim cliffs, lips, corners and hangs around the island perimeter, with the silhouette features (headlands,
    buttresses, corner bastions; BASE "headland" and on). place(kit, x, y, z, yaw, role) adds a piece
    (island-local). Returns {cell: cliff bottom y} for the lobes; `features` (if given) gets (x, z, r) of every
    feature's jut zone (fragments keep clear of them)."""
    pick = NoRepeat(rng)
    lip_pick = NoRepeat(rng)
    corner_pick = NoRepeat(rng)
    feat_pick = NoRepeat(rng)
    bottoms = {}
    hang_n = 0
    done_corners = set()
    feats = features if features is not None else []
    blockers = (outside_points(spec) + [(x, z) for x, z in hand_fragments(spec)]) if ext.get("headland") else []
    plain = 64                      # studs of plain rim since the last feature (start ready for one)
    for cell, e, f in perimeter(spec):
        H = bluff_height(ext, f)
        top = f - 0.5
        bottoms[cell] = min(bottoms.get(cell, 1e9), top - H)
        dx, dz = EDGES[e]
        out = np.array([dx, dz], float)
        along = np.array([0.0, 1.0]) if dx else np.array([1.0, 0.0])
        ctr = np.array([cell[0] * CELL + HALF, cell[1] * CELL + HALF], float)
        yaw = yaw_for((0, -1), (dx, dz))
        a0, a1 = -HALF, HALF
        kinds = {s: end_kind(spec, cell, e, s, ext.get("step_min")) for s in (-1, 1)}
        if kinds[-1] in ("convex", "concave", "step"):
            a0 += 16
        if kinds[1] in ("convex", "concave", "step"):
            a1 -= 16
        pieces = partition(int(a1 - a0), ext, pick)
        FH = (ext.get("feature_heights") or {}).get(H)
        a = a0
        for w, v in pieces:
            mid = a + w / 2
            bp = ctr + out * HALF + along * mid           # boundary point at the piece centre
            k = ext["cliff"].format(w=w, h=H, v=v)
            p = bp - out * (BACK - (BACK + JUT) / 2)      # pivot: the plane is 2 studs outward of the grid centre
            feat = None
            # no features within 40 of a convex corner (the bastion's) or a step cap
            near_end = (mid - a0 < 40 and kinds[-1] in ("convex", "step")) or \
                       (a1 - mid < 40 and kinds[1] in ("convex", "step"))
            if ext.get("headland") and FH and not near_end:
                jz = bp + out * 14
                want = plain >= 128 or rng.random() < (ext["p_headland"] if w == 64 else ext["p_buttress"])
                if want and plain >= 32 and w in (64, 32) and feature_ok(jz[0], jz[1], ext, blockers):
                    feat = "headland" if w == 64 else "buttress"
            if feat:
                fv = feat_pick.pick(["A", "B", "C"] if feat == "headland" else ["A", "B"])
                fk = ext[feat].format(h=FH, v=fv)
                fw, _, fd = foot(fk)
                fhgt = grid_h(fk)                          # the grid, not the mesh: the pivot is the grid bottom
                pp = bp + out * (fd / 2 - BACK)           # the plane is BACK in front of the grid's back
                place(fk, pp[0], top - fhgt, pp[1], yaw, "bluff")
                feats.append((float(bp[0] + out[0] * 14), float(bp[1] + out[1] * 14), w / 2 + 6))
                plain = 0
            else:
                place(k, p[0], top - H, p[1], yaw, "bluff")
                plain += w
            lw, lv = lip_pick.pick([(w, x) for x in ext["variants"]])
            lp = bp - out * 1.0
            place(ext["lip"].format(w=lw, v=lv), lp[0], f - LIP_DROP, lp[1], yaw, "bluff")
            hang_n += 1
            if not feat and ext["rim_hang"] and hang_n % max(1, ext["rim_hang_every"]) == 0:
                hk = ext["rim_hang"][int(rng.integers(len(ext["rim_hang"])))]
                hw = foot(hk)[0]
                off = float(rng.uniform(-(w - hw) / 2, (w - hw) / 2)) if w > hw else 0.0
                hp = bp + along * off + out * 2.0
                place(hk, hp[0], f - 1.0 - grid_h(hk), hp[1], yaw, "bluff")
            a += w
        # corners, each once
        for s in (-1, 1):
            if kinds[s] not in ("convex", "concave", "step"):
                continue
            perp = (0, s) if dx else (s, 0)
            corner_pt = ctr + out * HALF + np.array(perp, float) * HALF
            key = (round(corner_pt[0]), round(corner_pt[1]), kinds[s])
            if key in done_corners:
                continue
            done_corners.add(key)
            v = corner_pick.pick(ext["variants"])
            if kinds[s] in ("convex", "step"):
                cyaw = yaw_two((0, -1), (-1, 0), (dx, dz), perp)
                p = corner_pt - out * 4 - np.array(perp, float) * 4
                FH = (ext.get("feature_heights") or {}).get(H)
                bc = corner_pt - (out + np.array(perp, float)) * 14      # the bastion's circle centre (radius 40)
                if kinds[s] == "convex" and ext.get("bastions") and ext.get("bastion") and FH and \
                        feature_ok(bc[0], bc[1], dict(ext, feature_clear=ext.get("feature_clear", 40) + 28), blockers):
                    # the bastion carries the corner's cliff top band itself: no CornerOut under it
                    bk = ext["bastion"].format(h=FH, v=feat_pick.pick(["A", "B"]))
                    bw = foot(bk)[0]
                    cin = bw / 2 - 28                    # the island corner is 28 in from the box's outer sides
                    bpv = corner_pt - out * cin - np.array(perp, float) * cin
                    place(bk, bpv[0], top - grid_h(bk), bpv[1], cyaw, "bluff")
                    c = corner_pt + (out + np.array(perp, float)) * 10
                    feats.append((float(c[0]), float(c[1]), 44.0))
                else:
                    place(ext["corner_out"].format(h=H, v=v), p[0], top - H, p[1], cyaw, "bluff")
                place(ext["lip_out"].format(v=corner_pick.pick(ext["variants"])), p[0], f - LIP_DROP, p[1], cyaw, "bluff")
            else:
                # concave: the other face belongs to the diagonal cell, whose outward normal is -perp
                o2 = (-perp[0], -perp[1])
                cyaw = yaw_two((0, -1), (-1, 0), (dx, dz), o2)
                p = corner_pt + out * 2 + np.array(o2, float) * 2
                place(ext["corner_in"].format(h=H, v=v), p[0], top - H, p[1], cyaw, "bluff")
                place(ext["lip_in"].format(v=corner_pick.pick(ext["variants"])), p[0], f - LIP_DROP, p[1], cyaw, "bluff")
    return bottoms


def lobe_fit(ext: dict, top: float, floor: float, core_top: float) -> tuple[int, float]:
    """(height, top y) of the lobe under a rim cell whose cliff ends at `top`: the smallest whose inner edge reaches
    below the core rim (core_top - CORE_EDGE_DEPTH - 4). It always hangs from the cliff bottom (raising it would show
    its end faces above a lower neighbour's floor)."""
    need = top - (core_top - CORE_EDGE_DEPTH + LOBE_SHALLOW)
    hs = ext["under_heights"]
    H = next((h for h in hs if h >= need), hs[-1])
    return int(H), top


def under_layout(spec, ext: dict, rng, place, bottoms: dict, core_top: float):
    """Lobes under every rim cell edge (corner lobes at convex corners) and the 4 x 4 core masses."""
    pick = NoRepeat(rng)
    done = set()
    li = float(ext.get("lobe_in", 0))
    body = body_cells(spec, ext)
    if body:
        # (kit/under5) one deep rock body from the cliff foot down replaces the lobes, the core and the belly
        for k, x, y, z in body:
            place(k, x, y, z, 0, "underside")
        return
    for cell, e, f in perimeter(spec):
        H, top = lobe_fit(ext, bottoms[cell], f, core_top)
        dx, dz = EDGES[e]
        out = np.array([dx, dz], float)
        along = np.array([0.0, 1.0]) if dx else np.array([1.0, 0.0])
        ctr = np.array([cell[0] * CELL + HALF, cell[1] * CELL + HALF], float)
        yaw = yaw_for((0, -1), (dx, dz))
        for k, mid in enumerate((-32.0, 32.0)):
            s = -1 if k == 0 else 1
            kind = end_kind(spec, cell, e, s, ext.get("step_min"))
            if kind == "step":
                # a step down to the neighbour along the rim: a second lobe turned to face the lower cell, hanging
                # from this cell's cliff bottom, so the drop shows rock tapering in, not a flat end face or a gap
                perp = (0, s) if dx else (s, 0)
                corner_pt = ctr + out * HALF + np.array(perp, float) * HALF
                bp2 = corner_pt - out * 32
                p2 = bp2 - np.array(perp, float) * (28 + li)
                place(ext["under_rim"].format(h=H, v=pick.pick(ext["variants"])), p2[0], top - H + 0.5, p2[1],
                      yaw_for((0, -1), perp), "underside")
            if kind == "convex":
                perp = (0, s) if dx else (s, 0)
                corner_pt = ctr + out * HALF + np.array(perp, float) * HALF
                key = (round(corner_pt[0]), round(corner_pt[1]))
                if key in done:
                    continue
                done.add(key)
                cyaw = yaw_two((0, -1), (-1, 0), (dx, dz), perp)
                p = corner_pt - (out + np.array(perp, float)) * (28 + li)
                place(ext["under_rim_out"].format(h=H, v=pick.pick(ext["variants"])), p[0], top - H, p[1], cyaw,
                      "underside")
                continue
            bp = ctr + out * HALF + along * mid
            p = bp - out * (28 + li)
            place(ext["under_rim"].format(h=H, v=pick.pick(ext["variants"])), p[0], top - H, p[1], yaw, "underside")
    # core: the island interior inside the 64-stud ring, 4 x 4 cells of 128 around the island centre
    n = int(round(spec.params.get("grid", 5)))
    half = n * CELL / 2
    cells = belly_cells(spec, ext)
    if cells:
        for k, u, v in cells:
            place(k, u + half, core_top - grid_h(k), v + half, 0, "underside")
        return
    centres = {"Centre": (64, 64), "EdgeA": (192, 64), "EdgeB": (64, 192), "Corner": (192, 192)}
    cpick = NoRepeat(rng)
    for i in range(4):
        for j in range(4):
            cx, cz = 64 + 128 * i + 64 - half, 64 + 128 * j + 64 - half   # island-centred
            hit = None
            for kind, (u, v) in centres.items():
                for y in (0, 90, 180, 270):
                    w = rot(y) @ np.array([u, 0, v], float)
                    if abs(w[0] - cx) < 1e-6 and abs(w[2] - cz) < 1e-6:
                        hit = (kind, y)
                        break
                if hit:
                    break
            kind, y = hit
            k = ext["core"].format(kind=kind, v=cpick.pick(ext["variants"]))
            H = grid_h(k)
            place(k, cx + half, core_top - H, cz + half, y, "underside")


def body_cells(spec, ext: dict) -> list[tuple[str, float, float, float]]:
    """(kit/under5) [(KitId, x, y, z)] of the island's deep body cells (island-local pivots, yaw 0), or [] when the
    theme turns it off ("body": False) or the island has none built (then the lobes and the belly or core)."""
    if not ext.get("body", True):
        return []
    import os
    import sys
    from .core import index
    d = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "defs", "terrain", "exterior")
    if d not in sys.path:
        sys.path.insert(0, d)
    import _underside_body as UB
    if spec.island not in UB.BODIES:
        return []
    out = UB.body_layout(spec.island)
    if not all(k in index() for k, *_ in out):
        return []
    return out


BELLY_CELLS = 4    # the belly's cells per side (128 studs; _underside_families.ISLANDS)


def belly_cells(spec, ext: dict) -> list[tuple[str, float, float]]:
    """[(KitId, u, v)] of the island's own belly cells (island-centred centres, yaw 0), or [] when the theme turns it
    off or the island has none built (then the old core dome)."""
    if not ext.get("belly", True):
        return []
    from .core import index
    out = []
    for j in range(BELLY_CELLS):
        for i in range(BELLY_CELLS):
            k = f"T_Rock_Belly_{spec.island}_R{j}C{i}"
            if k not in index():
                return []
            out.append((k, -256 + 128 * i + 64, -256 + 128 * j + 64))
    return out


def dome_depth(u, v):
    """_exterior.dome_depth, for placing pinnacles: depth below the core top at island-centred (u, v)."""
    m = 2.2
    rho = min(1.0, ((abs(u) ** m + abs(v) ** m) ** (1 / m)) / 256.0)
    return 40 + 90 * (1 - rho ** 2) ** 0.85


def extras_layout(spec, ext: dict, rng, place, bottoms: dict, core_top: float, surface):
    """Hero pinnacles near the centre, stalactite clusters and family dressing under the lobes and core, fragments
    round the rim. surface(x, z) -> lowest underside y at an island point (None if none)."""
    n = int(round(spec.params.get("grid", 5)))
    half = n * CELL / 2
    placed = []

    def far_enough(x, z, r):
        return all(math.hypot(x - a, z - b) > r + c for a, b, c in placed)

    belly = bool(belly_cells(spec, ext))   # the belly carries its own masses, spikes, drips and roots
    body = bool(body_cells(spec, ext))     # (kit/under5) so does the body, and nothing may hang loose under it
    belly = belly or body

    # major hanging masses first: different sizes, spread round the core, each hung a different depth into it
    tries, got = 0, 0
    mk = list(ext.get("masses") or [])
    while mk and not belly and got < ext.get("n_masses", 0) and tries < 300:
        tries += 1
        a, r = rng.uniform(0, 2 * np.pi), rng.uniform(40, 190)
        x, z = half + r * math.cos(a), half + r * math.sin(a)
        k = mk[got % len(mk)]
        fw = foot(k)[0]
        if not far_enough(x, z, fw * 0.45):
            continue
        y = surface(x, z)
        if y is None:
            continue
        fh = grid_h(k)
        art = fh - meta(k)["meshSizeStuds"][1]
        py = y + float(rng.uniform(14, 34)) + 0.5 - fh       # tucked 14 to 34 into the dome: varied depths
        py = max(py, ext["floor"] - art)
        place(k, x, py, z, int(rng.integers(4)) * 90, "underside")
        placed.append((x, z, fw * 0.45))
        got += 1
    # pinnacles: within 150 studs of the centre, not symmetric
    tries = 0
    pk = list(ext["pinnacles"])
    got = 0
    while not belly and got < ext["n_pinnacles"] and tries < 200:
        tries += 1
        a, r = rng.uniform(0, 2 * np.pi), rng.uniform(20, 150)
        x, z = half + r * math.cos(a), half + r * math.sin(a)
        k = pk[got % len(pk)]
        fw, _, _ = foot(k)
        fh = grid_h(k)
        if not far_enough(x, z, fw * 0.6):
            continue
        y = surface(x, z)
        if y is None:
            continue
        py = y + 10.5 - fh
        art = fh - meta(k)["meshSizeStuds"][1]          # empty rows under the art (pivot = grid bottom)
        py = max(py, ext["floor"] - art)                # tuck deeper rather than hang below the island bounds
        place(k, x, py, z, int(rng.integers(4)) * 90, "underside")
        placed.append((x, z, fw / 2))
        got += 1
    # stalactite clusters and dressing on the underside: lobes (outer 110 studs) and core
    def scatter(pool, count, inner, tuck):
        nonlocal placed
        got, tries = 0, 0
        while got < count and tries < count * 40:
            tries += 1
            if inner:
                x, z = rng.uniform(80, 2 * half - 80), rng.uniform(80, 2 * half - 80)
            else:
                side = int(rng.integers(4))
                t, d = rng.uniform(16, 2 * half - 16), rng.uniform(16, 70)
                x, z = [(t, d), (2 * half - d, t), (t, 2 * half - d), (d, t)][side]
            k = pool[int(rng.integers(len(pool)))]
            fw = foot(k)[0]
            if not far_enough(x, z, fw * 0.6):
                continue
            y = surface(x, z)
            if y is None:
                continue
            place(k, x, y + tuck - grid_h(k), z, int(rng.integers(4)) * 90, "underside")
            placed.append((x, z, fw / 2))
            got += 1

    if not belly:
        scatter(ext["stalactites"], ext["n_stalactites"] // 2, True, 3.5)
    if not body:
        scatter(ext["stalactites"], ext["n_stalactites"] - ext["n_stalactites"] // 2, False, 3.5)
    if ext["under_hang"] and not body:
        scatter(ext["under_hang"], ext["n_under_hang"], False, 2.5)
    # fragments: round the rim, at least fragment_clear (40) studs out from the outermost rock (the face plane
    # plus the cliff jut and lip, 10), below the cliff tops; a few deep under the island
    got, tries = 0, 0
    frag = ext["fragments"]
    keep = ext.get("keepout") or []
    clear = float(ext.get("fragment_clear", 40)) + JUT + 2.0   # (kit/under3) also checked against the lobes below

    def rim_clear(x, z, fw):
        """No island underside (lobes follow the rim, headlands included) within clear of the fragment's edge."""
        for rr in (fw / 2 + clear, fw / 2 + clear * 0.5, 0.0):
            for k8 in range(16 if rr else 1):
                a8 = k8 * np.pi / 8
                if surface(x + rr * math.cos(a8), z + rr * math.sin(a8)) is not None:
                    return False
        return True

    while got < ext["n_fragments"] and tries < 600:
        tries += 1
        k = frag[int(rng.integers(len(frag)))]
        fw, _, _ = foot(k)
        fh = grid_h(k)
        deep = got % 4 == 3 and not body   # (kit/under5) no chunks floating under the body (review 2 item 11)
        if deep:
            a, r = rng.uniform(0, 2 * np.pi), rng.uniform(60, 200)
            x, z = half + r * math.cos(a), half + r * math.sin(a)
            s = surface(x, z)
            if s is None:
                continue
            y = s - rng.uniform(25, 60) - fh
            if y < ext["floor"]:
                continue
        else:
            # (silhouette3) at least fragment_clear outside the rim art: 50 past the face plane (buttresses and lips
            # jut up to 10), and clear of the
            # headlands, buttresses and bastions by as much (review pass 3: a fragment 25 studs off Crystal_05's rim)
            side = int(rng.integers(4))
            fc = ext.get("fragment_clear", 0)
            t, d = rng.uniform(-30, 2 * half + 30), rng.uniform(max(14, fc + 10 + fw / 2), max(70, fc + fw / 2 + 66))
            x, z = [(t, -d), (2 * half + d, t), (t, 2 * half + d), (-d, t)][side]
            c = (min(max(int(x // CELL), 0), n - 1), min(max(int(z // CELL), 0), n - 1))
            fl = spec.cell_floor(c)
            if fl is None:
                continue
            y = fl - rng.uniform(18, 110) - fh
            if not rim_clear(x, z, fw):
                continue
        if any(math.hypot(x - a, z - b) < r + fw for a, b, r in keep):
            continue
        if not deep and any(math.hypot(x - a, z - b) < r + ext.get("fragment_clear", 0) + fw / 2
                            for a, b, r in ext.get("_features") or []):
            continue
        if not far_enough(x, z, fw):
            continue
        place(k, x, y, z, int(rng.integers(4)) * 90, "underside")
        placed.append((x, z, fw / 2))
        got += 1


_BOT: dict = {}


def bottom_map(k: str):
    """Lowest horizontal surface of a kit piece per 1-stud column (piece-local, yaw 0): (y, x0, z0); NaN = none."""
    if k in _BOT:
        return _BOT[k]
    import os
    from voxkit import glb, kit
    m = meta(k)
    g = glb.read(os.path.join(kit.REPO, m["files"]["glb"]))
    V = np.concatenate([mm["positions"][mm["indices"].reshape(-1, 3)] for mm in g["meshes"]])
    x0, z0 = math.floor(V[:, :, 0].min()), math.floor(V[:, :, 2].min())
    W = int(math.ceil(V[:, :, 0].max()) - x0)
    D = int(math.ceil(V[:, :, 2].max()) - z0)
    B = np.full((W, D), np.inf)
    flat = V[np.ptp(V[:, :, 1], axis=1) < 1e-6]
    xs = np.arange(W) + x0 + 0.5
    zs = np.arange(D) + z0 + 0.5
    PX, PZ = np.meshgrid(xs, zs, indexing="ij")
    for t in flat:
        lo = (int(math.floor(t[:, 0].min() - x0)), int(math.floor(t[:, 2].min() - z0)))
        hi = (int(math.ceil(t[:, 0].max() - x0)), int(math.ceil(t[:, 2].max() - z0)))
        px, pz = PX[lo[0]:hi[0], lo[1]:hi[1]], PZ[lo[0]:hi[0], lo[1]:hi[1]]
        a, b, c = t[:, [0, 2]]
        d1 = (px - b[0]) * (a[1] - b[1]) - (a[0] - b[0]) * (pz - b[1])
        d2 = (px - c[0]) * (b[1] - c[1]) - (b[0] - c[0]) * (pz - c[1])
        d3 = (px - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (pz - a[1])
        inside = ((d1 >= 0) & (d2 >= 0) & (d3 >= 0)) | ((d1 <= 0) & (d2 <= 0) & (d3 <= 0))
        sub = B[lo[0]:hi[0], lo[1]:hi[1]]
        sub[inside] = np.minimum(sub[inside], t[0, 1])
    B[np.isinf(B)] = np.nan
    _BOT[k] = (B, x0, z0)
    return _BOT[k]


def make_surface(pieces: list[dict]):
    """surface(x, z): lowest underside y among the placed underside pieces at an island point."""
    cands = [p for p in pieces if p.get("role") == "underside"]

    def surface(x, z):
        best = None
        for pc in cands:
            fw, _, fd = foot(pc["kit"])
            r = max(fw, fd) * 0.75
            if abs(x - pc["p"][0]) > r or abs(z - pc["p"][2]) > r:
                continue
            B, x0, z0 = bottom_map(pc["kit"])
            v = rot(-pc["yaw"]) @ np.array([x - pc["p"][0], 0, z - pc["p"][2]])
            i, j = int(math.floor(v[0] - x0)), int(math.floor(v[2] - z0))
            if 0 <= i < B.shape[0] and 0 <= j < B.shape[1] and not np.isnan(B[i, j]):
                y = pc["p"][1] + B[i, j]
                best = y if best is None else min(best, y)
        return best
    return surface


def massif_joins(s, ext: dict) -> int:
    """Rock walls between the quarters of a massif cell whose tops differ (the T_Massif_Mass border used to show as a
    flat wall there; the exterior massif tops have closed sides). s is the massif cell's Stage; its levels give the
    quarter tops. Returns the number of walls added."""
    L = s.levels
    pick = NoRepeat(s.rng)
    n = 0
    for qi in (0, 1):
        for qj in (0, 1):
            top = float(L[qi * 4][qj * 4])
            for di, dj in ((1, 0), (0, 1)):
                ni, nj = qi + di, qj + dj
                if ni > 1 or nj > 1:
                    continue
                other = float(L[ni * 4][nj * 4])
                if abs(top - other) < 0.5:
                    continue
                hi_q, lo_v, hi_v = ((qi, qj), other, top) if top > other else ((ni, nj), top, other)
                # the join line runs through the cell middle; the face looks from the higher quarter to the lower
                face = (-di, -dj) if hi_q == (ni, nj) else (di, dj)
                yaw = yaw_for((0, -1), face)
                rise = hi_v - lo_v
                a = -HALF + 64 * (qj if di else qi)
                for w, v in partition(64, ext, pick, ext.get("wall_widths")):
                    mid = a + w / 2
                    bp = np.array([0.0, mid]) if di else np.array([mid, 0.0])
                    p = bp - np.array(face, float) * (BACK - (BACK + JUT) / 2)
                    for hgt, ly in wall_courses(rise, ext["heights"], 8):
                        s.add(ext["cliff"].format(w=w, h=hgt, v=v), p[0], lo_v + ly - s.floor, p[1], yaw, cls="border")
                    lp = bp - np.array(face, float) * 1.0
                    s.add(ext["lip"].format(w=w, v=v), lp[0], hi_v - LIP_DROP - s.floor, lp[1], yaw, cls="border")
                    a += w
                n += 1
    return n


def riser_lips(spec):
    """Island-local lips of the stages' rim risers (Stage.rim_risers), from the stage files on disk: straight
    [(yaw, perpendicular coordinate, lo, hi)] and corner [(x, z)]."""
    import json
    import os
    straight, corners = [], []
    for sid in spec.stage_ids:
        path = spec.layout_path(sid)
        if not os.path.exists(path):
            continue
        st = json.load(open(path))
        c = st["cell"]
        ox, oz = c[0] * CELL + HALF, c[1] * CELL + HALF
        for pc in st["pieces"]:
            if not pc.get("riser"):
                continue
            x, z = pc["p"][0] + ox, pc["p"][2] + oz
            if pc["kit"].startswith("T_Rock_LipOut"):
                corners.append((x, z))
            elif pc["kit"].startswith("T_Rock_Lip_"):
                w = foot(pc["kit"])[0]
                horiz = pc["yaw"] in (0, 180)
                straight.append((pc["yaw"], z if horiz else x, (x if horiz else z) - w / 2, (x if horiz else z) + w / 2))
    return straight, corners


def drop_buried_lips(pieces: list, spec) -> list:
    """The rim lips a stage's riser stands on (the riser carries its own lip at the raised floor; the buried one
    pokes out between its buttresses): returns pieces without them."""
    straight, corners = riser_lips(spec)
    if not straight and not corners:
        return pieces
    keep, dropped = [], []
    for pc in pieces:
        k = pc["kit"]
        if pc.get("role") == "bluff" and k.startswith("T_Rock_LipOut"):
            if any(abs(pc["p"][0] - x) < 1.5 and abs(pc["p"][2] - z) < 1.5 for x, z in corners):
                continue
        elif pc.get("role") == "bluff" and k.startswith("T_Rock_Lip_"):
            w = foot(k)[0]
            horiz = pc["yaw"] in (0, 180)
            perp = pc["p"][2] if horiz else pc["p"][0]
            a0 = (pc["p"][0] if horiz else pc["p"][2]) - w / 2
            reach = a0
            for lo, hi in sorted((lo, hi) for y, q, lo, hi in straight if y == pc["yaw"] and abs(q - perp) < 1.0):
                if lo <= reach + 0.5:
                    reach = max(reach, hi)
            if reach >= a0 + w - 0.5:
                dropped.append((pc["yaw"], perp, a0, a0 + w))
                continue
        keep.append(pc)
    # (silhouette3, item 6d) a rim hang under a dropped lip hung on at the old floor, a plate in front of the riser
    out = []
    for pc in keep:
        if pc.get("role") == "bluff" and "_Hang" in pc["kit"]:
            horiz = pc["yaw"] in (0, 180)
            perp = pc["p"][2] if horiz else pc["p"][0]
            a = pc["p"][0] if horiz else pc["p"][2]
            if any(y == pc["yaw"] and abs(q - perp) <= 4.5 and lo - 1 <= a <= hi + 1 for y, q, lo, hi in dropped):
                continue
        out.append(pc)
    return out


def rim_outline(pieces: list) -> np.ndarray:
    """Plan (x, z) of every vertex of the rim pieces (role bluff), island-local: the rim art's outline."""
    import os
    from voxkit import glb, kit
    pts = []
    for p in pieces:
        if p.get("role") != "bluff":
            continue
        g = glb.read(os.path.join(kit.REPO, meta(p["kit"])["files"]["glb"]))
        v = np.concatenate([m["positions"] for m in g["meshes"]])[:, [0, 2]]
        R = rot(p["yaw"])[np.ix_([0, 2], [0, 2])]
        pts.append(v @ R.T + np.array([p["p"][0], p["p"][2]]))
    return np.concatenate(pts) if pts else np.zeros((0, 2))


def push_fragments(pieces: list, clear: float, size: float) -> int:
    """Move rim fragments (T_Rock_Fragment outside the island square) straight out from the square until they are
    `clear` from the rim art (rim_outline). For a layout whose fragments are kept from an earlier composition
    (Meadow's rim-only splice); returns how many moved."""
    P = rim_outline(pieces)
    n = 0
    for p in pieces:
        if not p["kit"].startswith("T_Rock_Fragment") or len(P) == 0:
            continue
        x, z = p["p"][0], p["p"][2]
        if 0 < x < size and 0 < z < size:
            continue
        r = foot(p["kit"])[0] / 2
        nx, nz = min(max(x, 0), size), min(max(z, 0), size)
        d = np.array([x - nx, z - nz], float)
        d = d / (np.linalg.norm(d) or 1.0)
        moved = False
        for _ in range(40):
            dm = float(np.min(np.hypot(P[:, 0] - p["p"][0], P[:, 1] - p["p"][2]))) - r
            if dm >= clear:
                break
            p["p"] = [round(p["p"][0] + d[0] * 4), p["p"][1], round(p["p"][2] + d[1] * 4)]
            moved = True
        n += moved
    return n



# ---- lip support sweep (silhouette3, review pass 3 item 6d) -----------------------------------------------------------
def _island_pieces(spec) -> list[dict]:
    """Every stage and shell piece of an island in island-local coordinates (stage pieces offset by their origin)."""
    import json
    import os
    out = []
    for sid in spec.stage_ids:
        path = spec.layout_path(sid)
        if not os.path.exists(path):
            continue
        o = spec.stage_origin(sid)
        for p in json.load(open(path))["pieces"]:
            q = dict(p, p=[p["p"][0] + o[0], p["p"][1] + o[1], p["p"][2] + o[2]], stage=sid)
            out.append(q)
    isl = os.path.join(spec.dir, "_island.json")
    if os.path.exists(isl):
        out += json.load(open(isl))["pieces"]
    return out


def lip_gaps(pieces: list[dict], tol: float = 3.0) -> list[tuple]:
    """Straight turf lips (T_Rock_Lip_<w>) with a stretch longer than `tol` studs that no rock piece holds up: no
    cliff, headland or buttress on the same face line whose top is within 8 under the lip top, and no corner piece
    (CornerOut, CornerIn, Bastion) whose plan box holds that stretch. [(kit, island x, y, z, unsupported studs)]."""
    import re
    sup_straight, sup_box = [], []
    for p in pieces:
        k = p["kit"]
        if not k.startswith("T_Rock_"):
            continue
        m = re.match(r"T_Rock_(Cliff|Headland|Buttress)_(\d+)_H\d+", k)
        o = rot(p["yaw"]) @ np.array([0.0, 0.0, -1.0])
        top = p["p"][1] + float(meta(k)["footprintStuds"][1])
        if m:
            w = float(m.group(2))
            fd = float(meta(k)["footprintStuds"][2])
            plane = np.array([p["p"][0], p["p"][2]]) - np.array([o[0], o[2]]) * (fd / 2 - BACK)
            sup_straight.append((p["yaw"], plane, w, top))
        elif k.startswith(("T_Rock_CornerOut", "T_Rock_CornerIn", "T_Rock_Bastion")):
            fw = float(meta(k)["footprintStuds"][0])
            sup_box.append((p["p"][0], p["p"][2], fw / 2 + 0.5, top))
    bad = []
    for p in pieces:
        m = re.match(r"T_Rock_Lip_(\d+)_", p["kit"])
        if not m:
            continue
        w = float(m.group(1))
        o = rot(p["yaw"]) @ np.array([0.0, 0.0, -1.0])
        out = np.array([o[0], o[2]])
        along = np.array([-out[1], out[0]])
        lp = np.array([p["p"][0], p["p"][2]]) + out * 1.0           # the face line under the roll
        ltop = p["p"][1] + 6.0
        miss = 0.0
        for t in np.arange(-w / 2 + 1, w / 2 - 0.5, 2.0):
            q = lp + along * t
            ok = False
            for yaw, plane, sw, top in sup_straight:
                if yaw != p["yaw"] or not (ltop - 9 <= top <= ltop + 0.5):
                    continue
                d = q - plane
                if abs(d @ out) <= 2.0 and abs(d @ along) <= sw / 2 + 0.5:
                    ok = True
                    break
            if not ok:
                for x, z, r, top in sup_box:
                    if ltop - 9 <= top <= ltop + 0.5 and abs(q[0] - x) <= r and abs(q[1] - z) <= r:
                        ok = True
                        break
            miss += 0.0 if ok else 2.0
        if miss > tol:
            bad.append((p["kit"], round(p["p"][0], 1), p["p"][1], round(p["p"][2], 1), miss))
    return bad


def step_overruns(spec, pieces: list[dict], step_min: float = 12) -> list[tuple]:
    """Straight lips and cliffs on an outer face that run into the last 16 studs before a rim step (the rim drops
    step_min or more to the next cell along the edge; the shell caps the step with a CornerOut and stops its straights
    16 short): there they stand out past the cap's rounded corner, over the drop (review pass 3 item 6d: pink plates
    on Candy's cliffs). [(kit, island x, y, z, studs past)]."""
    import re
    steps = []
    for cell, e, f in perimeter(spec):
        dx, dz = EDGES[e]
        for s in (-1, 1):
            if end_kind(spec, cell, e, s, step_min) != "step":
                continue
            perp = np.array((0, s) if dx else (s, 0), float)
            out = np.array([dx, dz], float)
            ctr = np.array([cell[0] * CELL + HALF, cell[1] * CELL + HALF], float)
            steps.append((ctr + out * HALF + perp * HALF, out, perp))
    bad = []
    for p in pieces:
        m = re.match(r"T_Rock_(Lip|Cliff)_(\d+)_", p["kit"])
        if not m:
            continue
        w = float(m.group(2))
        o = rot(p["yaw"]) @ np.array([0.0, 0.0, -1.0])
        po = np.array([p["p"][0], p["p"][2]])
        for cpt, out, perp in steps:
            if abs(o[0] - out[0]) > 0.5 or abs(o[2] - out[1]) > 0.5:
                continue
            if abs((po - cpt) @ out) > 4.0:             # not on this face line (lips 1 in, cliffs 2 in)
                continue
            a = (po - cpt) @ perp                        # along the face, toward the step is +
            past = (a + w / 2) - (-16.0)
            if a - w / 2 < 0 and past > 0.5:
                bad.append((p["kit"], round(p["p"][0], 1), p["p"][1], round(p["p"][2], 1), round(past, 1)))
    return bad


def orphan_hangs(pieces: list[dict]) -> list[tuple]:
    """Rim hangs (role bluff, T_Rock_Hang*) with no turf lip over them at their own top (their lip was dropped under a
    riser, so they hang mid-face: review pass 3 item 6d). [(kit, island x, y, z)]."""
    import re
    lips = []
    for p in pieces:
        m = re.match(r"T_Rock_Lip_(\d+)_", p["kit"])
        if m:
            lips.append((p["yaw"], p["p"], float(m.group(1))))
    bad = []
    for p in pieces:
        if p.get("role") != "bluff" or not p["kit"].startswith("T_Rock_Hang"):
            continue
        top = p["p"][1] + grid_h(p["kit"])                    # f - 1
        horiz = p["yaw"] in (0, 180)
        ok = False
        for yaw, q, w in lips:
            if yaw != p["yaw"] or abs((q[1] + 6.0) - (top + 2.0)) > 1.5:
                continue
            if horiz and abs(q[2] - p["p"][2]) <= 4.5 and abs(q[0] - p["p"][0]) <= w / 2 + 1:
                ok = True
            if not horiz and abs(q[0] - p["p"][0]) <= 4.5 and abs(q[2] - p["p"][2]) <= w / 2 + 1:
                ok = True
            if ok:
                break
        if not ok:
            bad.append((p["kit"], p["p"][0], p["p"][1], p["p"][2]))
    return bad


# ---- massif chips (hub5, review pass 5 item 8) ------------------------------------------------------------------------
CHIP_DROP = 12      # a massif quarter's side whose neighbour is at least this much lower gets chipped


def chip_massif(s, ext: dict, palette: str | None = None) -> int:
    """Break the box outline of a massif cell (Storm's flat-topped blocks read as square boxes, review pass 5): on
    every quarter (64 x 64, its own top level) a boulder crown over each convex corner whose two sides drop CHIP_DROP
    or more, and a rock on the edge of every such side, both proud of the top and overhanging the drop, so the top edge
    reads chipped and the corners rounded. s is the massif cell's Stage (levels set); returns pieces added."""
    spec = s.spec
    L = s.levels

    def level(cell, qi, qj):
        if cell == s.cell:
            return float(L[qi * 4][qj * 4])
        if cell in spec.massif_levels:
            return float(spec.massif_levels[cell][qi * 4][qj * 4])
        f = spec.cell_floor(cell) if spec.cell_kind(cell) != "outer" else None
        return -1e9 if f is None else float(f)

    def nb(qi, qj, di, dj):
        """Level of the quarter-sized area across the side (di, dj) of quarter (qi, qj)."""
        ni, nj = qi + di, qj + dj
        cell = (s.cell[0] + (ni // 2), s.cell[1] + (nj // 2))
        return level(cell, ni % 2, nj % 2)

    crowns = ["N_Boulder_XL_A", "N_Boulder_XL_B", "N_Boulder_XL_C"]
    spires = []     # (St_SlateSpire carries Neon tips: left out)
    n = 0
    extra = {"palette": palette} if palette else {}
    for qi in (0, 1):
        for qj in (0, 1):
            top = float(L[qi * 4][qj * 4])
            cx, cz = -32 + 64 * qi, -32 + 64 * qj
            drop = {(di, dj): top - nb(qi, qj, di, dj) for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1))}
            for (di, dj), d in drop.items():
                if d < CHIP_DROP:
                    continue
                # a boulder on the edge, half over the drop, proud of the top: a broken crown, not a ruler line
                for t in ((-18,) if (qi + qj) % 2 else (14,)):
                    x = cx + di * 29 + (0 if di else t + 4 * (n % 2))
                    z = cz + dj * 29 + (0 if dj else t + 4 * (n % 2))
                    s.add(crowns[n % 3], x, top - 9 - s.floor, z, 90 * (n % 4), cls="massif_chip", **extra)
                    n += 1
            for di in (-1, 1):
                for dj in (-1, 1):
                    da, db = drop[(di, 0)], drop[(0, dj)]
                    if da < CHIP_DROP or db < CHIP_DROP:
                        continue
                    bk = ext.get("bastion", "T_Rock_Bastion_H{h}_{v}").format(h=32, v="AB"[n % 2])
                    if min(da, db) >= grid_h(bk) + 4:
                        # a deep drop on both sides: a rounded rock bastion over the corner (radius 40)
                        cin = foot(bk)[0] / 2 - 28
                        out = np.array([di, 0.0]), np.array([0.0, dj])
                        cyaw = yaw_two((0, -1), (-1, 0), (di, 0), (0, dj))
                        corner = np.array([cx + di * 32, cz + dj * 32], float)
                        pv = corner - (out[0] + out[1]) * cin
                        s.add(bk, pv[0], top - 0.5 - grid_h(bk) - s.floor, pv[1], cyaw, cls="massif_chip", **extra)
                        n += 1
                    # spires and a boulder crown on the corner
                    s.add(crowns[n % 3], cx + di * 27, top - 7 - s.floor, cz + dj * 27, 90 * (n % 4),
                          cls="massif_chip", **extra)
                    n += 1
                    for k, (ox, oz, sink) in enumerate(((-6, 2, 14), (3, -7, 20))[:len(spires) and 2]):
                        s.add(spires[(n + k) % 3], cx + di * (24 + ox), top - sink - s.floor, cz + dj * (24 + oz),
                              90 * ((n + k) % 4), cls="massif_chip", **extra)
                    n += 1
    return n
