"""Shared crafting for the machines group (premium12). Roles only from atlas_slots.json, so nothing but meshes is uploaded.

A machine is one def file: META["variants"] are its parts (M_FireRate_Body, M_FireRate_Gun ...), all authored on the
SAME grid, so a part placed at the machine's origin is already in place. MACHINE in the same file names the parts,
their joints (in voxels of that grid) and their parent; _spec.py turns every MACHINE into MachineSpec.luau.
Conventions: +X right as seen from +Z, front (what the player sees) is +Z on stands and -Z on everything else."""
from __future__ import annotations

import os
import sys

import numpy as np

_HERE = os.path.dirname(os.path.abspath(__file__))
_VOX = os.path.dirname(os.path.dirname(_HERE))
if _VOX not in sys.path:
    sys.path.insert(0, _VOX)
from voxkit import roles as _roles  # noqa: E402

SLOTS = _roles.slot_table()
ISLES = ["hub", "meadow_a", "candy_a", "crystal_a", "storm_a"]


def known(role: str) -> bool:
    return _roles.ALIASES.get(role, role) in SLOTS or role in SLOTS


def meta(name, size, parts, budget=900, voxel=0.5, palettes=None, tags=(), **kw):
    """META for a machine: every part shares the grid, the shared atlas and no collision (the placement tool owns it)."""
    m = {"name": name, "category": "prop", "tags": ["machine", "floating", *tags], "palettes": palettes or ["hub"],
         "size": size, "voxel": voxel, "budget": budget, "texture": "shared", "collision": "none",
         "variants": {p: {} for p in parts}}
    m.update(kw)
    return m


# ---- masks -----------------------------------------------------------------------------------------------------------
def R(g, x0, y0, z0, x1, y1, z1):
    return (g.X >= x0) & (g.X < x1) & (g.Y >= y0) & (g.Y < y1) & (g.Z >= z0) & (g.Z < z1)


def _axes(g, axis):
    X, Y, Z = g.X + 0.5, g.Y + 0.5, g.Z + 0.5
    return {"x": (Y, Z, X), "y": (X, Z, Y), "z": (X, Y, Z)}[axis]


def disc2(g, a, b, r, c0, c1, inner=0.0):
    """disc across y in half-stud stairs, for 0.25 stud grids."""
    d = np.hypot((g.X // 2) * 2 + 1 - a, (g.Z // 2) * 2 + 1 - b)
    return (d <= r) & (d >= inner) & (g.Y >= c0) & (g.Y < c1)


def disc(g, axis, a, b, r, c0, c1, inner=0.0):
    """Round slab across `axis`, centre (a, b) in the other two axes (x: y,z  y: x,z  z: x,y), from c0 to c1."""
    A, B, C = _axes(g, axis)
    d = (A - a) ** 2 + (B - b) ** 2
    return (d <= r * r) & (d >= inner * inner) & (C > c0) & (C < c1)


def gear(g, axis, a, b, r, teeth, c0, c1, inner=0.0, depth=1.0):
    A, B, C = _axes(g, axis)
    ang = np.arctan2(B - b, A - a)
    rr = r - depth * (np.cos(ang * teeth) < 0)
    d = np.sqrt((A - a) ** 2 + (B - b) ** 2)
    return (d <= rr) & (d >= inner) & (C > c0) & (C < c1)


def ball(g, x, y, z, r, squash=1.0):
    return (g.X + 0.5 - x) ** 2 + ((g.Y + 0.5 - y) / squash) ** 2 + (g.Z + 0.5 - z) ** 2 <= r * r


def bitmap(g, rows, x0, y0, z0, z1, key, flip=False):
    """Extrudes a picture along z. rows[0] is the top; key maps characters to roles. Drawn as seen from +Z
    (flip=True: as seen from -Z)."""
    w = max(len(r) for r in rows)
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            role = key.get(ch)
            if role:
                x = x0 + (w - 1 - i if flip else i)
                g.box(x, y0 + len(rows) - 1 - j, z0, x + 1, y0 + len(rows) - j, z1, role)


# ---- finish ----------------------------------------------------------------------------------------------------------
def lit(g, *names, top=True, foot=True):
    """The kit's two-tone bevel: the top layer of a role one step lighter, the lowest exposed layer one step darker."""
    s = g.solid
    up = np.zeros_like(s)
    up[:, 1:, :] = s[:, :-1, :]
    dn = np.zeros_like(s)
    dn[:, :-1, :] = s[:, 1:, :]
    for n in names:
        m = g.is_(n)
        if top and known(n + ".light"):
            g.data[m & ~dn] = g.role(n + ".light")
        if foot and known(n + ".shade"):
            g.data[m & ~up & dn] = g.role(n + ".shade")


def band(g, x0, y0, z0, x1, y1, z1, role):
    g.paint(R(g, x0, y0, z0, x1, y1, z1), role)


def splat(g, axis, a, b, r, c0, c1, role, seed=0.0, lobes=7):
    """A paint splat: a round blob with uneven arms and a couple of flecks. The game's signature."""
    A, B, C = _axes(g, axis)
    ang = np.arctan2(B - b, A - a)
    d = np.sqrt((A - a) ** 2 + (B - b) ** 2)
    rr = r * (0.80 + 0.22 * np.cos(ang * lobes + seed) + 0.10 * np.cos(ang * 3 + seed * 2.1))
    m = (d <= rr) & (C > c0) & (C < c1)
    g.fill(m, role)
    return m


# ---- upgrade stands --------------------------------------------------------------------------------------------------
STAND = (20, 30, 12)  # 10 x 15 x 6 studs; board plate x 3..17, y 10..18, flush with z = 12


def stand_board(g, frame, edge="gold"):
    """The board every upgrade stand carries, at exactly the old place: plate 7 x 4 studs, centre (0, 7, 3), facing +Z."""
    g.box(2, 9, 9, 18, 19, 12, frame)
    g.box(3, 10, 11, 17, 18, 12, "trim")
    for x in (2, 17):
        for y in (9, 18):
            g.set(x, y, 11, edge)
            g.set(x, y, 10, edge)
    lit(g, frame, foot=False)


def stand_foot(g, role="stone", x0=1, x1=19):
    g.chamfer_box(x0, 0, 0, x1, 1, 12, role + ".shade", corner=2)
    g.chamfer_box(x0, 1, 0, x1, 2, 12, role, corner=2)
    m = g.is_(role) & (g.Y == 1)
    g.paint(m & (((g.X + g.Z) // 4) % 3 == 0), role + ".light")


# ---- hub and plot pieces ---------------------------------------------------------------------------------------------
STAR7 = ["...#...", "...#...", ".#####.", "#######", ".#####.", ".##.##.", "##...##"]
STAR9 = ["....#....", "...###...", "...###...", "#########", ".#######.", "..#####..", "..#####..", ".###.###.", ".#.....#."]
PAW = [".#..#.", ".#..#.", "#....#", "#.##.#", ".####.", ".####."]
DIGITS = {"1": ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
          "2": [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
          "3": [".###.", "#...#", "....#", "..##.", "....#", "#...#", ".###."]}


def octagon(g, cx, cz, r, y0, y1, role, step=1):
    """step=2 on a 0.25 stud grid: half-stud stairs, half the triangles."""
    dx, dz = np.abs((g.X // step) * step + step / 2 - cx), np.abs((g.Z // step) * step + step / 2 - cz)
    m = (dx <= r) & (dz <= r) & (dx + dz <= r * 1.45) & (g.Y >= y0) & (g.Y < y1)
    g.fill(m, role)
    return m


def gem(g, x, z, y0, h, r, role, tip=None):
    """An upright faceted crystal: straight shaft, stepped point."""
    for k in range(h):
        rr = r if k < h - r * 2 else max(0.5, r - (k - (h - r * 2)) * 0.5)
        dx, dz = np.abs(g.X + 0.5 - x), np.abs(g.Z + 0.5 - z)
        g.fill((dx <= rr) & (dz <= rr) & (dx + dz <= rr * 1.5 + 0.1) & (g.Y == y0 + k), role if k < h - 2 or not tip else tip)


# Portal shells: 48 x 58 x 12 voxels (24 x 29 x 6 studs), passage x 14..34, spring line y 34, rise 12: the old arch's
# numbers, so the hub's collision and the travel pad fit without a change.
PORTAL = (48, 58, 12)
PL, PR, SPRING, RISE = 14, 34, 34, 12


def opening(g, grow=0.0):
    hw, rise = 10 + grow, RISE + grow
    dy = np.maximum(g.Y + 0.5 - SPRING, 0)
    return (np.abs(g.X + 0.5 - 24) <= hw * np.sqrt(np.clip(1 - (dy / rise) ** 2, 0, 1))) & (g.Y >= 2) & (g.Y < SPRING + rise)


def pane(g):
    g.fill(opening(g) & (g.Z == 5) & ~g.solid, "water")


PAW2 = ["..##..##..", "..##..##..", "##......##", "##.####.##", "...####...", "..######..", "..######..", "...####..."]


def bitmapy(g, rows, x0, z0, y0, y1, role):
    """A picture laid flat, the top of it toward -Z."""
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch == "#":
                g.box(x0 + i, y0, z0 + j, x0 + i + 1, y1, z0 + j + 1, role)
