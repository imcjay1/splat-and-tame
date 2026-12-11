"""F_Fence_8: wooden fence run, 8 studs long (S tier). One 2 x 2 post at its left end, two 1-stud-thick rails (2 x 2
voxels) reaching the right edge, so runs chain end to end; close a run with F_FencePost. Deviation from world_spec
6.3 (16 x 1 x 6): 2 voxels deep and 7 tall, because 0.5-stud rails read as wire at play distance."""

META = {
    "tier": "S",
    "tags": ["fence", "solid", "tileable-x"],
    "palettes": ["meadow_a"],
    "size": (16, 7, 2),
    "variants": {"A": {}, "B": {"cross": True}},
}


def build(g, ctx):
    g.box(0, 0, 0, 2, 7, 2, "wood.shade")       # post
    g.box(0, 6, 0, 2, 7, 2, "wood")             # lighter post top
    g.box(2, 1, 0, 16, 3, 2, "wood")  # lower rail, 1 x 1 stud
    g.box(2, 4, 0, 16, 6, 2, "wood")  # upper rail
    if ctx.params.get("cross"):
        # diagonal brace between the rails, stepped
        for i in range(12):  # stepped diagonal brace between the rails, on the front face
            g.box(3 + i, 3, 0, 4 + i, 4, 1, "wood.shade") if i % 4 == 0 else None
