"""Reusable hand-shaped forms for kit modellers. Every function takes the grid first, paints roles, and returns the
mask it filled, so you can paint over the result. These are deliberate, silhouette-first shapes (stepped discs,
chamfered blocks, placed details), not noise: use them in place of wobbly ellipsoids.

API is additive: new parameters get defaults, nothing is renamed. Coordinates are voxels; y = 0 is the ground.
"""
from __future__ import annotations

import math

from voxkit import noise

import numpy as np

# ---- masks -------------------------------------------------------------------------------------------------------


def disc_mask(g, cx: float, cz: float, r: float, y0: int, y1: int, cut: float = 0.35) -> np.ndarray:
    """Round column of radius r (voxels). `cut` > 0 trims the 45-degree corners a little so small discs read as
    stepped circles, not squares or diamonds."""
    dx = np.abs(g.X + 0.5 - cx)
    dz = np.abs(g.Z + 0.5 - cz)
    inside = dx * dx + dz * dz <= (r + cut * 0.5) ** 2
    return inside & (g.Y >= y0) & (g.Y < y1)


def stepped_sphere_mask(g, cx: float, cy: float, cz: float, r: float, squash: float = 1.0,
                        flat_bottom: float = 1.0, step: int = 1) -> np.ndarray:
    """A sphere built from horizontal discs whose radius changes in whole voxels, `step` layers at a time: the
    clean stepped dome the pack uses. squash < 1 flattens it vertically; flat_bottom < 1 cuts the underside off at
    that fraction of the radius (puff canopies sit flat on their branches)."""
    ry = r * squash
    m = np.zeros(g.shape, bool)
    lo = int(math.floor(cy - ry * flat_bottom))
    hi = int(math.ceil(cy + ry))
    for y in range(max(0, lo), min(g.H, hi)):
        yy = ((y // step) * step + 0.5 - cy) / max(ry, 1e-6)
        if abs(yy) > 1:
            continue
        rr = round(r * math.sqrt(max(0.0, 1 - yy * yy)) * 2) / 2
        if rr < 0.5:
            continue
        m |= disc_mask(g, cx, cz, rr, y, y + 1)
    return m


# ---- foliage -------------------------------------------------------------------------------------------------------


def puff(g, cx: float, cy: float, cz: float, r: float, role: str = "leaf", squash: float = 0.82,
         flat_bottom: float = 0.55, light: str | None = "leaf.light", shade: str | None = "leaf.shade",
         light_rows: int = 1, shade_rows: int = 1, step: int = 1, light_from: float = 0.45,
         shade_below: float = -0.25) -> np.ndarray:
    """One puff of canopy: a stepped dome with a lit crown and a shaded underside. Tone goes by height (the top
    part of the dome is `light`, the part below `shade_below` x radius is `shade`) rather than by exposed faces, so
    the crown reads as one sunlit cap instead of contour rings, and quads stay large. Overlap 2 to 4 puffs of
    different sizes for a tree; keep the biggest on top and slightly back. light_rows/shade_rows are kept for
    compatibility and ignored."""
    m = stepped_sphere_mask(g, cx, cy, cz, r, squash, flat_bottom, step)
    g.fill(m, role)
    ry = r * squash
    if light:
        g.paint(m & (g.Y + 0.5 >= cy + ry * light_from), light)
    if shade:
        g.paint(m & (g.Y + 0.5 < cy + ry * shade_below), shade)
    return m


def paint_lit_and_shaded(g, mask: np.ndarray, light: str | None, shade: str | None, light_rows: int = 1,
                         shade_rows: int = 1):
    """Sky-facing cells of mask (and `light_rows` below them) get `light`; cells with open air below get `shade`.
    This replaces random speckle: tone follows form, as on the pack's animals."""
    solid = g.solid
    if light:
        above = np.zeros(g.shape, bool)
        above[:, :-1, :] = solid[:, 1:, :]
        top = mask & ~above
        band = top.copy()
        cur = top
        for _ in range(light_rows - 1):
            nxt = np.zeros(g.shape, bool)
            nxt[:, :-1, :] = cur[:, 1:, :]
            cur = nxt & mask
            band |= cur
        g.paint(band, light)
    if shade:
        below = np.zeros(g.shape, bool)
        below[:, 1:, :] = solid[:, :-1, :]
        bot = mask & ~below & (g.Y > 0)
        band = bot.copy()
        cur = bot
        for _ in range(shade_rows - 1):
            nxt = np.zeros(g.shape, bool)
            nxt[:, 1:, :] = cur[:, :-1, :]
            cur = nxt & mask
            band |= cur
        g.paint(band, shade)


def trunk(g, cx: float, cz: float, y0: int, y1: int, w: int = 4, flare: int = 2, roots: int = 4,
          role: str = "bark", shade: str | None = "bark.shade", light: str | None = None,
          chamfer: bool = True) -> np.ndarray:
    """Chunky square trunk w voxels wide from y0 to y1, with a stepped root flare `flare` rows tall (each row one
    voxel wider per side) and up to 4 root stubs. Chibi trees want w >= 4 at S tier and a short trunk."""
    x0, z0 = int(round(cx - w / 2)), int(round(cz - w / 2))
    m = np.zeros(g.shape, bool)
    box = (g.X >= x0) & (g.X < x0 + w) & (g.Z >= z0) & (g.Z < z0 + w) & (g.Y >= y0) & (g.Y < y1)
    if chamfer and w >= 4:
        corner = ((g.X == x0) | (g.X == x0 + w - 1)) & ((g.Z == z0) | (g.Z == z0 + w - 1))
        box &= ~corner
    m |= box
    for i in range(flare):
        e = flare - i
        fl = (g.X >= x0 - e) & (g.X < x0 + w + e) & (g.Z >= z0) & (g.Z < z0 + w) & (g.Y == y0 + i)
        fl |= (g.X >= x0) & (g.X < x0 + w) & (g.Z >= z0 - e) & (g.Z < z0 + w + e) & (g.Y == y0 + i)
        m |= fl
    stubs = [(x0 - flare - 1, z0 + w // 2 - 1), (x0 + w + flare, z0 + w // 2), (x0 + w // 2, z0 - flare - 1),
             (x0 + w // 2 - 1, z0 + w + flare)][:roots]
    for sx, sz in stubs:
        m |= (g.X == sx) & (g.Z == sz) & (g.Y == y0)
    g.fill(m, role)
    if shade:
        g.paint(m & (g.Y < y0 + max(1, flare)), shade)
    if light:
        g.paint(m & ((g.X == x0 + w - 1) | (g.Z == z0)), light)
    return m


def branch(g, x: int, y: int, z: int, dx: int, dz: int, length: int, thick: int = 2, rise: int = 1,
           role: str = "bark") -> np.ndarray:
    """Stair-step branch from (x, y, z) heading (dx, dz), going up `rise` voxels per step, thick x thick."""
    m = np.zeros(g.shape, bool)
    for i in range(length):
        bx, by, bz = x + dx * i, y + (i * rise) // 1 if rise else y, z + dz * i
        m |= (g.X >= bx) & (g.X < bx + thick) & (g.Y >= by) & (g.Y < by + thick) & (g.Z >= bz) & (g.Z < bz + thick)
    g.fill(m, role)
    return m


def fruit(g, x: int, y: int, z: int, role: str = "leaf_alt", size: int = 2, stem: str | None = "bark",
          highlight: str | None = "leaf_alt.shade") -> np.ndarray:
    """One fruit: a size x size x size block hanging from a 1-voxel stem, darker underside. Place 3 to 6 per tree in
    clusters of 2 or 3, on the outside of the lower canopy where they read from below and the side."""
    m = (g.X >= x) & (g.X < x + size) & (g.Y >= y) & (g.Y < y + size) & (g.Z >= z) & (g.Z < z + size)
    g.fill(m, role)
    if highlight:
        g.paint(m & (g.Y == y), highlight)
    if stem:
        g.set(x + size // 2, y + size, z + size // 2, stem)
    return m


def fruit_cluster(g, x: int, y: int, z: int, n: int = 3, role: str = "leaf_alt", size: int = 2,
                  facing: tuple[int, int] = (0, -1)) -> np.ndarray:
    """2 or 3 fruits hung together, staggered one voxel down, spread along the face given by `facing`."""
    m = np.zeros(g.shape, bool)
    fx, fz = facing
    sx, sz = (1, 0) if fz else (0, 1)
    offsets = [(0, 0), (size + 1, -1), (-(size), -2)][:n]
    for along, dy in offsets:
        m |= fruit(g, x + sx * along, y + dy, z + sz * along, role=role, size=size)
    return m


def tuft(g, x: int, y: int, z: int, h: int = 3, role: str = "grass", tip: str | None = "grass.light",
         spread: int = 1) -> np.ndarray:
    """Grass tuft: a centre blade h tall plus 4 diagonal blades 1 to 2 shorter, leaning out `spread` voxels.
    Tips are lighter. Use at F tier (0.25 studs) for a 2 x 2 stud tuft."""
    m = np.zeros(g.shape, bool)

    def col(px, pz, hh, lean=(0, 0)):
        nonlocal m
        for i in range(hh):
            ox = px + (lean[0] if (i == hh - 1 and hh > 2) else 0)  # only the tip leans: fewer loose cubes
            oz = pz + (lean[1] if (i == hh - 1 and hh > 2) else 0)
            m |= (g.X == ox) & (g.Y == y + i) & (g.Z == oz)

    col(x, z, h)
    for dx, dz, dh in ((-1, -1, 1), (1, -1, 2), (-1, 1, 2), (1, 1, 1)):
        col(x + dx * spread, z + dz * spread, max(1, h - dh), (dx, dz))
    g.fill(m, role)
    if tip:
        g.paint(m & (g.Y >= y + h - 2), tip)  # the top two rows of the tallest blades
    return m


def flower(g, x: int, y: int, z: int, stem: int = 3, petal: str = "flower_a", centre: str = "gold",
           stem_role: str = "leaf.shade", leaf: str | None = "leaf", big: bool = False) -> np.ndarray:
    """Flower: a stem `stem` voxels tall, two leaves at its base, and a plus-shaped bloom (5 petals round a centre;
    big=True makes a 3 x 3 bloom with a raised centre). Bloom faces up so it reads from the camera."""
    m = np.zeros(g.shape, bool)
    for i in range(stem):
        g.set(x, y + i, z, stem_role)
        m |= (g.X == x) & (g.Y == y + i) & (g.Z == z)
    if leaf:
        g.set(x - 1, y, z, leaf)
        g.set(x + 1, y + 1, z, leaf)
    top = y + stem
    pts = [(0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)]
    if big:
        pts += [(1, 1), (-1, 1), (1, -1), (-1, -1)]
    for dx, dz in pts:
        g.set(x + dx, top, z + dz, petal)
    g.set(x, top, z, centre)
    if big:
        g.set(x, top + 1, z, centre)
    m |= (np.abs(g.X - x) <= 1) & (np.abs(g.Z - z) <= 1) & (g.Y >= top) & (g.Y <= top + 1) & g.solid
    return m


# ---- rock ----------------------------------------------------------------------------------------------------------


def boulder(g, x0: int, z0: int, w: int, d: int, h: int, role: str = "rock", y0: int = 0, chamfer: int = 2,
            top_steps: int = 2, lean: tuple[int, int] = (1, 1), light: str | None = "rock.light",
            shade: str | None = "rock.shade") -> np.ndarray:
    """Faceted boulder: `top_steps` + 1 chamfered slabs stacked like a weathered cairn. Each slab is pulled in from
    the `lean` side (x, z signs) and from the other sides by less, so the stone has a clear high back and steps down
    toward the lean side. Slab tops are `light`, the bottom row `shade`. Stack 2 or 3 boulders of falling size for a
    rock; put the small ones in front."""
    m = np.zeros(g.shape, bool)
    n = top_steps + 1
    for i in range(n):
        ya = y0 + (h * i) // n
        yb = y0 + h if i == n - 1 else y0 + (h * (i + 1)) // n + 1
        pull = i * max(1, min(w, d) // (2 * n + 1))
        ax0 = x0 + (pull if lean[0] < 0 else pull // 2)
        ax1 = x0 + w - (pull if lean[0] > 0 else pull // 2)
        az0 = z0 + (pull if lean[1] < 0 else pull // 2)
        az1 = z0 + d - (pull if lean[1] > 0 else pull // 2)
        if ax1 - ax0 < 2 or az1 - az0 < 2:
            break
        m |= _chamfer(g, ax0, ya, az0, ax1, yb, az1, max(1, chamfer - (i > 0)))
    g.fill(m, role)
    if light:
        above = np.zeros(g.shape, bool)
        above[:, :-1, :] = g.solid[:, 1:, :]
        g.paint(m & ~above & (g.Y > y0), light)
    if shade:
        g.paint(m & (g.Y == y0), shade)
    return m


def _chamfer(g, x0, y0, z0, x1, y1, z1, c):
    X, Y, Z = g.X, g.Y, g.Z
    inside = (X >= x0) & (X < x1) & (Y >= y0) & (Y < y1) & (Z >= z0) & (Z < z1)
    dx = np.minimum(X - x0, x1 - 1 - X)
    dz = np.minimum(Z - z0, z1 - 1 - Z)
    dy = (y1 - 1) - Y
    # vertical edges cut by c, top edges cut by 1 so the silhouette is soft but still blocky
    return inside & (dx + dz >= c) & ~((dy == 0) & ((dx == 0) | (dz == 0)))


def crack(g, x: int, y: int, z: int, length: int, axis: str = "y", role: str = "rock.dark") -> np.ndarray:
    """A 1-voxel crack line painted on the surface (zig-zags one voxel every 2 steps)."""
    m = np.zeros(g.shape, bool)
    for i in range(length):
        off = (i // 2) % 2
        if axis == "y":
            m |= (g.X == x + off) & (g.Y == y - i) & (g.Z == z)
        else:
            m |= (g.X == x + i) & (g.Y == y - off) & (g.Z == z)
    g.paint(m, role)
    return m


def moss_cap(g, mask: np.ndarray, role: str = "grass", light: str | None = "grass.light", inset: int = 1,
             drip: int = 1) -> np.ndarray:
    """Moss on the top of a shape: the sky-facing cells of mask, minus an `inset`-voxel border so the rock edge
    shows round it, plus a `drip`-voxel lip on the front (-Z) edge. A deliberate cap, not speckle."""
    solid = g.solid
    above = np.zeros(g.shape, bool)
    above[:, :-1, :] = solid[:, 1:, :]
    top = mask & ~above
    cap = top.copy()
    for _ in range(inset):
        edge = np.zeros(g.shape, bool)
        for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            sh = np.roll(cap, (dx, dz), axis=(0, 2))
            edge |= cap & ~sh
        cap &= ~edge
    g.paint(cap, role)
    if light:
        g.paint(cap & ((g.X + g.Z) % 5 == 0), light)
    if drip:
        # lip: under each cap cell on the front (-Z) edge, paint `drip` cells of the face below
        front = cap & np.roll(~solid, 1, axis=2)
        front[:, :, 0] |= cap[:, :, 0]
        cur = front
        for _ in range(drip):
            nxt = np.zeros(g.shape, bool)
            nxt[:, :-1, :] = cur[:, 1:, :]
            cur = nxt & mask
            g.paint(cur, role)
    return cap


# ---- carving -------------------------------------------------------------------------------------------------------

RUNES = {
    # 5 x 3 angular strokes, read bottom to top as rows; '1' = stroke. Old-tree and wind marks, not UI symbols.
    "fehu":  ["100", "110", "101", "110", "100"][::-1],
    "algiz": ["010", "010", "111", "101", "101"][::-1],
    "ing":   ["010", "101", "010", "101", "010"][::-1],
    "kaun":  ["001", "010", "100", "010", "001"][::-1],
    "tiwaz": ["010", "010", "010", "111", "101"][::-1],
    "wynn":  ["100", "100", "110", "101", "110"][::-1],
}


def carve_glyph(g, x: int, y: int, z: int, glyph: str | list[str], stroke: str = "glow",
                recess: str | None = None, face: str = "-z", depth: int = 1, frame: str | None = None) -> np.ndarray:
    """Carve a rune into a flat face as glowing grooves: each stroke cell is cut `depth` voxels into the surface and
    the cell at the back of the cut becomes `stroke` (Neon by default), so the rune reads as an engraving lit from
    inside rather than a sticker. recess (optional) also darkens a 1-voxel border round the glyph at the surface
    (old behaviour: a dark plaque). frame (optional) paints a stone frame round it. x, y = lower-left of the glyph
    on the face; z = the face's surface layer; face '-z' (front) or '+z' (back)."""
    rows = RUNES[glyph] if isinstance(glyph, str) else glyph
    gh, gw = len(rows), len(rows[0])
    sgn = 1 if face == "-z" else -1  # into the material
    strokes = np.zeros(g.shape, bool)
    if recess:
        for yy in range(y - 1, y + gh + 1):
            for xx in range(x - 1, x + gw + 1):
                if 0 <= xx < g.W and 0 <= yy < g.H and 0 <= z < g.D and g.data[xx, yy, z]:
                    g.set(xx, yy, z, recess)
    for r, bits in enumerate(rows):
        for c, b in enumerate(bits):
            if b != "1":
                continue
            for d in range(depth):
                g.set(x + c, y + r, z + sgn * d, None)
            g.set(x + c, y + r, z + sgn * depth, stroke)
            strokes |= (g.X == x + c) & (g.Y == y + r) & (g.Z == z + sgn * depth)
    if frame:
        m = np.zeros(g.shape, bool)
        for yy in (y - 2, y + gh + 1):
            m |= (g.Y == yy) & (g.X >= x - 2) & (g.X < x + gw + 2) & (g.Z == z)
        for xx in (x - 2, x + gw + 1):
            m |= (g.X == xx) & (g.Y >= y - 2) & (g.Y < y + gh + 2) & (g.Z == z)
        g.paint(m, frame)
    return strokes


def bevel(g, mask: np.ndarray | None = None, depth: int = 1, top: bool = True, bottom: bool = False,
          vertical: bool = False, y_min: int = 0, role: str | None = None, closed: tuple[str, ...] = ()) -> np.ndarray:
    """Stepped bevel for any tier (made for T, 1 stud per voxel): removes the voxels on the exposed edges of `mask`
    (default: every solid voxel), `depth` steps deep, so a block's top rim reads as a chamfer instead of a hard box
    corner. top: edges between the top face and a side; bottom: between the underside and a side; vertical: the
    upright corners between two sides. Only voxels at y >= y_min change. Sides listed in `closed` ("+x", "-x", "+z",
    "-z") count as covered (a tile seam stays flush). role=None clears the voxels; a role repaints them instead (a
    darker rim). Returns the mask of changed voxels."""
    m = (g.solid if mask is None else (mask & g.solid)).copy()
    changed = np.zeros(g.shape, bool)
    covered = {"+x": False, "-x": False, "+z": False, "-z": False}
    for c in closed:
        covered[c] = True

    def exposed(a: np.ndarray, axis: int, step: int, edge_covered: bool) -> np.ndarray:
        n = np.zeros_like(a)  # neighbour occupancy
        if step > 0:
            sl_dst = [slice(None)] * 3
            sl_src = [slice(None)] * 3
            sl_dst[axis] = slice(0, -1)
            sl_src[axis] = slice(1, None)
        else:
            sl_dst = [slice(None)] * 3
            sl_src = [slice(None)] * 3
            sl_dst[axis] = slice(1, None)
            sl_src[axis] = slice(0, -1)
        n[tuple(sl_dst)] = a[tuple(sl_src)]
        if edge_covered:  # outside the grid on this side counts as solid
            border = [slice(None)] * 3
            border[axis] = slice(-1, None) if step > 0 else slice(0, 1)
            n[tuple(border)] = True
        return a & ~n

    for _ in range(max(1, depth)):
        solid = m if role is not None else (m & g.solid)
        sx = exposed(solid, 0, 1, covered["+x"]) | exposed(solid, 0, -1, covered["-x"])
        sz = exposed(solid, 2, 1, covered["+z"]) | exposed(solid, 2, -1, covered["-z"])
        side = sx | sz
        edge = np.zeros(g.shape, bool)
        if top:
            edge |= exposed(solid, 1, 1, False) & side
        if bottom:
            edge |= exposed(solid, 1, -1, False) & side
        if vertical:
            edge |= sx & sz
        edge &= g.Y >= y_min
        edge &= ~changed
        if not edge.any():
            break
        changed |= edge
        m &= ~edge
        if role is None:
            g.data[edge] = 0
    if role is not None:
        g.data[changed] = g.role(role)
    return changed


# ---- placement -------------------------------------------------------------------------------------------------------


def poisson(rng, w: float, d: float, r: float, k: int = 24, margin: float = 0.0, existing=()) -> list[tuple[float, float]]:
    """Poisson-disk points in [margin, w - margin] x [margin, d - margin] with minimum spacing r (Bridson).
    Use for placing tufts, flowers or fruit with even, intentional spacing instead of uniform random."""
    cell = r / math.sqrt(2)
    gw, gd = int(math.ceil(w / cell)) + 1, int(math.ceil(d / cell)) + 1
    grid = -np.ones((gw, gd), int)
    pts: list[tuple[float, float]] = []
    active: list[int] = []

    def ok(p):
        if not (margin <= p[0] <= w - margin and margin <= p[1] <= d - margin):
            return False
        gx, gz = int(p[0] / cell), int(p[1] / cell)
        for i in range(max(0, gx - 2), min(gw, gx + 3)):
            for j in range(max(0, gz - 2), min(gd, gz + 3)):
                q = grid[i, j]
                if q >= 0 and (pts[q][0] - p[0]) ** 2 + (pts[q][1] - p[1]) ** 2 < r * r:
                    return False
        return all((e[0] - p[0]) ** 2 + (e[1] - p[1]) ** 2 >= r * r for e in existing)

    def add(p):
        pts.append(p)
        grid[int(p[0] / cell), int(p[1] / cell)] = len(pts) - 1
        active.append(len(pts) - 1)

    first = (margin + rng.random() * (w - 2 * margin), margin + rng.random() * (d - 2 * margin))
    if ok(first):
        add(first)
    while active:
        i = active[int(rng.integers(len(active)))]
        base = pts[i]
        for _ in range(k):
            a = rng.random() * 2 * math.pi
            rad = r * (1 + rng.random())
            p = (base[0] + math.cos(a) * rad, base[1] + math.sin(a) * rad)
            if ok(p):
                add(p)
                break
        else:
            active.remove(i)
    return pts


def ground_decals(g, top: np.ndarray, spot_role: str, tone_role: str | None = None, seed: int = 0, worn_role: str | None = None,
                  cluster_roles: tuple[str, ...] = ()) -> None:
    """Second texture layer for a tileable ground tile (pass 5): breaks the repeat of the base speckle. All of it is
    painted flush on `top` cells, so it costs no triangles in unique-texture mode.
    - a broad, low-frequency tone layer (tone_role) that wraps at the tile edge (period = tile size);
    - 1 to 3 small soft spots (spot_role) per 32-stud tile area, kept 4 voxels in from the edge so tiles stay seamless;
    - optionally a short worn streak (worn_role) and a few 3 to 5 cell clusters of specks (cluster_roles, e.g. flowers).
    The count, size and position of every decal come from g.seed + seed, so the variants of a tile differ."""
    T = g.W
    rng = np.random.default_rng((g.seed * 2654435761 + seed * 40503 + 17) % (2 ** 32))
    if tone_role:
        g.patches(top, tone_role, scale=max(10.0, T * 0.45), threshold=0.64, seed=seed + 31, period=T)
    big = T >= 64
    for _ in range(int(rng.integers(1, 3 if not big else 5))):
        cx, cz = int(rng.integers(6, T - 6)), int(rng.integers(6, T - 6))
        rx, rz = int(rng.integers(2, 5)), int(rng.integers(2, 5))
        m = (((g.X - cx) / (rx + 0.4)) ** 2 + ((g.Z - cz) / (rz + 0.4)) ** 2 <= 1.0)
        g.paint(m & top, spot_role)
    if worn_role and rng.random() < 0.5:
        x0, z0 = int(rng.integers(6, T - 6)), int(rng.integers(6, T - 6))
        ln, w = int(rng.integers(8, T // 2)), int(rng.integers(1, 3))
        if rng.random() < 0.5:
            m = (g.X >= x0) & (g.X < min(x0 + ln, T - 4)) & (g.Z >= z0) & (g.Z < z0 + w)
        else:
            m = (g.Z >= z0) & (g.Z < min(z0 + ln, T - 4)) & (g.X >= x0) & (g.X < x0 + w)
        g.paint(m & top & (noise.hash3(g.X, g.Y, g.Z, g.seed + seed + 5) < 0.75), worn_role)
    if cluster_roles:
        for _ in range(int(rng.integers(0, 3 if not big else 5))):
            cx, cz = int(rng.integers(6, T - 6)), int(rng.integers(6, T - 6))
            for _ in range(int(rng.integers(3, 6))):
                x, z = cx + int(rng.integers(-2, 3)), cz + int(rng.integers(-2, 3))
                m = top & (g.X == x) & (g.Z == z)
                g.paint(m, cluster_roles[int(rng.integers(len(cluster_roles)))])
