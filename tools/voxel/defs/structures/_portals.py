"""Own shells for the hub portals (Candy, Crystal, Storm). Each returns nothing; it builds geometry and paint into g.
Common frame: 48 x 58 x 12 voxels, pillars x 0..14 and 34..48, passage 14..34, spring y 34, rise 12, nameplate
(blank, flush with z = 0) x 12..36, y 48..53."""
import numpy as np
from _helpers_structures import *  # noqa

PL, PR, SPRING, RISE = 14, 34, 34, 12


def _ring_mask(g, cx, thick):
    dxa = np.abs(g.X + 0.5 - cx)
    dya = np.maximum(g.Y + 0.5 - SPRING, 0.01)
    hw0 = (PR - PL) / 2.0
    ell = np.sqrt((dxa / hw0) ** 2 + (dya / RISE) ** 2)
    ang = np.degrees(np.arctan2(dya / RISE, dxa / hw0 + 1e-6))
    return (g.Y >= SPRING - 1) & (ell > 0.99) & (ell < 1.0 + thick / hw0), ang


def _plate(g, frame, face, studs="gold", y0=48, y1=54):
    g.box(11, y0 - 1, 0, 37, y1, 2, frame)
    g.box(12, y0, 0, 36, y1 - 1, 1, "trim")
    g.paint(region(g, 11, y0 - 1, 0, 37, y1, 1) & ((g.X == 11) | (g.X == 36) | (g.Y == y0 - 1) | (g.Y == y1 - 1)), face)
    for (x, y) in ((12, y0), (35, y0), (12, y1 - 2), (35, y1 - 2)):
        g.set(x, y, 0, studs)


def candy(g, W, D):
    """Wafer-stack pillars with cream filling, a candy-cane arch ring, big swirl lollipops and gumdrops."""
    cx = W // 2
    # pillars: wafer stacks (2 voxels wafer, 1 voxel cream), slightly stepped in
    for y in range(0, 34):
        gr = 1 if y % 9 == 8 else 0                                          # one groove per cream layer
        g.chamfer_box(gr, y, gr, PL - gr, y + 1, D - gr, "path", corner=3)
    cream = (g.Y % 9 == 8) | (g.Y % 9 == 7)
    g.paint(g.is_("path") & cream & (g.Y < 34), "trim")
    g.chamfer_box(0, 0, 0, PL, 3, D, "roof", corner=2)                       # chocolate foot
    g.chamfer_box(0, 34, 0, PL, 36, D, "roof", corner=2)                     # chocolate cap
    g.box(PL, 0, 0, W - PL, 2, D, "path")
    g.mirror_x()
    ring, ang = _ring_mask(g, cx, 5.0)
    hw0 = (PR - PL) / 2.0
    # cane ring: build by carving a solid arch block
    blk = np.zeros(g.shape, dtype=bool)
    dxa = np.abs(g.X + 0.5 - cx)
    dya = np.maximum(g.Y + 0.5 - SPRING, 0.0)
    ell = np.sqrt((dxa / hw0) ** 2 + (dya / RISE) ** 2)
    blk = (g.Y >= SPRING) & (ell > 0.99) & (ell < 1.0 + 5.0 / hw0) & (g.Z >= 1) & (g.Z < D - 1)
    g.fill(blk, "trim")
    cane = g.is_("trim") & (g.Y >= SPRING + 1)
    diag = ((g.X + g.Y) // 3) % 2
    g.paint(cane & (diag == 0), "accent")
    g.paint(cane & (diag == 1), "trim")
    # wafer paint: crisp grid grooves and speckle
    wafer = g.is_("path")
    g.paint(wafer & ((g.X % 4 == 0) | (g.Z % 4 == 0)) & ((g.Y % 9) < 7), "path.shade")
    g.paint(wafer & (H(g, g.X, g.Y, g.Z, 61) > 0.9), "roof.light")
    g.paint(g.is_("trim") & (g.Y < 34) & (g.Y > 2), "trim")
    # lollipops on the pillar tops: vertical swirl discs
    for px in (7, W - 7):
        g.box(px - 1, 36, D // 2 - 1, px + 1, 41, D // 2 + 1, "trim")        # stick
        dx = g.X + 0.5 - px
        dy = g.Y + 0.5 - 47.0
        r = np.sqrt(dx ** 2 + dy ** 2)
        disc = (r < 7.0) & (g.Z >= D // 2 - 2) & (g.Z < D // 2 + 2)
        g.fill(disc, "accent")
        a = np.arctan2(dy, dx)
        sw = ((a / (2 * np.pi) * 3 + r / 7.0 * 1.5) % 1.0)
        g.paint(disc & (sw < 0.34), "trim")
        g.paint(disc & (sw >= 0.34) & (sw < 0.67), "flower_a")
        g.paint(disc & (r > 6.0), "accent.shade")
    # nameplate: cookie plaque with icing border, sits on the cane crown
    _plate(g, "path", "trim", studs="flower_a", y0=49, y1=55)
    g.paint(region(g, 11, 48, 0, 37, 55, 1) & ((g.X == 11) | (g.X == 36)), "roof")
    # gumdrops at the feet, icing drips under the cap
    for (px, role) in ((4, "flower_a"), (W - 4, "flower_b"), (cx - 6, "leaf"), (cx + 6, "flower_a")):
        g.ellipsoid(px, 3.0, 2.2, 3.0, 2.8, 2.2, role)
    g.paint(g.is_any("flower_a", "flower_b", "leaf") & (g.Y > 2) & (H(g, g.X, g.Y, g.Z, 62) < 0.25), "trim")
    for x in range(1, PL - 1, 2):
        ln = 1 + int(H(g, np.array([x]), np.array([0]), 0, 63)[0] * 3)
        for xx in (x, W - 1 - x):
            for z in (1, D - 2):
                g.box(xx, 34 - ln, z, xx + 1, 34, z + 1, "trim")


def crystal(g, W, D):
    """Dark rock footings, clustered faceted crystal spires for pillars, a faceted crystal ring and a crown cluster."""
    cx = W // 2
    g.chamfer_box(0, 0, 0, PL, 6, D, "rock", corner=2)
    g.box(PL, 0, 0, W - PL, 2, D, "rock")
    # main spire: tapering stack
    for y in range(6, 34):
        t = (y - 6) / 28.0
        hw = int(round(6.0 - 3.0 * t))
        g.chamfer_box(7 - hw, y, 6 - hw if hw < 6 else 0, 7 + hw, y + 1, 6 + hw if hw < 6 else D, "accent", corner=1)
    # shoulder spires: shorter, outer side
    for (x0, hgt, w) in ((1, 18, 3), (10, 24, 3)):
        for y in range(6, hgt):
            t = (y - 6) / float(hgt - 6)
            hw = max(1, int(round(w - 2.0 * t)))
            g.chamfer_box(x0 + 2 - hw + 1, y, 3, x0 + 2 + hw + 1, y + 1, 9, "accent.light", corner=1) if False else None
    g.mirror_x()
    # arch: faceted crystal ring
    ring, ang = _ring_mask(g, cx, 5.0)
    blk = ring & (g.Z >= 2) & (g.Z < D - 2) & (g.Y >= SPRING)
    g.fill(blk, "accent")
    facet = (ang // 12).astype(int)
    g.paint(blk & (facet % 2 == 0), "accent.light")
    g.paint(blk & (facet % 2 == 1), "accent.shade")
    # crown cluster: three spires rising from the keystone
    for (px, base, top, hw) in ((cx, 50, 62, 3), (cx - 7, 49, 57, 2), (cx + 7, 49, 57, 2)):
        for y in range(base, top):
            t = (y - base) / float(top - base)
            h = max(1, int(round(hw * (1 - t) + 0.4)))
            g.chamfer_box(px - h, y, D // 2 - h, px + h, y + 1, D // 2 + h, "accent.light" if y % 4 else "accent", corner=1)
    # nameplate: rock slab on the keystone
    _plate(g, "rock", "accent", studs="glow", y0=49, y1=55)
    # shade the spires: facets by column/height
    pill = g.is_("accent") & (g.Y < 34) & (g.Y >= 6)
    g.paint(pill & ((g.X % 4 < 1)), "accent.light")
    g.paint(pill & ((g.X % 5 == 3)), "accent.shade")
    g.paint(g.is_("rock") & (H(g, g.X, g.Y, g.Z, 64) > 0.8), "rock.shade")
    # glow veins: thin vertical Neon lines inside the pillar faces
    for px in (4, W - 5):
        for y in range(10, 31, 5):
            g.set(px, y, 0, "glow")
            g.set(px, y + 1, 0, "glow")


def storm(g, W, D):
    """Riveted dark-iron towers with copper bands, lightning rods, a bolt-lined ring and a thunderhead on top."""
    cx = W // 2
    g.chamfer_box(0, 0, 0, PL, 4, D, "rock", corner=2)
    g.chamfer_box(1, 4, 1, PL, 32, D - 1, "rock", corner=2)
    g.chamfer_box(0, 32, 0, PL, 35, D, "metal", corner=1)
    g.box(PL, 0, 0, W - PL, 2, D, "rock")
    # lightning rod on each pillar
    g.box(6, 35, 5, 8, 47, 7, "metal")
    g.box(5, 38, 4, 9, 39, 8, "metal")
    g.box(5, 43, 4, 9, 44, 8, "metal")
    g.box(6, 47, 5, 8, 50, 7, "glow")
    g.mirror_x()
    ring, ang = _ring_mask(g, cx, 5.0)
    blk = ring & (g.Z >= 1) & (g.Z < D - 1) & (g.Y >= SPRING)
    g.fill(blk, "rock")
    seg = (ang // 15).astype(int)
    g.paint(blk & (seg % 3 == 0), "metal")
    g.paint(blk & (seg % 3 != 0), "rock.shade")
    # copper bands and rivets on the towers
    tw = g.is_("rock") & (g.Y < 32) & (g.Y > 4) & ((g.X < PL) | (g.X >= W - PL))
    for by in (9, 18, 27):
        g.paint(tw & (g.Y >= by) & (g.Y < by + 2), "metal")
        for x in list(range(2, PL - 1, 3)) + list(range(W - PL + 1, W - 2, 3)):
            g.set(x, by + 1, 0, "metal.light")
    g.paint(g.is_("rock") & (H(g, g.X, g.Y, g.Z, 66) > 0.85), "rock.shade")
    # nameplate and thunderhead behind it
    _plate(g, "metal", "metal.light", studs="glow", y0=49, y1=55)
    for (px, py, rx, ry) in ((cx - 8, 58, 6.0, 3.0), (cx + 8, 58, 6.0, 3.0), (cx, 60, 7.0, 3.4)):
        g.ellipsoid(px, py, D / 2, rx, ry, 4.0, "cloth", wobble=0.1, seed=px)
    cl = g.is_("cloth")
    g.paint(cl & (g.Y < 58), "cloth.shade") if False else None
    g.paint(cl & (H(g, g.X, g.Y, g.Z, 67) < 0.3), "stone")
    # zigzag Neon bolt down the front of each tower
    for px in (5, W - 6):
        pts = [(px + 1, 30), (px - 1, 26), (px + 1, 23), (px - 1, 19), (px + 1, 16)]
        for (x, y) in pts:
            g.set(x, y, 0, "glow")
            g.set(x, y - 1, 0, "glow")
