"""Ground seal (pass 7, holes7): the missing side of a ground tile, W wide (X) by H high by 2 deep (Z; 2 so its centre
sits on the stud grid).

Ground tiles (T_Ground_Flat, C_Ground_*, X_Ground_*, St_Ground_*, St_CloudFloor_*, wafer tiles) have their four sides
closed so tiles abut without hidden faces; where a side is open to the air (a step down whose terrace stops short, a
tile over a drop) Roblox culls the tile's back faces and the side reads as a hole straight through the ground.
compose/seal.py stands seals against those sides: face out (-Z), back (+Z) on the tile's side plane, top flush with
the tile top. Four heights, the drop to the ground outside rounded up: 1 (a turf lip over a terrace's top step), 2, 5
(a 4 or 4.5 stud tile), 8 over open air (no dark crack under a shallow seal over a deep drop). 8-stud seals where a
terrace bank stands under the tile edge stood over the terrace steps a hill tile overhangs as flat soil walls. Turf
cap over soil: the tile's own edge, in the stage palette (shared atlas texture, so one mesh serves every island).
Variants W<w>H<h>: widths 4, 8, 16, 32, 64 by those heights. No collision (the tile's slab covers it). The back is
meshed too: a run may pass a stretch with no tile behind it (the last width overhangs, short gaps are bridged)."""

WIDTHS = {"W4": 4, "W8": 8, "W16": 16, "W32": 32, "W64": 64}
HEIGHTS = (1, 2, 5, 8)
VARIANTS = {f"{k}H{h}": {"w": w, "h": h} for k, w in WIDTHS.items() for h in HEIGHTS}


def _size(params, tile):
    v = VARIANTS[params.get("variant", "W16H5")]
    return (v["w"], v["h"], 2)


META = {
    "name": "T_Seal_Ground", "category": "trim", "tags": ["terrain", "ground", "seal"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "voxel": 1.0, "size": _size, "texture": "shared", "collision": "none",
    "variants": VARIANTS, "budget": 160,
}


def build(g, ctx):
    W, H, D = g.shape
    g.box(0, 0, 0, W, H, D, "soil")
    # turf: the top row (1 stud), as a tile's own edge; no drip (every seal is a few faces: there are hundreds)
    g.box(0, H - 1, 0, W, H, D, "grass")
