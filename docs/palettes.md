# Palettes (v1)

Owner: Palette and Texture builder. Files: `tools/voxel/palettes/` (JSON palettes, `specs.py`, `generate.py`, `validate.py`, `sheets.py`, `creatures_ref.json`), this doc, and `assets/kit/previews/palettes_*`.

Read with `docs/world_spec.md` 2.3, 2.4 and 2.6, the style sheet and the `splat-voxel-creatures` skill. Palette values are albedo (texture) colours; Roblox lighting at Brightness 2.3 to 3.0 lifts them, which is why the grounds sit mid-value.

## 1. What exists

31 palettes, named `<island>_<area>` with a `b` suffix for the sub-variant:

| Palette | Status |
|---|---|
| `hub` | final |
| `meadow_a` .. `meadow_e`, `meadow_ab` .. `meadow_eb` | final (Puffmeadow, 10) |
| `candy_a` .. `candy_e`, `candy_ab` .. `candy_eb` | final, ready for later (Sugar Shelf, 10) |
| `crystal_a` .. `crystal_e` | draft, base only, no b (Glassreach) |
| `storm_a` .. `storm_e` | draft, base only, no b (Thunderhead) |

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

**R8 Progression.** Consecutive stages must differ (grass dE at least 2, so neighbours never look identical) and not jump (dE at most 18 inside an area, 30 across an area boundary). Meadow steps run 2.8 to 13 inside and across areas, with one 22 step into Golden Crown; Sugar Shelf 4 to 27. Progress is carried by four things moving together: grass hue walks Spring Green to Sunflower yellow-green to Old Oak deep green to Blossom mint to Golden Crown olive-gold; accent chroma rises (meadow 52 to 58); the sky warms from clear blue (stage 1) to golden horizon (stage 20); ClockTime drifts 15.3 to 16.8.
Honest limit: Meadow grounds are held to one value band by R1, so A to C differ mostly in hue, sky, roofs and soil; the sheet shows three similar greens. Differences are larger in D and E.

**R9 Lighting caps.** Per area: ClockTime plus or minus 2.5, Density plus or minus 0.1, Saturation plus or minus 0.1 against the island preset.

**R10 Cohesion (warning).** A role hue should lie within 30 degrees of one of the island's three colours or the area accents, or be a warm neutral (saturation 25 percent or less, or earth tones). Warnings remain on Blossom greens and Candy fizz; they are deliberate hue steps.

### Role colours (main palettes; b variants differ only in grass and leaf)

| Palette | Title | grass | soil | rock | stone | path | leaf | wood | roof | accent | accent2 | status |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| hub | Hub Plaza | `#67B55C` | `#A86F45` | `#B9B2A6` | `#D9D0BC` | `#E9DEC6` | `#429242` | `#B9824A` | `#3DA5FF` | `#FF8FC7` | `#3DA5FF` | final |
| meadow_a | Spring Green | `#69B157` | `#A06A44` | `#B0A89C` | `#C2B8A6` | `#E8D3A0` | `#429242` | `#B9824A` | `#E0764A` | `#FF9F6B` | `#FFD166` | final |
| meadow_b | Sunflower | `#7EB04A` | `#9C683C` | `#C2B49A` | `#C2B8A6` | `#F0D99A` | `#548D30` | `#B9824A` | `#D98F3A` | `#FFD166` | `#FF9F6B` | final |
| meadow_c | Old Oak | `#5DAE61` | `#8E5E3C` | `#9FA29A` | `#C2B8A6` | `#D9C08C` | `#2B8543` | `#B9824A` | `#B95A38` | `#FF8F6B` | `#FFE9A0` | final |
| meadow_d | Blossom | `#57B278` | `#9A6A4A` | `#B3AFA8` | `#C2B8A6` | `#E3D2AE` | `#1C905B` | `#B9824A` | `#D9667A` | `#FFB0A0` | `#FFE9A0` | final |
| meadow_e | Golden Crown | `#87B04F` | `#A5703F` | `#D6CBB5` | `#C2B8A6` | `#FFE6A8` | `#63933B` | `#B9824A` | `#D9A03A` | `#FFD166` | `#FFF3B0` | final |
| candy_a | Sprinkle Shore | `#DD5885` | `#E3B07A` | `#FFF1A8` | `#FFF1D6` | `#FFF1D6` | `#F8A2C9` | `#F2C58A` | `#FF8FC7` | `#8FF0D0` | `#9AD8FF` | final |
| candy_b | Mint Garden | `#D0599C` | `#EBC08C` | `#FFE2B8` | `#FFF1D6` | `#FFF5DE` | `#A4F2D2` | `#F2C58A` | `#FF8FC7` | `#FF8FC7` | `#FFF1A8` | final |
| candy_c | Cocoa | `#C25B71` | `#D9A47A` | `#C99070` | `#FFF1D6` | `#FFE2B8` | `#FBA0C9` | `#C98A5A` | `#8A5A44` | `#8FF0D0` | `#FFF1A8` | final |
| candy_d | Lemon Fizz | `#C464B0` | `#F0C27E` | `#FFE9C9` | `#FFF1D6` | `#FFF5DF` | `#91F6CD` | `#F2C58A` | `#FFD36E` | `#FF8FC7` | `#9AD8FF` | final |
| candy_e | Sugarloaf | `#A16FC5` | `#D9A47A` | `#FFF1D6` | `#FFF1D6` | `#FFF1D6` | `#A4F2D7` | `#F2C58A` | `#FF8FC7` | `#FFF1A8` | `#F5F5F5` | final |
| crystal_a | Frostgate | `#EEF6FF` | `#8FB3D9` | `#7F9FC8` | `#CDDDF0` | `#C6D8EE` | `#6EBCF0` | `#8C80B5` | `#9680E0` | `#C9B6FF` | `#F5F5F5` | draft |
| crystal_b | Glint Pools | `#E8F3FF` | `#7FB0E0` | `#7298C4` | `#CDDDF0` | `#C0D4EA` | `#5BB4F2` | `#8C80B5` | `#9680E0` | `#9AD8FF` | `#C9B6FF` | draft |
| crystal_c | Lilac Ice | `#F1ECFF` | `#A89AD8` | `#8E80C0` | `#CDDDF0` | `#D6CCF2` | `#B6A4F0` | `#8C80B5` | `#9680E0` | `#9AD8FF` | `#F5F5F5` | draft |
| crystal_d | Mirror Deep | `#E6F0FC` | `#6F9ED4` | `#5D7FA6` | `#CDDDF0` | `#BBCFE6` | `#4FA6E6` | `#8C80B5` | `#9680E0` | `#A98FF5` | `#9AD8FF` | draft |
| crystal_e | Glass Crown | `#EEF6FF` | `#9CC4EA` | `#8CA3C8` | `#CDDDF0` | `#CFDDF1` | `#BCA8F2` | `#8C80B5` | `#9680E0` | `#9AD8FF` | `#F5F5F5` | draft |
| storm_a | Squall | `#2F3C50` | `#4A5870` | `#333F52` | `#7D8B9C` | `#8C9AAE` | `#3E8C7E` | `#7A6656` | `#3C4A5C` | `#3FE0D0` | `#FFE14D` | draft |
| storm_b | Rod Fields | `#2C3A4E` | `#4A5870` | `#323F54` | `#7D8B9C` | `#98A6B8` | `#2FB3A6` | `#7A6656` | `#3C4A5C` | `#FFE14D` | `#3FE0D0` | draft |
| storm_c | Static Marsh | `#2A3C46` | `#456070` | `#2F4250` | `#7D8B9C` | `#7E909C` | `#3FC8BC` | `#7A6656` | `#3C4A5C` | `#9CF5EC` | `#FFE14D` | draft |
| storm_d | Downpour | `#2E384A` | `#4C566C` | `#313A4C` | `#7D8B9C` | `#8A93A8` | `#4F8F9C` | `#7A6656` | `#3C4A5C` | `#FFE14D` | `#9CF5EC` | draft |
| storm_e | Thunder Anvil | `#313E54` | `#4A5870` | `#2C3649` | `#7D8B9C` | `#A7B3C6` | `#3E8C7E` | `#7A6656` | `#3C4A5C` | `#FFE14D` | `#3FE0D0` | draft |

### b sub-variants (grass and leaf)

| Palette | grass | leaf | grass L* | shift from main |
|---|---|---|---|---|
| meadow_ab | `#6BAD50` | `#458B3F` | 64.6 (main 65.9) | -5.4 deg, -0.022 lightness |
| meadow_bb | `#71A947` | `#48852D` | 63.6 (main 66.5) | +4.9 deg, -0.02 lightness |
| meadow_cb | `#64B16C` | `#2D8D4C` | 65.9 (main 64.5) | +3.3 deg, +0.02 lightness |
| meadow_db | `#50AF69` | `#1A874B` | 64.5 (main 65.9) | -6.0 deg, -0.02 lightness |
| meadow_eb | `#89A94C` | `#658C38` | 65.1 (main 67.1) | -4.7 deg, -0.02 lightness |
| candy_ab | `#DF6096` | `#F9ABD5` | 58.3 (main 56.1) | -5.2 deg, +0.02 lightness |
| candy_bb | `#CE518D` | `#9BF1D5` | 52.9 (main 55.0) | +5.0 deg, -0.02 lightness |
| candy_cb | `#BF5474` | `#FB96CC` | 50.3 (main 52.0) | -5.1 deg, -0.02 lightness |
| candy_db | `#C15DB5` | `#88F5C0` | 54.6 (main 56.1) | -5.3 deg, -0.02 lightness |
| candy_eb | `#9568C2` | `#9BF1CC` | 52.0 (main 55.0) | -4.9 deg, -0.02 lightness |

### Lighting brief

Values are the area on top of the island preset in world_spec 2.6. Ambient owner: `clockTime` is the absolute ClockTime; the other columns are the colours and deltas to apply. `skyTop` and `skyHorizon` are the zenith and horizon of the skybox gradient (the swatches on the sheets); `fog` is the Atmosphere.Color to use at ground level (horizon sky blended half with the preset's colour).

| Palette | Stages | ClockTime | Density delta | Saturation delta | Sky top | Sky horizon | Atmosphere.Color (fog) | Atmosphere.Decay | OutdoorAmbient | ColorShift_Top | Tint |
|---|---|---|---|---|---|---|---|---|---|---|---|
| hub | hub | 15.3 | +0.00 | +0.00 | `#5DB4FF` | `#D3ECFF` | `#D1E9FF` | `#9FC4FF` | `#8C8FA8` | `#FFE2B8` | `#FFF7EC` |
| meadow_a | 1-4 | 15.3 | +0.00 | +0.00 | `#5DB4FF` | `#D3ECFF` | `#D1E9FF` | `#9FC4FF` | `#8C8FA8` | `#FFE2B8` | `#FFF7EC` |
| meadow_b | 5-8 | 15.7 | -0.02 | +0.03 | `#62B2F5` | `#FFEBC4` | `#E7E8E2` | `#9FC4FF` | `#8C8FA8` | `#FFE2B8` | `#FFF7EC` |
| meadow_c | 9-12 | 14.8 | +0.04 | -0.02 | `#5A9BE0` | `#C9DDF0` | `#CCE2F8` | `#9FC4FF` | `#8C8FA8` | `#FFE2B8` | `#FFF7EC` |
| meadow_d | 13-16 | 16.0 | +0.02 | +0.05 | `#7FB8F5` | `#FFD9E2` | `#E7E0F0` | `#9FC4FF` | `#8C8FA8` | `#FFE2B8` | `#FFF7EC` |
| meadow_e | 17-20 | 16.8 | +0.03 | +0.06 | `#8FB0E8` | `#FFE2B0` | `#E7E4D8` | `#9FC4FF` | `#8C8FA8` | `#FFE2B8` | `#FFF7EC` |
| candy_a | 1-4 | 17.2 | +0.00 | +0.00 | `#FFB5D8` | `#FFE7F1` | `#FFDDEC` | `#FF9CC8` | `#A48CA8` | `#FFD0E4` | `#FFF0F6` |
| candy_b | 5-8 | 16.9 | -0.02 | +0.02 | `#9FE3D8` | `#E4FFF4` | `#F2E9EE` | `#FF9CC8` | `#A48CA8` | `#FFD0E4` | `#FFF0F6` |
| candy_c | 9-12 | 17.8 | +0.03 | +0.00 | `#E6A4C2` | `#FFDFC4` | `#FFD9D6` | `#FF9CC8` | `#A48CA8` | `#FFD0E4` | `#FFF0F6` |
| candy_d | 13-16 | 18.0 | +0.00 | +0.06 | `#FFE08A` | `#FFF6D2` | `#FFE4DD` | `#FF9CC8` | `#A48CA8` | `#FFD0E4` | `#FFF0F6` |
| candy_e | 17-20 | 16.6 | +0.05 | +0.08 | `#D9A8F0` | `#FFD3EC` | `#FFD3EA` | `#FF9CC8` | `#A48CA8` | `#FFD0E4` | `#FFF0F6` |
| crystal_a | 1-4 | 10.5 | +0.00 | +0.00 | `#8CCBFF` | `#E4F4FF` | `#E0F2FF` | `#A9C8FF` | `#9AA8C8` | `#E6F2FF` | `#F2F8FF` |
| crystal_b | 5-8 | 10.8 | +0.00 | +0.02 | `#86C8FF` | `#DDF2FF` | `#DDF1FF` | `#A9C8FF` | `#9AA8C8` | `#E6F2FF` | `#F2F8FF` |
| crystal_c | 9-12 | 11.1 | +0.02 | +0.04 | `#B7B8FF` | `#EEE6FF` | `#E6EBFF` | `#A9C8FF` | `#9AA8C8` | `#E6F2FF` | `#F2F8FF` |
| crystal_d | 13-16 | 9.7 | +0.03 | +0.00 | `#74B4F0` | `#D2E8FA` | `#D8ECFC` | `#A9C8FF` | `#9AA8C8` | `#E6F2FF` | `#F2F8FF` |
| crystal_e | 17-20 | 11.5 | +0.00 | +0.05 | `#A9D4FF` | `#F0F8FF` | `#E6F4FF` | `#A9C8FF` | `#9AA8C8` | `#E6F2FF` | `#F2F8FF` |
| storm_a | 1-4 | 18.6 | +0.00 | +0.00 | `#56627E` | `#9AA8C0` | `#92A1BA` | `#3C4A5C` | `#56627E` | `#B8C8E6` | `#E6F0FF` |
| storm_b | 5-8 | 18.2 | +0.02 | +0.00 | `#4F5C78` | `#94A2BC` | `#8F9EB8` | `#3C4A5C` | `#56627E` | `#B8C8E6` | `#E6F0FF` |
| storm_c | 9-12 | 18.8 | +0.05 | +0.03 | `#46606A` | `#8FAAB4` | `#8CA2B4` | `#3C4A5C` | `#56627E` | `#B8C8E6` | `#E6F0FF` |
| storm_d | 13-16 | 17.8 | +0.08 | -0.04 | `#454F68` | `#858FA8` | `#8894AE` | `#3C4A5C` | `#56627E` | `#B8C8E6` | `#E6F0FF` |
| storm_e | 17-20 | 19.4 | +0.00 | +0.04 | `#5E6C8C` | `#B2BFD6` | `#9EACC5` | `#3C4A5C` | `#56627E` | `#B8C8E6` | `#E6F0FF` |

Stage-specific tweaks already in the spec stay on top of these: Meadow_18 Lantern Grove ClockTime 18.2 and Density +0.06; Candy_13 Toffee Falls ClockTime 17.8; Crystal_09 Aurora Flats saturation +0.08, tint `#E6F4FF`; Crystal_18 ClockTime 9.0, Density +0.08; Storm_18 Eye of the Storm ClockTime 16.5, Density -0.1; Storm_11 rain x1.5.

Flag for the Ambient owner: Meadow_E sets ClockTime 16.8 (+1.5). Lantern Grove at 18.2 is then +1.4 on its area, but +2.9 against the island preset, over the 2.5 cap in spec 2.6. The spec example is inconsistent with its own cap; the palette side keeps within the cap and leaves the decision to the orchestrator.

## 4. Validator

`python3 tools/voxel/palettes/validate.py [-v] [palette ...]` (exit 1 on any error). `--colour "#HEX" --island Candy` checks a candidate creature colour on every ground of an island. It needs only python3 and Pillow and numpy (it builds every def to read the roles it paints with, so new defs are covered automatically). Result at hand-over: 0 errors, 55 warnings (16 HUE passes on Puffmeadow; the rest are species without art and cohesion hue notes).

## 5. Sheets

`python3 tools/voxel/palettes/sheets.py [meadow|candy|draft]` renders the pipeline's own mesh, bake and software renderer. Rows are palettes, columns are GrassTile, CliffEdge, PathTile, Tree, RockCluster, SmallHut, StageGateArch, with a sky swatch (zenith to horizon, fog and ambient chips) per row and the sky as each render's backdrop.
- `assets/kit/previews/palettes_meadow_v1.png` (hub + 10 Puffmeadow)
- `assets/kit/previews/palettes_candy_v1.png` (10 Sugar Shelf)
- `assets/kit/previews/palettes_draft_v1.png` (5 Glassreach, 5 Thunderhead, drafts)

## 6. Self-critique

- Puffmeadow reads as one friendly family, but A, B and C are close on the lawn; the difference is in the sky, tree greens, roofs and soil. Pushing grounds apart in value would break creature readability (R1), so the real lever for variety is props and accents.
- Candy lawns are raspberry to plum, dark for a sweet island. They pass readability and the pale props pop, but a lighter candy lawn needs lighter-bodied creatures to be recoloured darker. Spec colours such as Mint Garden's pastel mint lawn were not used for the ground; mint lives in foliage and path.
- Candy area identity (mint, cocoa, lemon) is carried by foliage, rock, soil and roof rather than the lawn, because R8 limits how far the lawn hue may jump between areas.
- Crystal draft: the near-white ground with blue patch noise looks blotchy; the `grass.shade` patches should be lighter for this island (pipeline roles are shared, so a per-palette `grass.shade` override is the fix). Thunderhead draft is gloomy: dark slate lawns with teal and yellow accents. A lighter Thunderhead needs lighter creatures. Both are drafts for Cameron's call.
- The software renderer has one fixed warm sun; judge colour in Studio. Palettes are albedo; check them under the real lighting presets before tuning values.
- Palettes use the pipeline's roles, not the spec's 8 x 8 slot atlas. If the atlas layout of spec 2.3 is adopted, the mapping in section 1 is the contract.
