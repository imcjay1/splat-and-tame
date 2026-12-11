"""Single flowers with distinct silhouettes per variant (petal count and shape, leaf form, droop), F tier 0.25 stud voxels.
Grid is 14 x 14 voxels; stem at (7, 7). Variant letters: A classic, B and C change the head, the leaves and the posture."""
from __future__ import annotations

from _flowers import bell, col, daisy, leaf, rect, spike, tulip

CX = 7


def blade(g, x, y, z, dx, dz, n, role="leaf", tip="leaf.light", rise=1, wide=False):
    """Straight-ish leaf blade, optionally 2 voxels wide, rising one voxel every `rise` cells."""
    for i in range(1, n + 1):
        yy = y + (i // rise if rise else 0)
        r = tip if i == n else role
        g.set(x + dx * i, yy, z + dz * i, r)
        if wide and i < n:
            g.set(x + dx * i + (1 if dz else 0), yy, z + dz * i + (1 if dx else 0), role)


# ---- daisy ------------------------------------------------------------------------------------------------------
def daisy_v(g, variant, h, petal, centre):
    x = z = CX
    if variant == "A":     # classic: 5 x 5 octagon disc
        daisy(g, x, z, h, petal, centre)
    elif variant == "B":   # star: eight long thin petals, strap leaves standing up
        col(g, x, 0, h, z, "leaf")
        for dx, dz in ((1, 0), (-1, 0)):
            blade(g, x, 1, z, dx, dz, 5, rise=2)
        for dx, dz in ((0, 1), (0, -1)):
            blade(g, x, 3, z, dx, dz, 4, rise=2)
        for d in (1, 2, 3):
            for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                g.set(x + dx * d, h, z + dz * d, petal)
        for dx, dz in ((1, 1), (-1, -1), (1, -1), (-1, 1)):
            g.set(x + dx, h, z + dz, petal)
            g.set(x + dx * 2, h, z + dz * 2, petal)
        rect(g, x - 1, x + 2, h + 1, z - 1, z + 2, centre)
        g.set(x, h + 2, z, centre)
    else:                  # nodding: stem bows over, head is an upright disc facing front, broad leaves
        col(g, x, 0, h - 2, z, "leaf")
        for i, yy in enumerate((h - 2, h - 1, h - 1, h - 2)):
            g.set(x + i, yy, z, "leaf")
        hx, hy = x + 4, h - 3
        for dx in range(-2, 3):
            for dy in range(-2, 3):
                if abs(dx) + abs(dy) <= 3:
                    g.set(hx + dx, hy + dy, z, petal)
                    g.set(hx + dx, hy + dy, z + 1, petal)
        rect(g, hx - 1, hx + 1, hy - 1, z - 1, z, centre)
        g.set(hx, hy, z - 1, centre)
        for s in (1, -1):
            for i in range(1, 5):
                for zz in (z, z + 1):
                    g.set(x + s * i, 1 + i // 2, zz, "leaf.light" if i == 4 else "leaf")


# ---- tulip ------------------------------------------------------------------------------------------------------
def tulip_v(g, variant, h, petal, tip):
    x = z = CX
    if variant == "A":     # closed four-point cup
        tulip(g, x, z, h, petal, tip)
    elif variant == "B":   # open goblet: flares to a 6 x 6 rim around a golden centre
        col(g, x, 0, h, z, "leaf")
        blade(g, x, 1, z, 1, 0, 5, rise=2)
        blade(g, x, 1, z, -1, 0, 5, rise=2)
        rect(g, x - 1, x + 1, h, z - 1, z + 1, petal)
        rect(g, x - 2, x + 2, h + 1, z - 2, z + 2, petal)
        for dx in range(-3, 3):
            for dz in range(-3, 3):
                if abs(dx + 0.5) > 2 and abs(dz + 0.5) > 2:
                    continue
                g.set(x + dx, h + 2, z + dz, tip if (abs(dx + 0.5) > 2 or abs(dz + 0.5) > 2) else petal)
        rect(g, x - 1, x + 1, h + 2, z - 1, z + 1, "leaf_alt")
        for dx, dz in ((-3, -1), (-3, 0), (2, -1), (2, 0), (-1, -3), (0, -3), (-1, 2), (0, 2)):
            g.set(x + dx, h + 3, z + dz, tip)
    else:                  # double: a bow of two small cups on a forked stem, wide curved leaves
        col(g, x, 0, h - 3, z, "leaf")
        for i in range(1, 4):
            g.set(x + i, h - 3 + i // 2, z, "leaf")
            g.set(x - i, h - 4 + i // 2 + 1, z, "leaf")
        for hx, hy in ((x + 3, h - 1), (x - 3, h - 2)):
            col(g, hx, h - 3, hy, z, "leaf") if False else None
            rect(g, hx - 1, hx + 2, hy, z - 1, z + 2, petal)
            rect(g, hx - 1, hx + 2, hy + 1, z - 1, z + 2, tip)
            for dx, dz in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
                g.set(hx + dx, hy + 2, z + dz, tip)
        for s in (1, -1):
            for i in range(1, 5):
                for zz in (z, z + 1):
                    g.set(x + s * i, 1 + (i * i) // 5, zz, "leaf")
            g.set(x + s * 5, 3, z, "leaf.light")


# ---- bell -------------------------------------------------------------------------------------------------------
def bell_v(g, variant, h, role):
    x = z = CX
    if variant == "A":     # arching stem, three hanging bells (shifted left so the arch is centred)
        bell(g, 3, z, h, role)
    elif variant == "B":   # upright stalk with alternating hanging bells on short pedicels
        col(g, x, 0, h, z, "leaf")
        blade(g, x, 1, z, 1, 0, 4, rise=2)
        blade(g, x, 1, z, -1, 0, 4, rise=2)
        for i, y in enumerate(range(h - 3, 3, -3)):
            s = 1 if i % 2 == 0 else -1
            g.set(x + s, y, z, "leaf")
            g.set(x + s * 2, y, z, "leaf")
            bx = x + s * 2
            rect(g, bx - 1, bx + 1, y - 1, z - 1, z + 1, role)
            rect(g, bx - 1, bx + 1, y - 2, z - 1, z + 1, role)
            rect(g, bx - 2, bx + 2, y - 3, z - 1, z + 1, role + ".light")
        g.set(x, h, z, role + ".light")
        g.set(x, h + 1, z, role + ".light")
    else:                  # one big nodding bell over a rosette of round leaves
        for s in (1, -1):
            for i in range(1, 5):
                for zz in (z - 1, z, z + 1):
                    g.set(x + s * i, (i > 3), zz, "leaf")
        col(g, x, 0, h, z, "leaf")
        for i in range(1, 4):
            g.set(x + i, h + (1 if i < 3 else 0), z, "leaf")
        bx = x + 3
        rect(g, bx - 1, bx + 2, h - 1, z - 1, z + 2, role)
        rect(g, bx - 1, bx + 2, h - 2, z - 1, z + 2, role)
        rect(g, bx - 2, bx + 3, h - 3, z - 2, z + 3, role)
        rect(g, bx - 2, bx + 3, h - 4, z - 2, z + 3, role + ".light")
        rect(g, bx - 1, bx + 2, h - 4, z - 1, z + 2, role + ".shade")


# ---- spike / globe ----------------------------------------------------------------------------------------------
def spike_v(g, variant, h, role, light):
    x = z = CX
    if variant == "A":     # tapering lupin
        spike(g, x, z, h, role, light)
    elif variant == "B":   # branched: a central spike with two shorter side spikes on arms
        col(g, x, 0, h - 6, z, "leaf")
        for dx, dz, n in ((1, 0, 5), (-1, 0, 5), (0, 1, 4), (0, -1, 4)):
            blade(g, x, 0, z, dx, dz, n, rise=2)
        for sx, top in ((x - 3, h - 8), (x + 3, h - 6), (x, h)):
            if sx != x:
                for i in range(0, 3):
                    g.set(x + (sx - x) * i // 3, h - 11 + i, z, "leaf")
                col(g, sx, h - 9, top, z, "leaf")
            for y in range(top - 8, top + 2):
                w = 1 if y < top - 2 else 0
                c = light if ((y - top) // 2) % 2 else role
                rect(g, sx - w, sx + w + 1, y, z - w, z + w + 1, c)
            g.set(sx, top + 2, z, light)
    else:                  # allium: a globe of florets on a bare stem, strap leaves hugging the ground
        col(g, x, 0, h, z, "leaf")
        for s in (1, -1):
            blade(g, x, 0, z, s, 0, 5, rise=3, wide=True)
        cy = h + 3
        for dx in range(-3, 4):
            for dy in range(-3, 4):
                for dz in range(-3, 4):
                    if dx * dx + dy * dy + dz * dz <= 11:
                        g.set(x + dx, cy + dy, z + dz, light if (dx + dy + dz) % 2 == 0 else role)
