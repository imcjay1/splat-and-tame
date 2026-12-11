"""Anvil Forge set-piece: an open-fronted slate forge hut with a glowing furnace mouth, a tall chimney with a smoke wisp, a
slate roof with lightning rods, a barrel of quench water and a giant anvil out front. About 22 x 28 x 20 studs. Front is -Z.
Variants A and B differ in roof and rod. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_AnvilForge", "category": "building", "tags": ["building", "landmark", "solid", "storm"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (44, 60, 40), "budget": 6000,
    "variants": {"A": {"roof": ("roof", "roof.light", "roof.shade"), "hot": True}, "B": {"roof": ("stone", "stone.light", "rock"), "hot": False}},
}


def build(g, ctx):
    p = ctx.params
    r0, r1, r2 = p["roof"]
    g.chamfer_box(0, 0, 0, 44, 2, 40, "rock", corner=3)
    # hut: back and side walls, open at the front (-Z)
    g.box(5, 2, 16, 39, 24, 38, "stone")
    g.box(7, 2, 14, 37, 24, 36, None)
    g.box(5, 2, 16, 39, 24, 18, "stone")
    g.box(5, 2, 14, 8, 24, 38, "stone"); g.box(36, 2, 14, 39, 24, 38, "stone")
    wall = g.is_("stone") & (g.Y >= 2)
    g.bricks(wall, ("stone", "stone", "stone.light", "rock"), length=4, height=2)
    g.box(7, 2, 14, 37, 3, 36, "rock.shade")
    for x in (4, 37):
        g.box(x, 2, 13, x + 4, 22, 17, "stone")
        g.box(x, 22, 13, x + 4, 24, 17, "stone.light")
    # roof: shed slope falling to the front, shingled
    for i in range(22):
        y = 24 + i // 2
        g.box(3, y, 12 + i, 41, y + 1, 14 + i, r0) if 12 + i < 40 else None
    roof = g.is_(r0)
    g.paint(roof & (g.Z % 3 == 0), r1)
    # chimney, furnace and smoke
    g.box(26, 2, 20, 38, 40, 30, "stone")
    ch = g.is_("stone") & (g.X >= 26) & (g.X < 38) & (g.Z >= 20) & (g.Z < 30) & (g.Y >= 2)
    g.bricks(ch, ("stone", "stone", "rock", "stone.light"), length=3, height=2, seed=3)
    g.box(29, 40, 22, 35, 48, 28, "stone"); g.box(30, 48, 23, 34, 50, 27, "rock"); g.box(31, 48, 24, 33, 50, 26, None)
    g.box(26, 4, 17, 38, 14, 20, None)
    g.box(27, 5, 18, 37, 13, 20, "rock.shade"); g.box(28, 6, 18, 36, 12, 20, "accent" if p["hot"] else "rock")
    g.box(30, 7, 19, 34, 11, 20, "glow" if p["hot"] else "rock.shade")
    g.box(26, 14, 17, 38, 16, 18, "stone.light")
    for (x, y, z, s) in ((31, 50, 24, 4), (29, 53, 22, 5), (32, 56, 24, 3)):
        puff(g, x + 1, y + 1, z + 1, s, 2, s, "mist", ry_down=1, q=1, cut=1)
    # lightning rods on the roof corners
    for (x, z) in ((6, 16), (40, 20)):
        pole(g, x, z, 26, 40, w=2); g.box(x, 40, z, x + 2, 41, z + 2, "glow")
    # quench barrel and the giant anvil in front
    g.chamfer_box(10, 2, 8, 17, 12, 14, "wood", corner=1); g.box(10, 5, 8, 17, 6, 14, "metal"); g.box(10, 9, 8, 17, 10, 14, "metal")
    g.box(11, 11, 9, 16, 12, 13, "water")
    g.chamfer_box(20, 2, 3, 40, 5, 12, "rock", corner=2)
    for i in range(10):
        g.box(23 + i * 0, 5, 4, 23, 5, 5, None)
    a0x, a0y, a0z = 21, 5, 4
    g.chamfer_box(a0x + 4, a0y, a0z + 1, a0x + 18, a0y + 3, a0z + 7, "metal", corner=1)
    g.chamfer_box(a0x + 1, a0y + 3, a0z, a0x + 21, a0y + 6, a0z + 8, "metal", corner=1)
    for i in range(6):
        g.box(a0x + 21 + i, a0y + 4 + i // 3, a0z + 2 + i // 3, a0x + 22 + i, a0y + 6, a0z + 6 - i // 3, "metal")
    g.box(a0x + 1, a0y + 6, a0z + 1, a0x + 20, a0y + 7, a0z + 7, "metal.light")
    if p["hot"]:
        g.box(a0x + 4, a0y + 7, a0z + 2, a0x + 16, a0y + 8, a0z + 6, "accent")
    # crates, scorch, moss
    g.box(2, 2, 22, 7, 7, 27, "wood"); g.planks(g.is_("wood"), ("wood", "wood.light", "wood.shade"), width=1, axis="y", seed=2)
    g.speckle(g.exposed_top() & g.is_any(r0, r1), "grass", 0.06, seed=1)
    g.grass_cap("grass", depth=1, drip=1, under=("rock",))
