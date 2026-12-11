"""Terrain v3 helpers: island-shell pieces authored natively at the T tier (1 stud per voxel) and the 32-stud ground tile.
Every function paints straight onto the def's own grid (no coarse/fine split, so no bevel: the chunky stepped outline IS the
tier). Colour work still uses the shared role painters of _helpers_terrain."""
from __future__ import annotations

import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from voxkit import noise  # noqa: E402
from voxkit.grid import VoxelGrid  # noqa: E402
from _helpers_terrain import (GRASS, build_ground, grass_flecks, grass_top_and_drips, hanging_tips, moss_drips,  # noqa: E402
                              mound, quantise, rock_flecks, solid_inner_cliff, solid_outer, strata_from_bottom,
                              strata_from_top, top_faces_light, window, _lumps, path_mask, pool_mask, build_water)

PAL4 = ["meadow", "candy", "crystal", "storm"]


# ---- tall cliffs (H32, H48) and terraces (+8, +12) --------------------------------------------------------------------
def tall_spec(H: int):
    """Wall of H studs, 8 deep: grass lip, N rock courses that each sit further back (a stepped overhang, one stratum
    each), a flush plinth foot. Returns face offsets P[t] (t = rows below the top) and the course row ranges."""
    if H == 24:  # same profile as the 0.5-stud T_Cliff_Straight_H24 (depth 6), so the 64-wide piece joins it
        offs = [1, 3, 3]
        lip, foot = 2, 2
        n = 3
        rows = H - lip - foot
        hs = [rows // n] * n
        hs[-1] += rows - sum(hs)
        courses, t = [], lip
        for h in hs:
            courses.append((t, t + h))
            t += h
        P = np.zeros(H, int)
        for (a, b), o in zip(courses, offs):
            P[a:b] = o
        return dict(depth=6, lip=lip, foot=foot, courses=courses, P=P, offs=offs)
    offs = {32: [1, 2, 4, 5], 48: [1, 2, 3, 4, 5, 5]}[H]
    lip, foot = 2, 3
    n = len(offs)
    rows = H - lip - foot
    hs = [rows // n] * n
    hs[-1] += rows - sum(hs)
    courses, t = [], lip
    for h in hs:
        courses.append((t, t + h))
        t += h
    P = np.zeros(H, int)
    for (a, b), o in zip(courses, offs):
        P[a:b] = o
    return dict(depth=8, lip=lip, foot=foot, courses=courses, P=P, offs=offs)


def course_faces_v3(W, H, spec, seed, p_deeper, p_proud, seg=(3, 6)):
    """(W, H) face offsets: canonical profile plus runs 3 to 6 studs wide one stud deeper (notch) or proud (buttress), chosen
    per course. Both ends stay canonical so corners and neighbours join."""
    P, depth = spec["P"], spec["depth"]
    F = np.broadcast_to(P[None, :], (W, H)).copy()
    rng = np.random.default_rng(seed)
    for (a, b), base in zip(spec["courses"], spec["offs"]):
        x = 1
        while x < W - 1:
            w = int(rng.integers(seg[0], seg[1] + 1))
            r = rng.random()
            d = 0
            if r < p_deeper and base + 1 <= depth - 2:
                d = 1
            elif r > 1 - p_proud and base >= 1:
                d = -1
            F[x:min(x + w, W - 1), a:b] = base + d
            x += w
    return F


TALL_ROLES = ["stone", "rock", "stone", "rock", "rock.shade", "rock"]


def build_tall_cliff(g: VoxelGrid, ctx, kind: str, H: int, seg=(3, 6)):
    var = ctx.params.get("variant", "A")
    spec = tall_spec(H)
    P, depth = spec["P"], spec["depth"]
    W, Hc, D = g.shape
    if kind == "straight":
        F = course_faces_v3(W, Hc, spec, ctx.seed, *({"A": (0.3, 0.2), "B": (0.42, 0.3), "C": (0.34, 0.26), "D": (0.26, 0.34)}[var]), seg=seg)
        t = Hc - 1 - np.arange(Hc)
        s = np.arange(D)[None, None, :] >= F[:, t][:, :, None]
    elif kind == "outer":
        s = solid_outer(W, Hc, D, P, chamfer=2 if var == "A" else 1)
    else:
        s = solid_inner_cliff(W, Hc, D, P, depth, depth, D - depth)
    g.fill(s, "rock")
    grass_top_and_drips(g, Hc - 1, 4, 0.55, ctx.seed)
    bands = [(spec["lip"], "soil")]
    for i, (a, b) in enumerate(spec["courses"]):
        bands.append((b, TALL_ROLES[i % len(TALL_ROLES)]))
    bands.append((Hc, "rock.shade"))
    wander = np.round((noise.value2d(W, D, 9.0, ctx.seed + 61, period=W) - 0.5) * 3.0).astype(int)
    strata_from_top(g, Hc, bands, seed=ctx.seed, dither=0.6, wander=wander)
    rock_flecks(g, seed=ctx.seed)
    top_faces_light(g, seed=ctx.seed, chance=0.3)
    foot_m = g.solid & (g.Y < spec["foot"]) & ~g.is_any(*GRASS)
    g.fill(foot_m, "rock.shade")
    g.speckle(foot_m & g.is_("rock.shade"), "rock", 0.18, seed=ctx.seed + 8)
    moss_drips(g, ctx.seed, chance=0.018, length=(3, 8))
    grass_flecks(g, period=W, seed=ctx.seed)


TERRACE_P = {8: [3, 3, 2, 2, 1, 1, 0, 0], 12: [5, 4, 4, 3, 3, 2, 2, 1, 1, 0, 0, 0]}


def terrace_faces(W: int, H: int, var: str, seed: int):
    """Irregular terrace face for the straight: per run of 3 to 6 studs the bank steps are shifted up or down a row, set back
    or forward a stud, and about half the runs carry a grass lip (the top row sticks out one stud past the row beneath).
    Both ends and the foot stay canonical, so corners and neighbours join."""
    P = np.array(TERRACE_P[H], int)
    F = np.broadcast_to(P[None, :], (W, H)).copy()
    rng = np.random.default_rng(seed)
    x = 1
    while x < W - 1:
        w = int(rng.integers(3, 7))
        dl = int(rng.integers(-1, 2))
        dz = int(rng.choice([-1, 0, 0, 1] if var == "A" else [-1, 0, 1, 1]))
        idx = np.clip(np.arange(H) + dl, 0, H - 1)
        Fr = np.clip(P[idx] + dz, 0, 6)
        if rng.random() < 0.55:
            Fr[0] = max(0, Fr[1] - 1)
        Fr[-1] = 0
        F[x:min(x + w, W - 1)] = Fr[None, :]
        x += w
    return F


def terrace_solid(kind: str, H: int, var: str, W: int, D: int, seed: int = 0, natural: bool = True):
    """Terrace bank: the face runs back from the foot (z = 0, flush) to the top lip, one stud of setback per two rows, so a
    +8 or +12 rise reads as a stepped grass bank (not a wall). The straight is irregular (terrace_faces); corners are
    canonical."""
    P = np.array(TERRACE_P[H], int)
    if kind == "straight":
        t = H - 1 - np.arange(H)
        if natural:
            F = terrace_faces(W, H, var, seed)
            return np.arange(D)[None, None, :] >= F[:, t][:, :, None]
        return np.arange(D)[None, None, :] >= np.broadcast_to(P[t][None, :], (W, H))[:, :, None]
    if kind == "outer":
        return solid_outer(W, H, D, P, chamfer=0)
    return solid_inner_cliff(W, H, D, P, D // 2, D // 2, D // 2)


def build_terrace(g: VoxelGrid, ctx, kind: str, H: int):
    var = ctx.params.get("variant", "A")
    W, Hc, D = g.shape
    s = terrace_solid(kind, H, var, W, D, seed=ctx.seed)
    g.fill(s, "rock")
    g.grass_cap("grass", depth=1, drip=2, drip_chance=0.55 if var == "A" else 0.8, under=("rock",), period=W)
    strata_from_top(g, Hc, [(2, "soil"), (H // 2 + 1, "stone"), (10 ** 4, "rock")], seed=ctx.seed, dither=1.0,
                    wander=np.round((noise.value2d(W, D, 6.0, ctx.seed + 7, period=W) - 0.5) * 3).astype(int))
    rock_flecks(g, seed=ctx.seed)
    side = g.exposed_side() & g.is_any("rock", "stone", "soil")
    g.speckle(side, "stone.light", 0.06, seed=ctx.seed + 3)
    top = g.exposed_top() & g.is_any(*GRASS)
    g.patches(top, "grass.light", scale=7, threshold=0.6, period=W, seed=ctx.seed % 41)
    moss_drips(g, ctx.seed, chance=0.02, length=(1, 3))


def build_waterfall_lip(g: VoxelGrid, ctx, H: int = 8, chan: int = 8):
    """Terrace bank (straight) with an 8-stud channel in the top; water enters from +Z, spills over the lip and runs down the
    bank steps as a one-stud sheet, white foam where it meets the foot. The channel width matches T_Stream_Straight."""
    var = ctx.params.get("variant", "A")
    W, Hc, D = g.shape
    P = np.array(TERRACE_P[H], int)
    s = terrace_solid("straight", H, var, W, D, natural=False)
    g.fill(s, "rock")
    cx0, cx1 = (W - chan) // 2, (W + chan) // 2
    # water sheet: the top solid cell of every column over the channel, from the foot to the back
    top_y = np.where(s.any(axis=1), Hc - 1 - np.argmax(s[:, ::-1, :], axis=1), -1)  # (x, z)
    water = np.zeros(g.shape, bool)
    for x in range(cx0, cx1):
        for z in range(D):
            y = top_y[x, z]
            if y >= 0:
                water[x, y, z] = True
    g.grass_cap("grass", depth=1, drip=1, drip_chance=0.5, under=("rock",), period=W)
    g.fill(water, "water")
    # banks of the channel stay grass; foam at the foot of the fall
    foam = water & (g.Z <= 1)
    g.fill(foam, "snow")
    strata_from_top(g, Hc, [(2, "soil"), (H // 2 + 1, "stone"), (10 ** 4, "rock")], seed=ctx.seed,
                    dither=0.5, exclude=GRASS + ("water", "snow"))
    rock_flecks(g, seed=ctx.seed)
    if var == "B":
        g.speckle(g.is_("grass") & g.exposed_top(), "grass.light", 0.05, seed=3)


# ---- massif masses and underside chunks -----------------------------------------------------------------------------------
MASS = {64: dict(H=48, hb={"A": 16, "B": 16, "C": 28, "D": 28}, top=44),
        96: dict(H=64, hb={"A": 20, "B": 20, "C": 36, "D": 36}, top=60)}


def build_mass(g: VoxelGrid, ctx, S: int):
    """Large island-shell mass, S x S studs on a 1-stud lattice: rolling base hills, plus rotated, eroded mesa masses at
    different heights with one or two stepped skirts, and stone outcrops. The height on the border is exactly hb (16 or 28
    for S 64; 20 or 36 for S 96): masses of the same class (A, B | C, D) meet flush, different classes meet with a
    cliff step (use T_Cliff_Straight_H8/H16/H24 or H32 along the join)."""
    var = ctx.params.get("variant", "A")
    cfg = MASS[S]
    rng = np.random.default_rng(ctx.seed)
    W, H, D = g.shape
    hb, top = cfg["hb"][var], cfg["top"]
    k = S / 32.0
    X = np.arange(W)[:, None] + 0.5
    Z = np.arange(D)[None, :] + 0.5
    win = window(W, D, 6.0 * k)
    # rolling base: lumps lifted to at most a third of the range, 2-stud steps
    base = hb + np.floor(_lumps(W, D, rng, int(3 * k)) * (top - hb) * 0.33 / 2.0 + 0.5).astype(int) * 2
    h = np.where(win > 0.99, base, hb)
    rough = noise.value2d(W, D, 6.0, ctx.seed + 11)
    nmass = int(3 * k) + {"A": 0, "B": 1, "C": 0, "D": 1}[var]
    for i in range(nmass):
        cx, cz = rng.uniform(0.22, 0.78) * W, rng.uniform(0.22, 0.78) * D
        th = rng.uniform(0, np.pi)
        rx, rz = rng.uniform(5.0, 8.5) * k * 0.8, rng.uniform(3.5, 6.0) * k * 0.8
        topk = int(hb + (top - hb) * rng.uniform(0.5, 1.0)) if i else top
        u = (X - cx) * np.cos(th) + (Z - cz) * np.sin(th)
        v = -(X - cx) * np.sin(th) + (Z - cz) * np.cos(th)
        d = (np.abs(u / rx) ** 2.6 + np.abs(v / rz) ** 2.6) ** (1 / 2.6) * (1.0 + (rough - 0.5) * 0.45)
        sk1, sk2 = rng.uniform(1.25, 1.5), rng.uniform(1.6, 1.95)
        sd = max(4, int(round(5 * np.sqrt(k))))
        hk = np.where(d < 1, topk, np.where(d < sk1, topk - sd, np.where(d < sk2, topk - 2 * sd, 0)))
        h = np.maximum(h, hk)
    h = np.where(win > 0.99, np.clip(h, hb, top), hb)
    out = np.zeros((W, D), bool)
    add = np.zeros((W, D), int)
    n_out, tries = int(2 * k) + 1, 0
    while n_out > 0 and tries < 300:
        tries += 1
        x0, z0 = int(rng.integers(int(8 * k), W - int(11 * k))), int(rng.integers(int(8 * k), D - int(11 * k)))
        if h[x0 + 1, z0 + 1] < hb + 0.25 * (top - hb):
            continue
        w, d_ = int(rng.integers(3, 6)), int(rng.integers(3, 6))
        hh = int(rng.integers(3, 6))
        basey = int(h[x0:x0 + w, z0:z0 + d_].max())
        out[x0:x0 + w, z0:z0 + d_] = True
        add[x0:x0 + w, z0:z0 + d_] = basey + hh - h[x0:x0 + w, z0:z0 + d_]
        out[x0 + 1:x0 + w - 1, z0 + 1:z0 + d_ - 1] = True
        add[x0 + 1:x0 + w - 1, z0 + 1:z0 + d_ - 1] += 2
        n_out -= 1
    h2 = h + np.where(out, add, 0)
    Y = np.arange(H)[None, :, None]
    g.fill(Y < np.clip(h2, 1, H)[:, None, :], "rock")
    outm = out[:, None, :] & (Y >= h[:, None, :])
    g.fill(outm, "stone")
    g.grass_cap("grass", depth=1, drip=2, drip_chance=0.5, under=("rock",), period=W)
    strata_from_bottom(g, 0, [(10, "rock.shade"), (26, "rock"), (46, "stone"), (10 ** 4, "rock")], seed=ctx.seed, dither=0.8)
    g.fill(outm & g.solid & ~g.is_any(*GRASS), "stone")
    rock_flecks(g, seed=ctx.seed)
    top_faces_light(g, seed=ctx.seed, chance=0.3)
    grass_flecks(g, period=W, seed=ctx.seed)
    moss_drips(g, ctx.seed, chance=0.006, length=(2, 5))


def build_underside_big(g: VoxelGrid, ctx, S: int, depth: int):
    """Hanging underside chunk, S x S studs, `depth` studs deep (T tier: stepped in 4, 6 or 8-stud rises). The wall is depth/3
    deep on all four borders, so equal-depth chunks meet exactly (a shallower chunk beside a deeper one makes a step);
    the interior is a contoured, stepped mound with stalactites. Top closed. Rim chunks sit 8 studs inside the lip of
    T_Ground_Edge_* (its taper ends 8 studs back)."""
    var = ctx.params.get("variant", "A")
    W, H, D = g.shape
    hb = depth // 3
    step = {48: 8, 96: 12, 144: 16}[depth]
    s = mound(W, D, ctx.seed, var, soft=S * 0.45)
    for _ in range(3):  # smooth the contour so the 1-stud lattice gives few, broad steps (fewer triangles)
        p = np.pad(s, 2, mode="edge")
        s = sum(p[2 + i:2 + i + W, 2 + j:2 + j + D] for i in (-2, 0, 2) for j in (-2, 0, 2)) / 9.0
    s = s * window(W, D, S * 0.3)
    h = np.clip(quantise(hb + (depth - hb) * s, hb, step), hb, depth)
    Y = np.arange(H)[None, :, None]
    g.fill(Y >= (H - h)[:, None, :], "rock")
    rng = np.random.default_rng(ctx.seed)
    hanging_tips(g, H, h, rng, count={"A": 3, "B": 4, "C": 3, "D": 4}[var] * (S // 64), margin=S // 8,
                 length=(4, 4 + depth // 6))
    bands = [(3, "soil"), (10, "stone"), (depth - 14, "rock"), (depth, "rock.shade")]
    strata_from_top(g, H, bands, seed=ctx.seed, dither=0.7)
    rock_flecks(g, seed=ctx.seed)
    top_faces_light(g, seed=ctx.seed, chance=0.3)


def build_keel(g: VoxelGrid, ctx):
    """Deep centre keel: a 56-stud top (sits under the deepest underside chunks) narrowing in 8-stud steps to a point 100+
    studs down, with a ring of satellite stalactites. Variants change the taper and crowding."""
    var = ctx.params.get("variant", "A")
    W, H, D = g.shape
    rng = np.random.default_rng(ctx.seed)
    X = np.arange(W)[:, None] + 0.5 - W / 2
    Z = np.arange(D)[None, :] + 0.5 - D / 2
    r = np.maximum(np.abs(X), np.abs(Z)) + 0.45 * np.minimum(np.abs(X), np.abs(Z))
    R = 29.0
    p = {"A": 1.2, "B": 1.8, "C": 0.9}[var]
    d = np.where(r < R, (H - 2) * np.clip(1 - r / R, 0, 1) ** p, 0)
    d = np.maximum(d, np.where(r < R, 8, 0))
    for _ in range({"A": 3, "B": 3, "C": 4}[var]):
        a = rng.uniform(0, 2 * np.pi)
        rad = rng.uniform(12, 22)
        cx, cz = rad * np.cos(a), rad * np.sin(a)
        Ri = rng.uniform(7, 11)
        di = rng.uniform(0.3, 0.6) * H
        ri = np.maximum(np.abs(X - cx), np.abs(Z - cz)) + 0.45 * np.minimum(np.abs(X - cx), np.abs(Z - cz))
        d = np.maximum(d, np.where(ri < Ri, di * np.clip(1 - ri / Ri, 0, 1) ** 1.1, 0))
    d = np.clip(np.round(d / 8.0) * 8, 0, H).astype(int)
    d = np.where(r < R, np.maximum(d, 8), d)
    Y = np.arange(H)[None, :, None]
    g.fill(Y >= (H - d)[:, None, :], "rock")
    strata_from_top(g, H, [(3, "soil"), (10, "stone"), (H - 30, "rock"), (H, "rock.shade")], seed=ctx.seed, dither=0.7)
    rock_flecks(g, seed=ctx.seed)
    top_faces_light(g, seed=ctx.seed, chance=0.3)


# ---- rope walkway -------------------------------------------------------------------------------------------------------
def build_rope_bridge(g: VoxelGrid, ctx):
    """Natural rope and plank walkway, 32 studs long (X) and 6 wide, on the 0.5-stud grid. Two bark end posts, a plank deck
    sagging two studs at mid-span on two rope stringers, hand ropes with hangers. Variant B has missing planks and moss."""
    var = ctx.params.get("variant", "A")
    W, H, D = g.shape
    rng = np.random.default_rng(ctx.seed)
    x = np.arange(W)
    sag = np.round(4 * (1 - ((x - (W - 1) / 2) / ((W - 1) / 2)) ** 2)).astype(int)
    deck_y = 18 - sag  # top of the planks (fine rows), ground_y 18 at the ends
    z0, z1 = 3, D - 3  # deck width (fine)
    # planks: 3 voxels long, 1 gap
    k = 0
    for x0 in range(2, W - 2, 4):
        if var == "B" and rng.random() < 0.14 and 8 < x0 < W - 10:
            continue
        for xx in range(x0, min(x0 + 3, W - 2)):
            for zz in range(z0, z1):
                g.set(xx, deck_y[xx] - 1, zz, "wood" if (k % 3) else "wood.light")
        k += 1
    # stringers under the deck
    for xx in range(2, W - 2):
        for zz in (z0 + 1, z1 - 2):
            g.set(xx, deck_y[xx] - 2, zz, "path")
    # hand ropes with hangers
    for xx in range(1, W - 1):
        for zz in (z0 - 1, z1):
            g.set(xx, deck_y[xx] + 5, zz, "path")
            if xx % 8 == 2:
                for yy in range(deck_y[xx] - 1, deck_y[xx] + 5):
                    g.set(xx, yy, zz, "path")
    # end posts
    for xx0 in (0, W - 3):
        g.box(xx0, 8, z0 - 2, xx0 + 3, 24, z0 + 1, "bark")
        g.box(xx0, 8, z1 - 1, xx0 + 3, 24, z1 + 2, "bark")
        g.box(xx0, 8, z0 - 2, xx0 + 3, 10, z1 + 2, "bark.shade")
    g.box(0, 16, z0 - 1, 3, 18, z1 + 1, "wood")
    g.box(W - 3, 16, z0 - 1, W, 18, z1 + 1, "wood")
    g.speckle(g.is_("bark"), "bark.shade", 0.12, seed=2)
    if var == "B":
        g.speckle(g.is_any("wood", "bark", "path") & g.exposed_top(), "grass.shade", 0.14, seed=4)


# ---- 32-stud ground tile, stream end ----------------------------------------------------------------------------------------
def build_ground32(g: VoxelGrid, ctx, bumps=0, flowers=0, tone="mixed", clusters=0):
    """T_Ground_Flat_32 body: same dressing as T_Ground_Flat on a 64 x 64 (fine) tile."""
    build_ground(g, ctx, bumps=bumps, flowers=flowers, tone=tone, clusters=clusters)


def build_stream_end_pool(g: VoxelGrid, ctx):
    var = ctx.params.get("variant", "A")
    m = pool_mask("edge", g.W, var) | path_mask("NS", g.W, "A" if var == "A" else "B", ctx.seed)
    build_water(g, ctx, m, var)


def build_waterfall_wide(g: VoxelGrid, ctx, H: int):
    """16-stud-wide waterfall, H studs high, 8 deep, 1-stud tier. A rock back wall (3 thick) and 2-stud cheeks frame a 12-stud
    sheet of water that kicks out over rock ledges (2 per 16 studs of height, each jutting 2 to 5 studs), runs along each
    ledge top, drops again, and plunges into a foam-edged pool at the foot. The channel matches T_Waterfall_Wide_Lip.
    Variants A and B use different ledge rhythms. Water is a Glass part."""
    var = ctx.params.get("variant", "A")
    W, Hc, D = g.shape
    X, Y, Z = g.X, g.Y, g.Z
    cheek = 2
    back = Z >= D - 3
    cheeks = ((X < cheek) | (X >= W - cheek)) & (Z >= 1)
    g.fill(back | cheeks, "rock")
    n = {16: 2, 32: 4, 48: 6}[H]
    outs_all = {"A": [2, 3, 4, 3, 4, 5], "B": [3, 2, 4, 5, 3, 4]}[var]
    tops = [int(round(H - 4 - k * (H - 10) / max(1, n - 1))) if n > 1 else H // 2 for k in range(n)]
    water = np.zeros(g.shape, bool)
    prev_z = D - 4
    y_hi = H
    xs = slice(cheek, W - cheek)
    for k, ty in enumerate(tops):
        out = outs_all[k % len(outs_all)]
        zf = D - 3 - out
        water[xs, ty:y_hi, prev_z] = True            # the sheet above this ledge
        g.box(1, ty - 3, zf, W - 1, ty, D - 3, "rock")  # the ledge
        g.paint(g.exposed_top() & (Y == ty - 1) & (Z >= zf) & (Z < D - 3), "stone.light")
        water[xs, ty, zf:prev_z + 1] = True           # water running out along the ledge top
        prev_z = zf - 1
        y_hi = ty
    water[xs, 3:y_hi, max(prev_z, 0)] = True
    # plunge pool and foam
    g.box(1, 0, 0, W - 1, 3, D - 3, "rock.shade")
    water[xs, 3, 0:max(prev_z, 0) + 1] = True
    g.fill(water, "water")
    g.fill((Y == 3) & (Z <= 1) & (X >= cheek) & (X < W - cheek) & water, "snow")
    g.fill(water & (Y == 3) & (Z == max(prev_z, 0)), "snow")
    # rock colour: bands up the wall, then moss and a grass cap on the cheeks
    bands = [(8, "rock.shade"), (H // 3 + 6, "rock"), (2 * H // 3 + 6, "stone"), (10 ** 4, "rock")]
    strata_from_bottom(g, 0, bands, exclude=GRASS + ("water", "snow", "stone.light"), seed=ctx.seed, dither=0.6)
    rock_flecks(g, seed=ctx.seed)
    g.fill(cheeks & (Y >= Hc - 2), "grass")
    g.fill(back & (Y >= Hc - 2) & (Z >= D - 3), "grass.shade")
    moss_drips(g, ctx.seed, chance=0.015, length=(2, 5))
