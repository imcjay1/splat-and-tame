# World spec appendix

Companion to `docs/world_spec.md` (v1, 11 Dec 2026). The same rules and columns apply; see section 4 of the main spec.

## A1. Stage tables for islands 2 to 4

Shared rules for all three tables:
- Cell is (col, row) on the island's 5 x 5 grid. Floor is studs above the island origin.
- Bold marks the first stage a species appears on.
- "Reach" is the average minutes from a fresh account to first entry (model in A3).
- Index requirements count distinct Common to Legendary species of the named island.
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
| 21 | Candy_01 | Sprinkle Landing | glider landing pad, sprinkle beach | (2,4), y 0 | Sherbet (C) | 5M coins + Index 7 Meadow | Pet slot 4 | Arrival by glider; new palette | Chest, Outpost | 76 |
| 22 | Candy_02 | Gumdrop Garden | gumdrop bushes, mint lawns | (1,4), y 5 | Sherbet (C), **Gumdrop** (U) | 5.5M coins | Coins 60 s income | Set-piece: gumdrop bushes | Chest | 84 |
| 23 | Candy_03 | Wafer Walk | wafer-tile terraces | (0,4), y 10 | Sherbet (C), Gumdrop (U), **Sugarflick** (R) | 6.6M coins | Coins 60 s income | Set-piece: wafer-tile terraces | Chest | 91 |
| 24 | Candy_04 | Lemonade Lagoon | fizzy pool, lemon-slice rafts | (0,3), y 15 | Sherbet (C), Gumdrop (U), Sugarflick (R) | 7.9M coins | Coins 60 s income | Set-piece: fizzy pool | Chest | 101 |
| 25 | Candy_05 | Cupcake Hill | outpost in a cupcake house | (0,2), y 20 | Sherbet (C), Gumdrop (U), Sugarflick (R), **Taffycat** (E) | 9.5M coins | Free Gumdrop Pod | Outpost, egg altar | Chest, Outpost | 110 |
| 26 | Candy_06 | Licorice Thicket | licorice reeds, dark contrast | (0,1), y 25 | Sherbet (C), **Jellybob** (C), Gumdrop (U), Sugarflick (R), Taffycat (E) | 11M coins | Coins 90 s income | New species | Chest, Spotlight Jellybob | 122 |
| 27 | Candy_07 | Marshmallow Meadow | marshmallow stacks, soft floor | (0,0), y 30 | Sherbet (C), Jellybob (C), Gumdrop (U), **Mallowseal** (U), Sugarflick (R), Taffycat (E) | 14M coins | Luck Boost 10 min | New species | Chest, Spotlight Mallowseal, FlockNest | 132 |
| 28 | Candy_08 | Candy Cane Forest | cane trees 20 to 30 studs | (1,0), y 35 | Sherbet (C), Jellybob (C), Gumdrop (U), Mallowseal (U), Sugarflick (R), Taffycat (E) | 16M coins + Index 4 Candy | Coins 90 s income | Set-piece: cane trees 20 to 30 studs | Chest | 143 |
| 29 | Candy_09 | Taffy Works | taffy-pull machines set-piece | (2,0), y 40 | Sherbet (C), Jellybob (C), Gumdrop (U), Mallowseal (U), Sugarflick (R), Taffycat (E) | 20M coins | Coins 90 s income | Set-piece: taffy-pull machines set-piece | Chest, BouncePads | 151 |
| 30 | Candy_10 | Jelly Bay | milestone bay of jelly cubes | (3,0), y 45 | Sherbet (C), Jellybob (C), Gumdrop (U), Mallowseal (U), Sugarflick (R), Taffycat (E) | 24M coins | Pet slot 5, Free Jelly Pod, Epic Alpha (Taffycat) | Alpha Epic; outpost | Chest, Outpost, Alpha | 161 |
| 31 | Candy_11 | Cocoa Canyon | chocolate canyon walls, river | (4,0), y 50 | Jellybob (C), Gumdrop (U), Mallowseal (U), Sugarflick (R), **Swirlpus** (R), Taffycat (E) | 28M coins | Coins 120 s income | New species | Chest, Spotlight Swirlpus | 168 |
| 32 | Candy_12 | Rock Candy Caves | open-roofed crystal-sugar caves | (4,1), y 55 | Jellybob (C), Gumdrop (U), Mallowseal (U), Sugarflick (R), Swirlpus (R), Taffycat (E), **Sugarsphinx** (L) | 34M coins | Luck Boost 15 min | New species | Chest, Spotlight Sugarsphinx, FlockNest | 178 |
| 33 | Candy_13 | Toffee Falls | toffee waterfall | (4,2), y 60 | Jellybob (C), Gumdrop (U), Mallowseal (U), Sugarflick (R), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 41M coins + Index 6 Candy | Coins 120 s income | Set-piece: toffee waterfall | Chest, Weather | 185 |
| 34 | Candy_14 | Sorbet Slopes | pastel stepped slopes | (4,3), y 65 | Jellybob (C), Gumdrop (U), Mallowseal (U), Sugarflick (R), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 49M coins | Coins 120 s income | Set-piece: pastel stepped slopes | Chest | 195 |
| 35 | Candy_15 | Fizz Springs | outpost, soda geysers (bounce) | (4,4), y 70 | Jellybob (C), Mallowseal (U), Sugarflick (R), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 59M coins | Free Fizz Pod | Outpost, egg altar | Chest, Outpost | 202 |
| 36 | Candy_16 | Bonbon Bazaar | sweet-stall market | (3,4), y 75 | Jellybob (C), Mallowseal (U), Sugarflick (R), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 71M coins + Range 8 | Coins 180 s income | Set-piece: sweet-stall market | Chest | 212 |
| 37 | Candy_17 | Caramel Dunes | caramel dunes, sphinx statue | (3,3), y 90 | Jellybob (C), Mallowseal (U), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 85M coins | Coins 180 s income | Set-piece: caramel dunes | Chest | 219 |
| 38 | Candy_18 | Frosting Cliffs | icing cliffs, drips | (3,2), y 100 | Jellybob (C), Mallowseal (U), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 100M coins | Luck Boost 15 min | Set-piece: icing cliffs | Chest | 229 |
| 39 | Candy_19 | Lollipop Spires | forest of 30-stud lollipops | (3,1), y 110 | Jellybob (C), Mallowseal (U), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 120M coins + Index 7 Candy | Coins 180 s income | Set-piece: forest of 30-stud lollipops | Chest | 237 |
| 40 | Candy_20 | Sugarloaf Crown | summit under the Sugarloaf Spire | (2,1)+(2,2), y 125 | Jellybob (C), Mallowseal (U), Swirlpus (R), Taffycat (E), Sugarsphinx (L) | 150M coins | Free Sugarloaf Pod, Legendary Alpha, badge | Island finale: Legendary Alpha, glider onward | Chest, Alpha, Outpost, Summit, FlockNest | 247 |

### Glassreach (Crystal), stages 41 to 60. Opens Wed 30 Dec (P1)
- Palettes: Crystal_A to Crystal_E.
- Stage tweaks: Aurora Flats (49) adds saturation +0.08 and tint `#E6F4FF`. Lantern Ice Caves (58) uses ClockTime 9.0 and Atmosphere Density +0.08.
- Alphas: Glacier (stage 10), Tundrabell (stage 20).
- The island gate needs 1 rebirth (section 4.5).

| # | Stage id | Name | Theme | Cell, floor | Spawns (bold = first appears) | Unlock | First-entry reward | New or exciting | Mechanics | Reach (min) |
|---|---|---|---|---|---|---|---|---|---|---|
| 41 | Crystal_01 | Frostgate Landing | glider pad, ice arch | (2,4), y 0 | **Glintpip** (C) | 250M coins + Index 7 Candy + 1 rebirth | Coins 120 s income | Arrival by glider; new palette | Chest, Outpost | 267 |
| 42 | Crystal_02 | Icicle Terrace | icicle-fringed terraces | (1,4), y 5 | Glintpip (C), **Frostnip** (U) | 280M coins | Coins 60 s income | Set-piece: icicle-fringed terraces | Chest | 274 |
| 43 | Crystal_03 | Snowdrift Steps | snow drifts, sledge tracks | (0,4), y 10 | Glintpip (C), Frostnip (U), **Shardhorn** (R) | 340M coins | Coins 60 s income | Set-piece: snow drifts | Chest | 283 |
| 44 | Crystal_04 | Glint Pools | glowing ice pools | (0,3), y 15 | Glintpip (C), Frostnip (U), Shardhorn (R) | 410M coins | Coins 60 s income | Set-piece: glowing ice pools | Chest | 294 |
| 45 | Crystal_05 | Shard Gardens | outpost among crystal clusters | (0,2), y 20 | Glintpip (C), Frostnip (U), Shardhorn (R), **Glacier** (E) | 490M coins | Free Frost Pod | Outpost, egg altar | Chest, Outpost | 306 |
| 46 | Crystal_06 | Frozen Falls | frozen waterfall | (0,1), y 25 | Glintpip (C), Frostnip (U), Shardhorn (R), Glacier (E) | 590M coins | Coins 90 s income | Set-piece: frozen waterfall | Chest | 321 |
| 47 | Crystal_07 | Geode Hollows | split geodes 16 to 24 studs | (0,0), y 30 | Glintpip (C), Frostnip (U), Shardhorn (R), Glacier (E), **Tundrabell** (L) | 710M coins | Luck Boost 10 min | Set-piece: split geodes 16 to 24 studs | Chest, FlockNest | 337 |
| 48 | Crystal_08 | Prism Bridges | ice bridges between pillars | (1,0), y 35 | Glintpip (C), **Spiralshell** (C), Frostnip (U), Shardhorn (R), Glacier (E), Tundrabell (L) | 860M coins + Index 4 Crystal | Coins 90 s income | New species | Chest, Spotlight Spiralshell | 351 |
| 49 | Crystal_09 | Aurora Flats | flat ice field, aurora sky tweak | (2,0), y 40 | Glintpip (C), Spiralshell (C), Frostnip (U), Shardhorn (R), Glacier (E), Tundrabell (L) | 1B coins | Coins 90 s income | Set-piece: flat ice field | Chest, BouncePads | 364 |
| 50 | Crystal_10 | Glass Grove | milestone grove of glass trees | (3,0), y 45 | Glintpip (C), Spiralshell (C), Frostnip (U), Shardhorn (R), **Lanternfin** (R), Glacier (E), Tundrabell (L) | 1.2B coins | Free Glass Pod, Epic Alpha | Alpha Epic; outpost | Chest, Spotlight Lanternfin, Outpost, Alpha | 376 |
| 51 | Crystal_11 | Lilac Ice Fields | lilac ice plates | (4,0), y 50 | Glintpip (C), Spiralshell (C), Frostnip (U), Shardhorn (R), Lanternfin (R), Glacier (E), Tundrabell (L) | 1.5B coins | Coins 120 s income | Set-piece: lilac ice plates | Chest | 387 |
| 52 | Crystal_12 | Echo Caverns | open-roofed ice caverns | (4,1), y 55 | Glintpip (C), Spiralshell (C), Frostnip (U), Shardhorn (R), Lanternfin (R), Glacier (E), **Geodeback** (E), Tundrabell (L) | 1.8B coins | Luck Boost 15 min | New species | Chest, Spotlight Geodeback, FlockNest | 399 |
| 53 | Crystal_13 | Mirror Lake | reflective frozen lake | (4,2), y 60 | Spiralshell (C), Frostnip (U), Shardhorn (R), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 2.2B coins + Index 6 Crystal | Coins 120 s income | Set-piece: reflective frozen lake | Chest, Weather | 411 |
| 54 | Crystal_14 | Hoarfrost Woods | frosted pine wood | (4,3), y 65 | Spiralshell (C), Frostnip (U), Shardhorn (R), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 2.6B coins | Coins 120 s income | Set-piece: frosted pine wood | Chest | 424 |
| 55 | Crystal_15 | Shard Quarry | outpost quarry, cranes | (4,4), y 70 | Spiralshell (C), Frostnip (U), Shardhorn (R), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 3.2B coins | Free Quarry Pod | Outpost, egg altar | Chest, Outpost | 437 |
| 56 | Crystal_16 | Frostbell Chapel | ice chapel with bells | (3,4), y 75 | Spiralshell (C), Frostnip (U), Shardhorn (R), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 3.8B coins + Range 10 | Coins 180 s income | Set-piece: ice chapel with bells | Chest | 450 |
| 57 | Crystal_17 | Glacier Stair | giant stepped glacier | (3,3), y 90 | Spiralshell (C), Frostnip (U), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 4.6B coins | Coins 180 s income | Set-piece: giant stepped glacier | Chest | 462 |
| 58 | Crystal_18 | Lantern Ice Caves | blue-lit caves | (3,2), y 100 | Spiralshell (C), Frostnip (U), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 5.5B coins | Luck Boost 15 min | Set-piece: blue-lit caves | Chest | 476 |
| 59 | Crystal_19 | Starfrost Ridge | ridge walk, star sparkles | (3,1), y 110 | Spiralshell (C), Frostnip (U), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 6.7B coins + Index 7 Crystal | Coins 180 s income | Set-piece: ridge walk | Chest | 489 |
| 60 | Crystal_20 | Glass Crown | summit under the Glass Crown | (2,1)+(2,2), y 125 | Spiralshell (C), Frostnip (U), Lanternfin (R), Glacier (E), Geodeback (E), Tundrabell (L) | 8B coins | Free Crown Shard Pod, Legendary Alpha, badge | Island finale: Legendary Alpha, glider onward | Chest, Alpha, Outpost, Summit, FlockNest | 503 |

### Thunderhead (Storm), stages 61 to 80. Opens Wed 6 Jan (P1, build only if the 4 Jan gate says continue)
- Palettes: Storm_A to Storm_E.
- Stage tweaks:
  - Eye of the Storm (78): ClockTime 16.5, Atmosphere Density -0.1, a sun shaft (the calm centre).
  - Downpour Docks (71): rain rate x1.5 (Ambient).
- Alphas: Thunderback (stage 10), Stormmane (stage 20).
- The island gate needs 2 rebirths.

| # | Stage id | Name | Theme | Cell, floor | Spawns (bold = first appears) | Unlock | First-entry reward | New or exciting | Mechanics | Reach (min) |
|---|---|---|---|---|---|---|---|---|---|---|
| 61 | Storm_01 | Squall Landing | glider pad, wind socks | (2,4), y 0 | **Zapwing** (C) | 12B coins + Index 7 Crystal + 2 rebirths | Coins 120 s income | Arrival by glider; new palette | Chest, Outpost | 518 |
| 62 | Storm_02 | Slate Steps | slate terraces | (1,4), y 5 | Zapwing (C), **Voltstripe** (U) | 14B coins | Coins 60 s income | Set-piece: slate terraces | Chest | 533 |
| 63 | Storm_03 | Puddle Flats | rain puddles, ripples | (0,4), y 10 | Zapwing (C), Voltstripe (U), **Nimbusneck** (R) | 17B coins | Coins 60 s income | Set-piece: rain puddles | Chest | 550 |
| 64 | Storm_04 | Rod Fields | lightning-rod field | (0,3), y 15 | Zapwing (C), Voltstripe (U), Nimbusneck (R) | 21B coins | Coins 60 s income | Set-piece: lightning-rod field | Chest | 571 |
| 65 | Storm_05 | Gust Gap | outpost on a wind gap, bounce vents | (0,2), y 20 | Zapwing (C), Voltstripe (U), Nimbusneck (R), **Thunderpaw** (E) | 25B coins | Free Squall Pod | Outpost, egg altar | Chest, Outpost | 597 |
| 66 | Storm_06 | Rain Gardens | storm-flower gardens | (0,1), y 25 | Zapwing (C), **Rumblecrab** (C), Voltstripe (U), Nimbusneck (R), Thunderpaw (E) | 30B coins | Coins 90 s income | New species | Chest, Spotlight Rumblecrab | 627 |
| 67 | Storm_07 | Thundercloud Shelf | walkable cloud shelf | (0,0), y 30 | Zapwing (C), Rumblecrab (C), Voltstripe (U), Nimbusneck (R), Thunderpaw (E), **Stormmane** (L) | 37B coins | Luck Boost 10 min | Set-piece: walkable cloud shelf | Chest, FlockNest | 655 |
| 68 | Storm_08 | Static Marsh | glowing teal marsh | (1,0), y 35 | Zapwing (C), Rumblecrab (C), Voltstripe (U), Nimbusneck (R), Thunderpaw (E), Stormmane (L) | 44B coins + Index 4 Storm | Coins 90 s income | Set-piece: glowing teal marsh | Chest | 678 |
| 69 | Storm_09 | Bolt Quarry | quarry, struck boulders | (2,0), y 40 | Zapwing (C), Rumblecrab (C), Voltstripe (U), **Gustfin** (U), Nimbusneck (R), Thunderpaw (E), Stormmane (L) | 54B coins | Coins 90 s income | New species | Chest, Spotlight Gustfin, BouncePads | 699 |
| 70 | Storm_10 | Anvil Forge | milestone forge set-piece | (3,0), y 45 | Zapwing (C), Rumblecrab (C), Voltstripe (U), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Stormmane (L) | 65B coins | Free Anvil Pod, Epic Alpha | Alpha Epic; outpost | Chest, Outpost, Alpha | 720 |
| 71 | Storm_11 | Downpour Docks | airship docks | (4,0), y 50 | Zapwing (C), Rumblecrab (C), Voltstripe (U), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Stormmane (L) | 79B coins | Coins 120 s income | Set-piece: airship docks | Chest | 740 |
| 72 | Storm_12 | Wind Turbines | giant turbines | (4,1), y 55 | Zapwing (C), Rumblecrab (C), Voltstripe (U), Gustfin (U), Nimbusneck (R), Thunderpaw (E), **Thunderback** (E), Stormmane (L) | 96B coins | Luck Boost 15 min | New species | Chest, Spotlight Thunderback, FlockNest | 761 |
| 73 | Storm_13 | Lightning Lanes | glowing paths | (4,2), y 60 | Rumblecrab (C), Voltstripe (U), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 120B coins + Index 6 Storm | Coins 120 s income | Set-piece: glowing paths | Chest, Weather | 783 |
| 74 | Storm_14 | Cyclone Ring | circular arena, swirling cloud | (4,3), y 65 | Rumblecrab (C), Voltstripe (U), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 140B coins | Coins 120 s income | Set-piece: circular arena | Chest | 805 |
| 75 | Storm_15 | Nimbus Terraces | outpost on cloud terraces | (4,4), y 70 | Rumblecrab (C), Voltstripe (U), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 170B coins | Free Nimbus Pod | Outpost, egg altar | Chest, Outpost | 829 |
| 76 | Storm_16 | Volt Ruins | ruined towers | (3,4), y 75 | Rumblecrab (C), Voltstripe (U), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 210B coins + Range 12 | Coins 180 s income | Set-piece: ruined towers | Chest | 853 |
| 77 | Storm_17 | Hailstone Hills | hail mounds | (3,3), y 90 | Rumblecrab (C), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 250B coins | Coins 180 s income | Set-piece: hail mounds | Chest | 878 |
| 78 | Storm_18 | Eye of the Storm | calm centre, sun shaft | (3,2), y 100 | Rumblecrab (C), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 300B coins | Luck Boost 15 min | Set-piece: calm centre | Chest | 904 |
| 79 | Storm_19 | Skyrender Ridge | knife ridge | (3,1), y 110 | Rumblecrab (C), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 370B coins + Index 7 Storm | Coins 180 s income | Set-piece: knife ridge | Chest | 930 |
| 80 | Storm_20 | Thunder Anvil | summit under the Thunder Anvil | (2,1)+(2,2), y 125 | Rumblecrab (C), Gustfin (U), Nimbusneck (R), Thunderpaw (E), Thunderback (E), Stormmane (L) | 450B coins | Free Thunder Pod, Legendary Alpha, badge | Island finale: Legendary Alpha, glider onward | Chest, Alpha, Outpost, Summit, FlockNest | 957 |

## A2. Gate costs and reach times
- Costs are rounded to 2 significant figures; Schema should enforce exactly these values.
- Island gates (local stage 1) also need the Index and rebirth requirements in the tables.
- Figures in brackets are minutes to reach, from the model.

| Local stage | Puffmeadow cost (reach min) | Sugar Shelf | Glassreach | Thunderhead |
|---|---|---|---|---|
| 1 | start (0) | 5,000,000 (76) | 250,000,000 (267) | 12,000,000,000 (518) |
| 2 | 250 (1) | 5,500,000 (84) | 280,000,000 (274) | 14,000,000,000 (533) |
| 3 | 1,200 (3) | 6,600,000 (91) | 340,000,000 (283) | 17,000,000,000 (550) |
| 4 | 4,500 (5) | 7,900,000 (101) | 410,000,000 (294) | 21,000,000,000 (571) |
| 5 | 11,000 (7) | 9,500,000 (110) | 490,000,000 (306) | 25,000,000,000 (597) |
| 6 | 35,000 (10) | 11,000,000 (122) | 590,000,000 (321) | 30,000,000,000 (627) |
| 7 | 60,000 (14) | 14,000,000 (132) | 710,000,000 (337) | 37,000,000,000 (655) |
| 8 | 100,000 (17) | 16,000,000 (143) | 860,000,000 (351) | 44,000,000,000 (678) |
| 9 | 160,000 (20) | 20,000,000 (151) | 1,000,000,000 (364) | 54,000,000,000 (699) |
| 10 | 230,000 (24) | 24,000,000 (161) | 1,200,000,000 (376) | 65,000,000,000 (720) |
| 11 | 330,000 (27) | 28,000,000 (168) | 1,500,000,000 (387) | 79,000,000,000 (740) |
| 12 | 480,000 (31) | 34,000,000 (178) | 1,800,000,000 (399) | 96,000,000,000 (761) |
| 13 | 680,000 (35) | 41,000,000 (185) | 2,200,000,000 (411) | 120,000,000,000 (783) |
| 14 | 900,000 (39) | 49,000,000 (195) | 2,600,000,000 (424) | 140,000,000,000 (805) |
| 15 | 1,200,000 (44) | 59,000,000 (202) | 3,200,000,000 (437) | 170,000,000,000 (829) |
| 16 | 1,500,000 (49) | 71,000,000 (212) | 3,800,000,000 (450) | 210,000,000,000 (853) |
| 17 | 1,900,000 (54) | 85,000,000 (219) | 4,600,000,000 (462) | 250,000,000,000 (878) |
| 18 | 2,400,000 (59) | 100,000,000 (229) | 5,500,000,000 (476) | 300,000,000,000 (904) |
| 19 | 2,900,000 (65) | 120,000,000 (237) | 6,700,000,000 (489) | 370,000,000,000 (930) |
| 20 | 3,500,000 (69) | 150,000,000 (247) | 8,000,000,000 (503) | 450,000,000,000 (957) |

**Formulas** (for Config generation):

| Island | Gate costs |
| --- | --- |
| Puffmeadow | the list in the table (hand-tuned for the first session) |
| Sugar Shelf | Candy_01 = 5M; Candy_k = 5.5M x 1.20 ^ (k - 2) |
| Glassreach | Crystal_01 = 250M; Crystal_k = 280M x 1.205 ^ (k - 2) |
| Thunderhead | Storm_01 = 12B; Storm_k = 14B x 1.212 ^ (k - 2) |

Rebirth cost is 2e8 x 6 ^ rebirths. In the model, rebirth 1 happens at about 254 minutes (on Candy_20) and rebirth 2 at about 502 minutes (on Crystal_20).

## A3. Pacing model
The model the economy numbers were tuned with.

**Assumptions:**
- One free player with no purchases, offline earnings, flock or daily gift.
- Active-play efficiency 70 percent. Each tame costs 5 s of seeking, plus the shots needed at the current FireRate with 75 percent accuracy, plus 2 s of chase for non-Commons.
- The player picks the best of 4 visible creatures. When the pen is full, the weakest is replaced and released for 30 s of income.
- Upgrades are bought greedily, cheapest first, when one costs no more than 30 percent of the current goal.
- Pet buffs are approximated as +25 percent paint from stage 3, +50 percent from stage 25, and +15 percent coins from stage 8.

**Accuracy:** results are averaged over 8 seeds and spread about plus or minus 10 percent. Real players will be slower in the first 5 minutes (learning) and faster with the daily gift, offline earnings and the flock. Re-tune from analytics after launch: the `StageUnlocked` event carries `minutesPlayed`.

**How to run:** `python3 model.py` (save the block below). Expected output: stage 2 at 1.2, stage 5 at 7.3, stage 10 at 23.5, stage 20 at 69.5, stage 40 at 247, stage 60 at 503, stage 80 at 957 minutes.

```python
# Splat and Tame pacing model (world_spec appendix A3). Python 3, standard library only.
import random, math
R = ['C', 'U', 'R', 'E', 'L']
HITS = {'C': 1, 'U': 2, 'R': 3, 'E': 4, 'L': 6}            # Rarities.hitsToTame
LAD = {'C': 1, 'U': 2.5, 'R': 6, 'E': 15, 'L': 40}          # base income per rarity (section 4.5)
UP = {  # id: (base, perLevel, maxLevel, costBase, costGrowth) -- PaintStrength as proposed
    'Range': (40, 8, 12, 30, 1.55), 'Fire': (2.5, 0.4, 12, 25, 1.6),
    'Paint': (1, 0.35, 40, 60, 1.42), 'Pen': (8, 2, 12, 120, 1.8)}
def upval(u, l): b, p, *_ = UP[u]; return b + p * (l - 1)
def upcost(u, l): *_, cb, g = UP[u]; return round(cb * g ** (l - 2))
def weights(k):  # local stage 1..20 (section 4.1)
    t = (k - 1) / 19
    return {'C': 60 - 35 * t, 'U': 25 + 5 * t, 'R': 10 + 12 * t,
            'E': 4 + 10 * t if k >= 3 else 0, 'L': 0.8 + 3.2 * t if k >= 6 else 0}
def costs_table():
    c = {}
    i1 = [250, 1200, 4500, 11000, 35000, 60000, 100000, 160000, 230000, 330000, 480000,
          680000, 900000, 1.15e6, 1.5e6, 1.9e6, 2.4e6, 2.9e6, 3.5e6]
    for n, v in enumerate(i1): c[n + 2] = v
    c[21] = 5e6
    for s in range(22, 41): c[s] = 5.5e6 * 1.20 ** (s - 22)
    c[41] = 2.5e8
    for s in range(42, 61): c[s] = 2.8e8 * 1.205 ** (s - 42)
    c[61] = 1.2e10
    for s in range(62, 81): c[s] = 1.4e10 * 1.212 ** (s - 62)
    return c
def run(costs, req={41: 1, 61: 2}, REB=(2e8, 6), seed=1, G=1.16, TG=1.05, eff=0.7, horizon=2000 * 60):
    rnd = random.Random(seed)
    coins, pen, up, s, t, reb = 0, [], {u: 1 for u in UP}, 1, 0.0, 0
    arrive, rebs = {1: 0}, []
    while s < 80 and t < horizon:
        k = (s - 1) % 20 + 1
        w = weights(k); tot = sum(w.values()); cands = []
        for _ in range(4):  # best of 4 visible creatures
            x = rnd.random() * tot
            for r in R:
                x -= w[r]
                if x <= 0: cands.append(r); break
        r = max(cands, key=R.index)
        petPaint = 1 + (0.25 if s >= 3 else 0) + (0.25 if s >= 25 else 0)
        shots = math.ceil(HITS[r] * TG ** (s - 1) / (upval('Paint', up['Paint']) * petPaint))
        dt = (5 + shots / upval('Fire', up['Fire']) / 0.75 + (2 if r != 'C' else 0)) / eff
        mult = (1 + 0.5 * reb) * (1 + (0.15 if s >= 8 else 0))
        cap, val = int(upval('Pen', up['Pen'])), LAD[r] * G ** (s - 1)
        coins += sum(pen) * mult * dt; t += dt
        if len(pen) < cap: pen.append(val)
        else:
            m = min(pen)
            if val > m: pen.remove(m); pen.append(val); coins += m * 30 * mult   # release weakest
            else: coins += val * 30 * mult
        pen.sort()
        while True:
            nxt = s + 1; need = req.get(nxt, 0); gc = costs[nxt]
            if reb < need:
                rc = REB[0] * REB[1] ** reb
                if coins >= rc:
                    coins = 0; up = {u: 1 for u in UP}; reb += 1; rebs.append((round(t / 60), s)); continue
                target = rc
            else:
                if coins >= gc: coins -= gc; s = nxt; arrive[s] = t; break
                target = gc
            best = min(((upcost(u, up[u] + 1), u) for u in UP if up[u] < UP[u][2]), default=None)
            if best and coins >= best[0] and best[0] <= 0.3 * target:
                coins -= best[0]; up[best[1]] += 1; continue
            break
    return arrive, rebs
if __name__ == "__main__":
    c = costs_table(); res = [run(c, seed=sd) for sd in range(1, 9)]
    for s in (2, 5, 10, 20, 21, 40, 41, 60, 61, 80):
        print(s, round(sum(a[s] for a, _ in res) / len(res) / 60, 1), "min")
    print("rebirths (min, stage):", res[0][1])
```
