"""T_Ground_Flat: 16 x 16 stud ground tile (T tier, 1-stud voxels). Two soil rows under a 2-voxel grass layer;
variants differ only in their 1-voxel micro-relief, which stays 2 voxels clear of every edge so tiles always meet
flush. Tufts and flowers are separate F-tier pieces placed by the layout, not baked in at this voxel size."""
from voxkit import shapes

META = {
    "tier": "T",
    "tags": ["ground", "walkable", "tileable"],
    "palettes": ["meadow_a", "candy_a", "crystal_a", "storm_a"],
    "size": (16, 4, 16),
    "ground_y": 4,
    "closed": ["+x", "-x", "+z", "-z"],
    "preview_tile": (2, 2),
    "variants": {"A": {}, "B": {"dips": [(5, 10, 2.5)]}, "C": {"dips": [(4.5, 5, 2.0), (11, 10.5, 2.5)]},
                 "D": {"dips": [(8, 8, 3.5)], "island": (8, 8, 1.5)}},
}


def build(g, ctx):
    g.box(0, 0, 0, 16, 2, 16, "soil")
    g.box(0, 2, 0, 16, 4, 16, "grass")
    for cx, cz, r in ctx.params.get("dips", []):
        dip = shapes.disc_mask(g, cx, cz, r, 3, 4)
        g.fill(dip, None)
        # the hollow's floor is the darker grass, so it reads as a soft dip, not a hole
        g.paint(shapes.disc_mask(g, cx, cz, r - 0.5, 2, 3), "grass.shade")
    if "island" in ctx.params:
        cx, cz, r = ctx.params["island"]
        g.fill(shapes.disc_mask(g, cx, cz, r, 3, 4), "grass")
    # sunlit patches: two deliberate soft discs, placed off-centre so a field of tiles does not grid up
    for cx, cz, r in ((3.5, 12.5, 2.0), (12.5, 3.5, 1.5)):
        g.paint(shapes.disc_mask(g, cx, cz, r, 3, 4), "grass.light")
