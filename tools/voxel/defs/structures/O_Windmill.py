"""O_Windmill_A (timber tower on a stone footing) / O_Windmill_B (whitewashed stone tower, timber frame): the tower and cap
WITHOUT sails, so the sails can spin. 14 x 14 x 28 studs. Front faces -Z; the sail axle stub is at the front of the cap,
hub centre at (0, 21 studs, -5.5 studs from the centre) -> see sockets; place O_Windmill_Sails there and rotate it about its
local Z axis. Door and lit windows on the front, a gallery ring at 9 studs. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_Windmill",
    "category": "building",
    "tags": ["windmill", "landmark", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (28, 58, 28),
    "budget": 3500,
    "variants": {"A": {}, "B": {}, "Candy": {}},
    "sockets": {"sailsHub": {"centreStuds": [0, 21, -7.0], "axis": "Z",
                             "note": "centre of O_Windmill_Sails (its hub is at 10 studs up on its own grid); spin about Z"}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    B = ctx.params["variant"] == "B"
    c = 14
    TOP = 40
    if ctx.params["variant"] == "Candy":
        return candy(g, W, D, c, TOP)
    # footing (square) then tapering tower
    g.chamfer_box(0, 0, 0, W, 4, D, "stone", corner=2)
    for y in range(4, TOP):
        hw = 12 - ((y - 4) * 4) // (TOP - 4)
        g.chamfer_box(c - hw, y, c - hw, c + hw, y + 1, c + hw, "stone" if (B or y < 12) else "wood", corner=4)
    # gallery ring at y 18..19, with posts and rail
    g.chamfer_box(c - 13, 18, c - 13, c + 13, 19, c + 13, "wood", corner=5)
    g.box(c - 12, 19, c - 12, c + 12, 25, c + 12, None) if False else None
    for ang in range(0, 360, 30):
        x = int(round(c + 12.0 * np.cos(np.radians(ang)) - 0.5))
        z = int(round(c + 12.0 * np.sin(np.radians(ang)) - 0.5))
        if (ang // 30) % 3 == 0 or True:
            g.box(x, 19, z, x + 1, 22, z + 1, "wood")
    for i in range(24):
        ang = np.radians(i * 15)
        x = int(round(c + 12.0 * np.cos(ang) - 0.5))
        z = int(round(c + 12.0 * np.sin(ang) - 0.5))
        g.set(x, 22, z, "wood.light")
    # cap: cone roof
    for i in range(14):
        hw = 10 - (i * 10) // 14
        g.chamfer_box(c - hw, TOP + i, c - hw, c + hw, TOP + i + 1, c + hw, "roof", corner=3 if hw > 4 else 1)
    g.box(c - 1, TOP + 14, c - 1, c + 1, TOP + 18, c + 1, "gold")                       # finial
    g.chamfer_box(c - 11, TOP - 1, c - 11, c + 11, TOP, c + 11, "wood", corner=4)       # eave ring
    # axle stub, hub, and bracket at the front of the cap
    g.box(c - 2, 41, 0, c + 2, 45, 7, "bark")
    g.box(c - 3, 40, 0, c + 3, 46, 2, "gold")
    # door and windows on the front (-Z): carve then frame
    fz = c - (12 - (4 * 4) // (TOP - 4))
    hw0 = 12
    g.box(c - 3, 4, 0, c + 3, 12, 3, None)
    g.box(c - 3, 4, 3, c + 3, 11, 4, "bark")
    g.chamfer_box(c - 2, 11, 3, c + 2, 12, 4, "bark", corner=1)
    for (wy, wh) in ((24, 5), (32, 4)):
        g.box(c - 2, wy, 4, c + 2, wy + wh, 6, None)
        g.box(c - 2, wy, 6, c + 2, wy + wh, 7, "window")
    # paint
    if B:
        s = g.is_("stone")
        g.paint(s & (g.Y >= 4) & (g.Y < TOP), "trim")
        g.paint(s & (g.Y >= 4) & (g.Y < TOP) & (H(g, g.X, g.Y, g.Z, 7) > 0.93), "stone.light")
        # timber frame lines: bands and verticals
        for by in (12, 26, 38):
            g.paint(s & (g.Y >= by) & (g.Y < by + 2), "wood")
        g.paint(s & (g.Y >= 12) & (g.Y < 38) & (((g.X - 2) % 8 == 0) | ((g.Z - 2) % 8 == 0)) & (g.Y % 14 > 1), "wood.shade") if False else None
        g.paint(g.is_("stone") & (g.Y < 4), "stone")
        ashlar(g, g.is_("stone") & (g.Y < 4), course=2, lens=(5, 4), seed=3, joint_chance=0.5)
        g.paint(g.is_("roof") & ((g.X + g.Z) % 6 < 1), "roof.light")
    else:
        w = g.is_("wood") & (g.Y >= 12) & (g.Y < TOP)
        boards_y(g, w, width=2, seed=5, grain=0.06)
        for by in (12, 24, 36):
            g.paint(g.is_("wood") & (g.Y >= by) & (g.Y < by + 1), "bark")
        ashlar(g, g.is_("stone") & (g.Y < 14), course=3, lens=(5, 7, 4), seed=4, joint_chance=0.4)
        g.paint(g.is_("roof"), "roof")
        g.paint(g.is_("roof") & (g.Y % 3 == 0), "roof.light")
    g.paint(g.is_("stone") & (g.Y < 1), "stone.shade")
    g.paint(region(g, c - 3, 4, 3, c + 3, 12, 4) & g.is_("bark"), "bark")
    for x in (c - 1,):
        g.set(x, 7, 3, "gold") if False else None
    g.set(c + 1, 7, 3, "gold")
    # lantern by the door
    lantern(g, c + 4, 8, 1, size=2)
    # flowers at the foot
    for (x, z) in ((3, 3), (W - 5, 3), (5, 1), (W - 7, 1)):
        g.box(x, 4, z, x + 2, 5, z + 2, "grass")
        g.set(x, 5, z, "flower_a")
        g.set(x + 1, 5, z + 1, "flower_b")


def candy(g, W, D, c, TOP):
    """Gingerbread-and-wafer mill: layered wafer tower with cream bands, a gumdrop dome with an icing skirt and a cherry,
    a gumdrop door, candy-striped balcony. Same footprint, axle and hub socket as the other variants."""
    g.chamfer_box(0, 0, 0, W, 4, D, "roof", corner=2)                       # chocolate base
    for y in range(4, TOP):
        hw = 12 - ((y - 4) * 4) // (TOP - 4)
        g.chamfer_box(c - hw, y, c - hw, c + hw, y + 1, c + hw, "path", corner=4)
    t = g.is_("path")
    g.paint(t & ((g.Y % 8) >= 6) & (g.Y >= 4), "trim")                      # cream filling bands
    g.paint(t & ((g.Y % 8) < 6) & (((g.X + g.Z) % 5) == 0), "path.shade")
    g.paint(t & (H(g, g.X, g.Y, g.Z, 71) > 0.92), "roof.light")
    # candy-striped balcony ring
    g.chamfer_box(c - 13, 18, c - 13, c + 13, 20, c + 13, "accent", corner=5)
    g.paint(g.is_("accent") & (((g.X + g.Z) // 3) % 2 == 0), "trim")
    # dome roof with icing skirt and cherry
    g.ellipsoid(c, TOP + 1, c, 11.5, 11.0, 11.5, "accent")
    g.box(0, 0, 0, 0, 0, 0, None)
    g.paint(g.is_("accent") & (g.Y >= TOP), "accent")
    g.chamfer_box(c - 12, TOP - 1, c - 12, c + 12, TOP + 2, c + 12, "trim", corner=5)    # icing skirt
    for i in range(24):
        a = np.radians(i * 15)
        x = int(round(c + 11.5 * np.cos(a) - 0.5)); z = int(round(c + 11.5 * np.sin(a) - 0.5))
        g.box(x, TOP - 3 + (i % 3 == 0) * 0 - (i % 2), z, x + 1, TOP - 1, z + 1, "trim")
    dm = g.is_("accent") & (g.Y >= TOP + 2)
    g.paint(dm & (((g.X + g.Z) // 3) % 2 == 0), "flower_a")
    g.ellipsoid(c, TOP + 13, c, 1.6, 1.6, 1.6, "roof")                         # cherry
    # axle and hub
    g.box(c - 2, 41, 0, c + 2, 45, 7, "bark")
    g.box(c - 3, 40, 0, c + 3, 46, 2, "gold")
    # gumdrop door and two lit windows
    g.box(c - 3, 4, 0, c + 3, 12, 3, None)
    g.box(c - 3, 4, 3, c + 3, 11, 4, "flower_b")
    g.chamfer_box(c - 2, 11, 3, c + 2, 12, 4, "flower_b", corner=1)
    for (wy, wh) in ((24, 5), (32, 4)):
        g.box(c - 2, wy, 4, c + 2, wy + wh, 6, None)
        g.box(c - 2, wy, 6, c + 2, wy + wh, 7, "window")
    for (x, z) in ((3, 3), (W - 6, 3), (5, 1), (W - 8, 1)):
        g.ellipsoid(x + 1, 5.0, z + 1, 2.0, 2.0, 2.0, "flower_a" if (x + z) % 2 else "leaf")
    lantern(g, c + 4, 8, 1, size=2)
