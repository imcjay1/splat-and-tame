"""Shared builders for the storm (Thunderhead) set. Underscore files are skipped by the def scanner.

Palette use: slate is `rock` / `stone` (with .shade/.light), storm moss `grass`, clouds `snow` / `trim` / `stone.light`,
metal `metal`, copper-gold `gold`, lightning yellow `accent` / `cloth`, teal `leaf` / `leaf_alt`. Neon (`glow`, teal) is
only ever an accent: bolt cracks, rod tips, coil rings, a few sparks.
"""
from __future__ import annotations

import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "crystal"))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))
from _crystal_helpers import lay, glow_dots, edge_hi  # noqa: E402,F401
from voxkit import noise  # noqa: E402,F401

TONES = {"light": ("cloud.light", "cloud", "cloud.shade"), "dark": ("cloud_grey.light", "cloud_grey", "cloud_dark"),
         "wisp": ("cloud", "leaf.light", "leaf"), "mist": ("cloud", "cloud_grey.light", "cloud_grey")}


def puff(g, cx, cy, cz, rx, ry, rz, tone="light", ry_down=None, q=2, cut=3, flat_top=False):
    """Chunky cloud lump: octagonal layers swelling then shrinking, top lit, underside shaded. cx, cy, cz is the widest
    layer's centre. Returns the mask of cells it added."""
    top, mid, bot = TONES[tone] if isinstance(tone, str) else tone
    ryd = ry if ry_down is None else ry_down
    ix, iz = int(round(cx)), int(round(cz))
    before = g.solid.copy()
    for dy in range(-ryd, ry):
        qd = dy // q * q if dy >= 0 else -((-dy + q - 1) // q) * q
        span = ry if dy >= 0 else ryd
        u = min(1.0, abs(qd) / max(1, span))
        k = np.sqrt(max(0.0, 1.0 - u * u)) if not (flat_top and dy >= 0) else 1.0
        a, b = int(round(rx * k)), int(round(rz * k))
        if a < 1 or b < 1:
            continue
        y = int(cy) + dy
        if not (0 <= y < g.H):
            continue
        r = bot if dy < -ryd * 0.35 else (top if dy >= ry * 0.4 else mid)
        lay(g, ix - a, y, iz - b, ix + a, iz + b, r, min(cut, max(0, min(a, b) // 2)))
    return g.solid & ~before


def slate_skin(g, moss=True, drip=2):
    """Slate in three big bands (dark foot, mid, pale top), a moss cap and bright edge highlights. No speckle."""
    g.strata([(3, "rock.shade"), (9, "rock"), (99, "stone")], wobble=0, scale=6, under=("rock",))
    if moss:
        g.grass_cap("grass", depth=1, drip=drip, drip_chance=0.45, light_chance=0.25, shade_chance=0.1, under=("rock", "stone"))
    edge_hi(g, ("grass",), "grass.light")
    edge_hi(g, ("rock", "stone"), "stone.light")


def plinth(g, cx, cz, rx, rz, h=3, role="rock", seed=0, th=1, shrink=0.2):
    rng = np.random.default_rng(g.seed + seed)
    n = max(1, -(-h // th))
    for i in range(n):
        inset = rx * shrink * i / max(1, n - 1) if n > 1 else 0
        a, b = max(2, int(round(rx - inset))), max(2, int(round(rz - inset * rz / rx)))
        yy = i * th
        g.chamfer_box(int(cx) - a, yy, int(cz) - b, int(cx) + a, min(yy + th, h), int(cz) + b, role, corner=max(1, int(min(a, b) * 0.35)))


def pole(g, cx, cz, y0, y1, w=2, role="metal", rings=(), ring_role="metal.light"):
    g.box(cx - w // 2, y0, cz - w // 2, cx - w // 2 + w, y1, cz - w // 2 + w, role)
    for y in rings:
        g.box(cx - w // 2 - 1, y, cz - w // 2 - 1, cx - w // 2 + w + 1, y + 1, cz - w // 2 + w + 1, ring_role)


def bolt(g, x, y_top, z, length, seed=0, role="glow", jog=2):
    """Zig-zag Neon bolt, 1 voxel wide, running down from y_top."""
    rng = np.random.default_rng(g.seed + 300 + seed)
    cx = x
    y = y_top
    while y > y_top - length:
        seg = int(rng.integers(2, 5))
        for _ in range(seg):
            g.set(cx, y, z, role)
            y -= 1
        d = int(rng.integers(-jog, jog + 1))
        for s in range(abs(d)):
            cx += 1 if d > 0 else -1
            g.set(cx, y + 1, z, role)


def bloom_petals(g, cx, cz, y, role, n=6, h=6, ring=2, tip="trim"):
    for i in range(n):
        a = 6.2832 * i / n + 0.3
        c, s = np.cos(a), np.sin(a)
        px, pz = cx + int(round(c * ring)), cz + int(round(s * ring))
        ox, oz = c * 2.2, s * 2.2
        for j in range(h):
            t = j / max(1, h - 1)
            w = 3 if t < 0.6 else 2
            x0 = px - w // 2 + int(round(ox * t))
            z0 = pz - w // 2 + int(round(oz * t))
            g.box(x0, y + j, z0, x0 + w, y + j + 1, z0 + w, role + ".light" if t > 0.7 else role)


def cloud_tree(g, cx, cz, tones, trunk_h, cy, big, small, tw=4, seed=0):
    rng = np.random.default_rng(g.seed + seed)
    # bent trunk: three offset sections, root flare
    g.box(cx - tw // 2 - 1, 0, cz - tw // 2 - 1, cx + tw // 2 + 1, 2, cz + tw // 2 + 1, "bark")
    ox = 0
    for i, (y0, y1) in enumerate(((0, trunk_h // 3), (trunk_h // 3, 2 * trunk_h // 3), (2 * trunk_h // 3, trunk_h))):
        ox += (-1, 2, -1)[i]
        g.box(cx - tw // 2 + ox, y0, cz - tw // 2, cx + tw // 2 + ox, y1, cz + tw // 2, "bark")
    g.planks(g.is_("bark"), ("bark", "bark", "wood", "bark.shade"), width=1, axis="x")
    puff(g, cx + ox, cy, cz, big, int(big * 1.15), big, tones[0], ry_down=int(big * 0.6))
    for i, (dx, dz, dy) in enumerate(((big - 1, 2, -2), (-big + 1, -2, -3), (2, big - 1, -3), (-2, -big + 1, -2))):
        puff(g, cx + ox + dx, cy + dy, cz + dz, small, int(small * 0.8), small, tones[(i + 1) % len(tones)], ry_down=int(small * 0.6))
    for i in range(6):
        a = 6.2832 * i / 6
        x, z = cx + ox + int(round(np.cos(a) * big * 0.75)), cz + int(round(np.sin(a) * big * 0.75))
        ln = int(rng.integers(5, 11))
        for j in range(ln):
            g.set(x + (1 if j > ln // 2 else 0), cy - int(big * 0.5) - j, z, "leaf.light" if j < ln - 1 else "leaf_alt")
    glow_dots(g, g.exposed_side() & g.is_any("leaf", "leaf.light") & (g.Y > cy - 8), 3, seed=2)


def blade(g, cx, cy, z, ang, length, w0, w1, body, tip):
    c, s = np.cos(ang), np.sin(ang)
    for t in range(2, length):
        u = t / length
        w_ = max(2, int(round(w0 + (w1 - w0) * u)))
        x, y = int(round(cx + c * t)), int(round(cy + s * t))
        r = tip if t > length - 6 else (body if (t // 3) % 2 else "trim")
        g.box(x - w_ // 2, y - w_ // 2, z, x - w_ // 2 + w_, y - w_ // 2 + w_, z + 3, r)


def cloud_tree2(g, cx, cz, tones, trunk_h, tw, nb, reach, pr, seed=0, tall=1.0):
    """Cloud tree: a twisted two-tone trunk spiralling up, `nb` bark limbs sweeping out and up, each tipped with an
    irregular cluster of small cloud puffs (mixed tones), a crown puff, and wispy strands trailing from the underside."""
    rng = np.random.default_rng(g.seed + seed)
    g.chamfer_box(cx - tw - 1, 0, cz - tw - 1, cx + tw + 2, 2, cz + tw + 2, "bark", corner=2)
    for y in range(2, trunk_h):
        ox, oz = int(round(2 * np.sin(y / 4.5))), int(round(2 * np.cos(y / 4.5)))
        g.box(cx - tw // 2 + ox, y, cz - tw // 2 + oz, cx - tw // 2 + ox + tw, y + 1, cz - tw // 2 + oz + tw, "bark" if (y // 3) % 2 == 0 else "wood")
    tx, tz = cx + int(round(2 * np.sin(trunk_h / 4.5))), cz + int(round(2 * np.cos(trunk_h / 4.5)))
    a0 = rng.random() * 6.2832
    ends = []
    for i in range(nb):
        a = a0 + 6.2832 * i / nb + rng.uniform(-0.3, 0.3)
        c, s = np.cos(a), np.sin(a)
        y0 = trunk_h - 5 - int(rng.integers(0, 4))
        rr = int(reach * rng.uniform(0.8, 1.1))
        for t in range(rr):
            x, z = tx + int(round(c * t)), tz + int(round(s * t))
            y = y0 + int(t * 0.55) + (1 if t > rr // 2 else 0)
            g.box(x - 1, y, z - 1, x + 1, y + 2, z + 1, "bark")
        ends.append((tx + int(round(c * rr)), y0 + int(rr * 0.55) + 2, tz + int(round(s * rr))))
    ti = 0
    for (ex, ey, ez) in ends:
        for k in range(5 if pr < 8 else 4):
            dx, dz = int(rng.integers(-pr + 1, pr)), int(rng.integers(-pr + 1, pr))
            dy = int(rng.integers(-2, pr // 2 + 2))
            sz = int(max(3, pr * rng.uniform(0.55, 0.95)))
            puff(g, ex + dx, ey + dy + sz // 2, ez + dz, sz, sz, sz, tones[ti % len(tones)], ry_down=max(2, sz // 2 + 1), q=1, cut=2)
            ti += 1
    puff(g, tx, trunk_h + pr // 2, tz, pr + 1, pr + 2, pr + 1, tones[0], ry_down=pr // 2 + 1, q=1, cut=2)
    for i in range(int(nb * 2.5)):
        a = 6.2832 * i / (nb * 2.5) + 0.4
        x, z = tx + int(round(np.cos(a) * reach * 0.8)), tz + int(round(np.sin(a) * reach * 0.8))
        ln = int(rng.integers(4, 9))
        y0 = trunk_h - 2 + int(reach * 0.2)
        for j in range(ln):
            g.set(x + (1 if j > ln // 2 else 0), y0 - j, z, "leaf.light" if j < ln - 1 else "leaf_alt")
    glow_dots(g, g.exposed_side() & g.is_any("leaf", "leaf.light") & (g.Y > 8), 3, seed=2)


def storm_ground_tile(g, ctx, kind, bumps=0, seed=0):
    """Walkable ground tile, T x T voxels (32 = 16 studs, 64 = 32 studs), 9 tall, walkable top at row 8, wrapped
    patterns. Tops stay at or below the lawn's lightness (creatures are lighter than the ground, never darker):
    flagstones in grass tones with stone.shade seams, wet rock with water inlays, scorch patches."""
    T = g.W
    top = (g.Y >= 5) & (g.Y < 8)
    surf = g.Y == 7
    g.box(0, 0, 0, T, 5, T, "soil")

    def nz(scale, s, octaves=2):
        return noise.value2d(T, T, scale, g.seed + s, octaves=octaves, period=T)[:, None, :]

    if kind == "flags":
        g.box(0, 5, 0, T, 8, T, "grass")
        cell = 8
        row = g.Z // cell
        col = ((g.X + (row % 2) * (cell // 2)) % T) // cell
        r = noise.hash3(col, row, np.zeros_like(col), g.seed + seed + 5)
        g.paint(top & (r < 0.28), "grass.light")
        g.paint(top & (r >= 0.28) & (r < 0.5), "grass.shade")
        # (ground3) no whole pale-grey flags (they read as a chequerboard from the rim) and a broken mortar line instead of
        # a ruler-straight grid; the pale stone only shows as specks inside a flag
        g.paint(top & (r >= 0.86), "grass.light")
        seam = (g.Z % cell == 0) | (((g.X + (row % 2) * (cell // 2)) % cell) == 0)
        broken = noise.hash3(g.X, g.Y, g.Z, g.seed + seed + 6) < 0.5
        g.paint(top & seam & broken, "grass.shade")
        g.speckle(surf, "stone.shade", 0.03, seed=seed + 2)
    elif kind == "wet":
        g.box(0, 5, 0, T, 8, T, "stone.shade")
        g.paint(top & (nz(7.0, seed + 1) > 0.52), "grass.shade")
        g.paint(top & (nz(5.0, seed + 2) > 0.7), "rock.light")
        rng = np.random.default_rng(g.seed + seed + 3)
        for i in range(max(3, T // 10)):
            cx, cz = int(rng.integers(5, T - 5)), int(rng.integers(5, T - 5))
            rx, rz = int(rng.integers(3, 6)), int(rng.integers(2, 5))
            m = (((g.X - cx) / rx) ** 2 + ((g.Z - cz) / rz) ** 2 < 1.0) & (g.Y == 7)
            g.paint(m, "water")
    elif kind == "scorch":
        g.box(0, 5, 0, T, 8, T, "grass")
        g.paint(top & (nz(9.0, seed + 1) > 0.5), "scorch.light")
        g.paint(top & (nz(7.0, seed + 2) > 0.66), "scorch")
        g.paint(top & (nz(6.0, seed + 3) > 0.8), "rock.light")
        g.speckle(surf & g.is_any("scorch", "scorch.light"), "accent.dark", 0.02, seed=seed + 4)
    else:
        raise ValueError(kind)
    # (pass 5) second texture layer: soft dark spots, a broad tone, worn streaks and (flags) pale lichen specks
    from voxkit import shapes as _sh
    if kind == "flags":
        _sh.ground_decals(g, top, "grass.dark", "grass.light", seed=seed, worn_role="rock.light", cluster_roles=("stone.light",))
    elif kind == "wet":
        _sh.ground_decals(g, top, "grass.dark", "rock.light", seed=seed)
    else:
        _sh.ground_decals(g, top, "scorch", "scorch.light", seed=seed)
    rng = np.random.default_rng(g.seed + seed + 9)
    for i in range(bumps):
        x, z = int(rng.integers(5, T - 7)), int(rng.integers(5, T - 7))
        w = int(rng.integers(2, 4))
        g.box(x, 8, z, x + w, 9, z + w, "stone.shade" if kind != "scorch" else "scorch.light")


def cloud_floor(g, ctx, kind="flat", seed=0, bumps=0):
    """Walkable cloud floor tile (T x T voxels, 9 tall, walkable top at row 8). `kind`: flat (all four sides closed),
    edge (free edge on -Z with a rolled puffy lip), corner_out (free edges -Z and -X, puffy corner) or corner_in (a puff
    nubbin on the inner corner of a hole). Tops use only light cloud tones (creatures are darker than the floor); the dark
    grey belly shows underneath. Patterns wrap, so tiles join."""
    T = g.W
    top = (g.Y >= 5) & (g.Y < 8)
    surf = g.Y == 7

    def nz(scale, s):
        return noise.value2d(T, T, scale, g.seed + s, octaves=2, period=T)[:, None, :]

    free_z = kind in ("edge", "corner_out")
    free_x = kind == "corner_out"
    z0 = 7 if free_z else 0
    x0 = 7 if free_x else 0
    g.box(x0, 0, z0, T, 3, T, "cloud_grey")
    g.box(x0, 3, z0, T, 5, T, "cloud_grey.light")
    g.box(x0, 5, z0, T, 8, T, "cloud")
    g.paint(top & (nz(7.0, seed + 1) > 0.52), "cloud.light")
    g.paint(top & (nz(5.0, seed + 2) > 0.74), "ice.light")
    sw = (g.X * 0.6 + g.Z * 0.8 + nz(9.0, seed + 3) * 18.0) % 12.0
    g.paint(surf & (sw < 0.9), "cloud.shade")
    g.speckle(surf, "snow", 0.08, seed=seed + 4)
    if free_z:
        for x in range(0, T, 9):
            puff(g, x + 5, 5, 6, 6, 3, 7, "light", ry_down=5, q=1, cut=2, flat_top=True)
        g.paint(g.Y < 4, "cloud_grey")
    if free_x:
        for z in range(0, T, 9):
            puff(g, 6, 5, z + 5, 7, 3, 6, "light", ry_down=5, q=1, cut=2, flat_top=True)
    if kind == "corner_out":
        puff(g, 7, 5, 7, 8, 3, 8, "light", ry_down=5, q=1, cut=3, flat_top=True)
    if kind == "corner_in":
        g.chamfer_box(0, 0, 0, 10, 9, 10, None, 0)
        for z in range(0, 10, 5):
            puff(g, 10, 5, z + 3, 3, 3, 4, "light", ry_down=5, q=1, cut=2, flat_top=True)
        for x in range(10, 20, 5):
            puff(g, x + 3, 5, 10, 4, 3, 3, "light", ry_down=5, q=1, cut=2, flat_top=True)
        puff(g, 10, 5, 10, 4, 3, 4, "light", ry_down=5, q=1, cut=2, flat_top=True)
    for i in range(3 if free_z else 0):
        x = int(g.rng.integers(10, T - 4)) if hasattr(g, "rng") else 10 + i * 11
        for j in range(5 + i):
            g.set(x, 2 - j if 2 - j >= 0 else 0, 4, "cloud_dark")
    rng = np.random.default_rng(g.seed + seed + 9)
    for i in range(bumps):
        x, z = int(rng.integers(10, T - 7)), int(rng.integers(10, T - 7))
        w = int(rng.integers(3, 6))
        g.chamfer_box(x, 8, z, x + w, 9, z + w, "cloud.light", corner=1)
