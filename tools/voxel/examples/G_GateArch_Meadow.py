"""G_GateArch_Meadow: Puffmeadow stage gate, 20 x 4 x 24 studs (S tier), 16-stud passage along Z. Masonry pillars on
stepped plinths, a lintel with stepped brackets, a raised crest with the Accent1 keystone and a moss cap. Two runes
are cut into the lintel face as grooves with glowing backs (Neon part), framed in darker stone, so they read
as an engraving lit from inside rather than as stickers or UI icons."""
from voxkit import shapes

META = {
    "tier": "S",
    "tags": ["gate", "landmark", "solid"],
    "palettes": ["meadow_a", "candy_a", "crystal_a", "storm_a"],
    "size": (40, 48, 8),
}


def build(g, ctx):
    W, H, D = g.shape
    # pillars 4 wide; plinth reaches 1 voxel into the passage at the foot
    for x0, x1, px0, px1 in ((0, 4, 0, 5), (36, 40, 35, 40)):
        g.box(px0, 0, 0, px1, 2, D, "stone.shade")
        g.box(x0, 2, 0, x1, 34, D, "stone")
        g.box(px0, 32, 0, px1, 34, D, "stone")  # capital
    # lintel and stepped brackets into the opening corners
    g.box(0, 34, 0, W, 42, D, "stone")
    for s in range(3):
        g.box(4, 33 - s, 0, 7 - s, 34 - s, D, "stone")
        g.box(33 + s, 33 - s, 0, 36, 34 - s, D, "stone")
    # crest: two steps up to the keystone
    g.box(8, 42, 1, 32, 44, D - 1, "stone")
    g.box(14, 44, 2, 26, 46, D - 2, "stone")
    stone = g.is_("stone")
    g.bricks(stone, ("stone", "stone.light", "stone", "stone.shade"), length=4, height=2)
    # keystone: Accent1 wedge through the lintel and crest, lit top
    g.box(18, 33, 0, 22, 48, D, "accent")
    g.box(17, 46, 1, 23, 48, D - 1, "accent")
    g.paint((g.X >= 17) & (g.X < 23) & (g.Y == 47), "accent.light")
    g.paint((g.X >= 18) & (g.X < 22) & (g.Y == 33), "accent.shade")
    # runes on the lintel front, either side of the keystone
    shapes.carve_glyph(g, 9, 36, 0, "algiz", frame="stone.shade")
    shapes.carve_glyph(g, 28, 36, 0, "fehu", frame="stone.shade")
    # moss on the crest and the lintel shoulders, a little on the plinths
    shapes.moss_cap(g, g.is_any("stone", "stone.light", "stone.shade") & (g.Y >= 41), inset=1, drip=1)
    g.paint((g.Y == 1) & (g.Z == 0) & ((g.X % 3) == 1) & g.solid, "grass")
