# World props (original work, safe to commit)

Voxel props for islands and plots as JSON box lists. No mesh uploads: the Studio generator script builds each box as a Part.
Generators: `assets/art-direction/tools/world.py` (islands, plot props, Meadow dressing), `world_set.py` (Candy/Crystal/Storm dressing, gates, bridge, egg shop, clouds), `world_scene.py` (renders).

## Format
`{name, anchor, unit:"studs", count, note, boxes:[{offset:[x,y,z], size:[x,y,z], colour:"#RRGGBB", material}]}`
- `offset` is the box CENTRE relative to the anchor, in studs at true Studio scale.
- Axes are Roblox: +X right, +Y up, -Z forward. Every prop's front faces -Z; rotate in multiples of 90 degrees.
- Materials: SmoothPlastic, plus Neon for glows only.

## Anchor convention
- Island bodies (`*IslandBody`): anchor = centre of the Ground Block's top surface (y=0). Ground is a square Block, 6 thick, so the body starts below y=-6 and hangs down. It does NOT contain the Ground. A 2-stud grass/icing/frost skirt wraps the Ground's sides (x/z = half..half+2, y -6..0) with drips below it; set the Ground Part's own colour to the island's top colour (Meadow 6CCB4A) so the top matches the skirt (4FA83A / 6CCB4A).
- `*Dressing`: ring of props round the island margin, outside the spawn zone, anchor = island centre at y=0; skips +-14 studs around the axes (gates, arrival, bridges) and the corners. The same props are also exported singly (Tree, FlowerPatch, RockCluster, Mushroom, Lollipop, CandyCane, GumdropCluster, Cupcake, CrystalCluster, IceBoulder, FrostTree, CrystalSpire, LightningRod, SlateSpire, BoltStone, StormCloudPuff) with anchor = base centre.
- Plot props (`UpgradeStand_1..4`, `GiftChest`, `RebirthShrine`, `IndexBoard`, `SkyLadder`, `EggPedestal_1..4`, `EggShop`): anchor = base centre on the ground. Stand, chest, shrine and board dress the 6x6x3 base Parts; the stand has a 6x4 sign frame on its +Z side; SkyLadder dresses the 8x8 pad and stays inside it.
- `PenFence`: anchor = Pen floor centre (26x26) at ground level, fence on the floor edge, 8-stud gate gap in the FRONT (-Z) side.
- `GateArch_<Island>`: anchor = centre of the 10x10 gate pad at ground level. Pillars straddle the pad (x=+-4..7), passage runs along Z. Rotate 90 for gates on the X axis (all gates are on the X axis).
- `Bridge`: anchor = centre of the deck top (y=0) of the 10x70x2 Bridge, runs along Z. Planks sit on the deck (y 0..1), rope rails 6 high, beams under (y -1..0), so the deck Part stays.
- `Cloud1..6`: anchor = base centre, flat underside at y=0, up to about 80 x 12 x 48 studs.

## Real footprints used
Meadow Ground 150 (spawn zone 130), Candy 110, Crystal 95, Storm 85, Plot 64; all Blocks 6 thick, top at y=0.

## Box counts
Bodies: Meadow 818, Candy 695, Crystal 570, Storm 518, Plot 345. Dressing rings: Meadow 484, Candy 288, Crystal 163, Storm 118. Island totals (body + ring): Meadow 1302, Candy 983, Crystal 733, Storm 636. Plot (body + fence + 4 stands + chest + shrine + board + ladder): 631.
Props: Bridge 111, PenFence 129, EggShop 59, EggPedestal 23, UpgradeStand 17, GiftChest 12, RebirthShrine 20, IndexBoard 20, SkyLadder 37, gates 29-33, clouds 15-28. All props are under 150.
