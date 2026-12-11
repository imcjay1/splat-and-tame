# Palettes (v3)

Owner: Palette and Texture builder. Files: `tools/voxel/palettes/` (JSON palettes, `specs.py`, `generate.py`, `validate.py`, `sheets.py`, `creatures_ref.json`), this doc, and `assets/kit/previews/palettes_*`.

Read with `docs/world_spec.md` 2.3, 2.4 and 2.6, the style sheet and the `splat-voxel-creatures` skill. Palette values are albedo (texture) colours; Roblox lighting at Brightness 2.3 to 3.0 lifts them, which is why the grounds sit mid-value.

## 1. What exists

31 palettes, named `<island>_<area>` with a `b` suffix for the sub-variant:

| Palette | Status |
|---|---|
| `hub` | final |
| `meadow_a` .. `meadow_e`, `meadow_ab` .. `meadow_eb` | final (Puffmeadow, 10) |
| `candy_a` .. `candy_e`, `candy_ab` .. `candy_eb` | final, ready for later (Sugar Shelf, 10) |
| `crystal_a` .. `crystal_e`, `crystal_ab` .. `crystal_eb` | Glassreach, main plus b (v3) |
| `storm_a` .. `storm_e`, `storm_ab` .. `storm_eb` | Thunderhead, main plus b (v3) |

The proof-batch palettes (`base`, `meadow`, `candy`, `crystal`, `storm`, `meadow_autumn`) are untouched so existing builds and texture hashes do not change. New defs should list the new names; `meadow` and friends can be retired once the proof batch is rebuilt.

Do not hand edit the generated JSON. Edit `specs.py`, run `python3 tools/voxel/palettes/generate.py`, then `validate.py`.

Role vocabulary is the pipeline's (README "Paint with roles"), not the spec's atlas slot numbers: the pipeline bakes a per-asset atlas, so the 8 x 8 swatch layout in spec 2.3 is not what the meshes sample today. Mapping, so the spec and the kit agree: GroundTop = `grass`, GroundTopShade/Light = `grass.shade/.light`, GroundSide and Soil = `soil`, Rock = `rock`, Foliage = `leaf`, Trunk = `bark`, Path = `path`, Accent1 = `accent`, Accent2 = `accent2`, Glow = `glow` (Neon part, colour only), Water = `water`, WoodPlank = `wood`, WoodDark = `wood.shade`, Metal = `metal`, Cloth1/2 = `cloth`/`cloth2`, Roof = `roof`, Stone = `stone`, SnowIcing = `snow`, Ink = `ink`, Cream = `trim`. Every palette lists 24 base roles (`grass soil stone rock path wood bark leaf leaf_alt roof cloth cloth2 metal gold trim accent accent2 glow water snow flower_a flower_b window ink`) and an explicit `.shade`, `.light` and `.dark` for each (not glow). The defs currently paint with 19 of them plus ramps; the validator builds every def and fails a palette that lacks any role a def uses.

## 2. Stage to palette mapping

Spec 2.3: five areas per island of four stages (A 1-4, B 5-8, C 9-12, D 13-16, E 17-20). Odd local stages use the main palette, even stages the b sub-variant. The same mapping holds for Sugar Shelf (local stage k = global stage minus 20).

| Local stage | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16 | 17 | 18 | 19 | 20 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Puffmeadow | a | ab | a | ab | b | bb | b | bb | c | cb | c | cb | d | db | d | db | e | eb | e | eb |
| Sugar Shelf | a | ab | a | ab | b | bb | b | bb | c | cb | c | cb | d | db | d | db | e | eb | e | eb |

Area names: Meadow A Spring Green (Burrow Green, Clover Steps, Mushroom Hollow, Pebble Brook), B Sunflower (Windmill Rise to Bramble Maze), C Old Oak (Lily Pond to Hay Bale Farm), D Blossom (Blossom Hills to Kite Hill), E Golden Crown (Mossy Ruins to Puff Tree Crown). Candy A Sprinkle Shore, B Mint Garden, C Cocoa, D Lemon Fizz, E Sugarloaf. Crystal A Frostgate, B Glint Pools, C Lilac Ice, D Mirror Deep, E Glass Crown. Storm A Squall, B Rod Fields, C Static Marsh, D Downpour, E Thunder Anvil.

The hub uses `hub` (plaza stone path, pink and blue accents).

## 3. Harmony rules (each is checked by `validate.py`)

**R0 Roles.** Every role any def paints with, and the 24 core roles, exist explicitly in every palette.

**R1 Creature readability.** Creatures must keep at least L* 15 (CIELAB lightness) between their base body colour and the stage's ground (`grass`). Rosters come from the spawn lists in the spec stage tables; body colours from the recolour configs in `assets/art-direction/tools/creatures_*.py` (`creatures_ref.json`). Three results:
- PASS: dL at least 15.
- HUE: dL between 8 and 15 and a*b* distance at least 45, so the creature is separated by hue and chroma as well (red-orange or pink on green is close to complementary). Reported as a warning with the numbers.
- FAIL: anything weaker. An error.

Why HUE exists, and the finding Cameron should know: Mudlet (pink `#FFA3A8`, L* 76) and Emberbrush (red-orange `#E8512E`, L* 55) share stages 3 to 14 and are only 21 L* apart. A ground has to be 15 away from both, which needs a 30 gap: impossible for any ground colour. The best possible is about L* 66, which gives 10 to each. Puffmeadow grounds therefore sit at L* 63 to 69, Mudlet and Emberbrush are HUE passes (16 rows), and everything else (PuffBun, Glimmerhorn) passes strictly. To make every Puffmeadow stage strict, one creature must move: lift Mudlet's base to L* 85 or more, or darken Emberbrush's base to L* 50 or less. Recommended to the creatures art owner; not changed here.
- Sugar Shelf: all four finished creatures are pale pastels (L* 73 to 94), so the ground has to be dark. Spec grounds at L* 80 to 95 would fail every one; the candy grounds are L* 50 to 58 (raspberry, bubblegum, mocha rose, orchid, plum) and all rows pass strictly. The pale sweet colours move to foliage, rock, path and roof, where they pop against the dark lawn.
- Glassreach: ground L* 94 to 97 (frost), every creature at least 15 below. Thunderhead: the slate creatures (L* 42 to 63) sit exactly at the spec's slate ground, so the draft ground goes dark (L* 23 to 26) to separate them. That makes Thunderhead gloomy; see section 6.
- New species with no art yet (Hopsprout, Pebblit, Burrowpup, Mossloth, Bloomtrunk, Jellybob, Mallowseal, Swirlpus, Sugarsphinx, Glintpip, Spiralshell, Lanternfin, Geodeback, Zapwing, Rumblecrab, Gustfin, Thunderback) are listed as warnings with their keep-out band. Check a candidate with `validate.py --colour "#HEX" --island Meadow`. A mid-green Hopsprout would fail on every Puffmeadow ground; keep frog and gecko bases out of L* 50 to 82 or push them to a clear hue (blue, yellow).
- Hub pens hold every creature, so the hub lawn is advisory only (7 of 17 pass strictly); pens should carry their own floor colour.
- Path is a warning-free exception: creatures spawn on the lawn. If Layout lets them spawn on path, PuffBun and Sugarflick will melt into cream paths.

**R2 Value bands (L*) by role.** Bright islands (hub, meadow, candy): grass 50-72, soil 38-85, rock 50-98, stone 62-98, path 72-97, bark 18-48, wood 45-85, leaf 40-92, roof 40-88, water 55-82, metal 40-70. Crystal: grass 90-97, soil 45-82, rock 40-78. Storm: grass 18-28, soil 22-48, rock 20-42, path 50-75. Full table in `validate.py` `BANDS`.

**R3 Saturation caps (CIELAB chroma).** Ground and structure roles at most 62 (grass 66, grass.light 74); foliage 72; accents, cloth, gold, water 92. Shades may exceed the cap by 14 (they are 5 percent more saturated by design). Never garish: no role beyond these, no pure white or black.

**R4 Role contrast.** Leaf at least 8 L* from grass (canopies must not melt into lawns; meadow leaves are about 12 darker, candy leaves 20 or more lighter). Path at least 8 from grass. Soil at least 8 from grass (the cliff lip). Bark at least 12 below grass. Accent must differ from grass in value (6) or hue (30). Rock and soil within 5 L* warns.

**R5 Ramps.** `.shade` is HLS lightness x 0.80 (plus or minus 0.03), nudged 6 percent toward orange. `.light` is x 1.25 (plus or minus 0.05), exempt only when it hits the lightest colour.

**R6 Limits.** Nothing darker than `#1E1F2E` or lighter than `#FBF6EC` (glow and `.dark` excepted). Base roles are clamped to L* 96.8.

**R7 Sub-variants.** b differs from main only in `grass` and `leaf`, by at most 6 degrees of hue and 0.04 of HLS lightness. Used: 3 to 6 degrees and 0.02 lightness, hue pointing at the next area.

**R8 Progression.** Consecutive stages must differ (grass dE at least 2, so neighbours never look identical) and not jump (dE at most 18 inside an area, 30 across an area boundary). Meadow steps are 2.8 to 6 inside an area and 12, 12, 25 and 35 across the four area boundaries. Sugar Shelf lawns change hue per area on purpose (steps of 76 to 100 across boundaries, 4 to 8 inside), because each area is its own sweet; the cap for candy is raised to 110 for that reason. Progress is carried by four things moving together: grass hue walks Spring Green to Sunflower yellow-green to Old Oak deep green to Blossom mint to Golden Crown olive-gold; accent chroma rises (meadow 52 to 58); the sky warms from clear blue (stage 1) to golden horizon (stage 20); ClockTime drifts 15.3 to 16.8.
Identity (v2): the lawn is held to one value band by R1, so recognition comes from everything else. Each area changes canopy (leaf, with `leaf.light` and `leaf.shade` re-hued as identity ramps, listed in each palette's `rampOverrides`), path material, rock and stone tint, roof, wood, bark, flowers, accents and sky. Puffmeadow: A fresh green, terracotta roofs, pale sand path, warm sandstone; B yellow-green lawn, golden canopy tops, clay path, grey rock, straw roofs; C cool deep-green lawn, deep olive canopy with russet tops, grey cobble path, mossy rock, russet roofs, overcast sky; D mint lawn, pink and white blossom canopy, pink gravel path, rose rock, rose roofs, lavender-pink sky; E olive-gold lawn, amber and gold canopy, gold path, honey rock, copper roofs, amber sky. Sugar Shelf: A raspberry lawn, pale pink icing canopy, cream path, lemon rock; B mint-teal lawn, pale mint canopy, mint path, peach rock, mint roofs; C cocoa-rose lawn, caramel canopy, brown rock and roofs; D apple-lime lawn, lemon canopy and path, lemon roofs; E plum lawn, lilac canopy, pearl path, lilac roofs. Glassreach differs by lawn tint (white-blue, aqua, lilac, steel, warm pearl), canopy (ice-teal, aqua, violet, deep blue, pink prism) and roofs; Thunderhead by lawn tint (slate, olive, marsh teal, rain blue, charcoal violet), canopy (teal, yellow-green, bright teal, grey-teal, teal), path and roofs.

**R9 Lighting caps.** Per area: ClockTime plus or minus 2.5, Density plus or minus 0.1, Saturation plus or minus 0.1 against the island preset.

**R10 Cohesion (warning).** A role hue should lie within 30 degrees of one of the island's three colours or the area accents, or be a warm neutral (saturation 25 percent or less, or earth tones). Warnings remain on Blossom greens and Candy fizz; they are deliberate hue steps.

### Role colours (main palettes; b variants differ only in grass and leaf)

| Palette | Title | grass | soil | rock | stone | path | leaf | leaf.light | wood | roof | accent | accent2 | status |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| hub | Hub Plaza | `#67B55C` | `#A86F45` | `#B9B2A6` | `#D9D0BC` | `#E9DEC6` | `#429242` | `#59B059` | `#B9824A` | `#3DA5FF` | `#FF8FC7` | `#3DA5FF` | final |
| meadow_a | Spring Green | `#69B157` | `#A06A44` | `#C4A98C` | `#D6C7AE` | `#EFE0B8` | `#429242` | `#59B059` | `#B9824A` | `#E0764A` | `#FF9F6B` | `#FFD166` | final |
| meadow_b | Sunflower | `#84AF40` | `#9C683C` | `#A9AAA6` | `#CFCFC8` | `#EBB68A` | `#8F901B` | `#E2CC4E` | `#C9A055` | `#D9A441` | `#FFD13A` | `#E58A2E` | final |
| meadow_c | Old Oak | `#6FAA6F` | `#80573A` | `#8FA27C` | `#A9B59A` | `#C4C2B8` | `#787125` | `#C8703A` | `#8C6A45` | `#A8472F` | `#E8743A` | `#FFE9A0` | final |
| meadow_d | Blossom | `#52B37B` | `#A06A5A` | `#C9A8A8` | `#DCC4C4` | `#F2C6CC` | `#FEB0CD` | `#FFE4EC` | `#C9A08A` | `#D9667A` | `#FF9DB8` | `#FFF1A0` | final |
| meadow_e | Golden Crown | `#9BAC40` | `#A5703F` | `#D6B97A` | `#E6D2A0` | `#FFDC8C` | `#B5820F` | `#F6C84A` | `#D9A85E` | `#C98A2E` | `#FFC93C` | `#FFF3B0` | final |
| candy_a | Sprinkle Shore | `#DD5885` | `#E3B07A` | `#FFF1A8` | `#FFF1D6` | `#FFF1D6` | `#FEB0D2` | `#FFD9E8` | `#F2C58A` | `#FF8FC7` | `#8FF0D0` | `#9AD8FF` | final |
| candy_b | Mint Garden | `#1D9B78` | `#EBC08C` | `#FFD9B8` | `#FFE9D2` | `#D5FFEF` | `#B1F0D5` | `#F5F5F5` | `#E8C59A` | `#6FD9B8` | `#FF8FC7` | `#FFF1A8` | final |
| candy_c | Cocoa | `#BE616E` | `#D9A47A` | `#B07A5A` | `#D9B393` | `#FFE2B8` | `#E9B886` | `#FFF1D6` | `#C98A5A` | `#8A5A44` | `#8FF0D0` | `#FFF1A8` | final |
| candy_d | Lemon Fizz | `#63933B` | `#F0C27E` | `#FFE9A0` | `#FFF0C8` | `#FFF2B0` | `#DEDC75` | `#EDECBB` | `#EACB78` | `#FFD36E` | `#FF8FC7` | `#9AD8FF` | final |
| candy_e | Sugarloaf | `#A16FC5` | `#D9A47A` | `#FFF1D6` | `#F6E8F0` | `#FBE9F5` | `#DBC9FD` | `#F1E2FF` | `#F2C58A` | `#C9A0E8` | `#FFF1A8` | `#F5F5F5` | final |
| crystal_a | Frostgate | `#EDF5FB` | `#8FB3D9` | `#7F9FC8` | `#CDDDF0` | `#C6D8EE` | `#35BBCE` | `#6CCAD8` | `#8C80B5` | `#7FA6D9` | `#C9B6FF` | `#F5F5F5` | draft |
| crystal_b | Glint Pools | `#DFF5FB` | `#7FB5D0` | `#6FA3B8` | `#CDDDF0` | `#B6D6E2` | `#02B2B4` | `#08D9DB` | `#8C80B5` | `#4FB0C4` | `#9AD8FF` | `#C9B6FF` | draft |
| crystal_c | Lilac Ice | `#F3EDFD` | `#A89AD8` | `#8E80C0` | `#CDDDF0` | `#D6CCF2` | `#AFA2E7` | `#F2F0FB` | `#8C80B5` | `#B196EC` | `#9AD8FF` | `#F5F5F5` | draft |
| crystal_d | Mirror Deep | `#DEF1FD` | `#6F9ED4` | `#5D7FA6` | `#CDDDF0` | `#BBCFE6` | `#0285B8` | `#08A4E0` | `#8C80B5` | `#4F6FA8` | `#A98FF5` | `#9AD8FF` | draft |
| crystal_e | Glass Crown | `#FAF4EB` | `#9CC4EA` | `#8CA3C8` | `#CDDDF0` | `#D9D2E8` | `#DC9CD4` | `#F4E2F2` | `#8C80B5` | `#D898C8` | `#9AD8FF` | `#F5F5F5` | draft |
| storm_a | Squall | `#313D47` | `#4A5870` | `#333F52` | `#7D8B9C` | `#8C9AAE` | `#258B76` | `#31AB92` | `#7A6656` | `#3C4A5C` | `#3FE0D0` | `#FFE14D` | draft |
| storm_b | Rod Fields | `#373B2C` | `#5A5E48` | `#3C4234` | `#7D8B9C` | `#B5B79A` | `#8F9D3F` | `#ABB95A` | `#7A6656` | `#4A4A34` | `#FFE14D` | `#3FE0D0` | draft |
| storm_c | Static Marsh | `#1F3E3F` | `#456070` | `#2F4250` | `#7D8B9C` | `#7E9CA0` | `#0DBB98` | `#16E4BB` | `#7A6656` | `#2F4A4A` | `#9CF5EC` | `#FFE14D` | draft |
| storm_d | Downpour | `#2F3844` | `#4C566C` | `#313A4C` | `#7D8B9C` | `#8A93A8` | `#428691` | `#58A3B0` | `#7A6656` | `#3F4A66` | `#FFE14D` | `#9CF5EC` | draft |
| storm_e | Thunder Anvil | `#3F3C4B` | `#52506E` | `#2C3649` | `#7D8B9C` | `#A7B3C6` | `#258B76` | `#31AB92` | `#7A6656` | `#4A3F5E` | `#FFE14D` | `#3FE0D0` | draft |

### b sub-variants (grass and leaf)

| Palette | grass | leaf | grass L* | shift from main |
|---|---|---|---|---|
| meadow_ab | `#6BAD50` | `#458B3F` | 64.6 (main 65.9) | -5.4 deg, -0.022 lightness |
| meadow_bb | `#78AB3F` | `#818C1A` | 64.5 (main 66.5) | +5.1 deg, -0.01 lightness |
| meadow_cb | `#75AE78` | `#807D27` | 66.1 (main 64.4) | +3.2 deg, +0.02 lightness |
| meadow_db | `#4DAE6C` | `#FEA6CF` | 64.1 (main 66.1) | -6.2 deg, -0.02 lightness |
| meadow_eb | `#9DA53D` | `#AC6E0E` | 65.3 (main 67.2) | -4.8 deg, -0.02 lightness |
| candy_ab | `#DF6096` | `#FEBADD` | 58.3 (main 56.1) | -5.2 deg, +0.02 lightness |
| candy_bb | `#1B927B` | `#A8EED6` | 54.3 (main 57.1) | +5.1 deg, -0.022 lightness |
| candy_cb | `#BB5A6F` | `#E7AA7D` | 50.7 (main 52.5) | -4.6 deg, -0.02 lightness |
| candy_db | `#658C38` | `#DCD16D` | 53.8 (main 55.9) | -4.9 deg, -0.02 lightness |
| candy_eb | `#9568C2` | `#CFBFFD` | 52.0 (main 55.0) | -4.9 deg, -0.02 lightness |

### Lighting brief

Values are the area on top of the island preset in world_spec 2.6. Ambient owner: `clockTime` is the absolute ClockTime; the other columns are the colours and deltas to apply. `skyTop` and `skyHorizon` are the zenith and horizon of the skybox gradient (the swatches on the sheets); `fog` is the Atmosphere.Color to use at ground level (horizon sky blended half with the preset's colour).

| Palette | Stages | ClockTime | Density delta | Saturation delta | Sky top | Sky horizon | Atmosphere.Color (fog) | Atmosphere.Decay | OutdoorAmbient | ColorShift_Top | Tint |
|---|---|---|---|---|---|---|---|---|---|---|---|
| hub | hub | 15.3 | +0.00 | +0.00 | `#5DB4FF` | `#D3ECFF` | `#D1E9FF` | `#9FC4FF` | `#8C8FA8` | `#FFE2B8` | `#FFF7EC` |
| meadow_a | 1-4 | 15.3 | +0.00 | +0.00 | `#5DB4FF` | `#D3ECFF` | `#D1E9FF` | `#9FC4FF` | `#8C8FA8` | `#FFE2B8` | `#FFF7EC` |
| meadow_b | 5-8 | 15.7 | -0.02 | +0.03 | `#62B2F5` | `#FFE3B0` | `#E7E4D8` | `#9FC4FF` | `#8C8FA8` | `#FFE2B8` | `#FFF7EC` |
| meadow_c | 9-12 | 14.7 | +0.05 | -0.03 | `#5A8FD0` | `#BCCBDA` | `#C6D8EC` | `#9FC4FF` | `#8C8FA8` | `#FFE2B8` | `#FFF7EC` |
| meadow_d | 13-16 | 16.0 | +0.02 | +0.05 | `#8CB6F0` | `#FFD3E2` | `#E7DCF0` | `#9FC4FF` | `#8C8FA8` | `#FFE2B8` | `#FFF7EC` |
| meadow_e | 17-20 | 16.8 | +0.03 | +0.06 | `#9AAEE0` | `#FFD99A` | `#E7E0CC` | `#9FC4FF` | `#8C8FA8` | `#FFE2B8` | `#FFF7EC` |
| candy_a | 1-4 | 17.2 | +0.00 | +0.00 | `#FFB5D8` | `#FFE7F1` | `#FFDDEC` | `#FF9CC8` | `#A48CA8` | `#FFD0E4` | `#FFF0F6` |
| candy_b | 5-8 | 16.9 | -0.02 | +0.02 | `#9FE3D8` | `#E4FFF4` | `#F2E9EE` | `#FF9CC8` | `#A48CA8` | `#FFD0E4` | `#FFF0F6` |
| candy_c | 9-12 | 17.8 | +0.03 | +0.00 | `#E6A4C2` | `#FFDFC4` | `#FFD9D6` | `#FF9CC8` | `#A48CA8` | `#FFD0E4` | `#FFF0F6` |
| candy_d | 13-16 | 18.0 | +0.00 | +0.06 | `#FFE08A` | `#FFF6D2` | `#FFE4DD` | `#FF9CC8` | `#A48CA8` | `#FFD0E4` | `#FFF0F6` |
| candy_e | 17-20 | 16.6 | +0.05 | +0.08 | `#D9A8F0` | `#FFD3EC` | `#FFD3EA` | `#FF9CC8` | `#A48CA8` | `#FFD0E4` | `#FFF0F6` |
| crystal_a | 1-4 | 10.5 | +0.00 | +0.00 | `#8CCBFF` | `#E4F4FF` | `#E0F2FF` | `#A9C8FF` | `#9AA8C8` | `#E6F2FF` | `#F2F8FF` |
| crystal_b | 5-8 | 10.8 | +0.00 | +0.02 | `#86C8FF` | `#D6F2F8` | `#DAF1FC` | `#A9C8FF` | `#9AA8C8` | `#E6F2FF` | `#F2F8FF` |
| crystal_c | 9-12 | 11.1 | +0.02 | +0.04 | `#B7B8FF` | `#EEE6FF` | `#E6EBFF` | `#A9C8FF` | `#9AA8C8` | `#E6F2FF` | `#F2F8FF` |
| crystal_d | 13-16 | 9.7 | +0.03 | +0.00 | `#74B4F0` | `#D2E8FA` | `#D8ECFC` | `#A9C8FF` | `#9AA8C8` | `#E6F2FF` | `#F2F8FF` |
| crystal_e | 17-20 | 11.5 | +0.00 | +0.05 | `#A9D4FF` | `#FFF0F4` | `#EEF0FA` | `#A9C8FF` | `#9AA8C8` | `#E6F2FF` | `#F2F8FF` |
| storm_a | 1-4 | 18.6 | +0.00 | +0.00 | `#56627E` | `#9AA8C0` | `#92A1BA` | `#3C4A5C` | `#56627E` | `#B8C8E6` | `#E6F0FF` |
| storm_b | 5-8 | 18.2 | +0.02 | +0.00 | `#5C6470` | `#A8AC96` | `#99A3A5` | `#3C4A5C` | `#56627E` | `#B8C8E6` | `#E6F0FF` |
| storm_c | 9-12 | 18.8 | +0.05 | +0.03 | `#46606A` | `#8FAAB4` | `#8CA2B4` | `#3C4A5C` | `#56627E` | `#B8C8E6` | `#E6F0FF` |
| storm_d | 13-16 | 17.8 | +0.08 | -0.04 | `#454F68` | `#858FA8` | `#8894AE` | `#3C4A5C` | `#56627E` | `#B8C8E6` | `#E6F0FF` |
| storm_e | 17-20 | 19.4 | +0.00 | +0.04 | `#5E6C8C` | `#B2BFD6` | `#9EACC5` | `#3C4A5C` | `#56627E` | `#B8C8E6` | `#E6F0FF` |

Stage-specific tweaks already in the spec stay on top of these: Meadow_18 Lantern Grove ClockTime 16.8 (Cameron's ruling, the same as its area, so only Density +0.06 is added); Candy_13 Toffee Falls ClockTime 17.8; Crystal_09 Aurora Flats saturation +0.08, tint `#E6F4FF`; Crystal_18 ClockTime 9.0, Density +0.08; Storm_18 Eye of the Storm ClockTime 16.5, Density -0.1; Storm_11 rain x1.5.

## 4. Validator

`python3 tools/voxel/palettes/validate.py [-v] [palette ...]` (exit 1 on any error). `--colour "#HEX" --island Candy` checks a candidate creature colour on every ground of an island. It needs only python3 and Pillow and numpy (it builds every def to read the roles it paints with, so new defs are covered automatically). Result at hand-over: 0 errors, 79 warnings (16 HUE passes on Puffmeadow; the rest are species without art and cohesion hue notes).

## 5. Sheets

`python3 tools/voxel/palettes/sheets.py [meadow|candy|draft]` renders the pipeline's own mesh, bake and software renderer. Rows are palettes, columns are GrassTile, CliffEdge, PathTile, Tree, RockCluster, SmallHut, StageGateArch, with a sky swatch (zenith to horizon, fog and ambient chips) per row and the sky as each render's backdrop.
- `assets/kit/previews/palettes_meadow_v2.png` (hub + 10 Puffmeadow)
- `assets/kit/previews/palettes_candy_v2.png` (10 Sugar Shelf)
- `assets/kit/previews/palettes_crystal_v3.png` and `palettes_storm_v4.png` (10 rows each, main and b, with a third chip row for the new roles)

## 6. Self-critique

- Puffmeadow reads as one friendly family, but A, B and C share a lawn value, so v2 pushed identity through canopy, path, rock, roof and sky instead (section 3, R8). The two olive lawns (Sunflower, Golden Crown) are the least pretty; they are the price of keeping the value band.
- Candy lawns are raspberry to plum, dark for a sweet island. They pass readability and the pale props pop, but a lighter candy lawn needs lighter-bodied creatures to be recoloured darker. Spec colours such as Mint Garden's pastel mint lawn were not used for the ground; mint lives in foliage and path.
- Candy area identity (mint, cocoa, lemon) is carried by foliage, rock, soil and roof rather than the lawn, because R8 limits how far the lawn hue may jump between areas.
- Crystal draft: the near-white ground with blue patch noise looks blotchy; the `grass.shade` patches should be lighter for this island (pipeline roles are shared, so a per-palette `grass.shade` override is the fix). Thunderhead draft is gloomy: dark slate lawns with teal and yellow accents. A lighter Thunderhead needs lighter creatures. Both are drafts for Cameron's call.
- The software renderer has one fixed warm sun; judge colour in Studio. Palettes are albedo; check them under the real lighting presets before tuning values.
- Palettes use the pipeline's roles, not the spec's 8 x 8 slot atlas. If the atlas layout of spec 2.3 is adopted, the mapping in section 1 is the contract.

## 7. v3: Glassreach and Thunderhead completed (80 of 80 stages covered)

Every island now has A to E plus b, so stages 1 to 20 of all four islands map to a palette (odd stage = main, even = b). The contracts test fallback can go.

New roles, defined in every palette (validator CORE list): `ice`, `glass`, `cloud`, `cloud_grey`, `cloud_dark`, `scorch`. Island-tuned values:

| Role | Glassreach | Thunderhead |
| --- | --- | --- |
| `leaf_alt` | lilac `#C4B2F0`, shade `#9F90D0`, light `#E6DEFA` (explicit, not derived) | teal `#3FE0D0` |
| `wood` / `bark` | warm stone-brown `#A8927C` / `#62564F` (not violet) | `#7A6656` / dark |
| `metal` / `gold` | `#8FA1B8` / `#EBCB78` | `#6F7C90` / `#D9B038` |
| `window` | cool glass blue `#5C86C8` | lit amber `#F2C84B` |
| `water` | `#7AD3EE` | `#3A9AB8` |
| `ice`, `glass` | per-area ice tint, `glass #7FD0F5`; shade and light explicit | same roles, slate-cool |
| `cloud`, `cloud_grey`, `cloud_dark` | white, pale blue-grey, lilac-grey underside | `#E6ECF5`, `#9CA8BA`, `#5A667E` |
| `snow`, `stone` ramps | explicit cool shade and light | explicit cool shade and light |
| `accent` | per-area (lilac, cyan) with explicit shade and light | always storm yellow `#FFE14D`, shade `#E0B826`, light `#FFF0A0`; `accent2` is teal `#3FE0D0` in all five areas |
| `scorch` | `#4A4652` | `#34303A` |

Shades for these two islands use a cool path (`palkit.shade(warm=False)`): no orange nudge or saturation boost, so slate and ice do not turn brown or purple.

b variants: Glassreach shifts hue by 5 degrees and boosts grass saturation by 1.6 with no lightness change, because creatures need ground at L* 93.5 or more and the near-white lawn has no lightness room to spare. Thunderhead shifts hue by 4 degrees and lightness by -0.02 (5 degrees tripped the 6 degree limit through 8-bit rounding on very dark colours). Only grass is affected by the saturation boost; leaf takes hue and lightness only.

The validator now walks every `tools/voxel/defs/**` folder (nature, decor, structures, crystal, storm, hub, candy and so on), builds every variant and checks the 22 role names they paint (65 role variants) exist in every palette. Result: 0 errors, 202 warnings (species without art, HUE passes, cohesion notes). New rule R11 checks the lilac ramp, non-violet wood, ice and glass ramps, storm yellow accent, cloud steps and dark scorch.

Honest critique of v3:
- The b variants of Glassreach and Thunderhead are weak: a b row reads almost the same as its main row on the sheets. The readability limits leave no room (near-white lawns, near-black lawns). Difference is carried by hue and saturation only.
- Thunderhead was gloomy at L* 20 to 26; fixed in section 9.
- `glass` is a plain colour role, not a Glass material; hero crystals wanting transparency need a material override by the modeller.
- Legacy proof palettes `crystal` and `storm` lack the new roles. Defs whose `islands` list names them must switch to `crystal_a` .. and `storm_a` .. names.

## 8. v3.1: sweets roles and calmer candy lawns (candy kit request)

New roles in every palette (identical on all islands so the all-roles rule holds; only the candy defs paint them): `choc` `#5C3624` (explicit `choc.light` `#8E5A3C`, milk chocolate), `sky` opaque periwinkle `#8FA0F0` (explicit shade `#7684CC`, light `#C4CFFF`), `berry` `#C8284F`, `orange` `#FF9A3C`, and jelly tints `jelly` `#FF6F9C`, `jelly_lime` `#8BE06A`, `jelly_blue` `#62AEF5` (material Glass, transparency 0.25).

Water overrides: `candy_c` (and `candy_cb`) is a chocolate river `#6B3B26`, Glass at transparency 0.1; `candy_d` (and `candy_db`) is pastel lemonade `#FFF08A`, Glass 0.35. The validator allows these two water lightness bands only for those palettes.

Candy lawns: the generic grass ramp (x0.80 and x1.25 lightness) made the GrassTile patches and tufts loud on saturated candy greens, pinks and purples. Candy palettes now carry explicit `grass.shade` (lightness x0.92) and `grass.light` (x1.07), both 15 percent less saturated, recorded as ramp overrides, and per-voxel jitter is 0.03 instead of 0.05. Grass base colour and the L* band are unchanged, so creature readability is unchanged. The patch and tuft thresholds live in the shared `GrassTile` def (toolsmith), so any further calming there is a request to the toolsmith.

The validator loader now puts each def's folder on `sys.path` so defs that import sibling helpers (`_helpers_candy`) build. Landmark defs still cannot be built by the generic loader (no `size` in META); their roles are not covered by the all-roles check. Sheet: `palettes_candy_v3.png` has a fourth chip row for the sweets roles.

## 9. v4: brighter Thunderhead, strict readability everywhere (approved by Cameron, 11 Dec 2026)

- Storm lawns are now L* 46 (A, B, C), 45 (D) and 47 (E), with b variants 2 to 4 L* lower (42 to 45). The cap is 48 because Stormmane (L* 63.3) needs a gap of 15. Lawns carry more chroma now (16 to 28) so they read as dramatic slate, olive, teal, indigo and plum rather than near-black. Soil is L* 31 and rock 22 to 27 so they stay darker than the lawn, and canopies are lifted to L* 59 to 68 to keep a gap of at least 8 from the grass.
- Storm `grass.shade` and `grass.light` use the same gentle ramp as candy (lightness x0.92 and x1.07, 15 percent less saturated), so the speckle never approaches a creature's tone. R2 storm grass band is 40 to 50.
- `creatures_ref.json` now has 34 species: the 17 new ones plus the v2 colours (Mudlet `#FFCAD3`, Emberbrush `#C1461B`, Voltstripe `#9FB0C9`, Nimbusneck `#A6BCD6`, Thunderpaw `#93AACB`). The base for the four value fixes is the atlas median reported in `NEW_SPECIES.md`; shade and light come from the recolour configs.
- The hue-pass rule is removed: R1 is strict (L* gap of at least 15, no exceptions). Mudlet and Emberbrush now pass strictly everywhere.
- Contact sheets use production defs (`T_Ground_Flat`, `T_Cliff_Straight_H8`, `T_Path_Straight`, `N_Tree_Puff_M`, `N_Rock_M`, `O_OutpostHut`, `G_GateArch`) because the old proof defs were removed from main. The meadow, candy and crystal sheets on disk were rendered with the older proof set and are not regenerated.

