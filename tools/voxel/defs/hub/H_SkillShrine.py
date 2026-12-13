"""H_SkillShrine_A: the Skill Shrine on the hub plaza (pass 4, world/hub4), 12 x 12 studs, 28 tall. An octagonal stepped
plinth in pale stone with gold inlay and a ring of glowing rune studs, a short fluted column, and on it the stat tree: a
crystal trunk that branches three times, each branch ending in a glowing node (the skills), thin gold links between the
nodes like a skill tree's lines, and a crowning crystal point. All glow is one Neon part (nodes 1.5 studs). Reads from
the spawn pads as a tall pale-blue crystal over the plaza. Front faces -Z. Anchor = bottom centre. The client adds a
ProximityPrompt to the SkillShrine tag (functional.interactables in hub.json)."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_SkillShrine",
    "category": "prop",
    "tags": ["shrine", "hub", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (24, 56, 24),
    "budget": 3200,
    "variants": {"A": {}},
}


def octagon(g, c, r, y0, y1, role):
    """Octagonal prism (an L-infinity square with its corners cut at 45 degrees), r in voxels."""
    dx, dz = np.abs(g.X + 0.5 - c), np.abs(g.Z + 0.5 - c)
    m = (dx <= r) & (dz <= r) & (dx + dz <= r * 1.42) & (g.Y >= y0) & (g.Y < y1)
    g.fill(m, role)
    return m


def crystal(g, x, y, z, h, r, role="ice", tip="ice.light"):
    """An upright hexagon-ish crystal: a prism of radius r, height h, ending in a stepped point."""
    for k in range(h):
        rr = r if k < h - r * 2 else max(0.5, r - (k - (h - r * 2)) * 0.5)
        dx, dz = np.abs(g.X + 0.5 - x), np.abs(g.Z + 0.5 - z)
        m = (dx <= rr) & (dz <= rr) & (dx + dz <= rr * 1.5) & (g.Y == y + k)
        g.fill(m, role if k < h - 2 else tip)


def build(g, ctx):
    c = 12.0
    # plinth: three octagonal steps, gold inlay band, rune studs
    octagon(g, c, 11.6, 0, 2, "stone")
    octagon(g, c, 10.0, 2, 4, "stone.light")
    octagon(g, c, 8.4, 4, 6, "stone")
    band = octagon(g, c, 8.4, 5, 6, "gold")
    g.fill(band & ((np.abs(g.X + 0.5 - c) < 7.4) & (np.abs(g.Z + 0.5 - c) < 7.4)), "stone")
    for a in range(4):
        t = a * np.pi / 2 + np.pi / 4
        g.box(int(c + np.cos(t) * 10.4) - 1, 2, int(c + np.sin(t) * 10.4) - 1,
              int(c + np.cos(t) * 10.4) + 1, 3, int(c + np.sin(t) * 10.4) + 1, "glow")
    # fluted column with a gold collar
    octagon(g, c, 4.6, 6, 14, "stone.light")
    octagon(g, c, 5.6, 14, 16, "gold")
    octagon(g, c, 4.6, 16, 17, "gold.shade")
    # the stat tree: trunk, three branch tiers, nodes, links, crown
    crystal(g, c, 17, c, 34, 2.0, "ice.shade", "ice")
    nodes = []
    for tier, (y, reach, n, rot0) in enumerate(((22, 7.0, 3, 0.3), (32, 6.0, 3, 1.35), (41, 4.5, 2, 0.8))):
        for k in range(n):
            t = rot0 + k * 2 * np.pi / n
            x, z = c + np.cos(t) * reach, c + np.sin(t) * reach
            # branch: a short crystal leaning out, stepped toward the node
            for s in range(6):
                f = s / 5
                bx, bz = c + (x - c) * f, c + (z - c) * f
                g.box(int(bx) - 1, y - 3 + s, int(bz) - 1, int(bx) + 1, y - 1 + s, int(bz) + 1, "ice")
            crystal(g, x, y + 2, z, 6, 1.4, "ice", "ice.light")
            g.box(int(x) - 1, y + 3, int(z) - 1, int(x) + 2, y + 6, int(z) + 2, "glow")      # the node
            nodes.append((x, y + 4, z))
    # gold links between consecutive nodes of the tree (skill-tree lines), one voxel thick
    for (x0, y0, z0), (x1, y1, z1) in zip(nodes, nodes[1:]):
        for s in range(13):
            f = s / 12
            p = (x0 + (x1 - x0) * f, y0 + (y1 - y0) * f, z0 + (z1 - z0) * f)
            xi, yi, zi = int(p[0]), int(p[1]), int(p[2])
            if g.data[xi, yi, zi] == 0:
                g.set(xi, yi, zi, "gold.light")
    # crown: a taller point and a glowing heart under it
    crystal(g, c, 46, c, 10, 2.0, "ice", "ice.light")
    g.box(11, 47, 11, 13, 49, 13, "glow")
    # (no ashlar: the joints split the atlas faces, about 600 triangles for little read at plaza distance)
