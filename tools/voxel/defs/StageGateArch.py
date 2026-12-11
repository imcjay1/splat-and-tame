"""Stage gate arch: two masonry pillars on stepped plinths, a lintel with an accent keystone, a mossy crown and
glowing rune slots (a separate Neon part). Passage 12 studs wide and 14 tall runs along Z (walk through front to
back). Anchor = bottom centre; the passage centre is the anchor."""
import numpy as np

META = {
    "name": "StageGateArch",
    "category": "gate",
    "tags": ["gate", "landmark", "solid"],
    "island": "any",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (44, 42, 12),
}

PASS_W, PASS_H = 24, 28


def build(g, ctx):
    W, H, D = g.shape
    cx = W // 2
    left0, left1 = cx - PASS_W // 2 - 9, cx - PASS_W // 2
    # plinths: 3 stepped layers wider than the pillar
    for i, (inset, y0, y1) in enumerate(((0, 0, 2), (1, 2, 4))):
        g.chamfer_box(left0 - 1 + inset, y0, 0 + inset, left1 + 1 - inset, y1, D - inset, "stone", corner=1)
    # pillar shaft with chamfered vertical edges
    g.chamfer_box(left0, 4, 1, left1, PASS_H + 2, D - 1, "stone", corner=1)
    # capital: one step wider again under the lintel
    g.chamfer_box(left0 - 1, PASS_H, 0, left1 + 1, PASS_H + 2, D, "stone", corner=1)
    g.mirror_x()
    # lintel across the top, with a stepped crown
    g.chamfer_box(left0 - 1, PASS_H + 2, 0, W - left0 + 1, PASS_H + 8, D, "stone", corner=2)
    g.chamfer_box(left0 + 3, PASS_H + 8, 1, W - left0 - 3, PASS_H + 10, D - 1, "stone", corner=1)
    g.chamfer_box(cx - 6, PASS_H + 10, 2, cx + 6, PASS_H + 12, D - 2, "stone", corner=1)
    # inner arch corners: stepped brackets so the opening is not a plain rectangle
    for s in range(3):
        g.box(left1, PASS_H + 1 - s, 1, left1 + 3 - s, PASS_H + 2 - s, D - 1, "stone")
        g.box(W - left1 - 3 + s, PASS_H + 1 - s, 1, W - left1, PASS_H + 2 - s, D - 1, "stone")

    stone = g.is_("stone")
    g.bricks(stone, ("stone", "stone", "stone.light", "stone.shade"), length=4, height=2)
    g.paint(stone & (g.Y < 2), "stone.shade")
    # keystone in the island accent, front and back
    g.box(cx - 2, PASS_H + 1, 0, cx + 2, PASS_H + 8, D, "accent")
    g.paint((g.X >= cx - 2) & (g.X < cx + 2) & (g.Y == PASS_H + 1), "accent.shade")
    g.paint((g.X >= cx - 1) & (g.X < cx + 1) & (g.Y == PASS_H + 7), "accent.light")

    # rune slots: three glyphs up each pillar's front and back faces (Neon part)
    glyphs = [
        ["010", "111", "010"],
        ["101", "010", "101"],
        ["111", "101", "111"],
    ]
    pc = (left0 + left1) // 2
    for side_x in (pc, W - 1 - pc):
        for i, glyph in enumerate(glyphs):
            y_top = 8 + i * 6 + 3
            for row, bits in enumerate(glyph):
                for col, b in enumerate(bits):
                    if b == "1":
                        x = side_x - 1 + col
                        y = y_top - row
                        g.set(x, y, 1, "glow")      # front face of the shaft is z = 1
                        g.set(x, y, D - 2, "glow")  # back face
    # moss and drips on the crown
    g.grass_cap("grass", depth=1, drip=3, drip_chance=0.5, light_chance=0.2,
                under=("stone", "stone.light", "stone.shade"))
    g.paint(g.is_any("grass", "grass.light", "grass.shade") & (g.Y < PASS_H), "stone")
