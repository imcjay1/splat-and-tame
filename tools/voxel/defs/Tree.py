"""Chunky round tree, about 14 studs tall: stepped root flare, a 4x4 trunk with one branch, and a canopy of three
lumpy blobs with a sunlit top, a shaded underside and a few fruit voxels. Anchor = trunk base centre."""
import numpy as np

META = {
    "name": "Tree",
    "category": "foliage",
    "tags": ["tree", "decor", "solid-trunk"],
    "island": "any",
    "islands": ["meadow", "candy", "crystal", "storm", "meadow_autumn"],
    "size": (26, 30, 26),
}


def build(g, ctx):
    W, H, D = g.shape
    cx, cz = W // 2, D // 2
    # trunk 4x4 with a two-step root flare
    g.box(cx - 2, 0, cz - 2, cx + 2, 16, cz + 2, "bark")
    g.box(cx - 3, 0, cz - 2, cx + 3, 2, cz + 2, "bark")
    g.box(cx - 2, 0, cz - 3, cx + 2, 2, cz + 3, "bark")
    for (dx, dz) in ((-4, 0), (3, 0), (0, -4), (0, 3)):
        g.box(cx + dx, 0, cz + dz, cx + dx + 1, 1, cz + dz + 1, "bark.shade")
    # branch to the right, under the side blob
    g.box(cx + 2, 12, cz - 1, cx + 6, 14, cz + 1, "bark")
    g.box(cx + 5, 14, cz - 1, cx + 7, 16, cz + 1, "bark")
    # bark streaks
    trunk = g.is_("bark")
    g.planks(trunk, ("bark", "bark", "bark.shade", "wood"), width=1, axis="x")

    # canopy: three blobs, the biggest on top
    leaf = np.zeros(g.shape, bool)
    leaf |= g.ellipsoid(cx, 21.5, cz, 9.5, 7.0, 9.5, None, wobble=0.12, wobble_scale=4.5)
    leaf |= g.ellipsoid(cx + 6, 17.5, cz + 1, 6.0, 5.0, 6.0, None, wobble=0.14, wobble_scale=4.0, seed=ctx.seed + 3)
    leaf |= g.ellipsoid(cx - 5, 18.5, cz - 3, 6.0, 5.0, 6.0, None, wobble=0.14, wobble_scale=4.0, seed=ctx.seed + 5)
    leaf &= g.Y >= 13
    g.fill(leaf, "leaf")
    # shade underside, sunlit cap, flecks
    under = leaf & (g.Y < 17)
    g.paint(under, "leaf.shade")
    tops = g.exposed_top() & leaf
    g.paint(tops, "leaf.light")
    g.speckle(leaf & ~tops & ~under, "leaf.light", 0.04, seed=1)
    g.speckle(leaf & ~under, "leaf.shade", 0.05, seed=2)
    # fruit / blossom: a few single voxels on the outside
    side = g.exposed_side() & leaf & (g.Y > 15)
    g.speckle(side, "leaf_alt", 0.035, seed=3)
