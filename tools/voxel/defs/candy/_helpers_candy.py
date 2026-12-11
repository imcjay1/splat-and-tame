"""Shared helpers for the Sugar Shelf (candy) kit. Defs import with:  from _helpers_candy import *

Why aliases: the candy palette has no chocolate, licorice, orange or blue roles yet, so every sweet is named here
once and mapped to the closest EXISTING role. When the palette builder adds the roles listed in the report
(choc, sky, berry ...), change the alias line and rebuild; no def needs touching.
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
from voxkit import noise  # noqa: E402,F401

import os as _os
# palettes the candy kit is baked in (v2: candy_a to candy_eb only). CANDY_PALS=candy_a,candy_c overrides for quick iteration.
ISLANDS = (_os.environ.get('CANDY_PALS') or 'candy_a,candy_ab,candy_b,candy_bb,candy_c,candy_cb,candy_d,candy_db,candy_e,candy_eb').split(',')

# ---- sweet colours -> palette roles (palettes v2: candy_a..e) -------------------------------------------------
# Identity colours follow the area palette (roof = the area's main sweet colour, leaf = its soft partner, leaf_alt =
# its contrast colour), so one mesh re-skins: pink on A, mint on B, cocoa on C, lemon on D, lilac on E. Food browns are
# fixed on purpose (chocolate = bark, wafer = wood, caramel = soil), so rocks stay chocolate and cookies stay biscuit.
PINK, MINT, LEMON, LILAC = "roof", "leaf", "cloth.shade", "leaf_alt"
ICING = "leaf"             # soft frosting: the area's pastel partner colour (pink-light, mint, caramel, lime, lilac)
CREAM = "trim"             # whipped cream, marshmallow, sugar
SUGAR = "stone"
ORANGE = "orange"          # tangerine
BLUE = "sky"               # blueberry periwinkle (fixed, with ramps)
CHOC = "choc"              # dark chocolate
MILK = "choc.light"        # milk chocolate
CARAMEL = "soil.shade"     # golden caramel
TOFFEE = "soil.shade.dark" # toffee brown
BISCUIT = "soil"           # biscuit / sponge
WAFER = "wood"             # wafer
LIC = "ink"                # licorice
JELLY = "jelly"            # translucent pink (Glass part); jelly_lime, jelly_blue are the other tints
JELLY_LIME, JELLY_BLUE = "jelly_lime", "jelly_blue"
GLOW = "glow"              # Neon, used sparingly
SWEETS = [PINK, MINT, LEMON, LILAC, BLUE, ORANGE]


def sh(r):
    """Shade of a role. Lilac derives to a saturated violet, so they keep their own tone instead;
    use .light on top for the form."""
    return r if r == LILAC else r + ".shade"


def lt(r):
    return r + ".light"


# ---- shapes -----------------------------------------------------------------------------------------------------
def disc(g, cx, cz, r, y0, y1, role):
    return g.cylinder(cx, cz, r, y0, y1, role)


def ball(g, cx, cy, cz, r, role, sy=1.0, sx=1.0, sz=1.0):
    """Chunky stepped sphere (no wobble: candy is smooth, steps only). centre in voxel coords."""
    return g.ellipsoid(cx, cy, cz, r * sx, r * sy, r * sz, role)


def dome(g, cx, y0, cz, r, h, role, rz=None, q=1):
    """Half ellipsoid sitting on y0, r wide, h tall. q > 1 snaps the profile to q-voxel courses (fewer triangles)."""
    rz = r if rz is None else rz
    yy = (g.Y // q) * q + q / 2 if q > 1 else g.Y + 0.5
    m = (((g.X + 0.5 - cx) / r) ** 2 + ((yy - y0) / h) ** 2 + ((g.Z + 0.5 - cz) / rz) ** 2 <= 1.0) & (g.Y >= y0)
    g.fill(m, role)
    return m


def ring(g, cx, cz, r_out, r_in, y0, y1, role):
    d2 = (g.X + 0.5 - cx) ** 2 + (g.Z + 0.5 - cz) ** 2
    m = (d2 <= r_out ** 2) & (d2 >= r_in ** 2) & (g.Y >= y0) & (g.Y < y1)
    g.fill(m, role)
    return m


def swirl_disc(g, cx, cy, cz, r, thick, roles, arms=2, band=2.2, rim=None, ascale=1.0):
    """Lollipop face in the XY plane (faces -Z / +Z), `thick` voxels deep starting at z=cz. Spiral bands of `roles`;
    optional 1-voxel rim in `rim` colour so the edge reads as a hard-candy edge."""
    dx, dy = g.X + 0.5 - cx, g.Y + 0.5 - cy
    d = np.sqrt(dx * dx + dy * dy)
    ang = np.arctan2(dy, dx) / (2 * np.pi)
    m = (d <= r) & (g.Z >= cz) & (g.Z < cz + thick)
    s = np.floor(ang * arms * len(roles) * ascale + d / band).astype(int)
    for i, role in enumerate(roles):
        g.fill(m & (s % len(roles) == i), role)
    if rim:
        g.fill(m & (d > r - 1.2), rim)
    return m


def stripe(g, mask, roles, axis_expr, band=2):
    """Colour mask cells in diagonal bands: axis_expr is an int array (e.g. g.Y + g.X)."""
    idx = (axis_expr // band) % len(roles)
    for i, role in enumerate(roles):
        g.paint(mask & (idx == i), role)


def sprinkles(g, mask, roles, chance=0.05, seed=0, length=2):
    """Paint 1 x length sprinkles flush on the exposed top cells of `mask` (zero extra triangles)."""
    top = g.exposed_top() & mask
    r = noise.hash3(g.X, g.Y, g.Z, g.seed + 700 + seed)
    pick = noise.hash3(g.X, g.Y, g.Z, g.seed + 800 + seed)
    horiz = noise.hash3(g.X, g.Y, g.Z, g.seed + 900 + seed) < 0.5
    starts = top & (r < chance)
    for i, role in enumerate(roles):
        sel = starts & (pick >= i / len(roles)) & (pick < (i + 1) / len(roles))
        g.paint(sel, role)
        for k in range(1, length):
            nx = np.roll(sel & horiz, k, axis=0) & top
            nz = np.roll(sel & ~horiz, k, axis=2) & top
            g.paint(nx | nz, role)


def dollop(g, cx, y0, cz, r, role, steps=None, tip=True, light=True):
    """Whipped-cream / frosting swirl: stacked discs shrinking by one voxel per two layers, with a pointed tip."""
    y = y0
    rr = r
    n = 0
    while rr >= 1:
        disc(g, cx, cz, rr, y, y + 2 if rr > 1.6 else y + 1, role)
        y += 2 if rr > 1.6 else 1
        rr -= 1.3 if n % 2 == 0 else 1.0
        n += 1
        if steps and n >= steps:
            break
    if tip:
        g.box(int(cx) - 0, y, int(cz) - 0, int(cx) + 1, y + 1, int(cz) + 1, role)
        y += 1
    return y


def speckle_light(g, mask, role, chance=0.08, seed=0):
    """Sugar-crystal sparkle: a few .light cells of the SAME role (never a different hue)."""
    g.speckle(mask & g.is_(role), lt(role), chance, seed=seed)


def top_highlight(g, role, chance=1.0):
    """Lighten the exposed top face of a role: the sunlit sheen on gumdrops, jelly and icing."""
    t = g.exposed_top() & g.is_(role)
    g.paint(t, lt(role))


def under_shade(g, role, y_below):
    g.paint(g.is_(role) & (g.Y < y_below), sh(role))


def sprinkle_front(g, mask, roles, chance=0.05, seed=0, length=2):
    """Like sprinkles() but on faces that look to the front (-Z): paints 1 x length sprinkles flush."""
    front = g.solid & mask
    fr = front.copy()
    fr[:, :, 1:] &= ~g.solid[:, :, :-1]
    fr[:, :, 0] = front[:, :, 0]
    r = noise.hash3(g.X, g.Y, g.Z, g.seed + 1700 + seed)
    pick = noise.hash3(g.X, g.Y, g.Z, g.seed + 1800 + seed)
    horiz = noise.hash3(g.X, g.Y, g.Z, g.seed + 1900 + seed) < 0.5
    starts = fr & (r < chance)
    for i, role in enumerate(roles):
        sel = starts & (pick >= i / len(roles)) & (pick < (i + 1) / len(roles))
        g.paint(sel, role)
        for k in range(1, length):
            g.paint((np.roll(sel & horiz, k, axis=0) | np.roll(sel & ~horiz, k, axis=1)) & fr, role)


def pleated_cup(g, cx, cz, y0, y1, r0, r1, roles, pleats=10, ridge=0.9):
    """Cupcake wrapper: a cone frustum whose surface ripples in `pleats` vertical folds, alternately coloured."""
    t = np.clip((g.Y - y0) / max(1, y1 - 1 - y0), 0, 1)
    r = r0 + (r1 - r0) * t
    dx, dz = g.X + 0.5 - cx, g.Z + 0.5 - cz
    ang = np.arctan2(dz, dx)
    fold = np.floor((ang / np.pi + 1) * pleats).astype(int) % 2
    m = (np.sqrt(dx * dx + dz * dz) <= r + ridge * fold) & (g.Y >= y0) & (g.Y < y1)
    for i, role in enumerate(roles):
        g.fill(m & (fold == i), role)
    return m


def icing_dollop(g, cx, cz, y0, r, role, layers=5):
    """Piped frosting swirl, 2 voxels per layer, shrinking and offset a touch per layer so it reads as a twist."""
    y = y0
    rr = float(r)
    k = 0
    while k < layers and rr >= 1.5:
        ox, oz = (1 if k % 2 else -1) * (1 if rr > 4 else 0), 0
        disc(g, cx + ox, cz + oz, rr, y, y + 2, role)
        y += 2
        rr -= max(1.2, r / (layers + 0.5))
        k += 1
    disc(g, cx, cz, 1.5, y, y + 1, role)
    return y + 1


def crystal(g, x, z, r, h, role, lean=0):
    """Hexagonal prism with a steep hexagonal-pyramid tip. r = circumradius in voxels, h = total height, lean = sideways
    shift of the tip in voxels. Six faces take turns: light, base, shade."""
    tip = max(4, int(r * 2.6))
    shaft = h - tip
    mask = np.zeros(g.shape, bool)
    for y in range(h):
        rr = r if y < shaft else r * (1 - (y - shaft) / (tip + 0.5))
        if rr < 0.6:
            rr = 0.6
        ox = int(round(lean * (y / max(1, h)) ** 2))
        dx, dz = g.X[:, y, :] + 0.5 - (x + ox), g.Z[:, y, :] + 0.5 - z
        # regular hexagon, flat sides facing +-z
        a = rr * 0.866
        hexm = (np.abs(dz) <= a) & (np.abs(dx) * 0.866 + np.abs(dz) * 0.5 <= a)
        mask[:, y, :] = hexm
    g.fill(mask & ~g.solid, role)
    own = mask & g.is_(role)
    ang = np.arctan2(g.Z + 0.5 - z, g.X + 0.5 - x - 0)
    sector = (np.floor((ang + np.pi) / (np.pi / 3)).astype(int)) % 3
    g.paint(own & (sector == 0), lt(role))
    g.paint(own & (sector == 2), sh(role))
    g.paint(own & g.exposed_top() & (g.Y >= shaft), lt(role))


def oct_rho(g, cx, cz):
    """Octagonal distance from (cx, cz): max(|dx|, |dz|, 0.7071 (|dx| + |dz|)). Round-ish solids built on it have straight
    faces that the greedy mesher merges, so they cost a fraction of a circle's triangles."""
    dx, dz = np.abs(g.X + 0.5 - cx), np.abs(g.Z + 0.5 - cz)
    return np.maximum(np.maximum(dx, dz), (dx + dz) * 0.7071)


def odome(g, cx, y0, cz, r, h, role, q=2):
    """Octagonal dome sitting on y0, r wide (flat to flat), h tall, snapped to q-voxel courses."""
    yy = (g.Y // q) * q + q / 2.0
    t = (yy - y0) / h
    rr = r * np.sqrt(np.clip(1 - t * t, 0, 1))
    m = (oct_rho(g, cx, cz) <= rr) & (g.Y >= y0) & (t < 1.0) & (t >= 0)
    g.fill(m, role)
    return m
