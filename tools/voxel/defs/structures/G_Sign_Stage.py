"""G_Sign_Stage: stage sign with a blank plate for a SurfaceGui (name, stage number, requirement ticks).
The plate's face is FLUSH with the mesh's front (-Z) bounding face, so a SurfaceGui (Face = Front) sits exactly on it
with no hovering. Plate rectangle is in _sockets.json (centre and size in studs, relative to the anchor).
Variant A: board on two posts under a little shingled hood. Variant B: board hung from a gallows arm on one post.
Anchor = bottom centre; front faces -Z; 10 studs tall."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "G_Sign_Stage",
    "category": "prop",
    "tags": ["sign", "gate"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": lambda p, tile: (22, 20, 5) if p["variant"] == "A" else (24, 20, 5),
    "budget": 300,
    "variants": {"A": {}, "B": {}},
    "sockets": lambda p: (
        {"plateFront": {"face": "Front", "sizeStuds": [7, 4.5], "centreStuds": [0, 6.75, -1.25],
                        "note": "flush with the front bounding face; SurfaceGui Face = Front on the MeshPart"}}
        if p["variant"] == "A" else
        {"plateFront": {"face": "Front", "sizeStuds": [7, 4.5], "centreStuds": [1.5, 6.25, -1.25],
                        "note": "flush with the front bounding face; SurfaceGui Face = Front on the MeshPart"}}),
}


def plate(g, x0, y0, x1, y1, z=0):
    """Board: 2 voxels thick, painted border band, blank cream face (1 flat role, nothing on it)."""
    g.box(x0, y0, z, x1, y1, z + 2, "wood")
    # outer frame ring
    ring = ((g.X < x0 + 1) | (g.X >= x1 - 1) | (g.Y < y0 + 1) | (g.Y >= y1 - 1)) & region(g, x0, y0, z, x1, y1, z + 2)
    g.paint(ring, "bark")
    # plate face: everything inside the frame on the front layer
    g.box(x0 + 1, y0 + 1, z, x1 - 1, y1 - 1, z + 1, "trim")
    g.paint(region(g, x0 + 1, y0 + 1, z, x1 - 1, y0 + 2, z + 1), "trim")  # keep flat; no shading rows on the face
    # side/back of the board
    g.paint(region(g, x0, y0, z + 1, x1, y1, z + 2) & ~ring, "wood.shade")


def build(g, ctx):
    W, Hh, D = g.shape
    v = ctx.params["variant"]
    if v == "A":
        # two posts behind the board
        for px in (2, W - 5):
            g.box(px, 0, 2, px + 3, 18, 5, "wood")
            g.box(px - 1, 18, 2, px + 4, 19, 5, "wood.light")        # cap
            g.box(px, 0, 1, px + 3, 2, 5, "stone")                    # footing stone
        plate(g, 4, 6, W - 4, 17)       # 14 x 11 board -> face 12 x 9 voxels (6 x 4.5 studs ... see sockets)
        # shingled hood
        g.box(2, 17, 0, W - 2, 18, 4, "roof")
        g.box(3, 18, 1, W - 3, 19, 3, "roof")
        g.box(4, 19, 2, W - 4, 20, 3, "roof")
        shingles(g, g.is_("roof"), 17, tile=3, rows=1, seed=2)
        boards_x(g, g.is_("wood") & (g.Y < 18), width=2, seed=1)
        g.paint(g.is_("wood") & (g.Y >= 0) & (g.Y < 1), "wood.shade")
    else:
        # one tall post, gallows arm, board hung on two short ropes
        g.box(2, 0, 1, 5, 20, 4, "wood")
        g.box(1, 0, 0, 6, 2, 5, "stone")
        g.box(1, 20 - 1, 1, 6, 20, 4, "wood.light")
        arm_y = 18
        g.box(5, arm_y, 1, W - 1, arm_y + 2, 3, "wood")
        # brace
        for i in range(5):
            g.box(5 + i, arm_y - 1 - i, 1, 6 + i, arm_y - i, 3, "wood.shade")
        for rx in (8, W - 4):
            g.box(rx, 14, 1, rx + 1, arm_y, 2, "path.shade")         # ropes
        plate(g, 7, 6, W - 2, 14, z=0)
        # recolour post
        boards_x(g, g.is_("wood") & (g.Y < 20) & (g.X < 6), width=1, seed=3)
        # little lantern on the arm tip
        lantern(g, W - 3, 14, 1, size=2)
        g.box(W - 3, arm_y, 1, W - 1, arm_y + 2, 3, "wood")
