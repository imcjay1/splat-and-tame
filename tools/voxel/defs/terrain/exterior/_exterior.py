"""Floating island exterior kit (rock1): perimeter cliffs, turf lips, hanging undersides, hero pinnacles, stalactites,
floating fragments and per-island hanging dressing. One set of shapes for all four islands, skinned by the palettes
(grass = turf, pink icing, snow or storm turf; rock and stone = the island's stone), plus a few family dressings
(roots, icicles, candy drips, storm slate) that the composer picks per island.

Frames (piece-local, front = -Z as everywhere in the kit; n = outward distance from the face plane, + is out):
- Rim cliff T_Rock_Cliff_<W>_H<h>: W x h x 20 studs. The face plane is 8 studs behind the front of the grid (z = 8),
  so buttresses jut up to 8 studs and the rock runs 12 studs back under the ground. Place the face plane on the cell
  boundary with the top 0.5 below the floor (composer: shell.Shell.exterior_rim). Columns more than 1 stud behind the
  plane stop TRIM studs below the top, under the 4-stud ground tiles, so nothing is coplanar with a ground top.
- Corner out T_Rock_CornerOut_H<h>: 24 x 24; the island corner is 8 studs in from the -X and -Z sides; its face is a
  rounded bulge that covers the square corner (straights attach 16 studs from the corner point on both faces).
- Corner in T_Rock_CornerIn_H<h>: 28 x 28; the inside corner is 16 studs in from -X and -Z; a filleted cove (straights
  attach 16 studs from the corner on both faces).
- Lip T_Rock_Lip_<W>, T_Rock_LipOut, T_Rock_LipIn (0.5-stud tier): a turf roll 6 studs tall whose top is 6 above the
  pivot. Place the top 1 above the floor (pivot y = floor - 5): the mat (0.5 thick, so its underside clears the
  ground top) runs 4 studs back, the roll overhangs the face plane by 1.5 to 3 studs and hangs 2 down, with drips down the cliff.
- Under-rim lobe T_Rock_UnderRim_64_H<h>, T_Rock_UnderRimOut_H<h>: 64 (or 72) wide, 72 deep (n = +8 .. -64), h deep;
  hangs from a cliff's bottom and curves in under the island to the core.
- Core masses T_Rock_Core_{Centre,EdgeA,EdgeB,Corner}: 128 x 128 cells of one island-wide inverted dome, deepest at
  the island centre; the composer turns them into place (shell.CORE_TYPES).
"""
from __future__ import annotations

import math
import os
import sys

import numpy as np

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(_HERE))  # the terrain group's shared painters
from voxkit import noise  # noqa: E402
from voxkit.grid import VoxelGrid  # noqa: E402
from _helpers_terrain import GRASS, rock_flecks, smoothstep, top_faces_light  # noqa: E402

PAL4 = ["meadow", "candy", "crystal", "storm"]


def island_palettes(family: str) -> list[str]:
    """The ten stage palettes of one island (family dressings use roles the family base palettes lack: ice, glass,
    choc ...)."""
    return [f"{family}_{a}{b}" for a in "abcde" for b in ("", "b")]
JUT, BACK = 8, 12
DEPTH = JUT + BACK
TRIM = 5
CORE_DEPTH = {"edge": 40, "centre": 130}   # island-wide dome: depth below the core top at the core rim and centre
CORE_HALF = 256                            # the core covers the island interior inside the 64-stud rim ring
DOME_M = 2.2                               # dome plan norm: near-round contours (a squarer norm drew square frames)


# ---- small field tools -------------------------------------------------------------------------------------------
def field(L: int, H: int, sx: float, sy: float, seed: int, octaves: int = 2) -> np.ndarray:
    """Smooth value noise in [0, 1] over (L, H) with feature sizes sx along and sy up (anisotropic)."""
    rows = int(math.ceil(H * sx / sy)) + 2
    n = noise.value2d(L, rows, sx, seed, octaves=octaves)
    yy = np.arange(H) * sx / sy
    i0 = np.floor(yy).astype(int)
    t = (yy - i0)[None, :]
    return n[:, i0] * (1 - t) + n[:, np.minimum(i0 + 1, rows - 1)] * t


def vnoise(x: np.ndarray, z: np.ndarray, scale: float, seed: int, octaves: int = 2) -> np.ndarray:
    """Value noise in [0, 1] at arbitrary (x, z) stud coordinates (any shape): the same field wherever it is sampled,
    so pieces that sample world positions meet seamlessly."""
    total, amp, norm, sc = 0.0, 1.0, 0.0, float(scale)
    for o in range(octaves):
        fx, fz = x / sc, z / sc
        x0, z0 = np.floor(fx), np.floor(fz)
        tx, tz = fx - x0, fz - z0
        tx, tz = tx * tx * (3 - 2 * tx), tz * tz * (3 - 2 * tz)
        x0, z0 = x0.astype(np.int64), z0.astype(np.int64)
        zero = np.zeros_like(x0)
        h = lambda a, b: noise.hash3(a, b, zero, seed + o * 1013)  # noqa: E731
        a = h(x0, z0) + (h(x0 + 1, z0) - h(x0, z0)) * tx
        b = h(x0, z0 + 1) + (h(x0 + 1, z0 + 1) - h(x0, z0 + 1)) * tx
        total = total + amp * (a + (b - a) * tz)
        norm += amp
        amp *= 0.5
        sc /= 2.0
    return total / norm


def vnoise4(u: np.ndarray, v: np.ndarray, scale: float, seed: int, octaves: int = 2) -> np.ndarray:
    """vnoise averaged over the four quarter turns about (0, 0): unchanged when the field is turned by 90 degrees, so a
    core piece turned into any quadrant meets its neighbours on the same relief."""
    return (vnoise(u, v, scale, seed, octaves) + vnoise(-v, u, scale, seed, octaves) +
            vnoise(-u, -v, scale, seed, octaves) + vnoise(v, -u, scale, seed, octaves)) / 4.0


def end_window(L: int, soft: float = 4.0) -> np.ndarray:
    s = np.arange(L)
    return smoothstep(np.minimum(s, L - 1 - s) / soft)


CLIFF_P = dict(fine=0.0, macro_oct=1, run=3, wob_run=4, yrun=3)


def hold_off(a: np.ndarray, run: int, off: int) -> np.ndarray:
    """hold() along axis 0 with the run breaks shifted by `off` cells."""
    if run <= 1:
        return a
    idx = np.arange(a.shape[0])
    idx = np.clip(idx - (idx - off) % run, 0, a.shape[0] - 1)
    return a[idx]


def hold(a: np.ndarray, run: int, axis: int = 0) -> np.ndarray:
    """Hold values over runs of `run` cells along an axis (fewer outline changes: fewer triangles)."""
    if run <= 1:
        return a
    idx = np.arange(a.shape[axis])
    idx = idx - idx % run
    return np.take(a, idx, axis=axis)


def cliff_field(L: int, H: int, seed: int, var: str) -> tuple[np.ndarray, np.ndarray]:
    """F[s, y]: outward face offset in studs (+ juts out of the face plane) along a face of length L, y = 0 at the
    bottom. Returns (F, ledge) where ledge marks the (s, y) rows whose top is a broken ledge (grass spill).
    Variant flavours: A buttresses, B strata overhangs, C caves and broken ledges."""
    rng = np.random.default_rng(seed)
    sc = H / 48.0
    # strata courses from the top band down; each course sits a little proud or back of the plane
    F = np.zeros((L, H))
    bounds = []
    y = H - 3
    while y > 2:
        h = int(rng.integers(max(3, int(4 * sc)), max(5, int(10 * sc)) + 1))
        bounds.append((max(0, y - h), y))
        y -= h
    # pass 6: the waved bands (H24 and up) cost faces; those faces hold their outline in coarser runs to pay for them
    P = dict(CLIFF_P, run=4, wob_run=12) if H >= 24 else CLIFF_P
    wob = hold(np.round((field(L, 1, 9.0, 1.0, seed + 11, 1)[:, 0] - 0.5) * 3).astype(int), P["wob_run"])
    prof = {"A": (-1, 0, 1), "B": (-2, -1, 0, 1, 2), "C": (-2, -1, 0, 1)}[var]
    prev = 0
    for k, (a, b) in enumerate(bounds):
        o = int(rng.choice(prof))
        if var == "B" and prev >= 1 and rng.random() < 0.6:
            o = -2  # a recessed band under a proud course: the course above overhangs it
        for s in range(L):
            lo, hi = max(0, a + wob[s]), min(H - 3, b + wob[s])
            F[s, lo:hi] = o
        prev = o
    # broad bulges and hollows stretched up the face, then finer lumps
    F += (field(L, H, 15.0, 34.0, seed + 19, P["macro_oct"]) - 0.5) * 8.0
    if P["fine"]:
        F += (field(L, H, 6.0, 12.0, seed + 21) - 0.5) * P["fine"]
    ledge = np.zeros((L, H), bool)
    # buttresses: tall rounded columns with broken turfed tops and a flared foot
    nb = int(round({"A": 1.6, "B": 0.8, "C": 1.1}[var] * L / 16.0))
    s = np.arange(L)
    for _ in range(nb):
        c = rng.uniform(3, L - 3)
        w = rng.uniform(2.5, 7.5 if L > 16 else 4.5)
        top = int(rng.integers(int(H * 0.3), H - 4))
        j = rng.uniform(3.0, 8.0) * (0.75 if var == "B" else 1.0)
        across = np.sqrt(np.clip(1 - ((s - c) / w) ** 2, 0, 1))
        for yy in range(top):
            flare = 1.0 + 0.5 * max(0.0, 1 - yy / 6.0)
            step = 1.0 if yy < top - 3 else 0.75  # the top steps back: a broken crown, not a box
            F[:, yy] = np.maximum(F[:, yy], j * flare * step * across - 0.5)
        ledge[np.abs(s - c) < w * 0.9, top - 1] = True
        ledge[np.abs(s - c) < w * 0.9, top - 4] = True
    # overhanging ledges (B): a proud slab two rows thick over a recess
    for _ in range({"A": 1, "B": 3, "C": 2}[var] * max(1, L // 32)):
        c, w = rng.uniform(0, L), rng.uniform(4, 12)
        yy = int(rng.integers(int(H * 0.2), H - 5))
        s = np.arange(L)
        m = np.abs(s - c) < w
        F[m, yy:yy + 2] = np.maximum(F[m, yy:yy + 2], rng.uniform(2.5, 4.5))
        F[m, max(0, yy - 3):yy] = np.minimum(F[m, max(0, yy - 3):yy], -1.5)
        ledge[m, yy + 1] = True
    # caves and alcoves (C mostly)
    for _ in range({"A": 1, "B": 1, "C": 3}[var] * max(1, L // 32)):
        c, w = rng.uniform(3, L - 3), rng.uniform(2.0, 5.0)
        yc, hy = rng.uniform(H * 0.15, H * 0.7), rng.uniform(2.0, 5.0 * sc + 2)
        s = np.arange(L)[:, None]
        yy = np.arange(H)[None, :]
        e = ((s - c) / w) ** 2 + ((yy - yc) / hy) ** 2
        F = np.where(e < 1, np.minimum(F, -2.0 - 3.0 * (1 - e)), F)
    # the top band stays near the plane for the lip; the rows over the trimmed back stay on or in front of the plane
    # (a recess there would open a hole through to the trimmed gap); the ends meet the neighbours on the plane
    F[:, H - TRIM - 1:] = np.maximum(F[:, H - TRIM - 1:], 0)
    F[:, H - 3:] = np.clip(np.round(field(L, 3, 5.0, 3.0, seed + 31)), 0, 1)
    win = end_window(L, 3.0)[:, None]
    F = hold(hold(F, P["run"], 0), P["yrun"], 1) * win
    F[[0, L - 1], :] = 0
    F = np.clip(np.round(F), -6, JUT)
    ledge &= np.roll(F, 0, axis=1) > 0.5
    return F.astype(int), ledge


# ---- painting --------------------------------------------------------------------------------------------------------
CLIFF_ROLES = ["soil", "stone", "rock", "rock.light", "rock", "stone", "rock.shade", "rock", "stone.light", "rock"]
# undersides: wider, softer bands (from far below a busy stripe reads as a layer cake), more rain streaks
UNDER_ROLES = ["soil", "rock", "stone", "rock", "rock.shade", "rock", "rock.light", "rock", "rock.shade", "rock"]


# Value grade by depth below the island rim (studs): soil under the turf, the island's stone for a short band, then
# rock through the cliffs, darkening down the underside so the island reads as mid-to-dark rock against the sky
# (pass 3: the old stone.light / stone bands made the cliffs near-white). No stone.light on rock pieces. Bands widen
# below the rim (fewer, larger strata where the island tapers away).
# Exterior rock uses its own roles (cliff.*, palettes: a copy of the rock ramp unless the area sets darker cake-rock or
# mid-value strata), so rim colours never move the island's prop rock (paint3b).
# Pass 7 (holes7): one grade lighter from 64 down. The cliff.dark band (64 to 110 under the rim) and the
# cliff.dark.dark below it made the lobes under the high stages slate-dark at bridge level, and in Studio that read as
# a navy hole under the overhang right of the Puff Bridge's Meadow landing (and as dark slots on every island). The
# underside bodies keep their own darker ramps, so the island still darkens toward its belly.
GRADE = [(3, "soil"), (8, "stone"), (18, "cliff.light"), (36, "cliff"), (110, "cliff.shade"), (1e9, "cliff.dark")]
ROCK_TO_CLIFF = (("rock.dark.dark", "cliff.dark.dark"), ("rock.dark", "cliff.dark"), ("rock.shade", "cliff.shade"),
                 ("rock.light", "cliff.light"), ("rock", "cliff"))
GRADE_ROLES = [r for _, r in GRADE]


def _band_role(dep):
    for end, role in GRADE:
        if dep < end:
            return role
    return GRADE[-1][1]


# Texture mode (13 Dec, v2): the rock family paints for the shared area atlas (one texture per palette, shared with
# every other kit piece; the atlas swatches carry the per-texel grain). On the atlas every colour change splits faces,
# so painting is coarse and geometry-aligned: grade bands snap to the piece's strata step, moss runs in column blocks,
# no speckle, cracks or streaks. SHARED = False brings back the per-piece painting for unique textures.
SHARED = True


def band_wave(L: int, seed: int, step: int, amp: int = 2, run=(8, 16), pin: int = 4, breaks=None) -> np.ndarray:
    """In-piece waviness of the strata (pass 6): the band edges step up or down by 1 to `amp` strata steps in runs of
    8 to 16 studs (cut short at `breaks` edges: outcrops), with 0 over the first and last `pin` studs, so a piece meets its neighbours on the same level and
    the joints stay straight while everything between wanders."""
    rng = np.random.default_rng(seed + 6060)
    out = np.zeros(L)
    if L < 32:  # narrow fillers and corner arcs stay flat (their joints are close; the waves cost faces for little)
        return out
    a, prev = pin, 0
    edges = set()
    if breaks is not None:  # outcrops: a run starts at each edge of a buttress or ledge, so the band breaks there
        b = np.asarray(breaks, bool)
        edges = {i for i in range(1, L) if b[i] != b[i - 1]}
    while a < L - pin:
        n = int(rng.integers(run[0], run[1] + 1))
        nxt = [e for e in edges if a + 4 <= e < a + n]
        if nxt:
            n = min(nxt) - a
        choices = [v for v in range(-amp, amp + 1) if v != prev]
        prev = int(rng.choice(choices))
        out[a:min(a + n, L - pin)] = prev * step
        a += n
    return out


def band_levels(ctx, L: int, sl: np.ndarray) -> np.ndarray:
    """Strata level offset (studs) along a face of length L, from the variant's "lvl" (start, end): 0 at both ends for
    A, B and C; F6/F12 a flat 6 or 12; U0/U6/D6/D12 a 6-stud ramp across a 64-stud piece (about 5 degrees). The
    composer picks them from an island-wide dip-and-warp field so the strata tilt and wander across joints (pass 5)."""
    a, b = ctx.params.get("lvl", (0, 0))
    t = (np.arange(L) + 0.5) / L
    return (a + (b - a) * t)[sl]


def face_wander(L: int, seed: int, amp: float = 11.0, hold_run: int = 8, quant: int = 1) -> np.ndarray:
    """Depth offset (studs) of the grade bands along a face of length L: a broad swell or sag across the piece plus a
    smaller second harmonic, zero at both ends. Pieces are instanced meshes (one mesh, many placements), so the bands
    cannot be keyed on world XZ; pinning the wander to 0 at the piece ends makes neighbours agree at every joint, and
    a run of pieces with alternating swells reads as a 100-odd stud wave instead of island-wide straight stripes.
    Held in `hold_run`-stud steps (the atlas splits faces on its lattice anyway; fewer extra triangles)."""
    rng = np.random.default_rng(seed + 4242)
    s = (np.arange(L) + 0.5) / L
    a1 = rng.uniform(0.55, 1.0) * rng.choice((-1, 1)) * amp * min(1.0, L / 48.0)
    a2 = rng.uniform(-0.35, 0.35) * amp * min(1.0, L / 64.0)
    w = a1 * np.sin(np.pi * s) + a2 * np.sin(2 * np.pi * s)
    w = hold(w, hold_run)
    w[: min(2, L)] = 0
    w[max(0, L - 2):] = 0
    return np.round(w / quant) * quant  # whole strata steps: band edges stay on the piece's ledges


def paint_shared(g: VoxelGrid, top: int, seed: int, ledge_cells=None, deep=None, depth0: float = 0.0,
                 soil: bool = True, moss_top: int = 0, snap: int = 3, spill: int = 1, run: int = 4,
                 wander=None, ledge_wide=None, streaks: float = 0.0, streak_block: int = 4, streak_axis_z: int = 4):
    """Atlas painting: GRADE bands by depth below the rim (plus `wander`[x, z] studs, see face_wander), snapped to
    `snap` rows (the piece's own strata step, so band edges sit on its ledges and add few faces); turf on ledge tops,
    spilling one row only off ledges in `ledge_wide` (4 studs or more; narrow ledges spill nothing); moss only as
    curtains in the top `moss_top` rows under the lip, in clustered runs 8 to 12 columns wide; recesses keep their band
    colour (pass 7); optional vertical streaks (one grade darker) down the lobes."""
    W, H, D = g.shape
    s = g.solid
    excl = g.is_any(*GRASS)
    raw = (top - 1 - g.Y).astype(float)
    if wander is not None:
        # full wander from 12 studs down; the soil and stone cap under the lip stays put
        raw = raw + np.asarray(wander, float)[:, None, :] * np.clip((depth0 + raw) / 12.0, 0.0, 1.0)
    dep = depth0 + np.floor(raw / snap) * snap
    lo = -1e9
    band = np.full(g.shape, -1, np.int8)
    for i, (end, role) in enumerate(GRADE):
        if not soil and role == "soil":
            lo = end
            continue
        m = s & ~excl & (dep >= lo) & (dep < end)
        g.fill(m, role)
        band[m] = i
        lo = end
    side = g.exposed_side()
    if streaks > 0:
        # vertical streaks: strips streak_block wide along x and streak_axis_z deep (a lobe's whole sweep under the
        # island, so from the side a streak runs unbroken down every terrace), one grade darker from a band edge
        # down to the bottom (rain-dark gullies; starting on a band edge adds no new faces)
        cx = (np.arange(W) // streak_block)[:, None, None] + 0 * g.Y
        cz = (np.arange(D) // streak_axis_z)[None, None, :] + 0 * g.Y
        on = noise.hash3(cx, 0 * g.Y, cz, seed + 131) < streaks
        b0 = 1 + np.floor(noise.hash3(cx, 1 + 0 * g.Y, cz, seed + 133) * (len(GRADE) - 3))
        m = on & s & (band >= b0) & ~excl
        for i in range(len(GRADE) - 2, -1, -1):
            if GRADE[i][1] == "soil":
                continue
            g.fill(m & (band == i), GRADE[i + 1][1])
    # pass 7 (holes7): recesses, alcoves and hollows (`deep`) are no longer painted. They were filled cliff.dark, and
    # in Studio those dark rectangles on the pale cliffs read exactly like holes in the map (Cameron, 14 Dec: "there
    # are multiple holes in the map still"). A one-row crease one grade darker was tried: it cost about 3% more
    # triangles on the atlas for a line nobody reads at play distance. The recess keeps its band colour; the course
    # over it shades it in game. `deep` stays in the signature for callers.
    for r, c in ROCK_TO_CLIFF:  # rock left unpainted (rows above a piece's grade start, pre-paint fills) joins the ramp
        g.fill(g.is_(r), c)
    if ledge_cells is not None:
        tops = g.exposed_top() & ledge_cells
        if ledge_wide is not None:  # narrow ledges stay rock: a 1 to 3 stud turf strip reads as a green speck
            tops &= ledge_wide
        cap = tops.copy()
        cur = tops
        for i in range(1, spill + 1):
            nxt = np.zeros(g.shape, bool)
            nxt[:, :-1, :] = cur[:, 1:, :]
            cur = nxt & side
            cap |= cur
        g.fill(cap, "grass")
    if moss_top > 0:
        # curtains: blocks of 4 columns, kept where a broad noise (28 studs) is high, so the blocks join into runs of
        # 8 to 12 and cluster; each run hangs 4 or 6 rows (one length per 8-column run: a clean hem, few faces)
        bx, bz = np.arange(W) // 4, np.arange(D) // 4
        cl = vnoise((bx[:, None] * 4 + 2.0), (bz[None, :] * 4 + 2.0), 28.0, seed + 117, 2)
        on = cl > 0.6
        hx, hz = np.arange(W) // 8, np.arange(D) // 8
        ln = np.where(noise.hash3(hx[:, None] + 0 * hz[None, :], 0 * hx[:, None] + 0 * hz[None, :],
                                  hz[None, :] + 0 * hx[:, None], seed + 119) < 0.5, 4, 6)
        ln = np.minimum(ln, moss_top)
        m = side & ~g.is_any(*GRASS) & on[:, None, :] & ((top - 1 - g.Y) < ln[:, None, :])
        g.fill(m, "leaf.shade")


def paint_rock(g: VoxelGrid, top: int, seed: int, ledge_cells: np.ndarray | None = None, spill: int = 3,
               crack_n: int = 5, stain: float = 0.02, deep: np.ndarray | None = None, bands=None, roles=None,
               streak: int = 12, depth0: float = 0.0, soil: bool = True, moss_top: int = 0, glint: float = 0.004,
               snap: int = 3, wander=None, ledge_wide=None, streaks: float = 0.0, streak_block: int = 4, streak_axis_z: int = 4):
    """Grade, strata lines, cracks, rain stains, ledge turf, moss under the lip and in hollows, and glints on a rock
    mass whose top row is top-1 and whose top sits depth0 studs below the island rim. Colour only: on unique-texture
    pieces none of it costs triangles. (bands and roles are kept for old callers and ignored.) With SHARED, the
    atlas painting (paint_shared) instead."""
    if SHARED:
        return paint_shared(g, top, seed, ledge_cells=ledge_cells, deep=deep, depth0=depth0, soil=soil,
                            moss_top=moss_top, snap=snap, spill=min(spill, 1), wander=wander, ledge_wide=ledge_wide,
                            streaks=streaks, streak_block=streak_block, streak_axis_z=streak_axis_z)
    W, H, D = g.shape
    s = g.solid
    rng = np.random.default_rng(seed + 7)
    wander = np.round((noise.value2d(W, D, 24.0, seed + 61, octaves=2) - 0.5) * 7).astype(int)
    depth = depth0 + (top - 1 - g.Y) + wander[:, None, :] + np.round((noise.hash3(g.X, g.Y, g.Z, seed + 5) - 0.5) * 1.1)
    excl = g.is_any(*GRASS)
    lo = -1e9
    for end, role in GRADE:
        if not soil and role == "soil":
            lo = end
            continue
        g.fill(s & ~excl & (depth >= lo) & (depth < end), role)
        lo = end
    # thin broken strata lines, one every 9 to 15 rows, a step lighter than the band they cross
    patch = noise.value2d(W, D, 9.0, seed + 63) > 0.42
    y = 4
    lighter = {"stone": "stone.light", "rock.light": "stone", "rock": "rock.light", "rock.shade": "rock",
               "rock.dark": "rock.shade", "rock.dark.dark": "rock.dark"}
    while y < H + depth0 + 20:
        line = (np.round(depth) == y) & s & ~excl & patch[:, None, :]
        for r, l in lighter.items():
            g.fill(line & g.is_(r), l)
        y += int(rng.integers(9, 16))
    if deep is not None:  # recesses and cave mouths read dark
        g.fill(s & deep, "rock.dark")
    g.speckle(g.is_any("rock", "rock.shade"), "rock.dark", 0.015, seed=seed)
    top_faces_light(g, seed=seed, chance=0.12)
    side = g.exposed_side()
    for _ in range(crack_n):
        x, z = int(rng.integers(1, W - 1)), int(rng.integers(0, D))
        cols = np.where(side[x, :, z])[0]
        if len(cols) < 6:
            continue
        yy = int(rng.choice(cols))
        for _k in range(int(rng.integers(5, 15))):
            if 0 <= x < W and 0 <= yy < H and side[x, yy, z]:
                g.data[x, yy, z] = g.role("rock.dark.dark" if depth[x, yy, z] > 100 else "rock.dark")
            yy -= 1
            x += int(rng.integers(-1, 2)) if rng.random() < 0.3 else 0
    # rain stains: long darker streaks from ledges and lips (wet slate on Storm)
    start = side & (noise.hash3(g.X, g.Y, g.Z, seed + 91) < stain)
    cur, ln = start, 4 + np.floor(noise.hash3(g.X, 0 * g.Y, g.Z, seed + 93) * (streak - 4)).astype(int)
    paint = start.copy()
    for i in range(1, streak):
        nxt = np.zeros(g.shape, bool)
        nxt[:, :-1, :] = cur[:, 1:, :]
        cur = nxt & side & (ln > i)
        paint |= cur
    for r, d in (("stone.light", "stone"), ("stone", "rock.light"), ("rock.light", "rock"), ("rock", "rock.shade"),
                 ("rock.shade", "rock.dark")):
        g.fill(paint & g.is_(r), d)
    # glints: a few bright flecks in the stone (sugar on Candy, ice on Crystal, wet sheen on Storm)
    g.speckle(side & g.is_any("rock", "rock.shade", "rock.light"), "stone.light", glint, seed=seed + 41)
    # turf on ledges and buttress tops, spilling down the faces (moss, icing, snow or storm turf by palette)
    if ledge_cells is not None:
        tops = g.exposed_top() & ledge_cells
        cap = tops.copy()
        cur = tops
        L = noise.hash3(g.X, 0 * g.Y, g.Z, seed + 101)
        for i in range(1, spill + 1):
            nxt = np.zeros(g.shape, bool)
            nxt[:, :-1, :] = cur[:, 1:, :]
            cur = nxt & side & (L * (spill + 1) > i)
            cap |= cur
        g.fill(cap, "grass")
        g.speckle(cap, "grass.light", 0.25, seed=seed + 3)
        g.speckle(cap & g.is_("grass"), "grass.shade", 0.15, seed=seed + 4)
    # moss and trailing vines: thick under the lip (top moss_top rows), a few elsewhere, and on hollow floors
    rnd = noise.hash3(g.X, g.Y, g.Z, seed + 111)
    st = side & ~g.is_any(*GRASS) & (rnd < 0.003)
    if moss_top > 0:
        st |= side & ~g.is_any(*GRASS) & (g.Y >= top - 1 - moss_top) & (rnd < 0.13)
    cur = st
    paint = st.copy()
    ln = 3 + np.floor(noise.hash3(g.X, 0 * g.Y, g.Z, seed + 113) * 12).astype(int)
    for i in range(1, 15):
        nxt = np.zeros(g.shape, bool)
        nxt[:, :-1, :] = cur[:, 1:, :]
        cur = nxt & side & (ln > i)
        paint |= cur
    g.fill(paint & ~g.is_any(*GRASS), "leaf.shade")
    g.speckle(paint & g.is_("leaf.shade"), "grass.shade", 0.35, seed=seed + 115)
    if deep is not None:
        g.fill(g.exposed_top() & deep & s, "grass.shade")


# ---- plan geometry: (s, n) per column for straights and corners -------------------------------------------------------
def plan_straight(W: int, D: int, plane: float):
    """s = x + 0.5 along the face, n = outward offset of the column centre from the plane at local z = plane."""
    s = np.broadcast_to(np.arange(W)[:, None] + 0.5, (W, D)).copy()
    n = np.broadcast_to(plane - (np.arange(D)[None, :] + 0.5), (W, D)).copy()
    return s, n


def plan_corner_out(B: int, cpt: float, R: float, bulge: float):
    """Convex corner in a B x B box; the island corner point is at (cpt, cpt). The face runs on z = cpt from x = B down
    to the corner, round a bulge, and back along x = cpt to z = B. C = (B, B); base radius R = B - cpt."""
    x = np.arange(B)[:, None] + 0.5
    z = np.arange(B)[None, :] + 0.5
    dx, dz = B - x, B - z
    th = np.arctan2(dx, dz)          # 0 toward -z, pi/2 toward -x
    th = np.clip(th, 0, np.pi / 2)
    d = np.hypot(dx, dz)
    R0 = R + bulge * np.sin(2 * th) ** 1.3
    s = th * R
    n = d - R0
    return s, n, R * np.pi / 2


def plan_corner_in(B: int, P: float, r: float):
    """Concave corner in a B x B box: the inside corner point P = (P, P); sky is x < P and z < P. Face 1 runs on z = P
    for x < P - r, a fillet of radius r centred at (P - r, P - r), then face 2 on x = P for z < P - r."""
    x = np.broadcast_to(np.arange(B)[:, None] + 0.5, (B, B))
    z = np.broadcast_to(np.arange(B)[None, :] + 0.5, (B, B))
    q = P - r
    L1 = q
    arc = r * np.pi / 2
    s = np.zeros((B, B))
    n = np.zeros((B, B))
    a = (x < q)
    b = (z < q) & ~a
    c = ~a & ~b
    s[a], n[a] = x[a], (P - z[a])
    s[b], n[b] = L1 + arc + (q - z[b]), (P - x[b])
    phi = np.arctan2(x - q, z - q)
    s[c] = L1 + r * np.clip(phi[c], 0, np.pi / 2)
    n[c] = r - np.hypot(x[c] - q, z[c] - q)
    return s, n, L1 + arc + q


def solid_from_plan(H: int, s: np.ndarray, n: np.ndarray, F: np.ndarray, inside: np.ndarray, back: float = BACK):
    """Voxel solid (W, H, D): rock where n <= F(s, y) and n >= -back; columns `inside` the cell (> 1 stud behind the
    boundary) stop TRIM below the top."""
    L = F.shape[0]
    si = np.clip(np.floor(s).astype(int), 0, L - 1)
    Fc = F[si]                      # (W, D, H)
    sol = (n[:, :, None] <= Fc + 0.0) & (n[:, :, None] >= -back)
    sol = np.transpose(sol, (0, 2, 1))
    y = np.arange(H)[None, :, None]
    sol &= ~(inside[:, None, :] & (y >= H - TRIM))
    return sol


# ---- 1. rim cliffs -------------------------------------------------------------------------------------------------
def build_rim_cliff(g: VoxelGrid, ctx, kind: str):
    var = ctx.params.get("shape", ctx.params.get("variant", "A"))
    W, H, D = g.shape
    if kind == "straight":
        s, n = plan_straight(W, D, JUT)
        L = W
        inside = (np.arange(D)[None, :] >= JUT + 1) & np.ones((W, 1), bool)
    elif kind == "out":
        s, n, L = plan_corner_out(W, JUT, W - JUT, 9.0)
        L = int(math.ceil(L)) + 1
        inside = (np.arange(W)[:, None] >= JUT + 1) & (np.arange(D)[None, :] >= JUT + 1)
    else:
        P = W - BACK
        s, n, L = plan_corner_in(W, P, 10.0)
        L = int(math.ceil(L)) + 1
        inside = (np.arange(W)[:, None] >= P + 1) | (np.arange(D)[None, :] >= P + 1)
    F, ledge2 = cliff_field(L, H, ctx.seed, var)
    sol = solid_from_plan(H, s, n, F, inside, back=BACK if kind == "straight" else 40)
    g.fill(sol, "rock")
    # paint helpers in 3D: ledges where the 2D field marks them, recesses where F < -1
    si = np.clip(np.floor(s).astype(int), 0, L - 1)
    led = np.transpose(ledge2[si], (0, 2, 1)) & (n[:, None, :] > 0)
    deep = np.transpose((F[si] <= -2), (0, 2, 1)) & (n[:, None, :] > -4)
    wide = np.transpose((F[si] >= 4), (0, 2, 1))  # ledges 4 studs or more proud: the only ones that spill turf
    # pass 6: bands wave inside the piece, and step once more where a buttress or outcrop juts (breaks the line there)
    jut = F.max(axis=1) >= 3
    wave = band_wave(L, ctx.seed, CLIFF_P["yrun"], run=(12, 16), breaks=jut) if H >= 24 else np.zeros(L)
    wander = face_wander(L, ctx.seed, quant=CLIFF_P["yrun"])[si] + band_levels(ctx, L, si) + wave[si]
    paint_rock(g, H, ctx.seed, ledge_cells=led, spill={"A": 3, "B": 4, "C": 2}[var], crack_n=2 + W // 16, deep=deep,
               depth0=0.0, moss_top=6, snap=CLIFF_P["yrun"], wander=wander, ledge_wide=wide)
    # the top band: soil under the turf, a grass edge where no lip covers it
    t = g.exposed_top() & (g.Y == H - 1)
    g.fill(t, "grass")
    if not SHARED:
        g.fill(g.solid & (g.Y == 0) & g.is_any("rock", "stone", "rock.light", "stone.light"), "rock.shade")


# ---- 2. turf lips (0.5-stud tier) ------------------------------------------------------------------------------------
# studs: height, face plane from the front, mat depth behind it. The top sits 1 stud above the floor (pivot y =
# floor - 5): the half-stud hummocks of the ground tiles meet the mat's underside face to face (opposite facing,
# no z-fight), and nothing standing on the floor shares a plane with the mat.
LIP_H, LIP_PLANE, LIP_BACK = 6.0, 4.0, 4.0  # pass 3: straights 10 deep (room for a 4.5-stud overhang), pivot unchanged
LIP_P = dict(run=8, drip_run=4, corner_block=2)  # outline runs in voxels (fewer triangles on the atlas)


def build_lip(g: VoxelGrid, ctx, kind: str):
    """Turf roll: a mat over the ground edge (top 0.5 above the floor), a rounded roll 1.5 to 3 studs past the face
    plane, drips hanging down the cliff. Grass role: turf, icing, snow or storm turf by palette."""
    var = ctx.params.get("variant", "A")
    v = ctx.voxel
    W, H, D = g.shape
    rng = np.random.default_rng(ctx.seed)
    if kind == "straight":
        s, n = plan_straight(W, D, LIP_PLANE / v)
        L = W
    elif kind == "out":
        cpt = JUT / v
        s, n, L = plan_corner_out(W, cpt, W - cpt, 9.0 / v)
        L = int(math.ceil(L)) + 1
    else:
        P = W - BACK / v
        s, n, L = plan_corner_in(W, P, 10.0 / v)
        L = int(math.ceil(L)) + 1
    if kind != "straight" and LIP_P.get("corner_block", 1) > 1:  # the corner arc steps in 1-stud blocks
        cb = LIP_P["corner_block"]
        n, s = hold(hold(n, cb, 0), cb, 1), hold(hold(s, cb, 0), cb, 1)
    n = n * v  # studs
    sl = np.clip(np.floor(s).astype(int), 0, L - 1)
    run = LIP_P["run"]
    # overhang 1.5, 3 or 4.5 studs, changing in 8-stud runs whose breaks sit 2 studs off the piece's ends; at both
    # ends the roll eases to a set 3-stud overhang, so the joint (which is on the cliff joint) shows no step or
    # pinch and the visible breaks fall between the cliff joints (pass 3: was a ruler-straight 1.75-stud kerb)
    win = end_window(L, 3.0 / v) > 0.5
    over = 1.5 + 1.5 * np.floor(2.999 * hold_off(noise.value2d(L, 1, 9.0 / v, ctx.seed + 3, octaves=2)[:, 0],
                                                  2 * run, run // 2))
    over = np.where(win, over, 3.0)
    back = LIP_BACK - 1.5 * hold(noise.value2d(L, 1, 5.0 / v, ctx.seed + 5)[:, 0], 2 * run)
    e = over[sl]
    bk = back[sl]
    Y = (np.arange(H) + 0.5) * v  # stud height of each row centre
    top = LIP_H
    mat = (n <= 0) & (n >= -bk)
    roll = (n > 0) & (n <= e)
    # the mat is half a stud thick over the ground (its underside clears the ground top, so props standing on the
    # floor never share a face with it), a stud thick on the last stud before the edge; the roll is 2 studs, 1.5 at
    # its nose
    thick = np.where(roll, np.where(n > e - 0.5, 1.5, 2.0), np.where(mat, np.where(n > -1.0, 1.5, 0.5), 0.0))
    sol = (Y[None, :, None] >= top - thick[:, None, :]) & (Y[None, :, None] < top) & (mat | roll)[:, None, :]
    g.fill(sol, "grass")
    # drips on the roll's front: runs of columns hanging 0 to 4 studs
    dl = hold(noise.value2d(L, 1, 2.5 / v, ctx.seed + 7, octaves=2)[:, 0], LIP_P["drip_run"])
    dl = np.where(dl > {"A": 0.5, "B": 0.44, "C": 0.56}[var], np.round((dl - 0.4) * 9.0), 0.0)
    front = roll & (n > e - 0.5 - v)
    L3 = dl[sl]
    drip = front[:, None, :] & (Y[None, :, None] < top - 1.0) & (Y[None, :, None] >= top - 1.0 - L3[:, None, :])
    # drips taper: the bottom stud is one voxel narrower on alternate columns
    g.fill(drip, "grass")
    tip = drip & ~np.concatenate([drip[:, :1, :], drip[:, :-1, :]], axis=1)
    g.fill(tip, "grass.shade")
    under = g.solid & ~np.concatenate([np.zeros_like(g.solid[:, :1, :]), g.solid[:, :-1, :]], axis=1) & ~drip
    g.fill(under, "grass.shade")
    # tufts along the roll
    tops = g.exposed_top() & (n[:, None, :] > -1.0) & (n[:, None, :] < e[:, None, :] - 0.5)
    tuft = tops & (noise.hash3(g.X, g.Y, g.Z, ctx.seed + 9) < 0.05)
    if not SHARED:  # on the atlas the swatch grain does the mottling; patches would split the top into pieces
        g.patches(g.is_("grass") & g.exposed_top(), "grass.light", scale=8 / v, threshold=0.6, seed=ctx.seed + 11)
    for x, y, z in zip(*np.where(tuft)):
        if y + 2 < H:
            g.data[x, y + 1, z] = g.role("grass.light")
            if rng.random() < 0.5:
                g.data[x, y + 2, z] = g.role("grass.light")


# ---- 3. undersides ---------------------------------------------------------------------------------------------------
def add_tips(sol: np.ndarray, depth: np.ndarray, H: int, rng, count: int, length, radius, margin: int, where=None,
             band: int = 1):
    """Stalactites under a hanging surface: depth[x, z] = surface depth below the top (0 = no rock). Cones of
    stepped radius hang from random points (optionally only where `where` is True)."""
    W, _, D = sol.shape
    X = np.arange(W)[:, None]
    Z = np.arange(D)[None, :]
    for _ in range(count):
        for _try in range(12):
            x = int(rng.integers(margin, W - margin))
            z = int(rng.integers(margin, D - margin))
            if depth[x, z] > 4 and (where is None or where[x, z]):
                break
        else:
            continue
        L = int(rng.integers(length[0], length[1] + 1))
        r0 = rng.uniform(*radius)
        base = int(depth[x, z]) - 2
        for k in range(L + 2):
            r = r0 * (1 - (k - k % band) / (L + 2)) ** 0.9
            if r < 0.5 and k < L:
                r = 0.5
            if r < 0.5:
                break
            yy = H - base - k
            if yy < 0:
                break
            m = (np.maximum(np.abs(X - x), np.abs(Z - z)) + 0.45 * np.minimum(np.abs(X - x), np.abs(Z - z))) <= r + 0.2
            sol[:, yy, :] |= m


def coarse_plan(t: np.ndarray, q: int) -> np.ndarray:
    """Hold a depth map constant over q x q stud blocks (block minimum depth), so contour outlines step in q-stud runs:
    far fewer triangles on big hanging masses, and the blocks read as chunky voxel rock at their viewing distance."""
    if q <= 1:
        return t
    W, D = t.shape
    a = t[: W - W % q, : D - D % q].reshape(W // q, q, D // q, q).mean(axis=(1, 3))
    out = np.repeat(np.repeat(a, q, 0), q, 1)
    full = np.zeros_like(t, dtype=float)
    full[: out.shape[0], : out.shape[1]] = out
    return full


def hang_depth_to_solid(t: np.ndarray, H: int) -> np.ndarray:
    Y = np.arange(H)[None, :, None]
    return Y >= (H - t)[:, None, :]


LOBE_P = dict(q=8, step=4, tips=(2, 1, 3))


def build_under_rim(g: VoxelGrid, ctx, kind: str):
    """Lobe under a rim cliff: the face continues the cliff (2 studs behind its plane, bulging out in places), then
    curves in under the island, reaching full depth at the core (n = -64). Plan in 4-stud blocks, strata ledges every 6 studs, stalactites."""
    var = ctx.params.get("shape", ctx.params.get("variant", "A"))
    W, H, D = g.shape
    rng = np.random.default_rng(ctx.seed)
    if kind == "straight":
        s, n = plan_straight(W, D, JUT)
        L = W
    else:  # convex corner: superellipse distance from the inner corner, face 64 out from it
        x = np.arange(W)[:, None] + 0.5
        z = np.arange(D)[None, :] + 0.5
        m = 6.0
        q = (np.maximum(W - x, 0) ** m + np.maximum(D - z, 0) ** m) ** (1 / m)
        n = q - (W - JUT)
        th = np.arctan2(W - x, D - z)
        s = np.clip(th, 0, np.pi / 2) * 64
        L = int(64 * np.pi / 2) + 1
    reach = 64.0 + JUT - 2.0
    # the top edge, per 16-stud stretch: bulges 0 to 10 studs out past the cliff foot (n0), and in front of the cliff
    # plane drops 0 to 12 below it (a shadowed notch under the foot), so the rim's foot is not one continuous ledge.
    # The first and last 8 studs keep a set bulge and no drop, so neighbouring lobes meet the same way at every joint.
    seg_rng = np.random.default_rng(ctx.seed + 77)
    nseg = L // 16 + 1
    bulge = seg_rng.uniform(0.0, 10.0, nseg)[np.arange(L) // 16]
    drop = seg_rng.choice((0, 0, 4, 8, 12), nseg)[np.arange(L) // 16].astype(float)
    bulge[:8], bulge[-8:], drop[:8], drop[-8:] = 4.0, 4.0, 0.0, 0.0
    if kind != "straight":  # corner lobes: one set bulge (radial wedges cost far more faces than they show)
        bulge[:], drop[:] = 4.0, 0.0
    n0 = -2.0 + bulge
    sl = np.clip(np.floor(s).astype(int), 0, L - 1)
    u = np.clip((n0[sl] - n) / (n0[sl] + 64.0), 0, 1)
    # profile: a short drop under the cliff, then the underside sweeps in under the island, steepening toward the core
    # (concave), so from rim height it reads as the island tapering, not as a second wall below the cliff
    q = {"A": 1.5, "B": 1.25, "C": 1.9}[var]
    t = H * (0.08 + 0.92 * u ** q)
    lump = noise.value2d(W, D, 14.0, ctx.seed + 2, octaves=2)
    # vertical fluting: ribs and gullies down the face, held in 4-stud runs
    rib = hold(noise.value2d(L, 1, 7.0, ctx.seed + 9)[:, 0], 4)[sl]
    # lumps fade out over the last 20 studs, so the inner edge meets the core at depth H all along
    fade = smoothstep((n + 64.0) / 20.0)
    t = np.minimum(t * (1.0 + fade * (-0.3 + 0.3 * lump + 0.25 * (rib - 0.5))), H)
    t = np.where(n > n0[sl], 0.0, np.maximum(t, 4.0))
    t = coarse_plan(t, LOBE_P["q"])
    st = LOBE_P["step"]
    t = np.where(t > 0, np.clip(np.round(t / st) * st, st, H), 0).astype(int)
    dtop = np.where((n > -2.0) & (t > 0), drop[sl], 0.0).astype(int)
    t = np.where(dtop > 0, np.maximum(t, dtop + st), t)
    sol = hang_depth_to_solid(t, H)
    sol &= np.arange(H)[None, :, None] < (H - dtop)[:, None, :]
    nt = LOBE_P["tips"]["ABC".index(var)] * max(1, W // 64)
    add_tips(sol, t, H, rng, nt, (6, 6 + H // 4), (1.5, 4.0), 3, where=(u > 0.15) & (u < 0.85), band=3)
    g.fill(sol, "rock")
    # no moss or turf on the lobes (pass 3: moss only as curtains under the lips); vertical streaks and the same
    # pinned band wander as the cliffs
    paint_rock(g, H, ctx.seed, ledge_cells=None, crack_n=5, stain=0.03, streak=18, depth0=30.0, soil=False,
               moss_top=0, snap=LOBE_P["step"], wander=(face_wander(L, ctx.seed + 5, hold_run=16, quant=LOBE_P["step"])[sl]
                                                           if kind == "straight" else 0.0 * sl) + band_levels(ctx, L, sl),
               streaks=0.18, streak_block=8, streak_axis_z=D if kind == "straight" else 8)
    if not SHARED:
        g.fill(g.solid & ~np.concatenate([np.zeros_like(g.solid[:, :1, :]), g.solid[:, :-1, :]], axis=1)
               & g.is_any("rock", "stone", "rock.light", "stone.light"), "rock.shade")


def dome_depth(u, v):
    """Island-wide core depth below the core top at island-centred (u, v) studs: CORE_DEPTH edge at the core rim,
    deepest at the centre; near-round contours (the plan corners stay at the rim depth)."""
    m = DOME_M
    rho = np.clip(((np.abs(u) ** m + np.abs(v) ** m) ** (1 / m)) / CORE_HALF, 0, 1)
    e, c = CORE_DEPTH["edge"], CORE_DEPTH["centre"]
    return e + (c - e) * (1 - rho ** 2) ** 0.85


CORE_CELLS = {"Centre": (0, 0), "EdgeA": (128, 0), "EdgeB": (0, 128), "Corner": (128, 128)}  # canonical (u0, v0)


CORE_P = dict(q=8, step=6, lump=40.0, amp=(34, 34, 34), tips=(1, 1, 2), tip_band=4, hollows=(2, 3, 2))


def build_core(g: VoxelGrid, ctx, kind: str):
    """Core mass: one 128-stud cell of the island-wide inverted dome (the canonical cell u0..u0+128, v0..v0+128 of the
    south-east quadrant, island centre at (0, 0)), with lumps, strata ledges and stalactite clusters. Lumps fade at
    the cell borders, so neighbours (any variant) meet on the dome. The plan steps in 4-stud blocks and the strata
    in 12-stud ledges: seen from the glide paths below, that keeps it a chunky voxel mass at about 2k triangles."""
    P = CORE_P
    var = ctx.params.get("variant", "A")
    vi = "ABC".index(var)
    W, H, D = g.shape
    rng = np.random.default_rng(ctx.seed)
    u0, v0 = CORE_CELLS[kind]
    U = u0 + np.arange(W)[:, None] + 0.5
    V = v0 + np.arange(D)[None, :] + 0.5
    base = dome_depth(U, V)
    win = np.minimum(np.minimum(np.arange(W)[:, None], W - 1 - np.arange(W)[:, None]),
                     np.minimum(np.arange(D)[None, :], D - 1 - np.arange(D)[None, :]))
    win = smoothstep(win / 14.0)
    # island-wide relief (identical in every core piece, any variant or turn), then variant sub-lobes inside the cell
    lump = (vnoise4(U, V, P["lump"], 4242) - 0.5) * 2.0
    # no relief on the core rim: it stays at CORE_DEPTH["edge"], just above the lobes' inner edges
    m = DOME_M
    rho = ((np.abs(U) ** m + np.abs(V) ** m) ** (1 / m)) / CORE_HALF
    t = base + P["amp"][vi] * lump * smoothstep((1.0 - rho) / 0.06)
    # sub-lobes: a few rounded bulges that hang lower
    for _ in range((3, 4, 2)[vi]):
        cx, cz = rng.uniform(20, W - 20), rng.uniform(20, D - 20)
        R = rng.uniform(14, 26)
        d = np.hypot(np.arange(W)[:, None] - cx, np.arange(D)[None, :] - cz)
        t = t + rng.uniform(10, 26) * np.clip(1 - (d / R) ** 2, 0, 1) ** 0.7 * win
    # hollows: pockets that rise into the mass (dark, mossy floors), away from the cell seams
    pocket = np.zeros((W, D))
    for _ in range(P["hollows"][vi]):
        cx, cz = rng.uniform(26, W - 26), rng.uniform(26, D - 26)
        R = rng.uniform(9, 17)
        d = np.hypot(np.arange(W)[:, None] - cx, np.arange(D)[None, :] - cz)
        pocket = np.maximum(pocket, rng.uniform(14, 28) * np.clip(1 - (d / R) ** 2, 0, 1) ** 0.5)
    t = t - pocket * win
    t = coarse_plan(t, P["q"])
    # strata steps of P["step"] studs whose levels drift region by region (a slow offset held per plan block), so
    # the dome is not ringed by even terraces
    st = P["step"]
    off = coarse_plan(vnoise4(U, V, 52.0, 4343, 1) * st * 1.999, P["q"])
    t = np.clip(np.round((t + off) / st) * st - np.floor(off), 8, H - 8).astype(int)
    sol = hang_depth_to_solid(t, H)
    add_tips(sol, t, H, rng, P["tips"][vi], (12, 30), (3.0, 7.0), 10, band=P["tip_band"])
    hollow = (pocket > 3)[:, None, :] & (np.arange(H)[None, :, None] >= (H - t - 6)[:, None, :])
    g.fill(sol, "rock")
    paint_rock(g, H, ctx.seed, ledge_cells=None, crack_n=8, stain=0.03, streak=20, depth0=55.0, soil=False, deep=hollow, snap=CORE_P["step"])
    if not SHARED:
        g.fill(g.solid & ~np.concatenate([np.zeros_like(g.solid[:, :1, :]), g.solid[:, :-1, :]], axis=1)
               & g.is_any("rock", "stone", "rock.light", "stone.light"), "rock.shade")


def spike(sol: np.ndarray, cx: float, cz: float, y_top: int, length: int, r0: float, rng, wobble: float = 0.25,
          lean=(0.0, 0.0), band: int = 5, ledge: float = 1.5, q: int = 1):
    """A hanging spike: stepped rounded discs from y_top down `length` rows, radius r0 tapering to a point. The outline
    changes only every `band` rows (strata drums: few, broad steps, so few triangles), each drum's lip a little
    proud (ledge), with a wobbling outline and a lean."""
    W, H, D = sol.shape
    # q > 1: outlines on a q-stud plan grid (block centres), so big drums step in q-stud runs
    X = (np.floor(np.arange(W) / q) * q + q / 2.0)[:, None]
    Z = (np.floor(np.arange(D) / q) * q + q / 2.0)[None, :]
    ang = np.arctan2(Z - cz, X - cx)
    ph = rng.uniform(0, 2 * np.pi, 3)
    mask = None
    for k in range(length):
        y = y_top - k
        if y < 0:
            break
        kb = k - k % band
        if k % band == 0 or mask is None:
            f = 1 - kb / length
            r = r0 * f ** 0.85
            if r < 0.6:
                r = 0.6
            ox, oz = lean[0] * kb, lean[1] * kb
            j = kb // band
            rr = r * (1 + wobble * (0.5 * np.sin(3 * ang + ph[0] + j * 0.4) + 0.35 * np.sin(5 * ang + ph[1]) +
                                   0.25 * np.sin(2 * ang + ph[2] - j * 0.3)))
            d = np.hypot(X - cx - ox, Z - cz - oz)
            mask = d <= rr
            lipm = d <= rr + ledge * f
        sol[:, y, :] |= lipm if (k % band) == 0 and band > 2 else mask


def build_pinnacle(g: VoxelGrid, ctx, size: str):
    """Hero pinnacle: a great leaning spike with strata ledges, side spurs and a broken twin tip; its flat top tucks into
    the core mass above it."""
    var = ctx.params.get("variant", "A")
    W, H, D = g.shape
    rng = np.random.default_rng(ctx.seed)
    sol = np.zeros(g.shape, bool)
    r0 = W / 2 - 3
    lean = {"A": (0.05, 0.02), "B": (-0.04, 0.06), "C": (0.02, -0.07)}[var]
    q = 2
    spike(sol, W / 2, D / 2, H - 1, H - 2, r0, rng, wobble=0.22, lean=lean, band=8, ledge=2.0, q=q)
    # twin / broken tips and spurs off the ledges
    for i in range({"A": 3, "B": 4, "C": 5}[var]):
        a = rng.uniform(0, 2 * np.pi)
        k = int(rng.uniform(0.15, 0.6) * H)
        f = 1 - k / H
        rad = r0 * f * rng.uniform(0.55, 0.85)
        cx = W / 2 + lean[0] * k + rad * np.cos(a)
        cz = D / 2 + lean[1] * k + rad * np.sin(a)
        Ls = int(rng.uniform(0.2, 0.45) * H)
        spike(sol, cx, cz, H - 1 - k, Ls, max(2.0, r0 * f * rng.uniform(0.25, 0.45)), rng, wobble=0.2, band=6, ledge=1.0)
    g.fill(sol, "rock")
    paint_rock(g, H, ctx.seed, ledge_cells=None, crack_n=10, stain=0.03, streak=16, depth0=130.0, soil=False, snap=8)
    if not SHARED:
        g.fill(g.solid & ~np.concatenate([np.zeros_like(g.solid[:, :1, :]), g.solid[:, :-1, :]], axis=1)
               & g.is_any("rock", "stone", "rock.light", "stone.light"), "rock.shade")


MASS_P = dict(band=6, q=4)


def build_mass(g: VoxelGrid, ctx, size: str):
    """Major hanging mass: a rounded hanging mountain that bulges under its flat top (tucked into the core) and tapers
    to one or two points, with 2 to 4 sub-lobes hanging at different depths, overhanging strata ledges (drum lips),
    a hollow bitten into one flank and stalactites. Drums change every 6 rows on a 4-stud plan grid, so it stays
    voxel-chunky at a few thousand triangles. The island composer hangs 3 to 5 of these, of different sizes and
    depths, under the core: the underside reads as a floating mountain, not a bowl."""
    var = ctx.params.get("variant", "A")
    W, H, D = g.shape
    rng = np.random.default_rng(ctx.seed)
    sol = np.zeros(g.shape, bool)
    band, q = MASS_P["band"], MASS_P["q"]
    X = (np.floor(np.arange(W) / q) * q + q / 2.0)[:, None]
    Z = (np.floor(np.arange(D) / q) * q + q / 2.0)[None, :]

    def body(cx, cz, y_top, L, R, bulge, lean, ph, ledge_every):
        ang = np.arctan2(Z - cz, X - cx)
        for k in range(L):
            y = y_top - k
            if y < 0:
                break
            kb = k - k % band
            f = kb / L
            # bulbous under the top, then a long taper: the classic floating-island belly
            r = R * (0.82 + bulge * np.sin(np.pi * min(f * 1.6, 1.0)) * (1 - f)) * (1 - f ** 1.7) ** 0.8
            if r < 0.8:
                r = 0.8 if k < L - 1 else 0
            if r <= 0:
                break
            j = kb // band
            rr = r * (1 + 0.16 * np.sin(3 * ang + ph[0] + j * 0.35) + 0.1 * np.sin(5 * ang + ph[1] - j * 0.2)
                      + 0.07 * np.sin(2 * ang + ph[2]))
            if j % ledge_every == 0 and k % band == 0:
                rr = rr + 1.5 * (1 - f)          # a proud drum lip: the strata overhang the band below
            d = np.hypot(X - cx - lean[0] * kb, Z - cz - lean[1] * kb)
            sol[:, y, :] |= d <= rr

    R = W / 2 - 3
    lean = {"A": (0.04, 0.0), "B": (-0.03, 0.05), "C": (0.0, -0.06)}[var]
    body(W / 2, D / 2, H - 1, H - 2, R, {"A": 0.25, "B": 0.18, "C": 0.3}[var], lean, rng.uniform(0, 6.3, 3), 3)
    for i in range({"A": 3, "B": 4, "C": 2}[var]):
        a = rng.uniform(0, 2 * np.pi)
        rad = R * rng.uniform(0.35, 0.6)
        top = H - 1 - int(rng.uniform(0.05, 0.3) * H)
        L = int(rng.uniform(0.35, 0.75) * H)
        body(W / 2 + rad * np.cos(a), D / 2 + rad * np.sin(a), top, L, R * rng.uniform(0.35, 0.5),
             0.2, (0.0, 0.0), rng.uniform(0, 6.3, 3), 2)
    # a hollow bitten into one flank under an overhang
    a = rng.uniform(0, 2 * np.pi)
    hx, hz = W / 2 + R * 0.75 * np.cos(a), D / 2 + R * 0.75 * np.sin(a)
    hy, hr = H * rng.uniform(0.55, 0.75), R * 0.4
    Xg = np.arange(W)[:, None, None] + 0.5
    Yg = np.arange(H)[None, :, None] + 0.5
    Zg = np.arange(D)[None, None, :] + 0.5
    cave = ((Xg - hx) ** 2 + ((Yg - hy) * 1.6) ** 2 + (Zg - hz) ** 2) < hr ** 2
    cave = hold(hold(cave, q, 0), q, 2)
    sol &= ~cave
    t = np.where(sol.any(1), H - np.argmax(sol[:, ::-1, :] == 0, axis=1), 0)
    add_tips(sol, np.where(sol.any(1), H - np.argmax(sol, axis=1), 0), H, rng, {"A": 5, "B": 6, "C": 4}[var],
             (8, 22), (2.0, 4.5), 6, band=4)
    deep = cave | (np.roll(cave, 2, 1) & ~cave)
    g.fill(sol, "rock")
    paint_rock(g, H, ctx.seed, ledge_cells=None, crack_n=10, stain=0.03, streak=18, depth0=95.0, soil=False, deep=deep, snap=MASS_P["band"])


MASSIF_HB = {"A": 16, "B": 16, "C": 28, "D": 28}


def build_massif_top(g: VoxelGrid, ctx):
    """Massif quarter for exterior islands (replaces T_Massif_Mass_64 there): a 64 x 64 turf top at exactly hb above
    the pivot on every border (16 for A, B; 28 for C, D, the T_Massif_Mass join rule), rolling a few studs over the
    middle with rounded rock outcrops and boulders, and NO side walls: its sides are closed, because every rise round
    a massif quarter is a rock wall (Stage.wall from the cells, Shell.massif between quarters). No flat border wall."""
    var = ctx.params.get("variant", "A")
    W, H, D = g.shape
    rng = np.random.default_rng(ctx.seed)
    hb = MASSIF_HB[var]
    win = smoothstep(np.minimum(np.minimum(np.arange(W)[:, None], W - 1 - np.arange(W)[:, None]),
                                np.minimum(np.arange(D)[None, :], D - 1 - np.arange(D)[None, :])) / 10.0)
    roll = hold(hold(noise.value2d(W, D, 22.0, ctx.seed + 3, octaves=1), 8, 0), 8, 1)
    h = hb + np.round(roll * 3 * win)
    # rounded outcrops: stepped boulders 3 to 7 high
    for _ in range(int(rng.integers(2, 5))):
        cx, cz = rng.uniform(12, W - 12), rng.uniform(12, D - 12)
        R = rng.uniform(3.5, 7.0)
        top = rng.uniform(3, 7)
        d = np.hypot(np.arange(W)[:, None] + 0.5 - cx, np.arange(D)[None, :] + 0.5 - cz)
        bump = np.where(d < R, np.ceil(top * np.sqrt(np.clip(1 - (d / R) ** 2, 0, 1)) / 2) * 2, 0)
        h = np.maximum(h, np.where(bump > 0, h + bump, h))
    h = np.clip(h, 1, H - 1).astype(int)
    Y = np.arange(H)[None, :, None]
    g.fill(Y < h[:, None, :], "rock")
    base = (Y < (hb + np.round(roll * 3 * win))[:, None, :])
    paint_rock(g, H, ctx.seed, ledge_cells=None, crack_n=2, stain=0.0, depth0=-(H - hb) + 6, soil=True)
    top_m = g.exposed_top()
    g.fill(top_m & base, "grass")
    g.fill(top_m & ~base, "grass")  # moss on the outcrops
    if not SHARED:
        g.patches(g.is_("grass"), "grass.light", scale=10, threshold=0.6, period=W, seed=ctx.seed + 5)
        g.patches(g.is_("grass"), "grass.shade", scale=14, threshold=0.72, period=W, seed=ctx.seed + 6)


def build_stalactites(g: VoxelGrid, ctx):
    var = ctx.params.get("variant", "A")
    W, H, D = g.shape
    rng = np.random.default_rng(ctx.seed)
    sol = np.zeros(g.shape, bool)
    # a short cap that tucks into the surface above, then 4 to 7 cones
    cap = 3
    X = np.arange(W)[:, None] + 0.5
    Z = np.arange(D)[None, :] + 0.5
    d = np.hypot(X - W / 2, Z - D / 2)
    for y in range(H - cap, H):
        sol[:, y, :] |= d < W / 2 - 1
    n = {"A": 5, "B": 6, "C": 4}[var] + W // 16
    for i in range(n):
        a = rng.uniform(0, 2 * np.pi)
        rad = rng.uniform(0, W / 2 - 4)
        L = int(rng.uniform(0.35, 1.0) * (H - cap))
        if i == 0:
            rad, L = 0, H - cap
        spike(sol, W / 2 + rad * np.cos(a), D / 2 + rad * np.sin(a), H - cap, L, rng.uniform(1.8, 2.2 + W / 10), rng,
              wobble=0.18, band=4, ledge=0.7)
    g.fill(sol, "rock")
    paint_rock(g, H, ctx.seed, ledge_cells=None, crack_n=3, stain=0.03, depth0=110.0, soil=False, snap=4)


def build_fragment(g: VoxelGrid, ctx):
    """Floating rock fragment (kit/under3): four shapes, see _underside_families.build_fragment."""
    import _underside_families
    return _underside_families.build_fragment(g, ctx)


# ---- 4. family dressing (0.5-stud tier) ---------------------------------------------------------------------------
def strand(g: VoxelGrid, x: int, y: int, z: int, length: int, role: str, rng, thick: int = 1, wander: float = 0.3,
           tip: str | None = None, leaf: str | None = None, leaf_p: float = 0.0):
    W, H, D = g.shape
    for k in range(length):
        yy = y - k
        if yy < 0:
            break
        for dx in range(thick):
            for dz in range(thick):
                if 0 <= x + dx < W and 0 <= z + dz < D:
                    g.data[x + dx, yy, z + dz] = g.role(tip if (tip and k >= length - 2) else role)
        if leaf and rng.random() < leaf_p:
            sx = int(rng.choice([-1, 1]))
            if 0 <= x + sx < W:
                g.data[x + sx, yy, z] = g.role(leaf)
        if rng.random() < wander:
            nx = x + int(rng.choice([-1, 1]))
            if 0 <= nx < W - thick + 1:
                x = nx
                if 0 <= yy < H:  # keep the strand connected on the step
                    g.data[x, yy, z] = g.role(role)


def cone_down(g: VoxelGrid, cx: float, cz: float, y_top: int, length: int, r0: float, role: str, tip: str | None = None,
              rz: float = 1.0):
    W, H, D = g.shape
    X = np.arange(W)[:, None] + 0.5
    Z = np.arange(D)[None, :] + 0.5
    for k in range(length):
        y = y_top - k
        if y < 0:
            break
        r = max(0.55, r0 * (1 - k / length))
        m = (np.abs(X - cx) <= r) & (np.abs(Z - cz) <= r * rz)
        g.data[:, y, :][m] = g.role(tip if (tip and k >= length - max(1, length // 4)) else role)


def build_hang(g: VoxelGrid, ctx, family: str):
    """Rim dressing hung under a lip or ledge, 16 studs wide. roots (meadow): roots and leafy vines; icicles (crystal):
    snow pad with icicles; drips (candy): icing and chocolate drips with sprinkles; storm: slate shards, moss and rain
    drips."""
    var = ctx.params.get("variant", "A")
    W, H, D = g.shape
    rng = np.random.default_rng(ctx.seed)
    top = H - 1
    zc = D // 2
    pad = {"roots": "soil", "icicles": "snow", "drips": "grass", "storm": "rock.shade"}[family]
    # a thin pad that tucks under the lip
    g.box(0, top - 1, max(0, zc - 2), W, top + 1, min(D, zc + 3), pad)
    n = {"A": 7, "B": 9}[var]
    xs = np.sort(rng.choice(np.arange(1, W - 2), size=min(n, W - 3), replace=False))
    for x in xs:
        L = int(rng.integers(H // 5, H - 2))
        if family == "roots":
            if rng.random() < 0.55:
                strand(g, int(x), top - 1, zc, L, "bark", rng, thick=1, wander=0.12, tip="bark.dark")
            else:
                strand(g, int(x), top - 1, zc + 1, L, "leaf", rng, thick=1, wander=0.08, tip="leaf.light",
                       leaf="leaf.light", leaf_p=0.2)
        elif family == "icicles":
            cone_down(g, x + 0.5, zc + 0.5, top - 1, max(3, L), rng.uniform(0.6, 1.6), "ice", tip="ice.light")
        elif family == "drips":
            r = rng.uniform(0.6, 1.4)
            role = "grass" if rng.random() < 0.6 else "choc"
            L = max(3, L // 2)
            cone_down(g, x + 0.5, zc + 0.5, top - 1, L, r, role)
            g.data[int(x), max(0, top - L), zc] = g.role(role + ".light")  # the drop at the end
        else:
            if rng.random() < 0.5:
                cone_down(g, x + 0.5, zc + 0.5, top - 1, max(3, L // 2), rng.uniform(0.8, 1.8), "stone.dark",
                          tip="rock.dark")
            else:
                strand(g, int(x), top - 1, zc + 1, L, "glass", rng, thick=1, wander=0.0, tip="glass.light")
    if family == "drips":  # sprinkles on the pad
        g.speckle(g.is_("grass"), "accent", 0.06, seed=ctx.seed + 1)
        g.speckle(g.is_("grass"), "accent2", 0.06, seed=ctx.seed + 2)
    if family == "storm":
        g.speckle(g.is_("rock.shade"), "leaf", 0.25, seed=ctx.seed + 1)


def build_under_hang(g: VoxelGrid, ctx, family: str):
    """Underside cluster, hung from a lobe or core tip: roots tangle (meadow), crystal cluster with glowing tips
    (crystal), candy drips (candy) or slate shards with rain (storm). (kit/under3: roots are the clustered tangle in
    _underside_families.build_root_tangle.)"""
    if family == "roots":
        import _underside_families
        return _underside_families.build_root_tangle(g, ctx)
    var = ctx.params.get("variant", "A")
    W, H, D = g.shape
    rng = np.random.default_rng(ctx.seed)
    top = H - 1
    X = np.arange(W)[:, None] + 0.5
    Z = np.arange(D)[None, :] + 0.5
    d = np.hypot(X - W / 2, Z - D / 2)
    capr = W / 2 - 2
    for y in range(top - 2, top + 1):
        g.data[:, y, :][d < capr] = g.role("rock.shade" if family != "drips" else "grass")
    n = {"A": 5, "B": 7}[var]
    for i in range(n):
        a = rng.uniform(0, 2 * np.pi)
        rad = rng.uniform(0, capr - 2)
        cx, cz = W / 2 + rad * np.cos(a), D / 2 + rad * np.sin(a)
        L = int(rng.uniform(0.3, 1.0) * (H - 4))
        if family == "roots":
            strand(g, int(cx), top - 2, int(cz), L, "bark" if i % 3 else "bark.dark", rng, thick=2 if i < 3 else 1,
                   wander=0.12, tip="bark.dark", leaf="leaf" if i % 2 else None, leaf_p=0.12)
        elif family == "crystals":
            r = rng.uniform(1.2, 2.6)
            cone_down(g, cx, cz, top - 2, max(4, L), r, "glass" if i % 2 else "ice", tip="glass.light")
            ty = top - 2 - max(4, L) + 1
            if ty >= 0 and i < 3:
                g.data[int(cx), ty, int(cz)] = g.role("glow")
        elif family == "drips":
            r = rng.uniform(1.0, 2.4)
            cone_down(g, cx, cz, top - 2, max(4, L // 2 + 2), r, "choc" if i % 2 else "grass", tip=None)
        else:
            if i % 3 == 0:
                strand(g, int(cx), top - 2, int(cz), L, "glass", rng, wander=0.0, tip="glass.light")
            else:
                cone_down(g, cx, cz, top - 2, max(4, L), rng.uniform(1.0, 2.4), "stone.dark", tip="rock.dark")
    if family == "drips":
        g.speckle(g.is_("grass"), "accent", 0.05, seed=ctx.seed + 1)
        g.speckle(g.is_("grass"), "flower_a", 0.05, seed=ctx.seed + 2)
