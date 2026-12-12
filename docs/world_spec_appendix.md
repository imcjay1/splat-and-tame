# World spec appendix

Companion to `docs/world_spec.md` (v1, 11 Dec 2026). The same rules and columns apply; see section 4 of the main spec.

## A1. Stage tables for islands 2 to 4

Shared rules for all three tables (12 Dec rework: Spawns, Unlock, First-entry reward and Reach regenerated from Config):
- Cell is (col, row) on the island's 5 x 5 grid. Floor is studs above the island origin.
- Bold marks the first stage a species appears on.
- "Reach" is the average minutes from a fresh account to first entry (model in A3).
- Index requirements count distinct Common to Legendary species of the named island.
- Every island's stages 1 to 4 have a Rare and an Epic species, and income steps up x3 at each island gate (section 4.1), so the first tames on a new island beat the old pen.
- Local stages 13 to 20 roll finishes with a bonus (finish chance x1.5 rising to x3); Pet XP rewards sit on local stages 3, 8, 13 and 17.
- Mechanics: Chest on every stage; Outpost on stages 1, 5, 10, 15 and 20; Alpha on 10 and 20; FlockNest on 7, 12 and 20; Spotlight on the stage that introduces a new species; BouncePads on stage 9; Weather on stage 13.
- Altar eggs, in stage order 5, 10, 15, 20:
  - Sugar Shelf: Gumdrop Pod, Jelly Pod, Fizz Pod, Sugarloaf Pod.
  - Glassreach: Frost Pod, Glass Pod, Quarry Pod, Crown Shard Pod.
  - Thunderhead: Squall Pod, Anvil Pod, Nimbus Pod, Thunder Pod.

### Sugar Shelf (Candy), stages 21 to 40
- Palettes: Candy_A (stages 1 to 4) through Candy_E (17 to 20).
- Lighting: the Sugar Shelf preset. Stage 13 (Toffee Falls) adds ClockTime 17.8 for a deeper golden hour.
- Alphas: Taffycat (stage 10), Sugarsphinx (stage 20).

| # | Stage id | Name | Theme | Cell, floor | Spawns (bold = first appears) | Unlock | First-entry reward | New or exciting | Mechanics | Reach (min) |
|---|---|---|---|---|---|---|---|---|---|---|
| 21 | Candy_01 | Sprinkle Landing | glider landing pad, sprinkle beach | (2,4), y 0 | **Sherbet** (C), **Gumdrop** (U), **Sugarflick** (R), **Taffycat** (E) | 15M coins + Index 7 Meadow | Pet slot 4, Free Candy Pod, 4.7M coins (19% of next gate) | Arrival by glider; new palette | Chest, Outpost | 77.1 |
| 22 | Candy_02 | Gumdrop Garden | gumdrop bushes, mint lawns | (1,4), y 5 | Sherbet (C), Gumdrop (U), Sugarflick (R), Taffycat (E) | 25M coins | 5.7M coins (19% of next gate) | Set-piece: gumdrop bushes | Chest | 84.5 |
| 23 | Candy_03 | Wafer Walk | wafer-tile terraces | (0,4), y 10 | Sherbet (C), Gumdrop (U), Sugarflick (R), Taffycat (E) | 30M coins | 6.1M coins (19% of next gate), Pet XP 100 | Set-piece: wafer-tile terraces | Chest | 90.8 |
| 24 | Candy_04 | Lemonade Lagoon | fizzy pool, lemon-slice rafts | (0,3), y 15 | Sherbet (C), Gumdrop (U), Sugarflick (R), Taffycat (E) | 32M coins | 8.3M coins (19% of next gate), Luck Boost 10 min | Set-piece: fizzy pool | Chest | 100.3 |
| 25 | Candy_05 | Cupcake Hill | outpost in a cupcake house | (0,2), y 20 | Sherbet (C), Gumdrop (U), Sugarflick (R), Taffycat (E) | 43M coins | Free Gumdrop Pod, 12M coins (20% of next gate) | Outpost, egg altar | Chest, Outpost | 110.5 |
| 26 | Candy_06 | Licorice Thicket | licorice reeds, dark contrast | (0,1), y 25 | Sherbet (C), **Jellybob** (C), Gumdrop (U), Sugarflick (R), Taffycat (E) | 60M coins | 13M coins (20% of next gate) | New species | Chest, Spotlight Jellybob | 117.9 |
| 27 | Candy_07 | Marshmallow Meadow | marshmallow stacks, soft floor | (0,0), y 30 | Sherbet (C), Jellybob (C), Gumdrop (U), **Mallowseal** (U), Sugarflick (R), Taffycat (E) | 64M coins | Luck Boost 10 min, 17M coins (20% of next gate) | New species | Chest, Spotlight Mallowseal, FlockNest | 128.3 |
| 28 | Candy_08 | Candy Cane Forest | cane trees 20 to 30 studs | (1,0), y 35 | Sherbet (C), Jellybob (C), Gumdrop (U), Mallowseal (U), Sugarflick (R), Taffycat (E) | 86M coins + Index 4 Candy | 18M coins (20% of next gate), Pet XP 100 | Set-piece: cane trees 20 to 30 studs | Chest | 134 |
| 29 | Candy_09 | Taffy Works | taffy-pull machines set-piece | (2,0), y 40 | Sherbet (C), Jellybob (C), Gumdrop (U), Mallowseal (U), Sugarflick (R), Taffycat (E) | 91M coins | 24M coins (20% of next gate) | Set-piece: taffy-pull machines set-piece | Chest, BouncePads | 144.3 |
| 30 | Candy_10 | Jelly Bay | milestone bay of jelly cubes | (3,0), y 45 | Sherbet (C), Jellybob (C), Gumdrop (U), Mallowseal (U), Sugarflick (R), Taffycat (E) | 120M coins | Pet slot 5, Free Jelly Pod, Epic Alpha (Taffycat), 27M coins (21% of next gate) | Alpha Epic; outpost | Chest, Outpost, Alpha | 151.3 |
| 31 | Candy_11 | Cocoa Canyon | chocolate canyon walls, river | (4,0), y 50 | Jellybob (C), Gumdrop (U), Mallowseal (U), Sugarflick (R), **Swirlpus** (R), Taffycat (E) | 130M coins | 43M coins (21% of next gate) | New species | Chest, Spotlight Swirlpus | 162.2 |
| 32 | Candy_12 | Rock Candy Caves | open-roofed crystal-sugar caves | (4,1), y 55 | Jellybob (C), Gumdrop (U), Mallowseal (U), Sugarflick (R), Swirlpus (R), Taffycat (E), **Sugarsphinx** (L) | 210M coins | Luck Boost 15 min, 69M coins (21% of next gate) | New species | Chest, Spotlight Sugarsphinx, FlockNest | 170.4 |
| 33 | Candy_13 | Toffee Falls | toffee waterfall | (4,2), y 60 | Jellybob (C), Gumdrop (U), Mallowseal (U), Sugarflick (R), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 330M coins + Index 6 Candy | 103M coins (21% of next gate), Pet XP 100, finish chance x1.5 | Set-piece: toffee waterfall | Chest, Weather | 178.9 |
| 34 | Candy_14 | Sorbet Slopes | pastel stepped slopes | (4,3), y 65 | Jellybob (C), Gumdrop (U), Mallowseal (U), Sugarflick (R), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 490M coins | 140M coins (21% of next gate), finish chance x1.5 | Set-piece: pastel stepped slopes | Chest | 187.8 |
| 35 | Candy_15 | Fizz Springs | outpost, soda geysers (bounce) | (4,4), y 70 | Jellybob (C), Mallowseal (U), Sugarflick (R), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 660M coins | Free Fizz Pod, 178M coins (21% of next gate), finish chance x2 | Outpost, egg altar | Chest, Outpost | 197.1 |
| 36 | Candy_16 | Bonbon Bazaar | sweet-stall market | (3,4), y 75 | Jellybob (C), Mallowseal (U), Sugarflick (R), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 830M coins + Range 8 | 216M coins (22% of next gate), finish chance x2 | Set-piece: sweet-stall market | Chest | 206.7 |
| 37 | Candy_17 | Caramel Dunes | caramel dunes, sphinx statue | (3,3), y 90 | Jellybob (C), Mallowseal (U), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 1B coins | 284M coins (22% of next gate), Pet XP 100, finish chance x2.5 | Set-piece: caramel dunes | Chest | 216.2 |
| 38 | Candy_18 | Frosting Cliffs | icing cliffs, drips | (3,2), y 100 | Jellybob (C), Mallowseal (U), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 1.3B coins | Luck Boost 15 min, 375M coins (22% of next gate), finish chance x2.5 | Set-piece: icing cliffs | Chest | 226.3 |
| 39 | Candy_19 | Lollipop Spires | forest of 30-stud lollipops | (3,1), y 110 | Jellybob (C), Mallowseal (U), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 1.7B coins + Index 7 Candy | 511M coins (22% of next gate), finish chance x3 | Set-piece: forest of 30-stud lollipops | Chest | 236.4 |
| 40 | Candy_20 | Sugarloaf Crown | summit under the Sugarloaf Spire | (2,1)+(2,2), y 125 | Jellybob (C), Mallowseal (U), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 2.3B coins | Free Sugarloaf Pod, Legendary Alpha (Sugarsphinx), badge, 784M coins (22% of next gate), finish chance x3 | Island finale: Legendary Alpha, glider onward | Chest, Alpha, Outpost, Summit, FlockNest | 246.8 |

### Glassreach (Crystal), stages 41 to 60. Ships at launch (Tue 29 Dec, Cameron 11 Dec)
- Palettes: Crystal_A to Crystal_E.
- Stage tweaks: Aurora Flats (49) adds saturation +0.08 and tint `#E6F4FF`. Lantern Ice Caves (58) uses ClockTime 9.0 and Atmosphere Density +0.08.
- Alphas: Glacier (stage 10), Tundrabell (stage 20).
- The island gate needs 1 rebirth (section 4.5).

| # | Stage id | Name | Theme | Cell, floor | Spawns (bold = first appears) | Unlock | First-entry reward | New or exciting | Mechanics | Reach (min) |
|---|---|---|---|---|---|---|---|---|---|---|
| 41 | Crystal_01 | Frostgate Landing | glider pad, ice arch | (2,4), y 0 | **Glintpip** (C), **Frostnip** (U), **Shardhorn** (R), **Glacier** (E) | 3.5B coins + Index 7 Candy + 1 rebirth | 2.9B coins (23% of next gate), Free Crystal Pod | Arrival by glider; new palette | Chest, Outpost | 260.7 |
| 42 | Crystal_02 | Icicle Terrace | icicle-fringed terraces | (1,4), y 5 | Glintpip (C), Frostnip (U), Shardhorn (R), Glacier (E) | 13B coins | 3.2B coins (23% of next gate) | Set-piece: icicle-fringed terraces | Chest | 271.5 |
| 43 | Crystal_03 | Snowdrift Steps | snow drifts, sledge tracks | (0,4), y 10 | Glintpip (C), Frostnip (U), Shardhorn (R), Glacier (E) | 14B coins | 3.4B coins (23% of next gate), Pet XP 150 | Set-piece: snow drifts | Chest | 285.1 |
| 44 | Crystal_04 | Glint Pools | glowing ice pools | (0,3), y 15 | Glintpip (C), Frostnip (U), Shardhorn (R), Glacier (E) | 15B coins | 3.7B coins (23% of next gate), Luck Boost 10 min | Set-piece: glowing ice pools | Chest | 298 |
| 45 | Crystal_05 | Shard Gardens | outpost among crystal clusters | (0,2), y 20 | Glintpip (C), Frostnip (U), Shardhorn (R), Glacier (E) | 16B coins | Free Frost Pod, 4B coins (23% of next gate) | Outpost, egg altar | Chest, Outpost | 309.5 |
| 46 | Crystal_06 | Frozen Falls | frozen waterfall | (0,1), y 25 | Glintpip (C), Frostnip (U), Shardhorn (R), Glacier (E) | 17B coins | 4.5B coins (24% of next gate) | Set-piece: frozen waterfall | Chest | 320 |
| 47 | Crystal_07 | Geode Hollows | split geodes 16 to 24 studs | (0,0), y 30 | Glintpip (C), Frostnip (U), Shardhorn (R), Glacier (E), **Tundrabell** (L) | 19B coins | Luck Boost 10 min, 7.1B coins (24% of next gate) | Set-piece: split geodes 16 to 24 studs | Chest, FlockNest | 330.5 |
| 48 | Crystal_08 | Prism Bridges | ice bridges between pillars | (1,0), y 35 | Glintpip (C), **Spiralshell** (C), Frostnip (U), Shardhorn (R), Glacier (E), Tundrabell (L) | 30B coins + Index 4 Crystal | 11B coins (24% of next gate), Pet XP 150 | New species | Chest, Spotlight Spiralshell | 338.7 |
| 49 | Crystal_09 | Aurora Flats | flat ice field, aurora sky tweak | (2,0), y 40 | Glintpip (C), Spiralshell (C), Frostnip (U), Shardhorn (R), Glacier (E), Tundrabell (L) | 48B coins | 17B coins (24% of next gate) | Set-piece: flat ice field | Chest, BouncePads | 349.8 |
| 50 | Crystal_10 | Glass Grove | milestone grove of glass trees | (3,0), y 45 | Glintpip (C), Spiralshell (C), Frostnip (U), Shardhorn (R), **Lanternfin** (R), Glacier (E), Tundrabell (L) | 70B coins | Free Glass Pod, Epic Alpha (Glacier), 23B coins (24% of next gate) | Alpha Epic; outpost | Chest, Spotlight Lanternfin, Outpost, Alpha | 362.2 |
| 51 | Crystal_11 | Lilac Ice Fields | lilac ice plates | (4,0), y 50 | Glintpip (C), Spiralshell (C), Frostnip (U), Shardhorn (R), Lanternfin (R), Glacier (E), Tundrabell (L) | 93B coins | 24B coins (24% of next gate) | Set-piece: lilac ice plates | Chest | 374.5 |
| 52 | Crystal_12 | Echo Caverns | open-roofed ice caverns | (4,1), y 55 | Glintpip (C), Spiralshell (C), Frostnip (U), Shardhorn (R), Lanternfin (R), Glacier (E), **Geodeback** (E), Tundrabell (L) | 100B coins | Luck Boost 15 min, 35B coins (25% of next gate) | New species | Chest, Spotlight Geodeback, FlockNest | 386.5 |
| 53 | Crystal_13 | Mirror Lake | reflective frozen lake | (4,2), y 60 | Spiralshell (C), Frostnip (U), Shardhorn (R), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 140B coins + Index 6 Crystal | 40B coins (25% of next gate), Pet XP 150, finish chance x1.5 | Set-piece: reflective frozen lake | Chest, Weather | 398.7 |
| 54 | Crystal_14 | Hoarfrost Woods | frosted pine wood | (4,3), y 65 | Spiralshell (C), Frostnip (U), Shardhorn (R), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 160B coins | 45B coins (25% of next gate), finish chance x1.5 | Set-piece: frosted pine wood | Chest | 411.4 |
| 55 | Crystal_15 | Shard Quarry | outpost quarry, cranes | (4,4), y 70 | Spiralshell (C), Frostnip (U), Shardhorn (R), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 180B coins | Free Quarry Pod, 58B coins (25% of next gate), finish chance x2 | Outpost, egg altar | Chest, Outpost | 423.6 |
| 56 | Crystal_16 | Frostbell Chapel | ice chapel with bells | (3,4), y 75 | Spiralshell (C), Frostnip (U), Shardhorn (R), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 230B coins + Range 10 | 69B coins (25% of next gate), finish chance x2 | Set-piece: ice chapel with bells | Chest | 436.4 |
| 57 | Crystal_17 | Glacier Stair | giant stepped glacier | (3,3), y 90 | Spiralshell (C), Frostnip (U), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 270B coins | 85B coins (26% of next gate), Pet XP 150, finish chance x2.5 | Set-piece: giant stepped glacier | Chest | 449.1 |
| 58 | Crystal_18 | Lantern Ice Caves | blue-lit caves | (3,2), y 100 | Spiralshell (C), Frostnip (U), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 330B coins | Luck Boost 15 min, 119B coins (26% of next gate), finish chance x2.5 | Set-piece: blue-lit caves | Chest | 461.8 |
| 59 | Crystal_19 | Starfrost Ridge | ridge walk, star sparkles | (3,1), y 110 | Spiralshell (C), Frostnip (U), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 460B coins + Index 7 Crystal | 159B coins (26% of next gate), finish chance x3 | Set-piece: ridge walk | Chest | 474.5 |
| 60 | Crystal_20 | Glass Crown | summit under the Glass Crown | (2,1)+(2,2), y 125 | Spiralshell (C), Frostnip (U), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 610B coins | Free Crown Shard Pod, Legendary Alpha (Tundrabell), badge, 160B coins (26% of next gate), finish chance x3 | Island finale: Legendary Alpha, glider onward | Chest, Alpha, Outpost, Summit, FlockNest | 487.2 |

### Thunderhead (Storm), stages 61 to 80. Ships at launch (Tue 29 Dec, Cameron 11 Dec)
- Palettes: Storm_A to Storm_E.
- Stage tweaks:
  - Eye of the Storm (78): ClockTime 16.5, Atmosphere Density -0.1, a sun shaft (the calm centre).
  - Downpour Docks (71): rain rate x1.5 (Ambient).
- Alphas: Thunderpaw (stage 10), Stormmane (stage 20). Thunderback first appears on stage 12, so it cannot be the stage 10 Alpha.
- The island gate needs 2 rebirths.

| # | Stage id | Name | Theme | Cell, floor | Spawns (bold = first appears) | Unlock | First-entry reward | New or exciting | Mechanics | Reach (min) |
|---|---|---|---|---|---|---|---|---|---|---|
| 61 | Storm_01 | Squall Landing | glider pad, wind socks | (2,4), y 0 | **Zapwing** (C), **Voltstripe** (U), **Nimbusneck** (R), **Thunderpaw** (E) | 460B coins + Index 7 Crystal + 2 rebirths | 686B coins (26% of next gate), Free Storm Pod | Arrival by glider; new palette | Chest, Outpost | 502.2 |
| 62 | Storm_02 | Slate Steps | slate terraces | (1,4), y 5 | Zapwing (C), Voltstripe (U), Nimbusneck (R), Thunderpaw (E) | 2.6T coins | 744B coins (27% of next gate) | Set-piece: slate terraces | Chest | 514.7 |
| 63 | Storm_03 | Puddle Flats | rain puddles, ripples | (0,4), y 10 | Zapwing (C), Voltstripe (U), Nimbusneck (R), Thunderpaw (E) | 2.8T coins | 803B coins (27% of next gate), Pet XP 200 | Set-piece: rain puddles | Chest | 529.3 |
| 64 | Storm_04 | Rod Fields | lightning-rod field | (0,3), y 15 | Zapwing (C), Voltstripe (U), Nimbusneck (R), Thunderpaw (E) | 3T coins | 863B coins (27% of next gate), Luck Boost 10 min | Set-piece: lightning-rod field | Chest | 543.4 |
| 65 | Storm_05 | Gust Gap | outpost on a wind gap, bounce vents | (0,2), y 20 | Zapwing (C), Voltstripe (U), Nimbusneck (R), Thunderpaw (E) | 3.2T coins | Free Squall Pod, 1T coins (27% of next gate) | Outpost, egg altar | Chest, Outpost | 555.8 |
| 66 | Storm_06 | Rain Gardens | storm-flower gardens | (0,1), y 25 | Zapwing (C), **Rumblecrab** (C), Voltstripe (U), Nimbusneck (R), Thunderpaw (E) | 3.7T coins | 1.2T coins (27% of next gate) | New species | Chest, Spotlight Rumblecrab | 568.1 |
| 67 | Storm_07 | Thundercloud Shelf | walkable cloud shelf | (0,0), y 30 | Zapwing (C), Rumblecrab (C), Voltstripe (U), Nimbusneck (R), Thunderpaw (E), **Stormmane** (L) | 4.5T coins | Luck Boost 10 min, 2T coins (28% of next gate) | Set-piece: walkable cloud shelf | Chest, FlockNest | 580.9 |
| 68 | Storm_08 | Static Marsh | glowing teal marsh | (1,0), y 35 | Zapwing (C), Rumblecrab (C), Voltstripe (U), Nimbusneck (R), Thunderpaw (E), Stormmane (L) | 7.2T coins + Index 4 Storm | 3T coins (28% of next gate), Pet XP 200 | Set-piece: glowing teal marsh | Chest | 592.5 |
| 69 | Storm_09 | Bolt Quarry | quarry, struck boulders | (2,0), y 40 | Zapwing (C), Rumblecrab (C), Voltstripe (U), **Gustfin** (U), Nimbusneck (R), Thunderpaw (E), Stormmane (L) | 11T coins | 4.2T coins (28% of next gate) | New species | Chest, Spotlight Gustfin, BouncePads | 606.9 |
| 70 | Storm_10 | Anvil Forge | milestone forge set-piece | (3,0), y 45 | Zapwing (C), Rumblecrab (C), Voltstripe (U), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Stormmane (L) | 15T coins | Free Anvil Pod, Epic Alpha (Thunderpaw), 4.8T coins (28% of next gate) | Alpha Epic; outpost | Chest, Outpost, Alpha | 621.1 |
| 71 | Storm_11 | Downpour Docks | airship docks | (4,0), y 50 | Zapwing (C), Rumblecrab (C), Voltstripe (U), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Stormmane (L) | 17T coins | 5.9T coins (28% of next gate) | Set-piece: airship docks | Chest | 634.9 |
| 72 | Storm_12 | Wind Turbines | giant turbines | (4,1), y 55 | Zapwing (C), Rumblecrab (C), Voltstripe (U), Gustfin (U), Nimbusneck (R), Thunderpaw (E), **Thunderback** (E), Stormmane (L) | 21T coins | Luck Boost 15 min, 9.7T coins (28% of next gate) | New species | Chest, Spotlight Thunderback, FlockNest | 649.1 |
| 73 | Storm_13 | Lightning Lanes | glowing paths | (4,2), y 60 | Rumblecrab (C), Voltstripe (U), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 34T coins + Index 6 Storm | 11T coins (29% of next gate), Pet XP 200, finish chance x1.5 | Set-piece: glowing paths | Chest, Weather | 655.8 |
| 74 | Storm_14 | Cyclone Ring | circular arena, swirling cloud | (4,3), y 65 | Rumblecrab (C), Voltstripe (U), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 38T coins | 14T coins (29% of next gate), finish chance x1.5 | Set-piece: circular arena | Chest | 672.4 |
| 75 | Storm_15 | Nimbus Terraces | outpost on cloud terraces | (4,4), y 70 | Rumblecrab (C), Voltstripe (U), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 47T coins | Free Nimbus Pod, 16T coins (29% of next gate), finish chance x2 | Outpost, egg altar | Chest, Outpost | 688.8 |
| 76 | Storm_16 | Volt Ruins | ruined towers | (3,4), y 75 | Rumblecrab (C), Voltstripe (U), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 54T coins + Range 12 | 18T coins (29% of next gate), finish chance x2 | Set-piece: ruined towers | Chest | 704.8 |
| 77 | Storm_17 | Hailstone Hills | hail mounds | (3,3), y 90 | Rumblecrab (C), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 63T coins | 24T coins (29% of next gate), Pet XP 200, finish chance x2.5 | Set-piece: hail mounds | Chest | 720.5 |
| 78 | Storm_18 | Eye of the Storm | calm centre, sun shaft | (3,2), y 100 | Rumblecrab (C), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 81T coins | Luck Boost 15 min, 33T coins (30% of next gate), finish chance x2.5 | Set-piece: calm centre | Chest | 736.1 |
| 79 | Storm_19 | Skyrender Ridge | knife ridge | (3,1), y 110 | Rumblecrab (C), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 110T coins + Index 7 Storm | 39T coins (30% of next gate), finish chance x3 | Set-piece: knife ridge | Chest | 752.2 |
| 80 | Storm_20 | Thunder Anvil | summit under the Thunder Anvil | (2,1)+(2,2), y 125 | Rumblecrab (C), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 130T coins | Free Thunder Pod, Legendary Alpha (Stormmane), badge, 49T coins (30% of next gate), finish chance x3 | Island finale: Legendary Alpha, glider onward | Chest, Alpha, Outpost, Summit, FlockNest | 767.4 |

## A2. Gate costs and reach times
Economy rework, 12 Dec 2026 (supersedes the 11 Dec table and its formulas).
- Costs are rounded to 2 significant figures and come from the pacing tuner (`lune run tests/lib/pacing_tune.luau`), not a formula: rewards are a fraction of the next gate, so each gate is searched so the modelled player reaches it on the target curve. Config/Stages.luau holds the values; `tests/contracts_stages.spec.luau` pins the rules (rising, 2 significant figures, Meadow_02 250 and Meadow_03 700 kept for onboarding).
- Gates rise with order. The one exception is a gate that needs a rebirth (Crystal_01, Storm_01): it may cost less than the gate before it, because the rebirth has just reset coins (Storm_01 does). The gate after it is above every earlier gate.
- Island gates (local stage 1) also need the Index and rebirth requirements in the tables.
- Figures in brackets are minutes to reach, from the model (A3).

| Local stage | Puffmeadow cost (reach min) | Sugar Shelf | Glassreach | Thunderhead |
|---|---|---|---|---|
| 1 | start (0) | 15,000,000 (77.1) | 3,500,000,000 (260.7) | 460,000,000,000 (502.2) |
| 2 | 250 (1.4) | 25,000,000 (84.5) | 13,000,000,000 (271.5) | 2,600,000,000,000 (514.7) |
| 3 | 700 (2.7) | 30,000,000 (90.8) | 14,000,000,000 (285.1) | 2,800,000,000,000 (529.3) |
| 4 | 3,300 (4.8) | 32,000,000 (100.3) | 15,000,000,000 (298) | 3,000,000,000,000 (543.4) |
| 5 | 10,000 (7.1) | 43,000,000 (110.5) | 16,000,000,000 (309.5) | 3,200,000,000,000 (555.8) |
| 6 | 38,000 (9.7) | 60,000,000 (117.9) | 17,000,000,000 (320) | 3,700,000,000,000 (568.1) |
| 7 | 79,000 (13.3) | 64,000,000 (128.3) | 19,000,000,000 (330.5) | 4,500,000,000,000 (580.9) |
| 8 | 140,000 (16.2) | 86,000,000 (134) | 30,000,000,000 (338.7) | 7,200,000,000,000 (592.5) |
| 9 | 280,000 (19.4) | 91,000,000 (144.3) | 48,000,000,000 (349.8) | 11,000,000,000,000 (606.9) |
| 10 | 520,000 (23.1) | 120,000,000 (151.3) | 70,000,000,000 (362.2) | 15,000,000,000,000 (621.1) |
| 11 | 900,000 (26.6) | 130,000,000 (162.2) | 93,000,000,000 (374.5) | 17,000,000,000,000 (634.9) |
| 12 | 1,300,000 (31.9) | 210,000,000 (170.4) | 100,000,000,000 (386.5) | 21,000,000,000,000 (649.1) |
| 13 | 1,800,000 (34.8) | 330,000,000 (178.9) | 140,000,000,000 (398.7) | 34,000,000,000,000 (655.8) |
| 14 | 2,100,000 (38.9) | 490,000,000 (187.8) | 160,000,000,000 (411.4) | 38,000,000,000,000 (672.4) |
| 15 | 3,000,000 (43.5) | 660,000,000 (197.1) | 180,000,000,000 (423.6) | 47,000,000,000,000 (688.8) |
| 16 | 4,200,000 (48.9) | 830,000,000 (206.7) | 230,000,000,000 (436.4) | 54,000,000,000,000 (704.8) |
| 17 | 5,200,000 (52.7) | 1,000,000,000 (216.2) | 270,000,000,000 (449.1) | 63,000,000,000,000 (720.5) |
| 18 | 6,300,000 (58) | 1,300,000,000 (226.3) | 330,000,000,000 (461.8) | 81,000,000,000,000 (736.1) |
| 19 | 9,200,000 (64.3) | 1,700,000,000 (236.4) | 460,000,000,000 (474.5) | 110,000,000,000,000 (752.2) |
| 20 | 11,000,000 (70.4) | 2,300,000,000 (246.8) | 610,000,000,000 (487.2) | 130,000,000,000,000 (767.4) |

**Targets the tuner aims at** (gaps between first entries): Puffmeadow follows the section 4.4 milestones; Sugar Shelf 7 then 7.5 rising to 10.5; Glassreach 14 for the rebirth gate, then 11 rising to 12.8; Thunderhead 15 for the rebirth gate, then 12.5 rising to 15.5. The spec's 957 minutes for Thunderhead needed 20 to 27-minute gates, which the 12 Dec audit ruled out, so Thunderhead now ends at about 770 minutes; the endgame rebirths (below) carry on after stage 80.

**Rebirth.** Costs 1,800,000,000, 500,000,000,000 and 170,000,000,000,000 coins for rebirths 1, 2 and 3 (`Economy.rebirth.costSchedule`), then x 2.2 each. Each rebirth doubles income and levels one perk. In the model rebirth 1 happens on entering Candy_20 (about 247 minutes), rebirth 2 on Crystal_20 (about 492 minutes), and the endgame rebirths after Storm_20 take about 19, 51, 40, 36, 34, 32 minutes each.

## A3. Pacing model
The model the economy numbers are tuned with. Since the 12 Dec rework it lives in code, fed from the real Config and the shared Logic, so it cannot drift from the game: `tests/lib/pacing.luau` (the model), `tests/lib/pacing_tune.luau` (the gate tuner) and `tests/contracts_stages.spec.luau` (the checks). The Python block that used to sit here modelled the 11 Dec numbers and is retired.

**Assumptions:**
- One free player with no purchases, offline earnings, flock or daily gift (Studio: run `/passes none` before any balance test).
- Active-play efficiency 70 percent. Each tame costs 5 s of seeking, plus the shots needed at the current FireRate with 75 percent accuracy, plus 2 s of chase for non-Commons.
- The player picks the best of 4 visible creatures, rolled from each stage's real `rarityWeights` and luck. Finishes are rolled (with the late-stage `finishLuck` bonus) and count in income. When the pen is full, the weakest is replaced and released for 30 s of income.
- Upgrades are bought greedily, cheapest first, when one costs no more than 30 percent of the current goal.
- Pet buffs are approximated as +25 percent paint from stage 3, +50 percent from stage 25, and +15 percent coins from stage 8, each times the island tier of the island being played.
- Rewards are paid as the game pays them (`Logic/Progress`): first-entry coins, free pods, luck boosts and the stage's chest on arrival; Index first catches and milestones on the tame that earns them.
- Rebirth when the next gate needs one: coins and upgrades reset except Pen Space, income doubles, the Income perk levels up. After stage 80 the model can keep rebirthing (endgame).

**Accuracy:** results are averaged over 8 seeds. Real players will be slower in the first 5 minutes (learning), slower when they miss chests, and faster with the daily gift, offline earnings, the flock and passes. Re-tune from analytics after launch: the `StageUnlocked` event carries `minutesPlayed`.

**How to run:** `lune run tests/run.luau` checks it; `lune run tests/lib/pacing_tune.luau out.json` re-tunes the gates and prints them.
