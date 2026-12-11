"""Shared crafting helpers for the structures and hub defs (owned by the structures modeller).

Everything here paints by role and adds no triangles: the detail is colour in the atlas, the silhouette stays simple.
Conventions: +X right, +Y up, front is -Z (grid row z = 0). All ranges half-open. Defs do
    sys.path.insert(0, <defs/structures>); from _helpers_structures import *
"""
from __future__ import annotations

import os
import sys

import numpy as np

_HERE = os.path.dirname(os.path.abspath(__file__))
_VOX = os.path.dirname(os.path.dirname(_HERE))
if _VOX not in sys.path:
    sys.path.insert(0, _VOX)
from voxkit import noise  # noqa: E402


def H(g, a, b=0, c=0, tag=0):
    """Per-cell hash in [0,1) from three integer arrays, keyed to the grid seed."""
    return noise.hash3(np.asarray(a), np.asarray(b) + 0 * np.asarray(a), np.asarray(c) + 0 * np.asarray(a), g.seed + 977 * tag)


def region(g, x0, y0, z0, x1, y1, z1):
    return (g.X >= x0) & (g.X < x1) & (g.Y >= y0) & (g.Y < y1) & (g.Z >= z0) & (g.Z < z1)


# ---- masonry -------------------------------------------------------------------------------------------------------
def ashlar(g, mask, course=3, lens=(5, 7, 6, 4), roles=("stone", "stone", "stone.light", "stone.shade"),
           seed=0, joint="stone.shade", joint_chance=0.55, base="stone"):
    """Coursed stone blocks. Each course (`course` voxels tall) gets its own block length and offset; every block
    takes a role at random; the lowest row of most courses is painted `joint` so the courses read as laid stone.
    Blocks wrap round corners (they count along x + z), which is what you want on a pillar."""
    cr = g.Y // course
    lens_a = np.asarray(lens)
    ln = lens_a[(H(g, cr, 0, 0, 11 + seed) * len(lens_a)).astype(int) % len(lens_a)]
    off = (H(g, cr, 1, 0, 12 + seed) * 8).astype(int)
    along = g.X + g.Z + off
    blk = along // ln
    r = H(g, blk, cr, 0, 13 + seed)
    n = len(roles)
    for i, role in enumerate(roles):
        g.paint(mask & (r >= i / n) & (r < (i + 1) / n), role)
    if joint:
        seam = (g.Y % course == 0) & (H(g, cr, 2, 0, 14 + seed) < joint_chance)
        g.paint(mask & seam, joint)
        # one voxel of vertical joint on the short faces of a few blocks, so the blocks read as separate stones
        vj = (along % ln == 0) & (H(g, blk, cr, 1, 15 + seed) < 0.35) & (g.Y % course != 0)
        g.paint(mask & vj, joint)


def cobbles(g, mask, roles=("stone", "stone.light", "stone.shade", "stone"), cell=3, seed=0, axis="y"):
    """Paving / cobble tops: a staggered grid of `cell` x `cell` stones in x,z, one role each, with a darker joint
    row on the near edge of every stone. Use for plaza tiles, bridge abutments, pen floors."""
    row = g.Z // cell
    stag = (row % 2) * (cell // 2 + 1)
    col = (g.X + stag) // cell
    r = H(g, col, row, 0, 21 + seed)
    n = len(roles)
    for i, role in enumerate(roles):
        g.paint(mask & (r >= i / n) & (r < (i + 1) / n), role)
    joint = ((g.X + stag) % cell == 0) | (g.Z % cell == 0)
    return joint


# ---- timber --------------------------------------------------------------------------------------------------------
def boards_y(g, mask, width=2, roles=("wood", "wood", "wood.light", "wood.shade"), seed=0, grain=0.07, nails=False):
    """Horizontal boards stacked up (width voxels tall), each board a random tone, with sparse grain streaks of the
    SAME role family and optional nail heads (metal) near the board ends."""
    b = g.Y // width
    r = H(g, b, 0, 0, 31 + seed)
    n = len(roles)
    for i, role in enumerate(roles):
        g.paint(mask & (r >= i / n) & (r < (i + 1) / n), role)
    # board-bottom edge a touch darker, so stacked boards separate
    if width >= 2:
        g.paint(mask & (g.Y % width == 0) & (H(g, g.X, g.Y, g.Z, 32 + seed) < 0.5), "wood.shade")
    streak = (H(g, (g.X + g.Z) // 3, g.Y // width, 0, 33 + seed) < grain) & (g.Y % width == width - 1)
    g.paint(mask & streak, "wood.light")
    if nails:
        end = ((g.X + g.Z + (H(g, b, 5, 0, 34 + seed) * 6).astype(int)) % 8 == 1) & (g.Y % width == width - 1)
        g.paint(mask & end & (H(g, b, 6, 0, 35 + seed) < 0.6), "metal")


def boards_x(g, mask, width=2, roles=("wood", "wood", "wood.light", "wood.shade"), seed=0, grain=0.08):
    """Vertical boards (width voxels wide along x+z), with the lowest voxel a shade darker (damp wood at the foot)."""
    b = (g.X + g.Z) // width
    r = H(g, b, 0, 0, 36 + seed)
    n = len(roles)
    for i, role in enumerate(roles):
        g.paint(mask & (r >= i / n) & (r < (i + 1) / n), role)
    g.paint(mask & ((g.X + g.Z) % width == 0) & (H(g, b, g.Y, 0, 37 + seed) < 0.18), "wood.shade")


def beam(g, x0, y0, z0, x1, y1, z1, role="bark", light="bark.light"):
    """A square timber with a lit top edge and darker underside."""
    g.box(x0, y0, z0, x1, y1, z1, role)
    if y1 - y0 >= 2:
        g.paint(region(g, x0, y1 - 1, z0, x1, y1, z1), light)
        g.paint(region(g, x0, y0, z0, x1, y0 + 1, z1), "bark.shade")


# ---- roofs ---------------------------------------------------------------------------------------------------------
def gable_roof_x(g, x0, x1, z0, z1, y0, over=2, thick=2, wall_role="wood", step=1, gable=True):
    """Stepped gable roof, ridge along X, spanning x0..x1 (already including any overhang) and z0..z1; the slope rises
    `step` voxels per voxel inwards from y0. Returns the ridge top y. Slopes are `thick` voxels so they read as
    shingled slabs; the gable ends are filled with wall_role between the slopes."""
    depth = z1 - z0
    ridge = y0
    for i in range(depth // 2 + 1):
        y = y0 + i * step
        za, zb = z0 + i, z1 - i
        if za >= zb:
            break
        ridge = y
        if zb - za <= 2 * thick:
            g.box(x0, y, za, x1, y + step, zb, "roof")
        else:
            g.box(x0, y, za, x1, y + step, za + thick, "roof")
            g.box(x0, y, zb - thick, x1, y + step, zb, "roof")
            if gable:
                g.box(x0 + over, y, za + thick, x1 - over, y + step, zb - thick, wall_role)
    return ridge + step


def shingles(g, mask, y_base, tile=3, rows=2, seed=0):
    """Roof tile pattern on the cells of `mask`: horizontal bands `rows` voxels tall (relative to y_base), staggered
    tile columns `tile` wide, each tile one of roof / roof.light / roof.shade, band bottoms darker, tile seams darker."""
    band = (g.Y - y_base) // rows
    colx = (g.X + (band % 2) * (tile // 2 + 1)) // tile
    r = H(g, colx, band, 0, 41 + seed)
    g.paint(mask & (r < 0.2), "roof.light")
    g.paint(mask & (r > 0.8), "roof.shade")
    g.paint(mask & ((g.Y - y_base) % rows == 0) & (r < 0.65), "roof.shade")
    g.paint(mask & ((g.X + (band % 2) * (tile // 2 + 1)) % tile == 0) & ((g.Y - y_base) % rows == 1), "roof.shade")


# ---- ornaments -----------------------------------------------------------------------------------------------------
RUNES = {
    # polylines in a 5 wide x 7 tall box, (x, y) with y down. Elder-futhark style: stems and diagonals, never boxes,
    # pluses or checks, so they cannot be mistaken for UI icons.
    "fehu": [[(0, 0), (0, 6)], [(0, 2), (4, 0)], [(0, 4), (4, 2)]],
    "uruz": [[(0, 6), (0, 0), (4, 2), (4, 6)]],
    "thurs": [[(0, 0), (0, 6)], [(0, 1), (4, 3), (0, 5)]],
    "ansuz": [[(0, 0), (0, 6)], [(0, 0), (4, 2)], [(0, 2), (4, 4)]],
    "raido": [[(0, 0), (0, 6)], [(0, 0), (4, 1), (4, 2), (0, 3)], [(0, 3), (4, 6)]],
    "kenaz": [[(4, 0), (0, 3), (4, 6)]],
    "wunjo": [[(0, 0), (0, 6)], [(0, 0), (4, 2), (0, 4)]],
    "hagal": [[(0, 0), (0, 6)], [(4, 0), (4, 6)], [(0, 2), (4, 4)]],
    "nauth": [[(2, 0), (2, 6)], [(0, 2), (4, 4)]],
    "jera": [[(1, 0), (0, 1), (0, 2), (1, 3)], [(3, 3), (4, 4), (4, 5), (3, 6)], [(1, 3), (3, 3)]],
    "sowilo": [[(3, 0), (1, 2), (3, 4)], [(1, 2), (1, 2)], [(3, 4), (1, 6)]],
    "tiwaz": [[(2, 0), (2, 6)], [(0, 2), (2, 0), (4, 2)]],
    "berkana": [[(0, 0), (0, 6)], [(0, 0), (3, 1), (3, 2), (0, 3)], [(0, 3), (3, 4), (3, 5), (0, 6)]],
    "othala": [[(2, 0), (4, 2), (2, 4), (0, 2), (2, 0)], [(2, 4), (0, 6)], [(2, 4), (4, 6)]],
    "algiz": [[(2, 0), (2, 6)], [(0, 0), (2, 3), (4, 0)]],
    "dagaz": [[(0, 0), (0, 6)], [(4, 0), (4, 6)], [(0, 0), (4, 6)], [(4, 0), (0, 6)]],
}


RUNES_S = {
    # the same alphabet drawn in a 3 x 5 box, for small pieces (pads, chests, stands)
    "fehu": [[(0, 0), (0, 4)], [(0, 1), (2, 0)], [(0, 2), (2, 1)]],
    "uruz": [[(0, 4), (0, 0), (2, 1), (2, 4)]],
    "ansuz": [[(0, 0), (0, 4)], [(0, 0), (2, 1)], [(0, 1), (2, 2)]],
    "kenaz": [[(2, 0), (0, 2), (2, 4)]],
    "algiz": [[(1, 0), (1, 4)], [(0, 0), (1, 2), (2, 0)]],
    "tiwaz": [[(1, 0), (1, 4)], [(0, 1), (1, 0), (2, 1)]],
    "hagal": [[(0, 0), (0, 4)], [(2, 0), (2, 4)], [(0, 1), (2, 3)]],
    "nauth": [[(1, 0), (1, 4)], [(0, 1), (2, 3)]],
}


def _line(p, q):
    (x0, y0), (x1, y1) = p, q
    n = max(abs(x1 - x0), abs(y1 - y0), 1)
    return [(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n)) for i in range(n + 1)]


def rune_cells(name, scale=1, small=False):
    cells = set()
    for poly in (RUNES_S if small else RUNES)[name]:
        for a, b in zip(poly, poly[1:] if len(poly) > 1 else poly):
            cells.update(_line(a, b))
    if scale > 1:
        cells = {(x * scale + i, y * scale + j) for x, y in cells for i in range(scale) for j in range(scale)}
    return cells


def carve_rune(g, name, cx, ytop, z, face=-1, depth=1, glow="glow", scale=1):
    """Cut a rune into a wall and put a Neon voxel at the bottom of the groove. face=-1: a front (-Z) face whose outer
    layer is z; face=+1: a back (+Z) face whose outer layer is z. cx = centre column, ytop = top row of the glyph."""
    cells = rune_cells(name, scale)
    wmax = max(x for x, _ in cells) + 1
    for (x, y) in cells:
        gx, gy = cx - wmax // 2 + x, ytop - y
        for d in range(depth):
            g.set(gx, gy, z + (d if face == -1 else -d), None)
        g.set(gx, gy, z + (depth if face == -1 else -depth), glow)


def lantern(g, x, y, z, size=2, body="glow", cap="bark"):
    """Small lantern: metal base and cap with a Neon core (keep Neon accents small: a 2-voxel core is 1 stud).
    (x, y, z) is the min corner of the core."""
    g.box(x - 1, y - 1, z - 1, x + size + 1, y, z + size + 1, cap)
    g.box(x, y, z, x + size, y + size, z + size, body)
    g.box(x - 1, y + size, z - 1, x + size + 1, y + size + 1, z + size + 1, cap)
    g.box(x, y + size + 1, z, x + size, y + size + 2, z + size, cap)


def stepped_arch_profile(half_w, rise):
    """Half-width per row above the springing line for a stepped elliptical arch (row 0 is the widest)."""
    return [int(round(half_w * np.sqrt(max(0.0, 1 - ((i + 0.5) / rise) ** 2)))) for i in range(rise)]


def moss(g, mask, role="grass", chance=0.35, seed=0, scale=3.0):
    """Moss patches on stone: low-frequency blobs in 3D noise, painted onto surface cells only."""
    n = noise.value3d(g.shape, scale, g.seed + 61 + seed, octaves=2)
    surf = g.exposed_top() | g.exposed_side()
    g.paint(mask & surf & (n > 1 - chance), role + ".shade")
    g.paint(mask & surf & (n > 1 - chance * 0.45), role)


def sym_x(g):
    g.mirror_x()


# ---- tier F helpers: author at S resolution, emit at 0.25 (every voxel becomes 2 x 2 x 2; triangles do not change) ----
def double(size):
    """META size for a piece authored at S resolution but built at F: doubles tuple or callable sizes. Callables see
    params; only variants that carry meta voxel 0.25 are doubled."""
    if callable(size):
        return lambda p, tile: tuple(2 * s for s in size(p, tile)) if p.get("meta", {}).get("voxel") == 0.25 else size(p, tile)
    return tuple(2 * s for s in size)


def build_half(fn):
    """Wrap an S-authored build(g, ctx) so it also works at F: builds on a half-size grid then repeats every voxel 2x2x2."""
    def wrapped(g, ctx):
        if ctx.voxel > 0.3:
            return fn(g, ctx)
        from voxkit.grid import VoxelGrid
        s = VoxelGrid(g.W // 2, g.H // 2, g.D // 2, seed=g.seed)
        fn(s, ctx)
        ids = np.zeros(256, dtype=np.uint8)
        for i, name in enumerate(s.roles):
            if i:
                ids[i] = g.role(name)
        up = np.repeat(np.repeat(np.repeat(s.data, 2, 0), 2, 1), 2, 2)
        g.data[:] = ids[up]
    return wrapped
