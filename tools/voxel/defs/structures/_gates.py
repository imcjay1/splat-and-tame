"""Island shells for G_GateArch_Candy / _Crystal / _Storm. Same 64 x 56 x 12 voxel grid, passage x 16..48 (16 studs),
springing y 32, rise 14, accent keystone with Neon gem at the same place, and a rune panel (Neon in the grooves) on every
pillar face, exactly as the Meadow arch, so layouts swap one for one. No floor in the passage."""
import numpy as np
from _helpers_structures import *  # noqa

PASS_L, PASS_R, SPRING, RISE = 16, 48, 32, 14


def ring_block(g, W, D, thick, z0=1, z1=None):
    cx = W // 2
    z1 = D - 1 if z1 is None else z1
    dx = np.abs(g.X + 0.5 - cx)
    dy = np.maximum(g.Y + 0.5 - SPRING, 0.0)
    hw0 = (PASS_R - PASS_L) / 2.0
    ell = np.sqrt((dx / hw0) ** 2 + (dy / RISE) ** 2)
    ang = np.degrees(np.arctan2(dy / RISE, dx / hw0 + 1e-6))
    m = (g.Y >= SPRING) & (ell > 0.99) & (ell < 1.0 + thick / hw0) & (g.Z >= z0) & (g.Z < z1)
    return m, ang


def keystone(g, W, D, role="accent"):
    cx = W // 2
    top = SPRING + RISE
    g.box(cx - 3, top - 1, 0, cx + 3, top + 6, D, role)
    g.paint(region(g, cx - 3, top - 1, 0, cx + 3, top, D), role + ".shade")
    g.paint(region(g, cx - 2, top + 4, 0, cx + 2, top + 6, D), role + ".light")
    g.box(cx - 1, top + 1, 0, cx + 1, top + 3, 1, "glow")
    g.box(cx - 1, top + 1, D - 1, cx + 1, top + 3, D, "glow")


def runes(g, W, D, panel, shade, hi):
    names = ["fehu", "algiz", "raido", "othala", "ansuz", "tiwaz", "hagal", "kenaz"]
    for side, (px0, px1) in enumerate(((3, 15), (W - 15, W - 3))):
        pc = (px0 + px1) // 2
        for fi, face in enumerate((-1, 1)):
            z = 0 if face == -1 else D - 1
            zf = 1 if face == -1 else D - 2
            g.box(px0, 8, z, px1, 29, z + 1, None)
            g.paint(region(g, px0, 8, zf, px1, 29, zf + 1), panel)
            g.paint(region(g, px0, 8, zf, px1, 9, zf + 1), shade)
            g.paint(region(g, px0, 28, zf, px1, 29, zf + 1), shade)
            carve_rune(g, names[(side * 2 + fi) % len(names)], pc, 25, zf, face=face, depth=1, scale=2)


def candy(g, W, D):
    cx = W // 2
    for y in range(0, 32):
        gr = 1 if y % 9 == 8 else 0
        g.chamfer_box(gr, y, gr, 16 - gr, y + 1, D - gr, "path", corner=2)
    g.paint(g.is_("path") & ((g.Y % 9) >= 7), "trim")
    g.chamfer_box(0, 0, 0, 16, 3, D, "roof", corner=2)
    g.chamfer_box(0, 30, 0, 16, 32, D, "roof", corner=2)
    g.mirror_x()
    blk, ang = ring_block(g, W, D, 5.0)
    g.fill(blk, "trim")
    cane = g.is_("trim") & (g.Y >= SPRING + 1)
    g.paint(cane & (((g.X + g.Y) // 3) % 2 == 0), "accent")
    wf = g.is_("path")
    g.paint(wf & ((g.X % 4 == 0) | (g.Z % 4 == 0)) & ((g.Y % 9) < 7), "path.shade")
    g.paint(wf & (H(g, g.X, g.Y, g.Z, 61) > 0.9), "roof.light")
    keystone(g, W, D, "accent")
    runes(g, W, D, "trim", "path.shade", "gold")
    for px in (8, W - 8):                                              # lollipops on the pillar tops
        g.box(px - 1, 32, D // 2 - 1, px + 1, 36, D // 2 + 1, "trim")
        dx, dy = g.X + 0.5 - px, g.Y + 0.5 - 43.0
        r = np.sqrt(dx ** 2 + dy ** 2)
        disc = (r < 7.0) & (g.Z >= D // 2 - 2) & (g.Z < D // 2 + 2)
        g.fill(disc, "accent")
        sw = ((np.arctan2(dy, dx) / (2 * np.pi) * 3 + r / 7.0 * 1.5) % 1.0)
        g.paint(disc & (sw < 0.34), "trim")
        g.paint(disc & (sw >= 0.34) & (sw < 0.67), "flower_a")
    for (px, role) in ((3, "flower_a"), (W - 3, "flower_b"), (cx - 20, "leaf"), (cx + 20, "flower_a")):
        g.ellipsoid(px, 3.0, 2.5, 3.0, 2.8, 2.4, role)
    g.paint(g.is_any("flower_a", "flower_b", "leaf") & (g.Y > 2) & (H(g, g.X, g.Y, g.Z, 62) < 0.25), "trim")


def crystal(g, W, D):
    cx = W // 2
    g.chamfer_box(0, 0, 0, 16, 6, D, "rock", corner=2)
    g.chamfer_box(2, 6, 1, 16, 30, D - 1, "accent", corner=3)
    g.chamfer_box(1, 30, 0, 16, 32, D, "rock", corner=1)
    for (x0, base, top, hw) in ((8, 32, 49, 5), (3, 32, 42, 3), (13, 32, 40, 2)):     # spire cluster on each pillar
        for y in range(base, top):
            t = (y - base) / float(top - base)
            h = max(1, int(round(hw * (1 - t) + 0.4)))
            g.chamfer_box(x0 - h, y, D // 2 - h, x0 + h, y + 1, D // 2 + h, "accent.light" if y % 4 else "accent", corner=1)
    g.mirror_x()
    blk, ang = ring_block(g, W, D, 5.0, z0=2, z1=D - 2)
    g.fill(blk, "accent")
    f = (ang // 12).astype(int)
    g.paint(blk & (f % 2 == 0), "accent.light")
    g.paint(blk & (f % 2 == 1), "accent.shade")
    pill = g.is_("accent") & (g.Y < 30) & (g.Y >= 6)
    g.paint(pill & (g.X % 4 < 1), "accent.light")
    g.paint(pill & (g.X % 5 == 3), "accent.shade")
    keystone(g, W, D, "accent")
    runes(g, W, D, "rock", "rock.shade", "glow")
    g.paint(g.is_("rock") & (H(g, g.X, g.Y, g.Z, 64) > 0.8), "rock.shade")


def storm(g, W, D):
    cx = W // 2
    g.chamfer_box(0, 0, 0, 16, 4, D, "rock", corner=2)
    g.chamfer_box(1, 4, 1, 16, 30, D - 1, "rock", corner=2)
    g.chamfer_box(0, 30, 0, 16, 32, D, "metal", corner=1)
    g.box(7, 32, 5, 9, 46, 7, "metal")                                  # lightning rod
    g.box(6, 36, 4, 10, 37, 8, "metal")
    g.box(6, 41, 4, 10, 42, 8, "metal")
    g.box(7, 46, 5, 9, 50, 7, "glow")
    g.mirror_x()
    blk, ang = ring_block(g, W, D, 5.0)
    g.fill(blk, "rock")
    seg = (ang // 15).astype(int)
    g.paint(blk & (seg % 3 == 0), "metal")
    g.paint(blk & (seg % 3 != 0), "rock.shade")
    tw = g.is_("rock") & (g.Y < 30) & (g.Y > 4)
    for by in (11, 19, 27):
        g.paint(tw & (g.Y >= by) & (g.Y < by + 1) & ((g.X < 16) | (g.X >= W - 16)), "metal")
    g.paint(g.is_("rock") & (H(g, g.X, g.Y, g.Z, 66) > 0.85), "rock.shade")
    keystone(g, W, D, "accent")
    runes(g, W, D, "rock.shade", "rock", "glow")
    for (x, y, rx, ry) in ((cx - 12, 53, 8.0, 3.0), (cx + 12, 53, 8.0, 3.0), (cx, 54, 9.0, 3.4)):
        g.ellipsoid(x, y, D / 2, rx, ry, 4.0, "cloth", wobble=0.1, seed=int(x))
    g.paint(g.is_("cloth") & (H(g, g.X, g.Y, g.Z, 67) < 0.3), "stone")
