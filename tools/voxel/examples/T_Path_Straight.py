"""T_Path_Straight: inlaid cobble path, 8 studs wide, running front to back (S tier, 1 voxel proud of the ground).
Lay it on top of a ground tile; pieces chain along Z (Z ends closed). Cobbles are 4 x 3 voxels in offset rows of two
tones with edge stones down both sides, so the path reads at a distance without speckle."""

META = {
    "tier": "S",
    "tags": ["path", "walkable", "overlay", "tileable-z"],
    "palettes": ["meadow_a", "candy_a", "crystal_a", "storm_a"],
    "size": (32, 1, 32),
    "ground_y": 1,
    "closed": ["+z", "-z"],
    "preview_tile": (1, 2),
    "variants": {"A": {}, "B": {"wide_edge": True}},
}


def build(g, ctx):
    x0, x1 = 8, 24
    g.box(x0, 0, 0, x1, 1, 32, "path")
    row = g.Z // 4
    col = (g.X - x0 + (row % 2) * 2) // 3  # 3-wide stones, every other row offset by 2
    inner = (g.X >= x0) & (g.X < x1)
    g.paint(inner & ((row + col) % 2 == 1), "path.light")
    edge = 2 if ctx.params.get("wide_edge") else 1
    g.box(x0, 0, 0, x0 + edge, 1, 32, "path.shade")
    g.box(x1 - edge, 0, 0, x1, 1, 32, "path.shade")
