"""H_FusionForge_A: the Fusion Forge by the pens (pass 4, world/hub4), 12 x 10 studs, 15 tall. A stone hearth with a
round fusion crucible of molten gold and orange, two iron horns curving over it to a twin-gem cap (two pets become
one), an anvil and a stack of ingots on the hearth, bellows at the back. No Neon (the hub's Neon budget is spent); the
molten top is gold and orange. Front faces -Z. Anchor = bottom centre. Tagged FusionForge through
functional.interactables in hub.json (pets4-ui opens the Fuse tab from it)."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_FusionForge",
    "category": "prop",
    "tags": ["forge", "hub", "solid"],
    "island": "hub",
    "palettes": ["hub"],
    "size": (24, 30, 20),
    "budget": 2600,
    "variants": {"A": {}},
}


def build(g, ctx):
    cx, cz = 12.0, 10.0
    # hearth: two stepped stone tiers, darker scorched top
    g.chamfer_box(0, 0, 0, 24, 2, 20, "stone", corner=2)
    g.chamfer_box(1, 2, 1, 23, 5, 19, "stone.light", corner=2)
    g.chamfer_box(2, 5, 2, 22, 6, 18, "scorch", corner=1)
    ashlar(g, region(g, 0, 0, 0, 24, 5, 20) & g.is_any("stone", "stone.light"), course=2, lens=(3, 4), seed=7,
           joint_chance=0.4)
    # crucible: a round iron pot with a gold rim and molten top
    g.stepped_frustum(cx, cz, 3.5, 5.5, 6, 12, "metal")
    g.cylinder(cx, cz, 5.9, 11, 12, "gold")
    g.cylinder(cx, cz, 4.6, 11, 12, "orange")
    g.cylinder(cx, cz, 2.6, 11, 12, "gold.light")
    g.cylinder(cx, cz, 1.2, 12, 13, "orange.light")
    # iron horns curving up over the crucible to a twin-gem cap
    for s in (-1, 1):
        for k in range(14):
            t = k / 13
            x = cx + s * (7.5 - 6.0 * t ** 1.6)
            y = 6 + int(round(16 * np.sin(t * np.pi / 2)))
            g.box(int(x) - 1, y, int(cz) - 1, int(x) + 1, y + 2, int(cz) + 1, "metal.dark" if k % 4 else "gold")
    g.box(10, 22, 9, 14, 24, 11, "gold")
    g.box(9, 24, 9, 12, 27, 11, "accent2")          # the twin gems: one blue, one pink, touching
    g.box(12, 24, 9, 15, 27, 11, "accent")
    g.box(10, 27, 9, 14, 28, 11, "accent.light")
    # anvil on the hearth's front-left corner, ingots front-right, bellows at the back
    g.box(2, 6, 2, 7, 7, 6, "metal.dark")
    g.box(3, 7, 3, 6, 9, 5, "metal.dark")
    g.box(1, 9, 2, 8, 11, 6, "metal")
    g.box(0, 10, 3, 1, 11, 5, "metal")
    for i, (x, y) in enumerate(((17, 6), (19, 6), (18, 7))):
        g.box(x, y, 3, x + 2, y + 1, 6, "gold" if i != 1 else "gold.shade")
    g.box(8, 6, 16, 16, 9, 19, "wood")
    g.box(9, 9, 16, 15, 10, 19, "bark.dark")
    g.box(11, 7, 14, 13, 8, 16, "metal.dark")
