"""Low rim parapet, 16 studs long, 2 thick, 3 high. A is a course of chunky stone blocks with a capping slab, B has taller
posts every 4 studs with a lower wall between, C is a mossy rubble wall with a grass cap. Both ends carry the same profile
so runs join. Art does not collide; the invisible fall barrier is the orchestrator's."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import grass_flecks

META = {
    "name": "T_Rim_Parapet_16", "category": "tile", "tags": ["terrain", "rim", "parapet"],
    "island": "any", "islands": ["meadow", "storm"],
    "size": (32, 6, 4), "ground_y": None, "closed": ["+x", "-x"],
    "preview_tile": (3, 1), "variants": {"A": {}, "B": {}, "C": {}}, "budget": 300,
}


def build(g, ctx):
    var = ctx.params["variant"]
    W = g.W
    if var == "A":
        g.box(0, 0, 0, W, 4, 4, "stone")
        for x in range(0, W, 8):  # block courses: 8 long, mortar gap row is colour only
            g.box(x, 0, 0, x + 8, 4, 4, "stone" if (x // 8) % 2 == 0 else "stone.shade")
        g.box(0, 4, 0, W, 6, 4, "stone.light")  # cap slab
    elif var == "B":
        g.box(0, 0, 0, W, 4, 4, "stone")
        for x in range(0, W, 8):
            g.box(x, 0, 0, x + 2, 6, 4, "stone.light")  # posts at 4-stud pitch (2 voxels wide)
        g.box(W - 2, 0, 0, W, 6, 4, "stone.light")
        for x in range(2, W - 2, 8):
            g.box(x + 2, 0, 0, x + 8, 4, 4, "stone.shade" if (x // 8) % 2 else "stone")
    else:
        g.box(0, 0, 0, W, 5, 4, "rock")
        g.box(0, 5, 0, W, 6, 4, "grass")
        g.speckle(g.solid & (g.Y < 5), "stone", 0.25, seed=2)
        g.speckle(g.solid & (g.Y < 5), "rock.shade", 0.15, seed=3)
        g.speckle(g.is_("rock") & (g.Y == 4), "grass.shade", 0.4, seed=4)
        grass_flecks(g, period=W, seed=5)
    # chip the top corners one step so the cap reads as hewn, not extruded
    g.box(0, g.H - 1, 0, 1, g.H, 1, None)
