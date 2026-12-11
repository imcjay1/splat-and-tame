"""Shared helpers for the decor set (set dressing). Underscore prefix: not a def, never built as an asset.

All helpers paint with palette ROLES only. Coordinates are voxels (0.5 stud). Boxes are half-open like VoxelGrid.
"""
import numpy as np
from voxkit import noise

BASES = ("grass", "soil", "stone", "rock", "path", "wood", "bark", "leaf", "leaf_alt", "roof", "cloth", "metal",
         "gold", "trim", "accent", "flower_a", "flower_b", "snow", "ink", "window", "water", "glow")


def variant(ctx):
    return ctx.params.get("variant", "A")


# ---- tone helpers -------------------------------------------------------------------------------------------
def top_layer(mask):
    above = np.zeros_like(mask)
    above[:, :-1, :] = mask[:, 1:, :]
    return mask & ~above


def bottom_layer(mask):
    below = np.zeros_like(mask)
    below[:, 1:, :] = mask[:, :-1, :]
    return mask & ~below


def tone(g, where, kind):
    """Shift every solid cell in `where` one step lighter or darker on its own role (wood -> wood.light)."""
    for n in list(g.roles[1:]):
        if "." in n:
            continue
        m = where & g.is_(n)
        if m.any():
            g.fill(m, f"{n}.{kind}")


def bevel_tone(g, mask, light_top=True, shade_bottom=True):
    """Lighter top layer and darker bottom layer of a region: gives every block the hand-placed toy look."""
    if light_top:
        tone(g, top_layer(mask) & mask, "light")
    if shade_bottom:
        tone(g, bottom_layer(mask) & mask, "shade")


def region(g, x0, y0, z0, x1, y1, z1):
    return (g.X >= x0) & (g.X < x1) & (g.Y >= y0) & (g.Y < y1) & (g.Z >= z0) & (g.Z < z1)


# ---- block pieces -------------------------------------------------------------------------------------------
def wood_box(g, x0, y0, z0, x1, y1, z1, role="wood", axis="x", width=2, seed=0, bevel=True):
    g.box(x0, y0, z0, x1, y1, z1, role)
    m = region(g, x0, y0, z0, x1, y1, z1) & g.is_(role)
    g.planks(m, (role, role, role + ".light", role + ".shade"), width=width, axis=axis, seed=seed)
    if bevel:
        bevel_tone(g, m)


def post(g, x, z, y0, y1, size=2, role="bark"):
    g.box(x, y0, z, x + size, y1, z + size, role)
    m = region(g, x, y0, z, x + size, y1, z + size)
    tone(g, top_layer(m & g.solid) & m, "light")


def ball(g, cx, cy, cz, r, role, wobble=0.0, seed=None):
    return g.ellipsoid(cx, cy, cz, r, r, r, role, wobble=wobble, seed=seed)


def stripes(g, mask, roles, width=2, axis="x"):
    """Alternate roles in bands across axis: awnings, blankets, pot rims."""
    coord = {"x": g.X, "y": g.Y, "z": g.Z}[axis]
    band = (coord // width) % len(roles)
    for i, r in enumerate(roles):
        g.paint(mask & (band == i), r)


def checker(g, mask, a, b, size=2):
    c = ((g.X // size) + (g.Z // size)) % 2
    g.paint(mask & (c == 0), a)
    g.paint(mask & (c == 1), b)


def barrel(g, cx, cz, r, y0, y1, role="wood", hoop="metal", lid=True, band_every=5):
    """Stepped round barrel: belly one voxel wider in the middle, hoops, lid ring."""
    h = y1 - y0
    for y in range(y0, y1):
        t = (y - y0) / max(1, h - 1)
        rr = r if 0.25 < t < 0.75 else r - 1
        g.cylinder(cx, cz, rr, y, y + 1, role)
    m = g.is_(role) & (g.Y >= y0) & (g.Y < y1) & (((g.X + .5 - cx) ** 2 + (g.Z + .5 - cz) ** 2) <= r * r + 1)
    g.planks(m, (role, role + ".light", role, role + ".shade"), width=1, axis="x", seed=cx + cz)
    for y in (y0 + 1, y1 - 2):
        ring = m & (g.Y == y)
        g.paint(ring, hoop)
    if lid:
        top = (g.Y == y1 - 1) & m
        g.paint(top, role + ".light")
        g.paint(top & (((g.X + .5 - cx) ** 2 + (g.Z + .5 - cz) ** 2) <= (r - 2) ** 2), role + ".shade")


def crate(g, x0, y0, z0, s=8, h=None, role="wood"):
    """Slatted crate: dark frame corners, lighter boards."""
    h = h or s
    x1, y1, z1 = x0 + s, y0 + h, z0 + s
    g.box(x0, y0, z0, x1, y1, z1, role)
    m = region(g, x0, y0, z0, x1, y1, z1)
    g.planks(m & g.is_(role), (role, role + ".light", role, role + ".light"), width=2, axis="y", seed=x0 + z0)
    fr = ((g.X == x0) | (g.X == x1 - 1)) & ((g.Z == z0) | (g.Z == z1 - 1))
    fr |= ((g.X == x0) | (g.X == x1 - 1)) & ((g.Y == y0) | (g.Y == y1 - 1))
    fr |= ((g.Z == z0) | (g.Z == z1 - 1)) & ((g.Y == y0) | (g.Y == y1 - 1))
    g.paint(m & fr, "bark")
    # top hatch inset
    g.paint(m & (g.Y == y1 - 1) & (g.X > x0) & (g.X < x1 - 1) & (g.Z > z0) & (g.Z < z1 - 1), role + ".shade")


def flower(g, x, y, z, stem, head="flower_a", centre="gold", leaf=True):
    """4-voxel-wide bloom on a stem: plus-shaped petals with a centre. Stem length `stem` voxels from y."""
    g.box(x, y, z, x + 1, y + stem, z + 1, "leaf")
    if leaf and stem >= 3:
        g.set(x - 1, y + 1, z, "leaf.light")
        g.set(x + 1, y + 2, z, "leaf.shade")
    ty = y + stem
    g.box(x - 1, ty, z, x + 2, ty + 1, z + 1, head)
    g.box(x, ty, z - 1, x + 1, ty + 1, z + 2, head)
    g.set(x, ty + 1, z, centre)
    g.set(x, ty, z, centre)


def tulip(g, x, y, z, stem, head="flower_a"):
    g.box(x, y, z, x + 1, y + stem, z + 1, "leaf")
    g.set(x + 1, y + 1, z, "leaf.light")
    g.box(x - 1, y + stem, z - 1, x + 2, y + stem + 2, z + 2, head)
    g.box(x, y + stem + 2, z, x + 1, y + stem + 3, z + 1, head)
    g.set(x - 1, y + stem + 1, z - 1, None)
    g.set(x + 1, y + stem + 1, z + 1, None)
    g.set(x - 1, y + stem + 1, z + 1, None)
    g.set(x + 1, y + stem + 1, z - 1, None)
    g.paint((g.X == x) & (g.Y == y + stem + 2) & (g.Z == z), head + ".light")


def tuft(g, x, y, z, h=3, role="leaf"):
    g.box(x, y, z, x + 1, y + h, z + 1, role)
    g.set(x + 1, y, z, role + ".light")
    g.set(x - 1, y, z + 1, role + ".shade")
    g.set(x + 1, y + 1, z + 1, role)


def bush(g, cx, y0, cz, rx, ry, rz, role="leaf", seed=0, wobble=0.18, dots=None):
    g.ellipsoid(cx, y0 + ry, cz, rx, ry, rz, role, wobble=wobble, wobble_scale=3.0, seed=seed + g.seed)
    m = g.is_(role) & (g.Y >= y0)
    tone(g, top_layer(m) & m & (noise.hash3(g.X, g.Y, g.Z, g.seed + seed) < 0.55), "light")
    tone(g, bottom_layer(m) & m, "shade")
    if dots:
        g.speckle(m & (g.Y > y0 + 1), dots, 0.07, seed=seed)


def wheel(g, cx, cy, r, z0, z1, rim="wood.shade", spoke="wood", hub="metal", spokes=True):
    """Wheel standing in the XY plane (rolls along Z)."""
    d2 = (g.X + .5 - cx) ** 2 + (g.Y + .5 - cy) ** 2
    m = (g.Z >= z0) & (g.Z < z1)
    g.fill(m & (d2 <= r * r), rim)
    g.fill(m & (d2 <= (r - 1.6) ** 2), None)
    if spokes:
        g.fill(m & (abs(g.X + .5 - cx) < 0.9) & (d2 <= r * r), spoke)
        g.fill(m & (abs(g.Y + .5 - cy) < 0.9) & (d2 <= r * r), spoke)
    g.fill(m & (d2 <= 1.9), hub)


def splat(g, cx, cz, y, r, role, seed=0, arms=6, thick=1):
    """Flat paint splat decal: an irregular blob with spiky arms and a few flung droplets. Lies on the ground."""
    X, Z = g.X + .5 - cx, g.Z + .5 - cz
    ang = np.arctan2(Z, X)
    rad = np.sqrt(X * X + Z * Z)
    rng = np.random.default_rng(seed + g.seed)
    ph, ph2 = rng.uniform(0, 6.28), rng.uniform(0, 6.28)
    lim = r * (0.74 + 0.30 * np.maximum(0, np.cos(arms * ang + ph)) + 0.1 * np.cos(2 * ang + ph2))
    m = (rad <= lim) & (g.Y >= y) & (g.Y < y + thick)
    g.fill(m, role)
    for _ in range(arms):
        a = rng.uniform(0, 6.28)
        d = r * rng.uniform(1.05, 1.4)
        px, pz = int(cx + d * np.cos(a)), int(cz + d * np.sin(a))
        g.box(px, y, pz, px + 2, y + thick, pz + 2, role)
    return m


def cloth_wave(g, x0, x1, y0, y1, z, role_a, role_b, width=2, wave=1):
    """Hanging cloth strip in the XY plane at depth z, hem bobbing by `wave` voxels."""
    for x in range(x0, x1):
        off = wave if ((x - x0) // width) % 2 else 0
        g.box(x, y0 + off, z, x + 1, y1, z + 1, role_a if ((x - x0) // (width * 2)) % 2 == 0 else role_b)


def pot(g, cx, cz, r, y0, y1, role="roof", soil=True):
    """Tapered flower pot with a rim: radius r at the top, r-1 at the base."""
    for y in range(y0, y1):
        rr = r - 1 if y < y0 + (y1 - y0) * 0.6 else r
        g.cylinder(cx, cz, rr, y, y + 1, role)
    rim = (g.Y == y1 - 1) & g.is_(role)
    g.paint(rim, role + ".light")
    g.paint((g.Y == y1 - 2) & g.is_(role), role + ".shade")
    if soil:
        g.cylinder(cx, cz, r - 1.5, y1 - 1, y1, "soil.shade")


def crystal(g, cx, cz, y0, w, h, tx=0, tz=0, role="accent", core="glow"):
    """Pointed crystal prism: straight shaft for the lower 55%, then a stepped taper to a point. (tx, tz) = how far the
    tip leans (voxels). A thin core of `core` runs up the middle for the Neon glow (one voxel wide)."""
    for i in range(h):
        f = i / max(1, h - 1)
        ww = w if f < 0.5 else max(1, int(round(w * (1 - (f - 0.5) / 0.55))))
        ox = int(round(tx * f * f)); oz = int(round(tz * f * f))
        x0 = cx - ww // 2 + ox
        z0 = cz - ww // 2 + oz
        g.box(x0, y0 + i, z0, x0 + ww, y0 + i + 1, z0 + ww, role)
    m = g.is_(role)
    return m


def cloud(g, cx, cy, cz, r, role="snow"):
    """Puffy cloud: a cluster of stepped balls with a flat-ish underside."""
    for dx, dy, dz, rr in ((0, 0, 0, 1.0), (-0.95, -0.2, 0.1, 0.75), (0.95, -0.15, -0.1, 0.8), (0.1, 0.35, 0.2, 0.7),
                           (-0.3, -0.25, -0.8, 0.6)):
        g.ellipsoid(cx + dx * r, cy + dy * r, cz + dz * r, rr * r, rr * r * 0.85, rr * r, role)
    m = g.is_(role)
    tone(g, bottom_layer(m) & m, "shade")
    tone(g, top_layer(m) & m, "light")


def sink(g, rows=1):
    """Bake a 0.5-stud (1 voxel) sink into a thin ground piece: shift the art up one voxel and copy its bottom row
    under it as a skirt. Place these with anchor.Y = ground - 0.5 studs so the visible art sits flush with the ground
    and nothing z-fights. Grid must be built one voxel taller than the art."""
    g.data[:, rows:, :] = g.data[:, :-rows, :].copy()
    g.data[:, :rows, :] = 0
    for r in range(rows):
        g.data[:, r, :] = g.data[:, rows, :]


def diag(g, cx, cz, u, y, role, thick=2):
    """One cell of a plane turned about 30 degrees toward the three-quarter camera (front-right): as x grows the
    plane steps toward -Z by 1 voxel every ~2 voxels. thick = cells across the plane (along Z)."""
    z = cz - int(round(0.5 * u))
    for t in range(thick):
        g.set(cx + u, y, z + t, role)


def paint_tin(g, cx, cz, y0, h, r, paint, body="trim"):
    """Paint tin: slightly flared cream body, metal rim and carry handle, paint colour on top with a drip."""
    for y in range(y0, y0 + h):
        rr = r - 1 if y < y0 + 2 else r
        g.cylinder(cx, cz, rr, y, y + 1, body)
    g.paint(g.is_(body) & (g.Y == y0), body + ".shade")
    g.paint(g.is_(body) & (g.Y == y0 + h - 2), "metal")
    g.paint(g.is_(body) & (g.Y == y0 + h - 1), "metal.light")
    d2 = (g.X + .5 - cx) ** 2 + (g.Z + .5 - cz) ** 2
    g.fill((d2 <= max(r - 1.0, 1.3) ** 2) & (g.Y == y0 + h - 1), paint)
    # label band in the paint colour
    g.paint(g.is_(body) & (g.Y >= y0 + 3) & (g.Y < y0 + 6) & (g.Z < cz), paint + ".dark")
