"""G_GateArch_Meadow: stage gate. Two coursed-masonry pillars on stepped plinths, a stepped round arch with a ring of
alternating voussoir stones, an accent keystone with a small Neon gem, a mossy crown, and a carved rune tablet on every
pillar face (front and back). The runes are cut INTO the stone with Neon only at the bottom of the grooves (separate
Neon part, a few dozen voxels), so locked = dimmed or recoloured by the World script, open = full glow.

Footprint 32 x 6 x 28 studs. Passage 16 wide x 20 tall (fits the 16 x 20 G_GateBarrier) then a 3-stud stepped arch
above it. Walk through along Z. Anchor = bottom centre of the footprint = centre of the passage floor.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "G_GateArch",
    "category": "gate",
    "tags": ["gate", "landmark", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (64, 56, 12),
    "budget": 2500,
    "variants": {"Meadow": {}, "Candy": {}, "Crystal": {}, "Storm": {}},
    "sockets": {
        "passage": {"widthStuds": 16, "heightStuds": 20, "centre": [0, 0, 0], "axis": "Z"},
        "barrier": "G_GateBarrier is 16 x 20 studs and sits in the passage centre, y 0..20",
        "neonParts": ["G_GateArch_<Island>_Glow"],
    },
}

PASS_L, PASS_R = 16, 48   # passage columns
SPRING = 32               # springing line: straight sides up to here (16 studs), then a 7-stud stepped arch


def build(g, ctx):
    W, Hh, D = g.shape
    cx = W // 2
    if ctx.params["variant"] != "Meadow":
        import _gates
        getattr(_gates, ctx.params["variant"].lower())(g, W, D)
        return
    # ---- pillars (left, then mirrored) ----------------------------------------------------------------------
    g.chamfer_box(0, 0, 0, 16, 3, D, "stone", corner=2)            # plinth, two stepped courses
    g.chamfer_box(1, 3, 1, 16, 6, D - 1, "stone", corner=1)
    g.chamfer_box(2, 6, 1, 16, 30, D - 1, "stone", corner=2)       # shaft
    g.chamfer_box(1, 30, 0, 16, 32, D, "stone", corner=1)          # capital: two flared corbel courses
    g.mirror_x()

    # ---- spandrel block across the opening, then the stepped arch is cut out of it ---------------------------------
    g.chamfer_box(0, SPRING, 0, W, 50, D, "stone", corner=2)
    rise = 14
    prof = stepped_arch_profile((PASS_R - PASS_L) // 2, rise)
    for i, hw in enumerate(prof):
        g.box(cx - hw, SPRING + i, 0, cx + hw, SPRING + i + 1, D, None)
    g.chamfer_box(5, 50, 1, W - 5, 52, D - 1, "stone", corner=2)    # crown: two stepped courses under the turf
    g.chamfer_box(13, 52, 2, W - 13, 54, D - 2, "stone", corner=2)

    stone = g.is_("stone")
    ashlar(g, stone, course=3, lens=(5, 7, 6, 4), roles=("stone", "stone", "stone", "stone", "stone.light", "stone.light",
           "stone.shade"), seed=1, joint_chance=0.4)
    # quoins: alternate light corner stones up each pillar edge
    qn = (g.Y // 3) % 2 == 0
    for xa, xb in ((2, 5), (13, 16), (W - 5, W - 2), (W - 16, W - 13)):
        g.paint(stone & (g.X >= xa) & (g.X < xb) & qn & (g.Y > 5) & (g.Y < 30), "stone.light")
    g.paint(stone & (g.Y < 3), "stone.shade")
    g.paint(stone & (g.Y >= 30) & (g.Y < 32) & ((g.X < PASS_L) | (g.X >= PASS_R)), "stone.light")

    # voussoirs: a ring 4 voxels thick round the opening, wedges of alternating tone
    dx = np.abs(g.X + 0.5 - cx)
    dy = np.maximum(g.Y + 0.5 - SPRING, 0.01)
    hw0 = (PASS_R - PASS_L) / 2.0
    ell = np.sqrt((dx / hw0) ** 2 + (dy / rise) ** 2)
    ang = np.degrees(np.arctan2(dy / rise, dx / hw0 + 1e-6))
    ring = stone & (g.Y >= SPRING - 2) & (ell > 0.99) & (ell < 1.0 + 4.5 / hw0)
    wedge = (ang // 10).astype(int)
    g.paint(ring & (wedge % 2 == 0), "stone.light")
    g.paint(ring & (wedge % 2 == 1), "stone.shade")
    g.paint(ring & (ell < 1.0 + 1.2 / hw0), "stone.shade")

    # keystone in the island accent (both faces) with a small Neon gem
    top = SPRING + rise
    g.box(cx - 3, top - 1, 0, cx + 3, top + 6, D, "accent")
    g.paint(region(g, cx - 3, top - 1, 0, cx + 3, top, D), "accent.shade")
    g.paint(region(g, cx - 2, top + 4, 0, cx + 2, top + 6, D) & g.is_("accent"), "accent.light")
    g.box(cx - 1, top + 1, 0, cx + 1, top + 3, 1, "glow")
    g.box(cx - 1, top + 1, D - 1, cx + 1, top + 3, D, "glow")

    # ---- rune tablets: a recessed panel on each pillar face with one bold carved rune (2x scale, 1 stud strokes) ----
    names = ["fehu", "algiz", "raido", "othala", "ansuz", "tiwaz", "hagal", "kenaz"]
    for side, (px0, px1) in enumerate(((3, 15), (W - 15, W - 3))):
        pc = (px0 + px1) // 2
        for fi, face in enumerate((-1, 1)):
            z = 0 if face == -1 else D - 1
            zf = 1 if face == -1 else D - 2
            g.box(px0, 8, z, px1, 29, z + 1, None)                      # recess the whole panel by one layer
            g.paint(region(g, px0, 8, zf, px1, 29, zf + 1), "stone.light")
            g.paint(region(g, px0, 8, zf, px1, 9, zf + 1), "stone.shade")
            g.paint(region(g, px0, 28, zf, px1, 29, zf + 1), "stone.shade")
            carve_rune(g, names[(side * 2 + fi) % len(names)], pc, 25, zf, face=face, depth=1, scale=2)
            # small unlit notch marks either side, so the panel reads as an inscription band
            for dy in (11, 14, 17, 20, 23):
                g.paint(region(g, px0 + 1, dy, zf, px0 + 2, dy + 1, zf + 1), "stone.shade")
                g.paint(region(g, px1 - 2, dy, zf, px1 - 1, dy + 1, zf + 1), "stone.shade")

    # ---- moss, turf crown, flowers --------------------------------------------------------------------------------
    moss(g, g.is_any("stone", "stone.light", "stone.shade") & (g.Y < 12), role="grass", chance=0.2, seed=2)
    g.grass_cap("grass", depth=1, drip=3, drip_chance=0.55, light_chance=0.22,
                under=("stone", "stone.light", "stone.shade"))
    gr = g.is_any("grass", "grass.light", "grass.shade")
    g.paint(gr & ((g.Y < 52) & ~(g.Y == 31)), "stone")                  # only the crown keeps turf, plus the capital tops
    # a few flowers and tufts on the crown
    crown = g.exposed_top() & (g.Y >= 52)
    r = H(g, g.X, g.Z, 0, 71)
    g.paint(crown & (r < 0.05), "flower_a")
    g.paint(crown & (r > 0.95), "flower_b")
    # painted ivy hanging from the lintel on both faces (colour only, no geometry)
    for z in (0, D - 1):
        for x in range(4, W - 4, 3):
            if H(g, np.array([x]), np.array([z]), 0, 72)[0] < 0.30:
                ln = int(3 + H(g, np.array([x]), np.array([z]), 1, 73)[0] * 7)
                for y in range(49, 49 - ln, -1):
                    if g.data[x, y, z]:
                        g.set(x, y, z, "leaf" if (y + x) % 3 else "leaf.shade")
