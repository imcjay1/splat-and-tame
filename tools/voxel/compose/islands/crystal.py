"""Glassreach (island 3, Crystal): composer parameters, the 20 stage recipes and the massif recipe.

Run: python3 tools/voxel/compose/cli.py Crystal [--stages Crystal_01 ...] [--shell] [--review out.png]

Terrain ideas, one per stage (set-pieces appear on at most two stages each):
 01 ice runway and arch   02 icicle terraces      03 snowdrift hills      04 glint-pool lakes
 05 crystal gardens       06 frozen falls cliff   07 sunken geode hollows 08 pillar plateaus and bridges
 09 aurora flats          10 glass-tree grove     11 lilac plateau        12 echo canyon
 13 mirror lake           14 hoarfrost wood       15 quarry pit           16 chapel ridge
 17 glacier stair         18 lantern caves        19 starfrost ridge      20 Glass Crown summit
"""
from __future__ import annotations

import json
import os

from ..core import Stage, foot, EDGES, surface_y, yaw_for, yaw_two, meta  # noqa: F401
from ..spec import bands, REPO  # noqa: F401
from .. import exterior


def quarters(nw, ne, sw, se):
    out = []
    for i in range(8):
        col = []
        for j in range(8):
            west, north = i < 4, j < 4
            col.append(float(nw if west and north else ne if north else sw if west else se))
        out.append(col)
    return out


PARAMS = {
    "massif_levels": {
        (1, 3): quarters(24, 24, 24, 24),
        (2, 3): quarters(40, 40, 40, 40),
        (1, 2): quarters(56, 56, 56, 56),
        (1, 1): quarters(72, 72, 72, 72),
    },
    "massif_palette": "Crystal_B",
    "summit_cells": [(2, 2)],
    "entry_edge": "S",
    "theme": {
        "ground_flat": ["X_Ground_Frost_16_A", "X_Ground_Frost_16_B", "X_Ground_Frost_16_C"],
        "ground_detail": ["X_Ground_Ice_16_A", "X_Ground_Cracked_16_A"],
        "ground_detail_frac": 0.12,
        "ground_32": ["X_Ground_Frost_32_A", "X_Ground_Frost_32_B", "X_Ground_Frost_32_C"],
        "rim": ["T_Ground_Edge_Straight_A", "T_Ground_Edge_Straight_C"],
        "welcome_arch": "G_GateArch_Crystal",
        "waterfall": ["X_IceFall_A", "X_IceFall_B"],
        "pool": {"corner": "X_IcePool_CornerA", "edge": "X_IcePool_EdgeA", "centre": "X_IcePool_CentreA"},
        "bluff_vine": "X_IcicleRow_A",
        "bluff_ledge": "X_Crystal_S_A",
        "fence": ("X_ShardFence_Run_A", "X_ShardFence_Post_A"),
        # rock1 floating-island exterior (tools/voxel/README.md "Exterior kit"); every stage uses this theme. Knobs:
        # - bluff_height 24 everywhere: from the hub only the far LOD (24-stud edge skirt) and the Persistent
        #   underside draw, and the lobes hang from the cliff bottom, so H32/H48 rims left an 8 to 24-stud band of sky
        #   between them; the lobes, not the cliffs, carry the height;
        # - 5 pinnacles (XL first) for a floating-island silhouette from the hub and the glide;
        # - icicle hangs under every third lip and 8 crystal clusters under the island (the family dressing is what
        #   reads as Glassreach), 10 fragments;
        # - keepouts for the glide in from Sugar Shelf (east, onto Crystal_01's south rim) and out to Thunderhead.
        "exterior": exterior.preset(
            "crystal", rim_hang_every=3, n_under_hang=8, n_fragments=10, bluff_height=[(-1e9, 24)], n_pinnacles=5,
            pinnacles=["T_Rock_Pinnacle_XL_A", "T_Rock_Pinnacle_L_B", "T_Rock_Pinnacle_XL_C", "T_Rock_Pinnacle_L_C",
                       "T_Rock_Pinnacle_XL_B"],
            fragments=["T_Rock_Fragment_M_A", "T_Rock_Fragment_S_A", "T_Rock_Fragment_S_B", "T_Rock_Fragment_M_B",
                       "T_Rock_Fragment_L_B", "T_Rock_Fragment_S_A"],
            keepout=[(320, 700, 70), (470, 660, 60), (600, 600, 70), (700, 540, 70), (660, 300, 50),
                     (700, 160, 60)]),
    },
    "landmark_palette": "crystal_e",
}

# ---- prop pools. Neon-free pieces first: the stage budget is 20 Neon parts. -----------------------------------------
CRY_S = ["X_Crystal_S_A", "X_Crystal_S_B"]
CRY_M = ["X_Crystal_M_A", "X_Crystal_M_B"]
CRY_L = ["X_Crystal_L_A", "X_Crystal_L_B"]
BUSH = ["X_CrystalBush_A", "X_CrystalBush_B"]
BOULD = ["X_IceBoulder_A", "X_IceBoulder_B"]
DRIFT = ["X_SnowDrift_A", "X_SnowDrift_B"]
PINE_M = ["X_FrostPine_M_A", "X_FrostPine_M_B"]
PINE_L = ["X_FrostPine_L_A", "X_FrostPine_L_B"]
ICICLE = ["X_IcicleRow_A", "X_IcicleRow_B"]
FLOWER = ["X_CrystalFlower_A", "X_CrystalFlower_B"]
LOWFILL = CRY_S + CRY_S + BUSH

ENTRY = {"S": (3, 6), "N": (3, 0), "W": (0, 3), "E": (6, 3)}
NEON_CAP = 19


# ---- helpers --------------------------------------------------------------------------------------------------------
def neon_of(k):
    return sum(1 for q in meta(k)["parts"] if q.get("material") == "Neon")


def neon_ok(s, k, n=1):
    return s.stats()["neon"] + neon_of(k) * n <= NEON_CAP


def route(s, mid=(), start=None, end=None):
    """Node list from the entry node through mid nodes to the exit node, joined with axis-aligned unit steps."""
    pts = [start or ENTRY[s.prev_edge]] + list(mid) + [end or ENTRY[s.next_edge]]
    out = [pts[0]]
    for a, b in zip(pts, pts[1:]):
        x, z = a
        while x != b[0]:
            x += 1 if b[0] > x else -1
            out.append((x, z))
        while z != b[1]:
            z += 1 if b[1] > z else -1
            out.append((x, z))
    ded = []
    for p in out:
        if not ded or ded[-1] != p:
            ded.append(p)
    return ded


def pathmask(nodes):
    m = set()
    for a, b in nodes:
        for i in (a, a + 1):
            for j in (b, b + 1):
                m.add((i, j))
    return m


def outer_tile(s, i, j):
    return ((i == 0 and "W" in s.outer) or (i == 7 and "E" in s.outer) or (j == 0 and "N" in s.outer)
            or (j == 7 and "S" in s.outer))


def paint(s, i0, j0, i1, j1, fam, variants="ABC", rotate=True):
    """Coloured ground: 16-stud tiles (Ice, Frost, Lilac, Cracked) over a block, keeping rim tiles on outer edges."""
    n = 0
    for i in range(i0, i1 + 1):
        for j in range(j0, j1 + 1):
            if outer_tile(s, i, j) or (i, j) in s.tiles:
                continue
            v = variants[(i * 3 + j * 5 + n) % len(variants)]
            s.set_tile(i, j, f"X_Ground_{fam}_16_{v}", 90 * ((i + 2 * j) % 4) if rotate else 0, kind="ground")
            n += 1


def sheet(s, i0, j0, i1, j1, kit, kind="water"):
    for i in range(i0, i1 + 1):
        for j in range(j0, j1 + 1):
            if (i, j) not in s.tiles:
                s.set_tile(i, j, kit, 0, kind=kind)


def lay(s, nodes, variant="A"):
    s.lay_path(nodes, variant, s.prev_edge, s.next_edge)
    s.nodes_ = nodes
    if s.next_edge:
        ne = EDGES[s.next_edge]
        s.keep.append((ne[0] * 60, ne[1] * 60, 14))
    return pathmask(nodes)


FRINGE = [CRY_S[0], BUSH[0], CRY_S[1], BUSH[1], CRY_S[0], CRY_S[1]]


def fringe(s, lat=13.5):
    """Low props either side of the path every 16 studs (the composer's own fill cannot reach the strips beside it)."""
    n = 0
    for idx, (a, b) in enumerate(getattr(s, "nodes_", [])):
        x, z = s.node_xz((a, b))
        prv = s.nodes_[idx - 1] if idx else None
        nxt = s.nodes_[idx + 1] if idx + 1 < len(s.nodes_) else None
        horiz = (prv and prv[1] == b) or (nxt and nxt[1] == b)
        vert = (prv and prv[0] == a) or (nxt and nxt[0] == a)
        offs = []
        if horiz and not vert:
            offs = [(0, lat), (0, -lat)]
        elif vert and not horiz:
            offs = [(lat, 0), (-lat, 0)]
        else:
            offs = [(lat, lat), (-lat, -lat)]
        for ox, oz in offs:
            px, pz = max(-46, min(46, x + ox)), max(-46, min(46, z + oz))
            n += 1
            if s.level_ok(px, pz, 3):
                s.prop(FRINGE[n % len(FRINGE)], px, pz, solid=False)


def lagoon(s, cells, edge_land=()):
    """A water body over any set of tiles: corner, edge or centre pool tiles by which of the four neighbours are land
    (outside the set). Staggered rows give a stepped, organic shoreline instead of a rectangle. A cell with land on two
    opposite sides or on three sides has no pool tile, so the shapes avoid one-tile necks and spurs."""
    p = s.theme["pool"]
    cells = set(cells)
    for (i, j) in sorted(cells):
        rims = [d for d in ((-1, 0), (1, 0), (0, -1), (0, 1)) if (i + d[0], j + d[1]) not in cells]
        assert len(rims) <= 2 and not (len(rims) == 2 and rims[0][0] == -rims[1][0] and rims[0][1] == -rims[1][1]), (i, j)
        if len(rims) == 2:
            s.set_tile(i, j, p["corner"], yaw_two((0, -1), (-1, 0), rims[0], rims[1]), kind="water")
        elif rims:
            s.set_tile(i, j, p["edge"], yaw_for((0, -1), rims[0]), kind="water")
        else:
            s.set_tile(i, j, p["centre"], 0, kind="water")


def shore(s, spots):
    """Shoreline dressing: drifts, boulders and low crystals sitting on the lagoon's lip, breaking its straight runs."""
    for n, (x, z) in enumerate(spots):
        k = [DRIFT[0], BOULD[0], CRY_S[0], DRIFT[1], BOULD[1], CRY_S[1]][n % 6]
        s.prop(k, x, z, solid=False, force=True)


def hero(s, k, x, z, yaw=0, y=None, **kw):
    return s.prop(k, x, z, yaw, role="setPiece", force=True, y=y, **kw)


def dress(s, items, force=True, occupy=True, solid=False):
    for it in items:
        s.prop(it[0], it[1], it[2], it[3] if len(it) > 3 else None, solid=solid, force=force, occupy=occupy)


def clusters(s, spots, big=None, mid=None, small=CRY_S, bush=BUSH, per=3):
    """Crystal clusters: optional large crystal in the middle, M crystals and S crystals and bushes round it."""
    for n, (x, z) in enumerate(spots):
        if big and neon_ok(s, big[n % len(big)]):
            s.prop(big[n % len(big)], x, z, solid=None)
        for a in range(per):
            ang = (n * 1.7 + a * 2.1)
            import math
            r = 8 + 2 * (a % 2) + (6 if big else 0)
            px, pz = round(x + r * math.cos(ang)), round(z + r * math.sin(ang))
            pool = mid if (mid and a == 0 and neon_ok(s, mid[0])) else (small if a % 2 else bush)
            if s.level_ok(px, pz, 3):
                s.prop(pool[(n + a) % len(pool)], px, pz, solid=False)


def lamps(s, spots, kit="X_CrystalLamp_A"):
    for x, z in spots:
        if neon_ok(s, kit):
            s.prop(kit, x, z, 0, solid=False, force=True)


def finish(s, groves=None, small=None, n_small=10, patches=None, tufts=0, fill=None, spawn=None, budget=37500,
           target=0.10, target2=0.17):
    fringe(s)
    if groves:
        s.groves(groves[0], groves[1], groves[2], budget=budget - 4000)
    if small:
        s.scatter(list(small), n_small, spacing=3, budget=budget)
    s.scatter(DRIFT + CRY_S, 4, spacing=3, budget=budget)
    s.fill_open(list(fill or LOWFILL), target=target, budget=budget + 1000,
                low=("X_Crystal_S_A", "X_IceBoulder_A", "X_CrystalBush_A"), water=("X_SnowDrift_A",))
    fill2(s, target=target2)
    fill_greedy(s, target=target2)
    return s.finish(spawn)


def fill2(s, target=0.17, budget=39700):
    """Second fill: low props on the emptiest free spots, reaching a little further to the rim than the composer's."""
    import numpy as np
    pool = [k for k in (CRY_S + CRY_S + CRY_S + BUSH) if s.kit_ok(k)]
    for _ in range(30):
        frac, pts, d = s.open_fraction()
        if frac <= target or s.stats()["tris"] > budget:
            return
        for i in np.argsort(-d)[:400]:
            x, z = float(round(pts[i][0])), float(round(pts[i][1]))
            k = pool[int(s.rng.integers(len(pool)))]
            w, hh, dd = foot(k)
            r = max(w, dd) / 2
            if s.in_vista(x, z, r) or not s.level_ok(x, z, 3) or not s.free(x, z, r, pad=1.0, lim=60):
                continue
            if s.near_functional(x, z, r):
                continue
            if s.prop(k, x, z, solid=False, force=True):
                break


def fill_greedy(s, target=0.17, budget=39700, n_max=8):
    """Last fill: one low prop at a time on the 2-stud grid where it covers the most open floor. fill2's spacing pad
    finds nothing on stages whose open floor is the band the exterior opened up along the cell edge (no rim tiles)."""
    import math
    import numpy as np
    pool = [k for k in (CRY_S + BUSH) if s.kit_ok(k)]
    for n in range(n_max):
        frac, pts, d = s.open_fraction()
        if frac <= target or s.stats()["tris"] > budget or not pool:
            return
        k = pool[n % len(pool)]
        w, hh, dd = foot(k)
        r = max(w, dd) / 2
        best = None
        for x in range(-56, 57, 2):
            for z in range(-56, 57, 2):
                if s.in_vista(x, z, r) or not s.level_ok(x, z, 3) or s.near_functional(x, z, r):
                    continue
                if any(math.hypot(x - a, z - b) < r + c for a, b, c in s.occ + s.keep):
                    continue
                if any(x + r > x0 and x - r < x1 and z + r > z0 and z - r < z1 for x0, z0, x1, z1 in s.rects):
                    continue
                gain = int(((d > 12) & (np.hypot(pts[:, 0] - x, pts[:, 1] - z) - r <= 12)).sum())
                if best is None or gain > best[0]:
                    best = (gain, x, z)
        if not best or best[0] == 0:
            return
        s.prop(k, float(best[1]), float(best[2]), solid=False, force=True)


_TOP: dict = {}


def art_top(k):
    """Height of a piece's art above its pivot at the middle of its footprint (the flat crown of a fragment)."""
    if k not in _TOP:
        import numpy as np
        from voxkit import glb, kit
        g = glb.read(os.path.join(kit.REPO, meta(k)["files"]["glb"]))
        V = np.concatenate([m["positions"] for m in g["meshes"]])
        mid = (np.abs(V[:, 0] - V[:, 0].mean()) < 4) & (np.abs(V[:, 2] - V[:, 2].mean()) < 4)
        _TOP[k] = float(V[mid, 1].max() - V[:, 1].min())
    return _TOP[k]


def islets(s, items):
    """Floating crystal islets off this stage's outer edges: a rock fragment with a crystal growing from its crown.
    items: (fragment, crystal or None, x, dy, z, yaw), stage-local, dy relative to the floor. They sit at least 12
    studs outside the cell (the rim cliffs jut 8), never in a glide lane, take no collision, and count toward the
    stage's triangle and Neon budgets like any piece."""
    for frag, cry, x, dy, z, yaw in items:
        assert max(abs(x), abs(z)) - foot(frag)[0] / 2 >= 76, (s.sid, frag, x, z)
        s.add(frag, x, dy, z, yaw, cls="detail", note="floating islet")
        if cry and neon_ok(s, cry):
            s.add(cry, x, dy + art_top(frag) - 2.0, z, (yaw + 90) % 360, cls="detail", note="islet crystal")


def step_corner(s):
    """Crystal_16 stands 75 studs over Crystal_01, its south-west corner a convex corner of rock above 01's floor.
    The shell's rim runs straight through it (exterior.end_kind sees a stage, not the sky, to the west), so the
    rim cliff's and lobe's ends showed as a flat strip over the arrival stage. Two outer-corner pieces in the
    shell's palette round it off from the lip down to 01's lip: H24 beside the H24 rim cliff, H48 over the lobe."""
    from ..exterior import LIP_DROP, ext_of
    ext = ext_of(s.theme) or {}
    if ext.get("step_min") is not None:
        return  # (v2) the core exterior caps rim steps itself (exterior.end_kind "step": CornerOut, LipOut, step lobe)
    yaw = yaw_two((0, -1), (-1, 0), (0, 1), (-1, 0))     # piece -Z, -X faces -> south, west
    x, z = -64 + 4, 64 - 4                                 # corner point (-64, 64), straights 16 from it
    pal = PARAMS["massif_palette"]
    s.add("T_Rock_CornerOut_H24_B", x, -0.5 - 24, z, yaw, cls="border", palette=pal, note="step corner over Crystal_01")
    s.add("T_Rock_CornerOut_H48_C", x, -0.5 - 24 - 48, z, yaw, cls="border", palette=pal, note="step corner, lower")
    s.add("T_Rock_LipOut_A", x, -LIP_DROP, z, yaw, cls="border", palette=pal, note="step corner lip")


def outpost_c(s, hut, hyaw, stands, altar, syaw=0, ayaw=0):
    s.outpost(hut, hyaw, stands, altar_xz=altar, altar_yaw=ayaw, stand_yaw=syaw)


def vista_edge(s, along=0, width=32):
    for e in ["N", "S", "W", "E"]:
        if e in s.outer and e not in (s.prev_edge, s.next_edge):
            return s.vista(e, along=along, width=width)
    for e in ["N", "S", "W", "E"]:
        if e in s.outer:
            return s.vista(e, along=along if along else 40, width=width)
    # inner stages: the edge that drops to the lower stage
    s.vista(s.prev_edge, along=40, width=width)


def plateau(s, i0, j0, i1, j1, h, mask=(), steps=()):
    for i in range(i0, i1 + 1):
        for j in range(j0, j1 + 1):
            if (i, j) not in mask:
                s.h[i, j] = h
    for st in steps:
        s.steps(*st)


def cone(s, d, lat=0):
    """Point d studs inside the entry gate along its axis, lat to the side; also the yaw facing the gate."""
    ex, ez = EDGES[s.prev_edge]
    x, z = ex * 60 - ex * d + (-ez) * lat, ez * 60 - ez * d + ex * lat
    return round(x), round(z), yaw_for((0, -1), (ex, ez))


def wpoint(s, side=1, d=24, lat=15):
    x, z, _ = cone(s, d, side * lat)
    s.waypoint(x, z)
    s.keep.append((x, z, 13))


def at_cone(s, k, d, lat=0, **kw):
    x, z, yaw = cone(s, d, lat)
    return hero(s, k, x, z, yaw, **kw)


def far_chest(s, x, z, yaw=0, y=None):
    s.chest(x, z, yaw, y=y)


# =====================================================================================================================
def crystal_01(spec):
    s = Stage(spec, "Crystal_01")
    s.notes = ["Frostgate Landing: gliders land on an ice runway (blue-ice tiles) under the Prism Arch, set-piece at the gate axis.",
               "A frost bluff (+8) with steps on the east, a lagoon and the outpost on the west lawn."]
    nodes = route(s, [(3, 5), (3, 3)])
    m = pathmask(nodes)
    paint(s, 2, 4, 5, 7, "Ice")
    paint(s, 5, 0, 6, 1, "Lilac")
    plateau(s, 5, 0, 7, 2, 8, m, steps=[(6, 3, (0, -1))])
    s.pool(5, 5, 6, 6)
    s.ground()
    s.borders()
    lay(s, nodes)
    s.add("G_GateArch_Crystal", 0, 0, 60, 0, solid=True, cls="gate", role="gateIn")
    s.keep.append((0, 58, 14))
    s.func["gateIn"] = {"p": [0, 0, 60], "yaw": 0}
    # The arch stands free on the lawn past the turn, about 76 studs from the gate eye, so the first view runs up the
    # runway to the whole arch; at 30 studs in, only its two legs filled the screen.
    hero(s, "X_PrismArch_A", 0, -22, 0)
    s.keep.append((0, 30, 10))
    s.waypoint(-24, 40)
    s.keep.append((-24, 40, 13))
    s.vista("S", along=-30, width=32)
    far_chest(s, -52, -40, 90)
    outpost_c(s, (-44, 22), 90, [(-34, 14), (-34, 30), (-50, 34), (-50, 50)], (-26, 24))
    clusters(s, [(40, -24), (-30, -36), (-48, -4), (36, -4)], big=["X_Crystal_L_A", "X_Crystal_L_B"], mid=None)
    lamps(s, [(14, 46), (14, 12), (-14, 12)])
    # pass 11 island11: the way back to the Sugar Shelf summit portal
    s.func["islandPortal"] = {"p": [-12, 0, 30], "yaw": 90, "to": "Candy_20", "back": True}
    return finish(s, groves=(3, PINE_M, BUSH + CRY_S), small=FLOWER[:1], n_small=3)


def crystal_02(spec):
    s = Stage(spec, "Crystal_02")
    s.notes = ["Icicle Terrace: three frost terraces climb toward the massif; icicle rows hang off every lip, steps between the beds,",
               "and an ice spire on the top terrace."]
    nodes = route(s, [(3, 3)])
    m = pathmask(nodes)
    plateau(s, 0, 0, 7, 2, 8, m)
    plateau(s, 1, 0, 6, 1, 12, m)
    paint(s, 1, 0, 6, 1, "Ice")
    paint(s, 0, 2, 7, 2, "Cracked")
    s.steps(2, 3, (0, -1)); s.steps(5, 3, (0, -1)); s.steps(3, 2, (0, -1))
    s.ground()
    s.borders()
    lay(s, nodes)
    at_cone(s, "X_IceSpire_L_A", 46, 12)
    wpoint(s, -1)
    vista_edge(s, along=0)
    far_chest(s, 48, -50, 180, y=12)
    for x in (-40, -8, 24, 48):
        s.prop(ICICLE[(x // 8) % 2], x, -30, 0, solid=False, y=12, force=True)
    clusters(s, [(-40, 38), (40, 42)], mid=CRY_M[:2])
    islets(s, [("T_Rock_Fragment_M_B", "D_CrystalShards_A", -24, -46, 94, 90)])
    return finish(s, groves=(4, PINE_M, BUSH + CRY_S), small=FLOWER[:1], n_small=3)


def crystal_03(spec):
    s = Stage(spec, "Crystal_03")
    s.notes = ["Snowdrift Steps: rolling snow hills (+4, +8) in the north east, drifts and sledges on the slopes, a spire at the top."]
    nodes = route(s, [(3, 3)])
    m = pathmask(nodes)
    plateau(s, 4, 0, 7, 4, 8, m)
    plateau(s, 5, 0, 7, 2, 12, m)
    paint(s, 5, 0, 7, 2, "Ice")
    s.steps(5, 3, (0, -1))
    s.ground()
    s.borders()
    lay(s, nodes)
    at_cone(s, "X_IceSpire_L_B", 44, -14)
    wpoint(s, 1)
    vista_edge(s, along=0)
    far_chest(s, -50, -50, 90)
    dress(s, [("X_Sledge_A", 30, -8, 90), ("X_Sledge_B", -30, 22, 0), ("X_Sledge_C", 20, -40, 180)], force=False)
    clusters(s, [(-36, -30), (-40, 40)], mid=CRY_M[:1])
    islets(s, [("T_Rock_Fragment_L_B", "X_Crystal_L_A", -96, -38, -14, 0), ("T_Rock_Fragment_S_A", "D_CrystalShards_C", -40, -62, 86, 180)])
    return finish(s, groves=(5, PINE_M, BUSH + CRY_S), small=DRIFT, n_small=8)


def crystal_04(spec):
    s = Stage(spec, "Crystal_04")
    s.notes = ["Glint Pools: four shimmering pools (blue-ice rims) either side of the path, a pylon of the aurora in the entry cone."]
    nodes = route(s)
    m = pathmask(nodes)
    for (a, b, c, d) in ((1, 1, 2, 2), (1, 5, 2, 6), (5, 1, 6, 2), (5, 5, 6, 6)):
        paint(s, a - 1, b - 1, c + 1, d + 1, "Ice")
        s.pool(a, b, c, d)
    s.ground()
    s.borders()
    lay(s, nodes)
    at_cone(s, "X_AuroraPylon_A", 46, 12)
    wpoint(s, 1)
    s.vista("W", along=-8, width=32)
    far_chest(s, -50, 48, 90)
    clusters(s, [(-44, -30), (44, 30)], mid=CRY_M[:1])
    return finish(s, groves=(3, PINE_M, BUSH + CRY_S), small=FLOWER[:1], n_small=2)


def crystal_05(spec):
    s = Stage(spec, "Crystal_05")
    s.notes = ["Shard Gardens: a terraced garden of crystal clusters with a giant crystal in the entry cone, the outpost on the garden terrace (+4)."]
    nodes = route(s)
    m = pathmask(nodes)
    plateau(s, 5, 0, 7, 3, 8, m, steps=[(4, 1, (1, 0))])
    paint(s, 5, 0, 7, 3, "Lilac")
    paint(s, 1, 1, 2, 6, "Cracked")
    s.ground()
    s.borders()
    lay(s, nodes)
    # 80 studs in and 26 off the axis, so the whole 39-stud crystal sits inside the first view (it was cut by the
    # frame edge at 30 off the axis, 46 in).
    at_cone(s, "X_Crystal_XL_A", 80, 26)
    wpoint(s, 1)
    vista_edge(s, along=30)
    far_chest(s, -48, -48, 90)
    outpost_c(s, (40, 40), 270, [(26, 9), (42, 9), (26, 25), (42, 25)], (24, 40), ayaw=270)
    clusters(s, [(-36, 20), (-44, -2), (28, -30), (-44, 44)], big=CRY_L, mid=CRY_M[:1], small=CRY_S)
    islets(s, [("T_Rock_Fragment_M_A", "X_Crystal_M_B", -90, 3, 34, 270)])  # in the west vista, at eye level
    return finish(s, groves=(2, PINE_M, BUSH + CRY_S), small=FLOWER[:1], n_small=2)


def crystal_06(spec):
    s = Stage(spec, "Crystal_06")
    s.notes = ["Frozen Falls: the massif wall to the east carries a frozen fall into an ice lagoon; the frozen-fall wall frames the path."]
    nodes = route(s)
    m = pathmask(nodes)
    # The lagoon is a staggered blob that reaches the foot of the fall (east tiles), not a 2 x 3 rectangle.
    lagoon(s, [(5, 1), (6, 1), (5, 2), (6, 2), (7, 2), (6, 3), (7, 3)])
    paint(s, 4, 0, 6, 4, "Ice")
    s.ground()
    s.borders(waterfall=("E", -16))
    s.falls(57, 47, -16, 90, 47, wide=True, cls="XL", note="Frozen Falls")
    lay(s, nodes)
    s.keep.append((50, -16, 12))
    shore(s, [(14, -46), (28, -52), (50, -40), (13, -22), (27, -12), (40, 3), (58, 3)])
    hero(s, "X_FrozenFallWall_A", -24, 10, 270)
    wpoint(s, -1)
    vista_edge(s, along=0)
    far_chest(s, 48, 50, 180)
    clusters(s, [(-30, -34), (-44, 40), (30, 40)], mid=CRY_M[:1])
    islets(s, [("T_Rock_Fragment_S_B", "D_CrystalShards_B", -86, -30, -36, 90)])
    return finish(s, groves=(3, PINE_M, BUSH + CRY_S), small=ICICLE[:1], n_small=3)


def crystal_07(spec):
    s = Stage(spec, "Crystal_07")
    s.notes = ["Geode Hollows: two sunken hollows (-8) with geode splits; the walk-in geode stands beside the path."]
    nodes = route(s, [(3, 3)])
    m = pathmask(nodes)
    plateau(s, 1, 0, 2, 2, -8, m)
    paint(s, 1, 0, 2, 2, "Lilac")
    s.ground()
    s.borders()
    lay(s, nodes)
    hero(s, "X_CathedralSpire_B", -28, 8, 0)
    wpoint(s, 1)
    vista_edge(s, along=-30)
    far_chest(s, 50, -40, 270)
    s.func["flockNest"] = {"p": [-40, 0, -44]}
    dress(s, [("X_Geode_Split_A", -40, -40), ("X_Geode_Split_B", -24, -40, 90), ("X_Geode_Split_C", 40, -30, 180)], force=False, solid=True)
    clusters(s, [(40, 40), (-40, 44)], mid=CRY_M[:1])
    islets(s, [("T_Rock_Fragment_L_A", "X_Crystal_L_B", 18, -58, -98, 90), ("T_Rock_Fragment_S_A", "D_CrystalShards_A", -86, -22, -10, 0)])
    return finish(s, groves=(3, PINE_M, BUSH + CRY_S), small=FLOWER[:1], n_small=2)


def crystal_08(spec):
    s = Stage(spec, "Crystal_08")
    s.notes = ["Prism Bridges: prism pillars stand on raised plateaus (+8) linked by ice bridges; the path runs below."]
    nodes = route(s)
    m = pathmask(nodes)
    plateau(s, 1, 0, 2, 2, 8, m)
    plateau(s, 5, 0, 6, 2, 8, m)
    paint(s, 1, 0, 2, 2, "Ice")
    paint(s, 5, 0, 6, 2, "Ice")
    s.steps(2, 3, (0, -1)); s.steps(5, 3, (0, -1))
    s.ground()
    s.borders()
    lay(s, nodes)
    at_cone(s, "X_PrismPillar_A", 46, -14)
    wpoint(s, 1)
    vista_edge(s, along=0)
    far_chest(s, -48, 50, 90)
    dress(s, [("X_PrismPillar_B", -44, -34), ("X_PrismPillar_C", 44, -34)], force=False, solid=True)
    # bridges4: the ice bridge the notes promised, plateau to plateau (+8) over the gully
    from .candy import stage_bridge
    stage_bridge(s, "X_GlassBridge_32_A", 0, -26, 8, "glass bridge over the gully")
    clusters(s, [(-36, 40), (40, 40)], mid=CRY_M[:1])
    return finish(s, groves=(3, PINE_M, BUSH + CRY_S), small=FLOWER[:1], n_small=2)


def crystal_09(spec):
    s = Stage(spec, "Crystal_09")
    s.notes = ["Aurora Flats: a violet ice field split by a sunken mirror pool in the north and a +8 aurora dais in the south,",
               "pylons in a long arc between them, and two bounce pads that throw the player onto the dais."]
    nodes = route(s)
    m = pathmask(nodes)
    paint(s, 0, 0, 7, 7, "Ice")
    s.pool(3, 1, 5, 2)
    plateau(s, 2, 5, 5, 6, 8, m, steps=[(1, 5, (1, 0)), (6, 5, (-1, 0))])
    paint(s, 2, 5, 5, 6, "Lilac")
    s.ground()
    s.borders()
    lay(s, nodes)
    at_cone(s, "X_AuroraPylon_B", 46, -14)
    wpoint(s, 1)
    s.vista("N", along=-44, width=32)
    far_chest(s, 50, 50, 180)
    s.bounce_pad(-30, 24, (-30, 24, 24))
    s.bounce_pad(30, -30, (30, 0, -30))
    s.func["bouncePads"] = s.func.get("bouncePads", [])
    clusters(s, [(-44, -40), (44, 40), (0, 44), (44, -40), (-44, 40)], mid=CRY_M[:1])
    islets(s, [("T_Rock_Fragment_M_B", "X_Crystal_M_A", -42, 4, -90, 0)])  # framed by the north vista
    # target2 0.12: with the exterior the ice field runs to the cell edge (no rim tiles), so more open floor to fill
    return finish(s, groves=(2, PINE_M, BUSH + CRY_S), small=FLOWER[:1], n_small=2, target2=0.12)


def crystal_10(spec):
    s = Stage(spec, "Crystal_10")
    s.notes = ["Glass Grove: a grove of glass trees on a frost lawn; the outpost clearing, Alpha ring, and a big glass tree in the cone."]
    nodes = route(s)
    m = pathmask(nodes)
    paint(s, 1, 1, 6, 6, "Frost")
    s.ground()
    s.borders()
    lay(s, nodes)
    at_cone(s, "X_GlassTree_L_A", 58, -15)
    wpoint(s, 1)
    vista_edge(s, along=0)
    far_chest(s, -50, 48, 90)
    # The outpost clearing is on the north lawn with its stands fanned away from the path: the fourth stand stood
    # 15 studs from the gate eye and filled the first view.
    outpost_c(s, (-40, -40), 90, [(-50, -29), (-34, -29), (-18, -29), (-2, -29)], (-24, -44))
    islets(s, [("T_Rock_Fragment_L_B", "X_Crystal_L_A", 34, -44, -96, 180)])
    s.func["alphaSpot"] = {"p": [30, 0, -30], "ring": 14}
    return finish(s, groves=(6, ["X_GlassTree_M_A", "X_GlassTree_M_B", "X_GlassTree_M_C"], BUSH + CRY_S), small=FLOWER[:1], n_small=2)


def crystal_11(spec):
    s = Stage(spec, "Crystal_11")
    s.notes = ["Lilac Ice Fields: broad lilac fields (32-stud tiles) and a cracked-ice bluff (+4); the cathedral spire stands in the cone."]
    nodes = route(s, [(3, 3)])
    m = pathmask(nodes)
    paint(s, 0, 0, 7, 7, "Lilac")
    plateau(s, 4, 4, 6, 6, 8, m, steps=[(4, 5, (1, 0))])
    paint(s, 4, 4, 6, 6, "Cracked")
    s.ground()
    s.borders()
    lay(s, nodes)
    at_cone(s, "X_CathedralSpire_A", 46, 26)
    wpoint(s, -1)
    vista_edge(s, along=30)
    far_chest(s, 50, -40, 270)
    clusters(s, [(-40, -36), (-40, 40)], mid=CRY_M[:1])
    return finish(s, groves=(2, PINE_M, BUSH + CRY_S), small=DRIFT, n_small=3)


def crystal_12(spec):
    s = Stage(spec, "Crystal_12")
    s.notes = ["Echo Canyon: raised shelves (+8) wall the path in; cavern arches span it; the flock nest sits in a side cave."]
    nodes = route(s, [(3, 3)])
    m = pathmask(nodes)
    plateau(s, 0, 1, 1, 6, 8, m, steps=[(2, 3, (-1, 0))])
    plateau(s, 6, 1, 7, 6, 8, m, steps=[(5, 3, (1, 0))])
    paint(s, 0, 1, 1, 6, "Cracked")
    paint(s, 6, 1, 7, 6, "Cracked")
    s.ground()
    s.borders()
    lay(s, nodes)
    hero(s, "X_CavernArch_A", -26, 14, 0)
    wpoint(s, 1)
    vista_edge(s, along=0)
    s.keep.append((48, 0, 26))  # the east vista sits on the +8 shelf: keep drifts and pines off it
    far_chest(s, 48, -48, 270, y=8)
    s.func["flockNest"] = {"p": [-44, 8, -30]}
    for x, z in ((20, -4), (20, 36), (-20, 40), (-30, -30)):
        s.prop("X_CavernWall_A", x, z, 0, solid=True, force=True)
    clusters(s, [(-40, 40), (40, 40)], mid=CRY_M[:1])
    return finish(s, groves=(2, PINE_M, BUSH + CRY_S), small=ICICLE[:1], n_small=3)


def crystal_13(spec):
    s = Stage(spec, "Crystal_13")
    s.notes = ["Mirror Lake: a still lake fills the east of the stage; the lake rim cliffs frame its shore; mist sparkles on the surface."]
    nodes = route(s)
    m = pathmask(nodes)
    s.pool(5, 1, 6, 6)
    paint(s, 4, 0, 7, 7, "Ice")
    s.ground()
    s.borders()
    lay(s, nodes)
    hero(s, "X_MirrorLakeRim_A", 28, -8, 270)
    wpoint(s, -1)
    s.vista("W", along=40, width=32)
    far_chest(s, -50, -50, 90)
    clusters(s, [(-40, -40), (-44, 36)], mid=CRY_M[:1])
    islets(s, [("T_Rock_Fragment_L_A", "X_Crystal_L_B", 96, -34, -18, 270), ("T_Rock_Fragment_S_B", "D_CrystalShards_C", 84, -64, 40, 90)])
    return finish(s, groves=(2, PINE_M, BUSH + CRY_S), small=FLOWER[:1], n_small=2)


def crystal_14(spec):
    s = Stage(spec, "Crystal_14")
    s.notes = ["Hoarfrost Woods: frost pines on a cracked-ice slope; a giant crystal stands in a clearing."]
    nodes = route(s)
    m = pathmask(nodes)
    plateau(s, 0, 0, 2, 7, 8, m, steps=[(3, 4, (-1, 0))])
    paint(s, 0, 0, 2, 7, "Frost")
    s.ground()
    s.borders()
    lay(s, nodes)
    at_cone(s, "X_GlassTree_L_B", 52, -28)
    wpoint(s, 1)
    vista_edge(s, along=0)
    far_chest(s, -50, -48, 90, y=8)
    return finish(s, groves=(9, PINE_L + PINE_M, BUSH + CRY_S), small=DRIFT, n_small=3)


def crystal_15(spec):
    s = Stage(spec, "Crystal_15")
    s.notes = ["Shard Quarry: a quarry pit (-8) cut into the stage with cranes on the lip, mine carts on the floor, the outpost up top."]
    nodes = route(s, [(3, 3)])
    m = pathmask(nodes)
    plateau(s, 5, 4, 6, 6, -8, m, steps=[(5, 5, (-1, 0))])
    paint(s, 4, 4, 6, 6, "Cracked")
    s.ground()
    s.borders()
    lay(s, nodes)
    # 15 off the axis, not 14: the exterior's zfight nudges can shift a path tile 0.05 into the crane's base box
    at_cone(s, "X_QuarryCrane_A", 46, 15)
    wpoint(s, -1)
    vista_edge(s, along=0)
    far_chest(s, -50, -48, 90)
    outpost_c(s, (-40, 34), 90, [(-50, 24), (-30, 24), (-50, 44), (-34, 44)], (-24, 38))
    dress(s, [("X_MineCart_A", 30, 30, 90), ("X_MineCart_B", 42, 42, 0)], force=False, solid=True)
    clusters(s, [(-40, -36)], mid=CRY_M[:1])
    return finish(s, groves=(2, PINE_M, BUSH + CRY_S), small=BOULD, n_small=4)


def crystal_16(spec):
    s = Stage(spec, "Crystal_16")
    s.notes = ["Frostbell Chapel: the chapel crowns a frost ridge (+8) in the cone with bells on the approach."]
    nodes = route(s, [(5, 3), (5, 1), (3, 1)])
    m = pathmask(nodes)
    plateau(s, 2, 3, 4, 4, 8, m)
    paint(s, 2, 3, 4, 4, "Ice")
    s.steps(5, 3, (-1, 0))
    s.ground()
    s.borders()
    lay(s, nodes)
    hero(s, "X_FrostbellChapel_A", -6, 0, 270, y=8)
    wpoint(s, 1)
    vista_edge(s, along=0)
    far_chest(s, -50, 48, 90)
    dress(s, [("X_FrostBell_A", -30, 30), ("X_FrostBell_B", 30, 30), ("X_FrostBell_C", 0, 36)], force=False, solid=True)
    clusters(s, [(-40, 36), (42, 40)], mid=CRY_M[:1])
    step_corner(s)
    return finish(s, groves=(3, PINE_M, BUSH + CRY_S), small=FLOWER[:1], n_small=2)


def crystal_17(spec):
    s = Stage(spec, "Crystal_17")
    s.notes = ["Glacier Stair: a giant stepped glacier (+4, +8, +12) rises across the north, with a glacier step as set-piece."]
    nodes = route(s)
    m = pathmask(nodes)
    plateau(s, 5, 4, 7, 5, 4, m, steps=[(4, 4, (1, 0)), (6, 4, (0, -1))])
    plateau(s, 5, 2, 7, 3, 8, m, steps=[(6, 2, (0, -1))])
    plateau(s, 5, 0, 7, 1, 12, m)
    paint(s, 5, 0, 7, 5, "Ice")
    s.ground()
    s.borders()
    lay(s, nodes)
    at_cone(s, "X_GlacierStep_A", 46, 22)
    wpoint(s, -1)
    vista_edge(s, along=0)
    far_chest(s, -50, -48, 90)
    clusters(s, [(-40, -30), (-40, 36)], mid=CRY_M[:1])
    return finish(s, groves=(3, PINE_M, BUSH + CRY_S), small=DRIFT, n_small=3)


def crystal_18(spec):
    s = Stage(spec, "Crystal_18")
    s.notes = ["Lantern Ice Caves: blue-lit caves; a walk-in geode in the cone, lamps and light pillars lining the path."]
    nodes = route(s)
    m = pathmask(nodes)
    plateau(s, 0, 0, 1, 4, 8, m, steps=[(2, 2, (-1, 0))])
    plateau(s, 6, 3, 7, 7, 8, m, steps=[(5, 5, (1, 0))])
    paint(s, 0, 0, 1, 4, "Ice")
    paint(s, 6, 3, 7, 7, "Ice")
    s.ground()
    s.borders()
    lay(s, nodes)
    at_cone(s, "X_Crystal_XL_B", 46, 26)
    wpoint(s, -1)
    vista_edge(s, along=0)
    far_chest(s, -50, -48, 90, y=8)
    lamps(s, [(-14, 30), (14, 30), (-14, 0), (14, 0), (-14, -30), (14, -30)], "X_CrystalLamp_C")
    clusters(s, [(-44, 20), (44, -20)], mid=CRY_M[:1])
    return finish(s, groves=(2, PINE_M, BUSH + CRY_S), small=FLOWER[:1], n_small=2)


def crystal_19(spec):
    s = Stage(spec, "Crystal_19")
    s.notes = ["Starfrost Ridge: the path runs a raised ridge (+8) strung with prism pillars and star sparkles."]
    nodes = route(s, [(3, 3)])
    m = pathmask(nodes)
    plateau(s, 5, 1, 7, 6, 8, m, steps=[(4, 4, (1, 0))])
    paint(s, 5, 1, 7, 6, "Lilac")
    s.ground()
    s.borders()
    lay(s, nodes)
    at_cone(s, "X_PrismPillar_B", 46, 14)
    wpoint(s, 1)
    vista_edge(s, along=0)
    far_chest(s, -50, -48, 90)
    dress(s, [("X_StarSparkle_A", 20, 20), ("X_StarSparkle_B", -20, -20), ("X_StarSparkle_C", 30, -30)], force=False)
    clusters(s, [(-40, 36), (42, -36)], mid=CRY_M[:1])
    return finish(s, groves=(2, PINE_M, BUSH + CRY_S), small=FLOWER[:1], n_small=2)


def crystal_20(spec):
    """Summit over cells (2,1) and (2,2): the stage origin is the centre of (2,1); (2,2) is z = +64..+192."""
    s = Stage(spec, "Crystal_20")
    s.notes = ["Glass Crown: the crown stands over cell (2,1); an octagonal ice room opens through four arches (the east one faces the gate).",
               "Altar and chest in the room. The plaza in cell (2,2) holds the outpost, the Alpha ring, the flock nest and a glider pad facing east.",
               "The crown pieces here are landmarkAssembly references for previews and validation; Islands.Crystal.Landmark is built from the assembly."]
    s.outer = set()
    plazas = {"Ice": {(i, j) for i in range(2, 6) for j in range(8, 12)}, "Lilac": {(i, j) for i in range(0, 8) for j in (3, 4)}}
    for i in range(8):
        for j in range(16):
            x, z = -56 + 16 * i, -56 + 16 * j
            if abs(x) <= 32 and abs(z) <= 32:
                continue
            fam = "Ice" if (i, j) in plazas["Ice"] else "Lilac" if (i in (0, 7) and j > 4 and j % 3 == 0) else "Frost"
            if (i + j) % 7 == 0:
                fam = "Cracked"
            s.add(f"X_Ground_{fam}_16_{'ABC'[(i + 2 * j) % 3]}", x, -4, z, 90 * ((i + j) % 4), cls="ground")
    s.add("X_CrownFloor_A", 0, -4, 0, 0, cls="ground")
    s.slab([0, -2, 64], [128, 4, 256], "ground", "floor, both cells")
    a = json.load(open(os.path.join(REPO, "assets", "kit", "assemblies", "L_GlassCrown.json")))
    for p in a["pieces"]:
        if p["kit"].endswith("_Far"):
            continue
        if p["kit"].endswith("_Arch"):
            for yw in (0, 90, 180, 270):
                s.add(p["kit"], 0, 0, 0, yw, cls="landmark", landmarkAssembly=True)
        else:
            s.add(p["kit"], 0, 0, 0, 0, cls="landmark", role="setPiece" if p["kit"].endswith("_Base") else None, landmarkAssembly=True)
    for (cx, cz) in ((13.4, 13.4), (-13.4, 13.4), (13.4, -13.4), (-13.4, -13.4)):
        s.slab([cx, 19, cz], [15, 38, 15], "prop", "crown leg")
    s.slab([0, 31, 0], [49, 14, 49], "prop", "crown circlet")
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
    for x in (32, 16):
        s.add("T_Path_Straight_B", x, 0, 0, 90, cls="path")
    s.rects.append((8, -8, 56, 8))
    s.keep += [(0, 0, 40)]
    s.prop("O_EggAltar_A", 0, 0, 90, col="foot", force=True, role="eggAltar")
    s.func["eggAltar"] = {"p": [0, 0, 0], "yaw": 90, "eggId": s.st.get("eggId")}
    s.chest(-12, -12, 180)
    s.func["gliderPad"] = {"p": [44, 0, 168], "yaw": 270, "to": "Storm_01"}
    # pass 11 island11: the island portal, clear of the crystal by the old glider pad (replaces the glider)
    s.func["islandPortal"] = {"p": [44, 0, 142], "yaw": 0, "to": "Storm_01"}
    s.prop("O_GliderPad_A", 44, 168, 270, solid=False, force=True, cls="func", role="gliderPad")
    s.occ += [(44, 168, 9)]
    s.keep += [(0, 128, 16)]
    s.outpost((-40, 160), 90, [(-48, 114), (-32, 114), (-48, 130), (-32, 130)], altar_xz=(-24, 160), altar_yaw=90, stand_yaw=90)
    s.func["alphaSpot"] = {"p": [0, 0, 128], "ring": 18}
    s.func["flockNest"] = {"p": [-40, 0, 64]}
    s.func["summit"] = {"badge": "SummitCrystal", "p": [0, 0, 128]}
    s.waypoint(44, 128)
    s.keep.append((44, 128, 13))
    s.func["vista"] = {"edge": "S", "c": [0, 0, 180], "size": [40, 3, 24], "maxHeight": 3}
    for k, x, z in (("X_Crystal_L_A", -52, 90), ("X_Crystal_L_B", -52, 176), ("X_Crystal_L_A", 40, 174),
                    ("X_Crystal_L_B", -50, 30), ("X_Crystal_L_A", 30, -52), ("X_Crystal_L_B", -30, -52)):
        if neon_ok(s, k):
            s.prop(k, x, z, solid=None, force=True)
    lamps(s, [(-12, 104), (12, 104), (-12, 152), (12, 152)], "X_CrystalLamp_B")
    for along in range(-56, 57, 16):
        if abs(along) > 8:
            s.add("T_Rim_Parapet_16_A", along, 0, -63, 0, cls="border")
        if abs(along) > 24:
            s.add("T_Rim_Parapet_16_C", along, 0, 191, 180, cls="border")
    for z in range(-56, 185, 16):
        s.add("T_Rim_Parapet_16_A", -63, 0, z, 90, cls="border")
        if z > 64:
            s.add("T_Rim_Parapet_16_C", 63, 0, z, 270, cls="border")
    s.scatter(CRY_S + BUSH + BOULD, 14, region=(-60, 60, 60, 190), spacing=3)
    s.scatter(CRY_S + BUSH, 8, region=(-60, -60, 60, 60), spacing=3)
    s.gate_funcs()
    s.func["spawnZones"] = [{"p": [0, 0, 124], "size": [104, 12, 100]}]
    s.func["stageZone"] = {"p": [0, -10, 64], "size": [112, 60, 240]}
    return s


# ---------------------------------------------------------------------------------------------------------------------
def massif(s: Stage):
    """Massif cell: 2 x 2 masses at the quarter levels, cliffs up to higher neighbours, crystal spires and a pine wood."""
    th = s.theme
    L = s.levels
    for qi in (0, 1):
        for qj in (0, 1):
            top = L[qi * 4][qj * 4]
            hb = th["massif_border"]["low"]
            k = th["massif_mass"]["low"][(qi + 2 * qj + s.cell[0]) % 2]
            s.add(k, -32 + 64 * qi, top - hb - s.floor, -32 + 64 * qj, 90 * ((qi * 3 + qj + s.cell[1]) % 4), solid=True, cls="massif")
    for e in "NSWE":
        wf = 8 if (s.cell == (2, 3) and e == "N") else None
        s.wall(e, waterfall_at=wf)
        if wf is not None:
            lv = s.spec.neighbour_levels(s.cell, e)[0]
            s.falls(8, lv - s.floor, -60, 180, lv - L[4][0] + 8, wide=True, cls="border", note="Frozen falls (upper)")
    spires = CRY_L + PINE_L + CRY_M
    n = 0
    for _ in range(90):
        if n >= 6:
            break
        x, z = [round(float(v)) for v in s.rng.uniform(-50, 50, 2)]
        qi, qj = int(x > 0), int(z > 0)
        if abs(x) < 6 or abs(z) < 6 or abs(x) > 54 or abs(z) > 54:
            continue
        if any(abs(x - ox) < 12 and abs(z - oz) < 12 for ox, oz, _r in s.occ):
            continue
        mass = next(p for p in s.pieces if p.get("class") == "massif" and (p["p"][0] > 0) == (x > 0) and (p["p"][2] > 0) == (z > 0))
        y = surface_y(mass, x, z)
        if y is None:
            continue
        s.add(spires[n % len(spires)], x, y, z, 90 * (n % 4), cls="L")
        s.occ.append((x, z, 8))
        n += 1
