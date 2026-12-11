"""O_Stairs_R2A / R2B / R4A / R4B / R8A / R8B: straight stairs, 6 studs wide, one stud of rise per step and two studs of
run per step (R2 = 2 stud rise over 4 studs, R4 = 4 over 8, R8 = 8 over 16). Climb towards +X: the bottom step is at -X,
the top landing at +X (rotate for other directions). A = stone with side walls and a mossy foot, B = timber treads on
stringers. The walkable surface is the stepped top; `ground_y` is 0 (the first tread is 1 stud). Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

RISES = {"R2": 2, "R4": 4, "R8": 8}
META = {
    "name": "O_Stairs",
    "category": "prop",
    "tags": ["stairs", "walkable", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": lambda p, tile: (RISES[p["variant"][:2]] * 4 + 4, RISES[p["variant"][:2]] * 2 + 2, 12),
    "budget": 1400,
    "variants": {k + s: ({"meta": {"voxel": 0.25, "tier": "F"}} if k == "R2" else {}) for k in RISES for s in "AB"},
}


def build(g, ctx):
    W, Hh, D = g.shape
    v = ctx.params["variant"]
    R, B = RISES[v[:2]], v[2] == "B"
    n = R                                                    # steps, 1 stud (2 voxels) rise each
    xe = lambda i: W if i == n - 1 else i * 4 + 4            # the top tread runs on into the landing
    for i in range(n):
        x0, x1 = i * 4, W
        top = 2 * (i + 1)
        if B:
            g.box(x0, top - 1, 0, xe(i), top, D, "wood")   # tread
            g.box(x0, top - 2, 1, xe(i), top - 1, D - 1, "wood.shade") if False else None
        else:
            g.box(x0, 0, 1, xe(i), top, D - 1, "stone")
    if B:
        # stringers either side and posts under the treads
        for z0 in (0, D - 2):
            for i in range(n):
                g.box(i * 4, 0, z0, xe(i), 2 * (i + 1) - 1, z0 + 2, "bark")
        g.paint(g.is_("wood") & (g.Y == g.Y), "wood") if False else None
        for i in range(n):
            top = 2 * (i + 1)
            m = region(g, i * 4, top - 1, 0, xe(i), top, D)
            g.paint(m, "wood" if i % 2 else "wood.light")
            g.paint(m & (g.X == i * 4), "wood.shade")
            g.paint(m & (g.Z % 4 == 0) & (g.X % 2 == 0), "wood.shade")
        g.paint(g.is_("bark") & (g.Y % 2 == 0), "bark.shade")
        # nosing studs
        for i in range(0, n, 2):
            for z in (2, D - 3):
                g.set(i * 4 + 3, 2 * (i + 1) - 1, z, "metal")
    else:
        for z0, z1 in ((0, 1), (D - 1, D)):                   # side walls follow the slope
            for i in range(n):
                g.box(i * 4, 0, z0, xe(i), 2 * (i + 1) + 1, z1, "stone.light")
        for i in range(n):
            top = 2 * (i + 1)
            m = region(g, i * 4, 0, 1, xe(i), top, D - 1)
            g.paint(m & (g.Y >= top - 1), "path" if i % 2 else "path.light")
            g.paint(m & (g.Y < top - 1) & (g.X == i * 4), "stone.shade")
            g.paint(m & (g.Y < top - 1), "stone")
        ashlar(g, g.is_("stone") & (g.Z > 0), course=2, lens=(4, 5), seed=3, joint_chance=0.5)
        g.paint(g.is_("stone.light") & (g.Y % 4 == 0), "stone")
        moss(g, g.is_any("stone", "stone.light", "stone.shade") & (g.Y < 2), role="grass", chance=0.25, seed=4)


META["size"] = double(META["size"])
build = build_half(build)
