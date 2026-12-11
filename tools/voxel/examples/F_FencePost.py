"""F_FencePost: the post that closes a F_Fence_8 run, 1 x 1 x 3.5 studs. F tier (0.25-stud voxels) because a lone
post is only 7 S-tier voxels tall, under the spec's density floor; the extra resolution buys a stepped cap."""

META = {"tier": "F", "tags": ["fence", "solid"], "palettes": ["meadow_a"], "size": (4, 15, 4)}


def build(g, ctx):
    g.box(0, 0, 0, 4, 12, 4, "wood.shade")
    g.box(0, 12, 0, 4, 14, 4, "wood")
    g.box(1, 14, 1, 3, 15, 3, "wood")  # stepped cap
    g.box(0, 3, 0, 4, 4, 4, "wood")    # band where the lower rail meets it
