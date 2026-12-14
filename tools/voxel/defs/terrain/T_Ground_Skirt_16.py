"""Ground skirt (pass 7, holes7): the missing side of a ground tile, 16 wide (X) by 4 high by 1 deep (Z; 1 so its centre sits on the stud grid).

Ground tiles (T_Ground_Flat, the island ground families, plaza tiles) have all four sides closed so tiles abut without
hidden faces. Where a tile's side is not against another tile or rock (a step down to a lower terrace whose edge piece
stops short, a stair landing, a ledge tile over a drop), Roblox culls the tile's back faces and the side reads as a
hole: you see through the tile. compose/seal.py finds those sides and stands one of these against each exposed
16-stud stretch, face out (-Z), back (+Z, closed) on the tile's side plane, top flush with the tile top. Grass cap
over soil, the tile's own side paint, so it reads as the tile's edge. No collision (the tile's slab covers it)."""

META = {
    "name": "T_Ground_Skirt_16", "category": "trim", "tags": ["terrain", "ground", "skirt"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "voxel": 0.5, "size": (32, 8, 2), "closed": ["+z"], "texture": "unique", "collision": "none",
    "budget": 40,
}


def build(g, ctx):
    g.box(0, 0, 0, 32, 8, 2, "soil")
    g.box(0, 6, 0, 32, 8, 2, "grass")
    g.box(0, 0, 0, 32, 2, 2, "soil.shade")
