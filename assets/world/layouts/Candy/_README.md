# Sugar Shelf layouts (v1)

Stage-local coordinates (origin = cell centre at floorY, -Z north). `_island.json` is island-local (origin = NW corner at the island origin y).
All 20 layouts pass `tools/voxel/validate_layout.py`. `_review_v1.png` is the review sheet (overhead and entry-gate view per stage).

Format additions over spec 7.3 (the orchestrator's BuildStages must honour them):
- `collisionSlabs`: stage-local boxes `{c, s}` for the ground pad, terraces, cliff walls and rim parapets. Ground, border and
  path pieces are `solid: false` so the validator does not count one box per tile; real collision is slabs plus every piece with `solid: true`
  (the table's Collision column counts both and stays at or under 112).
- Piece roles beyond the spec: `setPiece`, `outpost`, `stand`, `eggAltar`, `chest`, `waypoint`, `bouncePad`, `gliderLanding`, `gliderPad`, `flockNest`,
  `landmarkAssembly` (Candy_20 only: the Sugarloaf Spire pieces at the cell centre for preview and validation; BuildStages must skip them, the island `Landmark` already holds them).
- `functional.stands`, `functional.eggAltar`, `functional.bouncePads` (Candy_09), `functional.alphaSpot` (Candy_10, Candy_20), `functional.flockNest`, `functional.gliderPad` (Candy_20).
- Candy_20 origin is the centre of cell (2,1); the pad runs 128 studs further south (z 64 to 192) over cell (2,2).

| # | Stage | Name | Palette | Set-piece | Tris/40k | MeshParts/350 | Unique/50 | Collision/120 | Neon/20 | Transp/30 | Open floor |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Candy_01 | Sprinkle Landing | Candy_A | C_CandyCane_XL_B | 38140 | 189 | 45 | 83 | 5 | 0 | 7% |
| 2 | Candy_02 | Gumdrop Garden | Candy_Ab | C_Lollipop_XL_A | 37900 | 130 | 26 | 33 | 2 | 0 | 18% |
| 3 | Candy_03 | Wafer Walk | Candy_A | O_KiteTower_B | 31802 | 140 | 33 | 43 | 3 | 0 | 11% |
| 4 | Candy_04 | Lemonade Lagoon | Candy_Ab | C_LemonadeFountain_A | 38066 | 169 | 46 | 46 | 2 | 23 | 8% |
| 5 | Candy_05 | Cupcake Hill | Candy_B | C_Lollipop_XL_B | 37528 | 144 | 41 | 72 | 4 | 0 | 10% |
| 6 | Candy_06 | Licorice Thicket | Candy_Bb | C_CandyCane_XL_A | 29000 | 167 | 35 | 111 | 2 | 6 | 7% |
| 7 | Candy_07 | Marshmallow Meadow | Candy_B | C_Lollipop_XL_A | 37898 | 126 | 24 | 96 | 2 | 0 | 17% |
| 8 | Candy_08 | Candy Cane Forest | Candy_Bb | C_CandyCane_XL_B | 23992 | 145 | 30 | 69 | 2 | 0 | 5% |
| 9 | Candy_09 | Taffy Works | Candy_C | O_Windmill_A | 29630 | 169 | 39 | 71 | 3 | 6 | 9% |
| 10 | Candy_10 | Jelly Bay | Candy_Cb | C_Lollipop_XL_B | 27960 | 170 | 39 | 52 | 4 | 21 | 11% |
| 11 | Candy_11 | Cocoa Canyon | Candy_C | O_Windmill_B | 27344 | 142 | 33 | 52 | 3 | 0 | 6% |
| 12 | Candy_12 | Rock Candy Caves | Candy_Cb | C_SphinxStatue_B | 33516 | 144 | 28 | 43 | 3 | 0 | 9% |
| 13 | Candy_13 | Toffee Falls | Candy_D | C_ToffeeFall_A | 31872 | 145 | 39 | 36 | 2 | 9 | 5% |
| 14 | Candy_14 | Sorbet Slopes | Candy_Db | C_LemonadeFountain_B | 37560 | 146 | 31 | 93 | 2 | 8 | 6% |
| 15 | Candy_15 | Fizz Springs | Candy_D | C_SodaGeyser_A | 37904 | 140 | 38 | 69 | 4 | 14 | 11% |
| 16 | Candy_16 | Bonbon Bazaar | Candy_Db | C_Lollipop_XL_B | 37492 | 140 | 33 | 90 | 4 | 4 | 8% |
| 17 | Candy_17 | Caramel Dunes | Candy_E | C_SphinxStatue_A | 32790 | 146 | 29 | 42 | 3 | 0 | 7% |
| 18 | Candy_18 | Frosting Cliffs | Candy_Eb | C_ToffeeFall_B | 37530 | 142 | 34 | 78 | 2 | 0 | 6% |
| 19 | Candy_19 | Lollipop Spires | Candy_E | C_Lollipop_XL_A | 31058 | 151 | 27 | 87 | 2 | 0 | 6% |
| 20 | Candy_20 | Sugarloaf Crown | Candy_Eb | L_SugarloafSpire_Drum | 38442 | 248 | 36 | 61 | 4 | 2 | 17% |
