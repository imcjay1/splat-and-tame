"""Writes the exterior kit's def files (one per KitId stem); META sizes are in voxels. Run after changing the size table:
    python3 tools/voxel/defs/terrain/exterior/_gen_defs.py
The defs are thin: all shape code is in _exterior.py."""
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ABC = '{"A": {}, "B": {}, "C": {}}'
AB = '{"A": {}, "B": {}}'
# pass 5 strata levels (_exterior.band_levels): flats at 6 and 12 for every rim cliff, corner and lobe, and 6-stud
# ramps for the 64-wide straights; each reuses an A/B/C shape
FLATS = '"F6": {"shape": "A", "lvl": (6, 6)}, "F12": {"shape": "B", "lvl": (12, 12)}'
RAMPS = ('"U0": {"shape": "C", "lvl": (0, 6)}, "U6": {"shape": "A", "lvl": (6, 12)}, '
         '"D6": {"shape": "B", "lvl": (6, 0)}, "D12": {"shape": "C", "lvl": (12, 6)}')
ABC_LV = '{"A": {}, "B": {}, "C": {}, ' + FLATS + '}'
ABC_LVR = '{"A": {}, "B": {}, "C": {}, ' + FLATS + ', ' + RAMPS + '}'

HEAD = '''"""{doc}"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {{
    "name": "{name}", "category": "cliff", "tags": {tags}, "island": "{island}", "palettes": {pals},
    "voxel": {voxel}, "size": {size}, "variants": {variants}, "budget": {budget},
    "texture": "shared",{collision}{extra}
}}


def build(g, ctx):
    {call}
'''

DEFS = []
FAM = {"Roots": "meadow", "Icicles": "crystal", "Crystals": "crystal", "Drips": "candy", "Storm": "storm"}


def fam_pals(f):
    return "X.island_palettes(%r)" % f

CLIFF_TRIS = {8: 700, 16: 1100, 24: 1500, 32: 1900, 48: 2600}
for H in (8, 16, 24, 32, 48):
    for W in (8, 16, 32, 64):
        DEFS.append(dict(
            name=f"T_Rock_Cliff_{W}_H{H}",
            doc=f"Rim cliff, {W} wide, {H} high (exterior kit, see _exterior.py): an irregular face with buttresses, "
                f"overhanging strata, caves and turfed broken ledges; face plane 8 studs behind the front, rock 12 back.",
            tags='["terrain", "cliff", "exterior"]', voxel=1.0, size=(W, H, 20), variants=(ABC_LVR if W == 64 else ABC_LV),
            budget=int(CLIFF_TRIS[H] * (0.45 + 0.55 * W / 64) + 200), extra="",
            call='X.build_rim_cliff(g, ctx, "straight")'))
    DEFS.append(dict(
        name=f"T_Rock_CornerOut_H{H}",
        doc=f"Rim cliff outer corner, {H} high: a rounded bulge that covers the square island corner (24 x 24 box, corner "
            f"point 8 in from -X and -Z; straights attach 16 studs from it).",
        tags='["terrain", "cliff", "exterior", "corner"]', voxel=1.0, size=(24, H, 24), variants=ABC_LV,
        budget=int(CLIFF_TRIS[H] * 0.75) + 200, extra="", call='X.build_rim_cliff(g, ctx, "out")'))
    DEFS.append(dict(
        name=f"T_Rock_CornerIn_H{H}",
        doc=f"Rim cliff inner corner, {H} high: a filleted cove (28 x 28 box, inside corner 16 in from -X and -Z; "
            f"straights attach 16 studs from it).",
        tags='["terrain", "cliff", "exterior", "corner"]', voxel=1.0, size=(28, H, 28), variants=ABC_LV,
        budget=int(CLIFF_TRIS[H] * 0.75) + 200, extra="", call='X.build_rim_cliff(g, ctx, "in")'))
for W in (8, 16, 32, 64):
    DEFS.append(dict(
        name=f"T_Rock_Lip_{W}",
        doc=f"Turf lip, {W} wide (0.5-stud tier): a mat over the ground edge and a roll overhanging the cliff by 1 to 4.5 "
            f"studs with drips. Top 6 above the pivot: place at floor - 5.5.",
        tags='["terrain", "rim", "exterior", "lip", "floating"]', voxel=0.5, size=(2 * W, 12, 20), variants=ABC,
        budget=300 + 12 * W, extra="", call='X.build_lip(g, ctx, "straight")'))
DEFS.append(dict(name="T_Rock_LipOut", doc="Turf lip for T_Rock_CornerOut_*: follows its rounded bulge.",
                 tags='["terrain", "rim", "exterior", "lip", "corner", "floating"]', voxel=0.5, size=(48, 12, 48), variants=ABC,
                 budget=1150, extra="", call='X.build_lip(g, ctx, "out")'))
DEFS.append(dict(name="T_Rock_LipIn", doc="Turf lip for T_Rock_CornerIn_*: follows its fillet.",
                 tags='["terrain", "rim", "exterior", "lip", "corner", "floating"]', voxel=0.5, size=(56, 12, 56), variants=ABC,
                 budget=1150, extra="", call='X.build_lip(g, ctx, "in")'))
for H in (48, 72, 96, 120):
    for W in (32, 64):
        DEFS.append(dict(
            name=f"T_Rock_UnderRim_{W}_H{H}",
            doc=f"Under-rim lobe, {W} wide, {H} deep: hangs from a rim cliff's bottom, its face 2 studs behind the cliff "
                f"plane, curving in under the island to full depth 64 studs in; strata ledges and stalactites.",
            tags='["terrain", "underside", "exterior", "floating"]', voxel=1.0, size=(W, H, 72), variants=(ABC_LVR if W == 64 else ABC_LV),
            budget=int((1400 + 14 * H) * (0.5 + 0.5 * W / 64)), extra="", call='X.build_under_rim(g, ctx, "straight")'))
    DEFS.append(dict(
        name=f"T_Rock_UnderRimOut_H{H}",
        doc=f"Under-rim lobe for an outer corner, {H} deep (72 x 72; island corner 8 in from -X and -Z).",
        tags='["terrain", "underside", "exterior", "floating"]', voxel=1.0, size=(72, H, 72), variants=ABC_LV,
        budget=1600 + 16 * H, extra="", call='X.build_under_rim(g, ctx, "out")'))
for kind, H in (("Centre", 212), ("EdgeA", 188), ("EdgeB", 188), ("Corner", 176)):
    DEFS.append(dict(
        name=f"T_Rock_Core_{kind}",
        doc=f"Core mass, 128 x 128, {kind}: one cell of the island-wide inverted dome (canonical cell "
            f"{kind} of the south-east quadrant; the composer turns it into place). Lumps, strata ledges, stalactites.",
        tags='["terrain", "underside", "exterior", "floating"]', voxel=1.0, size=(128, H, 128), variants=ABC,
        budget=5000, extra='\n    "closed": ["+y"],', call=f'X.build_core(g, ctx, "{kind}")'))
for size, (W, H) in (("L", (40, 100)), ("XL", (56, 140))):
    DEFS.append(dict(
        name=f"T_Rock_Pinnacle_{size}",
        doc=f"Hero pinnacle {size}: a leaning spike {H} long with strata ledges, spurs and broken twin tips; the flat top "
            f"tucks into the core above.",
        tags='["terrain", "underside", "exterior", "floating", "hero"]', voxel=1.0, size=(W, H, W), variants=ABC,
        budget=4000 if size == "L" else 4600, extra='\n    "closed": ["+y"],', call=f'X.build_pinnacle(g, ctx, "{size}")'))
for size, (W, H) in (("M", (80, 110)), ("L", (112, 140)), ("XL", (160, 130))):
    DEFS.append(dict(
        name=f"T_Rock_Mass_{size}",
        doc=f"Major hanging mass {size} ({W} wide, {H} deep): a bulging hanging mountain tapering to a point or two, with "
            f"sub-lobes, overhanging strata, a hollow and stalactites; the flat top tucks into the core (XL: the hub's "
            f"centre).",
        tags='["terrain", "underside", "exterior", "floating", "hero"]', voxel=1.0, size=(W, H, W), variants=ABC,
        budget={"M": 4000, "L": 6200, "XL": 8800}[size], extra='\n    "closed": ["+y"],',
        call=f'X.build_mass(g, ctx, "{size}")'))
DEFS.append(dict(
    name="T_Rock_MassifTop_64",
    doc="Massif quarter for exterior islands: 64 x 64 turf top, border at exactly 16 (A, B) or 28 (C, D) above the "
        "pivot, rolling with mossy outcrops, sides closed (rock walls do every rise). Replaces T_Massif_Mass_64 there.",
    tags='["terrain", "massif", "exterior", "solid"]', voxel=1.0, size=(64, 40, 64),
    variants='{"A": {}, "B": {}, "C": {}, "D": {}}', budget=1400, collision="",
    extra='\n    "closed": ["+x", "-x", "+z", "-z"], "max_col_boxes": 24,', call='X.build_massif_top(g, ctx)'))
for size, (W, H) in (("S", (16, 24)), ("M", (28, 44))):
    DEFS.append(dict(
        name=f"T_Rock_Stalactites_{size}",
        doc=f"Stalactite cluster {size}: a cap that tucks into the surface above and 4 to 8 hanging cones.",
        tags='["terrain", "underside", "exterior", "floating"]', voxel=1.0, size=(W, H, W), variants=ABC,
        budget=600 if size == "S" else 1800, extra='\n    "closed": ["+y"],', call='X.build_stalactites(g, ctx)'))
for size, (W, H) in (("S", (8, 10)), ("M", (16, 18)), ("L", (24, 28))):
    DEFS.append(dict(
        name=f"T_Rock_Fragment_{size}",
        doc=f"Floating rock fragment {size}: A turfed cone, B twin point, C broken slab, D leaning shard.",
        tags='["terrain", "exterior", "floating"]', voxel=1.0, size=(W, H, W), variants='{"A": {}, "B": {}, "C": {}, "D": {}}',
        budget={"S": 400, "M": 900, "L": 2000}[size], extra="", call='X.build_fragment(g, ctx)'))
for fam, title in (("Roots", "roots and leafy vines (Meadow)"), ("Icicles", "a snow pad with icicles (Crystal)"),
                   ("Drips", "icing and chocolate drips with sprinkles (Candy)"),
                   ("Storm", "slate shards, moss and rain drips (Storm)")):
    DEFS.append(dict(
        name=f"T_Rock_Hang{fam}",
        doc=f"Rim dressing, 16 wide (0.5-stud tier): {title}, hung under a lip or ledge.",
        island=FAM[fam], pals=fam_pals(FAM[fam]),
        tags='["terrain", "exterior", "decor", "floating"]', voxel=0.5, size=(32, 28, 6), variants=AB,
        budget=700, extra="", call=f'X.build_hang(g, ctx, "{fam.lower()}")'))
for fam, title in (("Roots", "a root tangle (Meadow)"), ("Crystals", "a crystal cluster with glowing tips (Crystal)"),
                   ("Drips", "candy drips (Candy)"), ("Storm", "slate shards and rain (Storm)")):
    DEFS.append(dict(
        name=f"T_Rock_UnderHang{fam}",
        doc=f"Underside dressing, 16 x 16 (0.5-stud tier): {title}, hung from a lobe or core tip.",
        island=FAM[fam], pals=fam_pals(FAM[fam]),
        tags='["terrain", "underside", "exterior", "decor", "floating"]', voxel=0.5, size=(32, 48, 32), variants=AB,
        budget=1500, extra='\n    "closed": ["+y"],', call=f'X.build_under_hang(g, ctx, "{fam.lower()}")'))


# the shared area atlas splits faces at its 16-voxel swatches (README "Textures"): about 1.4x the per-piece-texture
# triangles, so budgets carry that factor
ATLAS_FACTOR = 1.5


def main():
    for d in DEFS:
        d["budget"] = int(round(d["budget"] * ATLAS_FACTOR / 50.0) * 50)
        d.setdefault("island", "any")
        d.setdefault("pals", "X.PAL4")
        d.setdefault("collision", ' "collision": "none",')
        with open(os.path.join(HERE, d["name"] + ".py"), "w") as fh:
            fh.write(HEAD.format(**d))
    print(len(DEFS), "defs")


if __name__ == "__main__":
    main()
