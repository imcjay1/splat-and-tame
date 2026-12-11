"""Shared builders for the crystal (Glassreach) set. Underscore files are skipped by the def scanner.

Everything paints with palette roles only. Crystal bodies use `leaf` (ice blue) or `leaf_alt` (lilac) with their
.light/.shade ramps, tips use `trim`, frost uses `grass` (the crystal palette's frost white), plinths use `rock` and
`stone`. Neon (`glow`) is kept to a few accent voxels per piece.
"""
from __future__ import annotations

import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
from voxkit import noise  # noqa: E402


def lay(g, x0, y, z0, x1, z1, role, cut=0):
    """One horizontal layer: a rectangle with its four corners notched by `cut` voxels (octagon look)."""
    g.box(x0, y, z0, x1, y + 1, z1, role)
    for k in range(cut):
        for (ax, az) in ((x0, z0), (x1 - 1, z0), (x0, z1 - 1), (x1 - 1, z1 - 1)):
            sx = 1 if ax == x0 else -1
            sz = 1 if az == z0 else -1
            for a in range(cut - k):
                g.set(ax + sx * a, y, az, None)
                g.set(ax, y, az + sz * a, None)


RAMPS = {"leaf": ("leaf.light", "leaf", "leaf.shade"), "leaf_alt": ("leaf_alt.light", "leaf_alt", "wood"),
         "stone": ("stone.light", "stone", "stone.shade"), "grass": ("grass.light", "grass", "grass.shade")}


def ramp(role):
    """(light, mid, shade). Lilac takes `wood` (a dusty violet) as its shade: leaf_alt.shade derives to a hot purple."""
    return RAMPS.get(role, (role + ".light", role, role + ".shade"))


def shard(g, cx, cz, y0, fw, h, lean=(0.0, 0.0), role="leaf", tip="trim", taper_from=0.55, lit=True, depth=None,
          glow=False, pt=0.8, q=None):
    """Faceted crystal prism, `fw` x `depth` voxels, `h` tall, narrowing linearly to a point and leaning by `lean`
    voxels (x, z) over its height. Width and lean change every `q` layers (chunky steps merge into fewer triangles).
    Three-tone facets: lit front-left, body front-right, shaded right face. `glow` puts a Neon vein down the front.
    Returns the top (x, y, z)."""
    light, mid, shade = ramp(role)
    depth = fw if depth is None else depth
    q = q or (1 if h < 14 else (2 if h < 30 else (3 if h < 50 else 4)))
    t0 = int(h * taper_from) // q * q
    nt = max(1, h - 1 - t0)
    top = (cx, y0 + h - 1, cz)
    for i in range(h):
        iq = min(i // q * q, h - 1)
        t = iq / max(1, h - 1)
        u = 0.0 if iq < t0 else ((iq - t0 + q) / (nt + q)) ** pt
        w = max(1, int(round(fw - (fw - 1) * u)))
        d = max(1, int(round(depth - (depth - 1) * u)))
        ox, oz = int(round(lean[0] * t)), int(round(lean[1] * t))
        x0, z0 = cx - w // 2 + ox, cz - d // 2 + oz
        cut = 2 if min(w, d) >= 9 else (1 if min(w, d) >= 4 else 0)
        base = shade if (i < max(1, h // 10) and h > 8) else mid
        lay(g, x0, y0 + i, z0, x0 + w, z0 + d, base, cut)
        if lit and w >= 3:
            g.box(x0 + cut, y0 + i, z0, x0 + w // 2, y0 + i + 1, z0 + 1, light if base == mid else base)
            g.box(x0 + w - 1, y0 + i, z0 + cut, x0 + w, y0 + i + 1, z0 + d - cut, shade)
        if i >= h - max(1, q - 1) and tip:
            g.box(x0, y0 + i, z0, x0 + w, y0 + i + 1, z0 + d, tip)
        top = (x0 + w // 2, y0 + i, z0 + d // 2)
        if glow and fw >= 5 and int(h * 0.18) <= i < int(h * 0.55) and i % 3 != 2:
            g.set(x0 + w // 2, y0 + i, z0, "glow")
    return top


def mound(g, cx, cz, rx, rz, h, role="rock", y0=0, seed=0, wobble=0.1, th=2, shrink=0.25):
    """Chunky stepped plinth of stone: octagonal tiers `th` voxels thick, each inset from the one below and nudged
    by a voxel so the stack looks quarried, not machined. Cheap in triangles (straight runs merge). Returns the mask."""
    rng = np.random.default_rng(g.seed + seed)
    m = np.zeros(g.shape, bool)
    n = max(1, -(-h // th))
    for i in range(n):
        inset = rx * shrink * i / max(1, n - 1) if n > 1 else 0
        jx, jz = int(rng.integers(-1, 2)), int(rng.integers(-1, 2))
        a, b = max(2, int(round(rx - inset))), max(2, int(round(rz - inset * rz / rx)))
        c = max(1, int(min(a, b) * 0.4))
        yy = y0 + i * th
        m |= g.chamfer_box(int(cx) - a + jx, yy, int(cz) - b + jz, int(cx) + a + jx, min(yy + th, y0 + h), int(cz) + b + jz,
                           role, corner=c)
    return m


def rock_skin(g, frost_depth=1, drip=2):
    """Banded rock with a frost cap: shade at the foot, rock in the middle, stone on top, frost on the top faces."""
    m = g.is_any("rock")
    if m.any():
        g.strata([(2, "rock.shade"), (5, "rock"), (99, "rock")], wobble=1, scale=4, under=("rock",))
        g.speckle(g.is_("rock"), "rock.shade", 0.12, seed=1)
        g.speckle(g.is_("rock"), "rock.light", 0.07, seed=2)
    g.grass_cap("grass", depth=frost_depth, drip=drip, drip_chance=0.5, light_chance=0.25, shade_chance=0.1,
                under=("rock", "rock.shade", "rock.light", "stone"))


def diamond(g, cx, cy, cz, rx, ry, rz, role, tip=None, ry_down=None, q=2):
    """Chunky gem: octagonal layers that shrink toward both points in steps of `q` layers. Lower half shaded, upper
    half sunlit, `tip` colours the top point. cx, cy, cz is the widest layer's centre."""
    light, mid, shade = ramp(role)
    ryd = ry if ry_down is None else ry_down
    ix, iz = int(round(cx)), int(round(cz))
    m0 = g.solid.copy()
    for dy in range(-ryd, ry, 1):
        frac = (abs(dy) // q * q + (0 if dy >= 0 else q)) / (ry if dy >= 0 else ryd)
        k = max(0.0, 1.0 - frac)
        a, b = int(round(rx * k)), int(round(rz * k))
        if a < 1 or b < 1:
            continue
        c = max(0, min(a, b) // 3)
        r = shade if dy < 0 else (light if dy >= ry * 0.45 else mid)
        _lay_y(g, ix - a, int(cy) + dy, iz - b, ix + a, iz + b, r, c)
    if tip:
        ys = np.where(g.solid & ~m0)[1]
        if len(ys):
            g.paint((g.Y == ys.max()) & g.solid & ~m0, tip)
    return g.solid & ~m0


def _lay_y(g, x0, y, z0, x1, z1, role, cut):
    if 0 <= y < g.H:
        lay(g, x0, y, z0, x1, z1, role, cut)


def icicle(g, cx, cz, ytop, fw, h, role="leaf", tip="trim", depth=None):
    """Hanging cone: widest at ytop (its top layer), narrowing downward to a point `h` layers below."""
    light, mid, shade = ramp(role)
    depth = fw if depth is None else depth
    for i in range(h):
        u = i / max(1, h)
        w, d = max(1, int(round(fw * (1 - u)))), max(1, int(round(depth * (1 - u))))
        y = ytop - i
        if y < 0:
            break
        r = tip if (i == h - 1 and tip) else (light if i < 2 else mid)
        lay(g, cx - w // 2, y, cz - d // 2, cx - w // 2 + w, cz - d // 2 + d, r, 0)


def glow_dots(g, mask, n, seed=0, role="glow"):
    """Turn n exposed cells of mask into Neon accents (kept tiny: a few per piece)."""
    idx = np.argwhere(mask & g.solid)
    if len(idx) == 0:
        return
    r = np.random.default_rng(g.seed + 77 + seed)
    for i in r.choice(len(idx), size=min(n, len(idx)), replace=False):
        g.set(*[int(v) for v in idx[i]], role)


def crystal_cluster(g, cx, cz, rad, hmain, n, roles, base_h=3, seed=0, glow=False, spread=0.30, skin=True):
    """Rock footing with one tall central shard and `n` satellites on a ring, leaning outward."""
    rng = np.random.default_rng(g.seed + seed)
    mound(g, cx, cz, rad * 0.88, rad * 0.8, base_h, "rock", seed=seed + 1, wobble=0.15)
    fw = max(4, int(hmain * 0.27))
    shard(g, cx, cz, base_h - 1, fw, hmain, lean=(int(rng.integers(-1, 2)), -1), role=roles[0], glow=glow)
    a0 = rng.random() * 6.2832
    for i in range(n):
        a = a0 + 6.2832 * i / n + rng.uniform(-0.25, 0.25)
        r = rad * rng.uniform(0.5, 0.72)
        h = int(hmain * rng.uniform(0.34, 0.7))
        w = max(3, int(h * 0.27))
        c, s = np.cos(a), np.sin(a)
        shard(g, cx + int(round(r * c)), cz + int(round(r * s)), base_h - 1, w, h,
              lean=(c * h * spread, s * h * spread), role=roles[(i + 1) % len(roles)])
    if skin:
        rock_skin(g)


def rubble(g, cx, cz, rad, n, seed=0, role="rock", maxh=2):
    """A few loose stones round a piece's foot (2 to 4 voxels), frost-capped by rock_skin."""
    rng = np.random.default_rng(g.seed + 500 + seed)
    for _ in range(n):
        a = rng.uniform(0, 6.2832)
        r = rad * rng.uniform(0.85, 1.0)
        x, z = int(cx + r * np.cos(a)), int(cz + r * np.sin(a))
        s = int(rng.integers(2, 4))
        g.box(x, 0, z, x + s, int(rng.integers(1, maxh + 1)), z + s, role)


def pine(g, cx, cz, r0, tiers, role, y0=5, tier_h=8, step=7, trunk_h=9, tipcrystal=False):
    """Stepped fir: bark trunk, then `tiers` octagonal skirts, each narrower and higher, frost on the top ledges."""
    light, mid, shade = ramp(role)
    g.box(cx - 2, 0, cz - 2, cx + 2, trunk_h, cz + 2, "bark")
    g.box(cx - 3, 0, cz - 2, cx + 3, 1, cz + 2, "bark")
    g.box(cx - 2, 0, cz - 3, cx + 2, 1, cz + 3, "bark")
    g.planks(g.is_("bark"), ("bark", "bark", "bark.shade", "wood"), width=1, axis="x")
    dec = max(1.0, (r0 - 2) / max(1, tiers - 1) * 0.9)
    top_y = y0
    leafm = np.zeros(g.shape, bool)
    for k in range(tiers):
        rk = r0 - k * dec
        yk = y0 + k * step
        nst = max(1, tier_h // 2)
        for i in range(tier_h):
            rad = max(1, int(round(rk - (i // 2) * (rk - 1) * 0.8 / nst)))
            c = max(1, rad // 2)
            r = shade if i < 2 else (light if i >= tier_h - 2 else mid)
            leafm |= g.chamfer_box(cx - rad, yk + i, cz - rad, cx + rad, yk + i + 1, cz + rad, r, corner=c)
        top_y = yk + tier_h
    if tipcrystal:
        shard(g, cx, cz, top_y - 2, 4, 11, role=role, q=1)
    else:
        g.box(cx - 1, top_y, cz - 1, cx + 1, top_y + 2, cz + 1, light)
        g.box(cx, top_y + 2, cz, cx + 1, top_y + 3, cz + 1, "trim")
    tops = g.exposed_top() & leafm
    g.speckle(tops, "grass", 0.55, seed=3)
    g.speckle(tops, "grass.light", 0.15, seed=4)


def glass_tree(g, cx, cz, roles, trunk_h, cy, big, small, tw=4):
    """Crystal trunk, crown of gem blocks, icicle fringe, glow fruit."""
    shard(g, cx, cz, 0, tw + 2, trunk_h + 2, lean=(1, 0), role=roles[0], tip=None, taper_from=1.0, q=3)
    g.box(cx - tw // 2 - 3, 0, cz - tw // 2 - 3, cx + tw // 2 + 3, 2, cz + tw // 2 + 3, "rock")
    g.grass_cap("grass", depth=1, drip=1, under=("rock",))
    diamond(g, cx + 1, cy + 2, cz, big, int(big * 1.35), big, roles[0], tip="trim", ry_down=int(big * 0.85), q=2)
    for (dx, dz, dy, r) in ((big - 1, 2, -big // 2, roles[1]), (-big + 1, -2, -big // 2 + 1, roles[1]),
                            (1, big - 1, -big // 2 - 1, roles[0]), (-2, -big + 1, -big // 2, roles[0])):
        diamond(g, cx + dx, cy + dy, cz + dz, small, small, small, r, tip="trim", ry_down=int(small * 0.8), q=2)
    rng = np.random.default_rng(g.seed + 9)
    for i in range(7):
        a = 6.2832 * i / 7
        x, z = cx + int(round(np.cos(a) * big * 0.7)), cz + int(round(np.sin(a) * big * 0.7))
        icicle(g, x, z, cy - int(big * 0.55), 3, int(rng.integers(4, 8)), role=roles[i % 2])
    glow_dots(g, g.exposed_side() & (g.Y > cy) & g.is_any("leaf", "leaf_alt", "leaf.light", "leaf_alt.light"), 4, seed=1)
