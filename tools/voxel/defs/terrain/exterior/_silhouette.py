"""Silhouette pieces for the floating-island rim (world/silhouette3, 13 Dec 2026): headlands, buttresses and corner
bastions that break the straight 128-stud rim runs and the square corners (art review pass 3, item 5).

They reuse the rock2 cliff field and painter in _exterior.py (so they take the kit lead's paint and grade changes), and
follow the cliff frame (piece-local, front = -Z, n = outward distance from the rim face plane):

- Headland T_Rock_Headland_64_H<h> (64 x (h + taper) x 36): replaces a 64-wide rim cliff of height h. The face plane is
  24 studs behind the front (z = 24), rock runs 12 back under the ground as on a cliff. Across the middle the face juts
  up to 24 studs out of the plane in a rounded nose; its top is a turf shelf SHELF studs under the cliff top (a lower
  ledge beyond the stage's fall barrier, so it never reads as walkable lawn behind an invisible wall), the rim cliff
  band above it stays on the plane under the rim lip. Below the cliff band the nose sweeps back in to the plane over
  the taper rows, so from below it reads as a headland, not a shelf. The ends are a plain cliff on the plane (open,
  like a cliff's), so it sits in a run of cliffs.
- Buttress T_Rock_Buttress_32_H<h> (32 x (h + taper) x 32): replaces a 32-wide rim cliff; a narrow rock rib jutting
  20 out of the plane, its top 10 under the cliff top, tapering down past the cliff foot.
- Bastion T_Rock_Bastion_H<h> (84 x (h + taper) x 84): an add-on outside a convex island corner, placed over the
  CornerOut. The island corner point is at (28, 28) (x, z); the island is x >= 28 and z >= 28. A circle of radius 40
  round a centre 14 inside the corner on the diagonal: it leaves the faces 52 from the corner, juts up to 26 out of
  them and 20 past the square corner (a rounded corner of radius 40 in plan), shelf top under the corner lip, shrinking
  to nothing outside the faces down the taper. Above the shelf it carries the corner's cliff top band (rounded 8 past
  the corner, like a CornerOut), so the composer drops the CornerOut where it places a bastion.
"""
from __future__ import annotations

import math

import numpy as np

import _exterior as X
from _exterior import field, hold, noise

TAPER = {48: 24, 32: 20, 24: 20}
SHELF = {"A": 6, "B": 9, "C": 5}          # turf shelf depth under the cliff top per variant (a variant's "shelf" param
                                          # overrides it: the hub's lobes, hub5, sit 2 under the lawn)


def _vprofile(dtop: np.ndarray, Hc: int, Hg: int, keep: float = 0.55) -> np.ndarray:
    """1 down the top `keep` of the cliff band, then a concave sweep back to 0 at the grid bottom."""
    a = Hc * keep
    t = np.clip((dtop - a) / max(1.0, Hg - a), 0.0, 1.0)
    return (1.0 - t) ** 1.6


def _paint(g, Hg: int, seed: int, sol: np.ndarray, deep: np.ndarray, shelf_top: np.ndarray):
    g.fill(sol, "rock")
    X.paint_rock(g, Hg, seed, ledge_cells=None, spill=2, crack_n=4, deep=deep, depth0=0.0, moss_top=6,
                 snap=X.CLIFF_P["yrun"])
    # turf on the cliff top band and on the shelf
    t = g.exposed_top() & ((g.Y == Hg - 1) | shelf_top)
    g.fill(t, "grass")


def build_jut(g, ctx, kind: str):
    """Headland ("head") or buttress ("rib") on a straight rim run."""
    var = ctx.params.get("variant", "A")
    shape_var = var if var in ("A", "B", "C") else "A"    # extra variants (shelf overrides) take A's outline
    W, Hg, D = g.shape
    Hc = int(ctx.params["cliff"])
    J = float(ctx.params["jut"])
    plane = D - X.BACK                      # z of the face plane (columns in front of it have n > 0)
    rng = np.random.default_rng(ctx.seed)
    s = np.arange(W)[:, None] + 0.5
    n = plane - (np.arange(D)[None, :] + 0.5)
    # the cliff band: the rock2 field over the top Hc rows (strata, buttresses, caves), on the plane
    F, _led = X.cliff_field(W, Hc, ctx.seed, shape_var)
    Ff = np.zeros((W, Hg))
    Ff[:, Hg - Hc:] = F
    # the nose outline: a rounded bump, off-centre per variant, edges held in 4-stud runs
    if kind == "head":
        c = W * {"A": 0.5, "B": 0.42, "C": 0.58}[shape_var]
        hw = W * {"A": 0.40, "B": 0.36, "C": 0.42}[shape_var]
        p = 2.6
    else:
        c = W * {"A": 0.5, "B": 0.46, "C": 0.54}[shape_var]
        hw = W * 0.30
        p = 1.8
    u = np.abs((np.arange(W) + 0.5 - c) / hw)
    bump = np.clip(1 - u ** p, 0, 1) ** 0.55
    wob = 0.82 + 0.3 * hold(noise.value2d(W, 1, 10.0, ctx.seed + 41)[:, 0], 4)
    o = hold(J * bump * wob, 4)                                       # (W,) nose offset at the top
    shelf = int(ctx.params.get("shelf", SHELF.get(var, 6) + (4 if kind == "rib" else 0)))
    Y = np.arange(Hg)
    dtop = (Hg - 1 - Y).astype(float)
    v = _vprofile(dtop, Hc, Hg, 0.5 if kind == "head" else 0.35)     # (Hg,)
    # face noise on the nose: strata courses proud or back by a stud or two, in 3-row steps
    nf = np.round((field(W, Hg, 6.0, 9.0, ctx.seed + 47) - 0.5) * 5)
    nf = hold(hold(nf, 4, 0), 3, 1)
    oy = o[:, None] * v[None, :] + np.where(o[:, None] > 2, nf, 0)   # (W, Hg) offset per row
    oy = hold(np.round(oy / 2) * 2, 4, 1)[:, ::1]
    # solid: (W, Hg, D)
    N = n[:, None, :]
    in_band = (dtop >= 0) & (Y >= Hg - Hc)
    cliff = in_band[None, :, None] & (N <= Ff[:, :, None]) & (N >= -X.BACK)
    nose = (N <= oy[:, :, None]) & (N >= np.where(in_band, -X.BACK, -6.0)[None, :, None]) & (o[:, None, None] > 1)
    nose &= in_band[None, :, None] | (oy[:, :, None] >= 2)
    sol = cliff | nose
    # the shelf: in front of the plane the nose stops `shelf` under the cliff top
    front = N > 1.0
    sol &= ~(front & (dtop[None, :, None] < shelf) & (oy[:, :, None] > 1.5) & ~cliff)
    # rows over the trimmed back (more than 1 behind the plane) stop TRIM under the top, as on a cliff
    inside = N < -1.0
    sol &= ~(inside & (dtop[None, :, None] < X.TRIM))
    # cliff band columns in front of the plane above the shelf keep only the cliff field
    deep = (N <= -2) & (N > -4) & in_band[None, :, None]
    shelf_top = (dtop[None, :, None] == shelf) & front
    _paint(g, Hg, ctx.seed, sol, deep & sol, shelf_top)


def build_bastion(g, ctx):
    """Rounded mass outside a convex island corner (island corner point at (P, P), island x >= P and z >= P): a circle
    of radius R round a centre `a` inside the corner on the diagonal, so it leaves both faces about L = a + sqrt(R^2 -
    a^2) from the corner and bulges past the square corner; it shrinks to the circle tangent to both faces down the
    taper (nothing outside at the bottom)."""
    var = ctx.params.get("variant", "A")
    B, Hg, _ = g.shape
    Hc = int(ctx.params["cliff"])
    P = float(ctx.params["corner"])
    a = float(ctx.params["centre"])
    R = float(ctx.params["radius"])
    x = np.arange(B)[:, None] + 0.5
    z = np.arange(B)[None, :] + 0.5
    C = P + a
    # the round outline in 4-stud plan blocks (a 1-stud staircase round a radius-40 arc costs about 3x the faces)
    xq, zq = np.floor(x / 4) * 4 + 2, np.floor(z / 4) * 4 + 2
    q = np.hypot(C - xq, C - zq)
    th = np.arctan2(C - xq, C - zq)
    lump = hold(noise.value2d(64, 1, 9.0, ctx.seed + 3)[:, 0], 3)
    li = np.clip((th / (np.pi / 2) * 63).astype(int), 0, 63)
    Rr = R * (0.93 + 0.14 * lump[li])
    outside = (x < P) | (z < P)
    collar = ~outside & ((x < P + 12) | (z < P + 12))
    Y = np.arange(Hg)
    dtop = (Hg - 1 - Y).astype(float)
    v = _vprofile(dtop, Hc, Hg, 0.45)
    v = hold(v[::-1], 6)[::-1]                                          # 6-row steps, counted from the top
    Rz = a + (Rr[:, :, None] - a) * v[None, None, :]
    Rz = np.round(Rz / 4) * 4
    sol = (q[:, :, None] <= Rz) & (outside | collar)[:, :, None]
    shelf = int(ctx.params.get("shelf", SHELF.get(var, 6) + 2))
    sol &= ~(dtop[None, None, :] < shelf)
    # the corner cap above the shelf (it stands in for the rim's CornerOut): the cliff top band round the square corner,
    # rounded 8 past it, 12 back under the ground, TRIM under the top behind the faces as on a cliff
    qc = np.hypot(np.clip(P - x, 0, None), np.clip(P - z, 0, None))
    cap2 = (qc <= 8) & (outside | collar)
    cap = cap2[:, :, None] & (dtop[None, None, :] < shelf + 1)
    cap &= ~((~outside & ((x > P + 1) | (z > P + 1)) & ~((x < P - 1) | (z < P - 1)))[:, :, None]
             & (dtop[None, None, :] < X.TRIM))
    sol |= cap
    sol = np.transpose(sol, (0, 2, 1))                                  # (B, Hg, B)
    shelf_top = (dtop[None, :, None] == shelf) & np.ones((B, 1, B), bool)
    _paint(g, Hg, ctx.seed, sol, np.zeros_like(sol), shelf_top)
