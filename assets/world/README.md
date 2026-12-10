# World props (original work, safe to commit)

Voxel props for the islands and plots, as JSON lists of boxes. No mesh uploads: the generator script in Studio builds each box as a Part.

Generator: `assets/art-direction/tools/world.py` (props) and `world_scene.py` (composition and style frames). Pure Python for the JSON.

## Format
Each file: `{name, anchor, unit:"studs", count, boxes:[{offset:[x,y,z], size:[x,y,z], colour:"#RRGGBB", material}]}`.
- `offset` is the box CENTRE relative to the anchor, in studs at true Studio scale.
- Axes are Roblox: +X right, +Y up, -Z forward.
- Materials: SmoothPlastic, plus Neon for glows only.

## Anchor convention
- Island body: anchor is the centre of the Ground part's top surface (y = 0). The body starts below y = -4 (the Ground is assumed 4 studs thick) and hangs downwards. It does NOT include the Ground itself.
- Island dressing (trees, flowers, rocks, mushrooms): same anchor as the island, props sit on y = 0.
- Plot props (UpgradeStand, GiftChest, RebirthShrine, IndexBoard, SkyLadder, EggPedestal): anchor is the centre of the prop's base on the ground (y = 0).
- PenFence: anchor is the centre of the pen at ground level.
- Plot layout used in the style frame (offsets from the plot centre, studs): fence z=-6; four stands at z=26, x=-18/-6/6/18; chest (32, -8); shrine (-32, -8); index board z=-36; sky ladder z=38.

## Assumptions (unverified, please check against Studio)
Meadow Ground radius 80, plot island radius 48, Ground thickness 4. The generator is parametric (`island_body(R)`), so other sizes are a re-run.

## Box counts
MeadowIslandBody 1315, MeadowDressing 424 (Meadow total 1739); PlotIslandBody 689; PenFence 121; UpgradeStand 17; GiftChest 15; RebirthShrine 28; IndexBoard 40; SkyLadder 52; EggPedestal 24. Plot total with island: 899 (one set, 4 stands counted).
