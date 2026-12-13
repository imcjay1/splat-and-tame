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


def ramp(role):
    """(light, mid, shade) for any role: palettes v3 define proper .light and .shade for every role, lilac included."""
    return (role + ".light", role, role + ".shade")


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


def edge_hi(g, mask_roles, to):
    """Edge highlight: top-facing cells of `mask_roles` that sit on a silhouette edge (an open horizontal neighbour) go
    to `to`. Crisp and readable, unlike speckle."""
    m = g.is_any(*mask_roles) & g.exposed_top()
    s = g.solid
    open_n = np.zeros(g.shape, bool)
    for ax, sh in ((0, 1), (0, -1), (2, 1), (2, -1)):
        open_n |= ~np.roll(s, sh, axis=ax)
    g.paint(m & open_n, to)


def rock_skin(g, frost_depth=1, drip=2):
    """Banded rock: three big bands (shade foot, rock, stone top) with a frost cap and bright edge highlights."""
    m = g.is_any("rock")
    if m.any():
        g.strata([(3, "rock.shade"), (9, "rock"), (99, "rock")], wobble=0, scale=6, under=("rock",))
    g.grass_cap("grass", depth=frost_depth, drip=drip, drip_chance=0.5, light_chance=0.25, shade_chance=0.1,
                under=("rock", "rock.shade", "rock.light", "stone"))
    edge_hi(g, ("grass",), "grass.light")
    edge_hi(g, ("rock", "stone"), "rock.light")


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


def facet_shard(g, cx, cz, y0, w, d, h, role="leaf", lean=(0, 0), slant=1, tipn=None, tip="trim", core=False, q=2):
    """Faceted crystal: a w x d prism leaning by `lean` voxels over its height (stepped every `q` layers) that ends in
    an ANGLED tip: `tipn` layers each narrower than the last, all pushed to one side (`slant` +1 or -1) so the top
    reads as a sloped cut with a point, not a flat block. Three-tone sides (lit front, shaded right and foot). `core`
    inlays a Neon slit up the front face. Returns (x, y, z) of the apex."""
    light, mid, shade = ramp(role)
    tipn = max(3, int(h * 0.24)) if tipn is None else tipn
    bh = max(1, h - tipn)
    ox = oz = 0
    for i in range(bh):
        t = i / max(1, h - 1)
        iq = i // q * q / max(1, h - 1)
        ox, oz = int(round(lean[0] * iq)), int(round(lean[1] * iq))
        x0, z0 = cx - w // 2 + ox, cz - d // 2 + oz
        cut = 1 if min(w, d) >= 5 else 0
        base = shade if i < max(1, min(3, h // 9)) else mid
        lay(g, x0, y0 + i, z0, x0 + w, z0 + d, base, cut)
        if w >= 3 and base == mid:
            g.box(x0 + cut, y0 + i, z0, x0 + w - 1, y0 + i + 1, z0 + 1, light)
        if w >= 3:
            g.box(x0 + w - 1, y0 + i, z0 + cut, x0 + w, y0 + i + 1, z0 + d - cut, shade)
        if core and w >= 6 and int(h * 0.18) <= i < int(h * 0.62):
            gx = x0 + w // 2
            g.set(gx - 1, y0 + i, z0, shade)
            g.set(gx + 1, y0 + i, z0, shade)
            g.set(gx, y0 + i, z0, "glow")
    x0, z0 = cx - w // 2 + ox, cz - d // 2 + oz
    top = (cx, y0 + bh, cz)
    for j in range(tipn):
        f = (j + 1) / (tipn + 1)
        wj, dj = max(1, int(round(w * (1 - f)))), max(1, int(round(d * (1 - 0.65 * f))))
        xj = x0 + (w - wj if slant > 0 else 0)
        zj = z0 + (d - dj) // 2
        last = j == tipn - 1
        lay(g, xj, y0 + bh + j, zj, xj + wj, zj + dj, tip if (last and tip) else (light if j < tipn - 1 else mid), 0)
        if wj >= 2 and not last:
            g.box(xj + (wj - 1 if slant > 0 else 0), y0 + bh + j, zj, xj + (wj if slant > 0 else 1), y0 + bh + j + 1, zj + dj, shade)
        top = (xj + wj // 2, y0 + bh + j, zj + dj // 2)
    return top


def cluster2(g, cx, cz, rad, hmain, n, roles, base_h=3, seed=0, core=False, spread=0.28, pk=0.62, mw=None):
    """Hero crystal cluster: a small frosted footing, one tall faceted mother crystal (optional glow core) and `n`
    satellites that splay outward with alternating tip slants, plus two low stubs."""
    rng = np.random.default_rng(g.seed + seed)
    mound(g, cx, cz, rad * pk, rad * pk * 0.9, base_h, "rock", seed=seed + 1)
    mw = mw or max(5, int(hmain * 0.3))
    facet_shard(g, cx, cz, base_h - 1, mw, max(4, int(mw * 0.8)), hmain, roles[0], lean=(int(rng.integers(-2, 3)), -1), slant=1, core=core)
    a0 = rng.random() * 6.2832
    for i in range(n):
        a = a0 + 6.2832 * i / n + rng.uniform(-0.2, 0.2)
        r = rad * rng.uniform(0.38, 0.55)
        h = int(hmain * rng.uniform(0.36, 0.72))
        w = max(3, int(h * 0.3))
        c, s = np.cos(a), np.sin(a)
        facet_shard(g, cx + int(round(r * c)), cz + int(round(r * s)), base_h - 1, w, max(3, w - 1), h,
                    roles[(i + 1) % len(roles)], lean=(c * h * spread, s * h * spread), slant=1 if i % 2 else -1)
    for i in range(2):
        a = a0 + 3.3 + i * 2.2
        r = rad * 0.72
        h = max(5, int(hmain * 0.18))
        facet_shard(g, cx + int(round(r * np.cos(a))), cz + int(round(r * np.sin(a))), 0, max(3, h // 3), max(3, h // 3), h,
                    roles[(i + 2) % len(roles)], lean=(np.cos(a) * 3, np.sin(a) * 3), slant=1 - 2 * i)
    rock_skin(g)


def lobe(g, x, y, z, h, roles, rng, spread=3, n=3, w=5):
    """A crown lobe: 1 tall faceted crystal and `n` shorter ones splayed round it, every tip slanted a different way."""
    facet_shard(g, x, z, y, w, max(3, w - 1), h, roles[0], lean=(int(rng.integers(-1, 2)), int(rng.integers(-1, 2))), slant=1)
    for i in range(n):
        a = 6.2832 * i / n + rng.uniform(0, 1.0)
        c, s = np.cos(a), np.sin(a)
        hh = int(h * rng.uniform(0.55, 0.8))
        facet_shard(g, x + int(round(c * 3)), z + int(round(s * 3)), y, max(3, w - 2), max(3, w - 2), hh, roles[(i + 1) % len(roles)],
                    lean=(c * 5, s * 5), slant=1 if i % 2 else -1)


def glass_tree2(g, cx, cz, roles, trunk_h, tw, nl, limb_h, lobe_h, reach, seed=0, w=5):
    """Glass tree: stocky faceted trunk, `nl` branching glass limbs that lean out (stepped), each carrying a lobe of
    faceted crystals; irregular on purpose. Frosted footing and a couple of glow accents."""
    rng = np.random.default_rng(g.seed + seed)
    mound(g, cx, cz, tw * 1.7, tw * 1.5, 3, "rock", seed=seed + 2, th=1, shrink=0.2)
    ox = 2
    facet_shard(g, cx, cz, 2, tw + 1, tw, trunk_h, roles[0], lean=(ox, 1), slant=1, tipn=1, tip=None, q=3)
    tx, tz = cx + ox, cz + 1
    ty = trunk_h + 1
    a0 = rng.random() * 6.2832
    for i in range(nl):
        a = a0 + 6.2832 * i / nl + rng.uniform(-0.3, 0.3)
        c, s = np.cos(a), np.sin(a)
        rr = reach * rng.uniform(0.8, 1.15)
        lh = int(limb_h * rng.uniform(0.85, 1.15))
        y0 = ty - int(rng.integers(5, 9))
        lw = max(3, tw - 1)
        facet_shard(g, tx, tz, y0, lw, lw, lh, roles[(i + 1) % 2], lean=(c * rr, s * rr), slant=1, tipn=1, tip=None, q=2)
        ex, ez = tx + int(round(c * rr)), tz + int(round(s * rr))
        lobe(g, ex, y0 + lh, ez, int(lobe_h * rng.uniform(0.8, 1.15)), [roles[(i + 1) % 2], roles[i % 2]], rng, n=3, w=w)
    lobe(g, tx, ty, tz, int(lobe_h * 1.25), roles, rng, n=4, w=w + 1)
    g.grass_cap("grass", depth=1, drip=1, under=("rock",))
    edge_hi(g, ("grass",), "grass.light")
    glow_dots(g, g.exposed_side() & (g.Y > ty + 4) & g.is_any("leaf", "leaf_alt", "leaf.light", "leaf_alt.light"), 5, seed=1)


# ---------------------------------------------------------------- ground tiles (v3)
def _band(n, centre, half):
    return np.abs(n - centre) < half


def ground_tile(g, ctx, kind, bumps=0, seed=0):
    """Walkable ground tile, T x T voxels (32 = 16 studs, 64 = 32 studs), 9 tall, walkable top at row 8 (the kit's
    ground_y), soil below a three-voxel cap. Every pattern wraps at the tile edge (noise `period=T`), so tiles abut with
    no seam. Contrast comes from patterning, hairline cracks and tiny raised studs, never from dark ground: every top
    colour used here stays within the island's creature-readability band (crystal tops L* 77 to 97, storm tops at or
    below the lawn)."""
    T = g.W
    top = (g.Y >= 5) & (g.Y < 8)
    surf = g.Y == 7
    g.box(0, 0, 0, T, 5, T, "soil")
    k = T / 32.0

    def nz(scale, s, octaves=2):
        return noise.value2d(T, T, scale * k ** 0.5 * 2 if False else scale, g.seed + s, octaves=octaves, period=T)[:, None, :]

    if kind == "ice":            # blue-ice: a strong ice floor with deep ice.shade streaks and pale ice.light glints
        g.box(0, 5, 0, T, 8, T, "ice")
        n = nz(8.0, seed + 1)
        wave = (g.X * 0.5 + g.Z * 0.9 + n * 14.0) % 10.0
        g.paint(top & (wave < 1.6), "ice.shade")
        g.paint(top & (wave >= 5.0) & (wave < 5.8), "ice.light")
        g.paint(top & (nz(6.0, seed + 2) > 0.7), "ice.light")
        g.paint(surf & (nz(5.0, seed + 3) > 0.84), "snow")
        g.speckle(surf, "ice.shade", 0.012, seed=seed + 4)
    elif kind == "frost":        # teal-frost: frost lawn with broad teal patches (cloth2) and glass-blue flecks
        g.box(0, 5, 0, T, 8, T, "grass")
        g.paint(top & (nz(7.0, seed + 1) > 0.42), "cloth2")
        g.paint(top & (nz(5.0, seed + 2) > 0.74), "glass.light")
        g.speckle(surf, "cloth2.shade", 0.05, seed=seed + 3)
        g.speckle(surf, "grass.light", 0.06, seed=seed + 4)
    elif kind == "lilac":        # lilac-crystal: lilac field with pale stone patches and lilac studs
        g.box(0, 5, 0, T, 8, T, "leaf_alt")
        g.paint(top & (nz(7.0, seed + 1) > 0.6), "leaf_alt.light")
        g.paint(top & (nz(5.0, seed + 4) > 0.7), "leaf_alt.shade")
        g.paint(top & (nz(4.5, seed + 2) > 0.8), "snow")
        g.speckle(surf, "leaf_alt.shade", 0.03, seed=seed + 3)
    elif kind == "cracked":      # cracked-ice: snow with hairline ice.shade cracks and ice slabs
        g.box(0, 5, 0, T, 8, T, "snow")
        n = nz(9.0, seed + 1, 2)
        g.paint(top & (nz(10.0, seed + 5) > 0.58), "ice.light")
        g.paint(top & _band(n, 0.5, 0.03), "ice.shade")
        n2 = nz(6.0, seed + 6, 2)
        g.paint(top & _band(n2, 0.5, 0.02), "ice")
        g.paint(top & (nz(5.0, seed + 7) > 0.7), "ice")
    else:
        raise ValueError(kind)
    # (pass 5) second texture layer: soft spots, a broad tone, worn streaks and glint specks
    from voxkit import shapes as _sh
    _spot, _tone = {"ice": ("ice.shade", "ice.light"), "frost": ("cloth2.shade", "glass.light"), "lilac": ("leaf_alt.shade", "leaf_alt.light"),
                    "cracked": ("ice", "ice.light")}[kind]
    _sh.ground_decals(g, top, _spot, _tone, seed=seed, worn_role="ice.light" if kind != "cracked" else None,
                      cluster_roles=("snow",) if kind in ("frost", "lilac") else ())
    rng = np.random.default_rng(g.seed + seed + 9)
    for i in range(bumps):
        x, z = int(rng.integers(5, T - 7)), int(rng.integers(5, T - 7))
        w = int(rng.integers(2, 4))
        role = {"ice": "ice.light", "frost": "snow", "lilac": "leaf_alt", "cracked": "ice"}[kind]
        g.box(x, 8, z, x + w, 9, z + w, role)
