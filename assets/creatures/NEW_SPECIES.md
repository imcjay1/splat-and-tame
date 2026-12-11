# New species for the 80-stage world (11 Dec 2026)

Owner: Art lead (creature art). Covers the 17 species in world spec 4.3, the Mudlet v2 lift, and the approved value fixes for Emberbrush, Voltstripe, Nimbusneck and Thunderpaw. All are recolours of the licensed voxel pack.

Status:
- Cameron approved all 17 species and Mudlet v2 on 11 Dec 2026. The orchestrator uploaded those 18 atlases and built them into `ReplicatedStorage.CreatureModels` (place v65).
- The four value fixes (Emberbrush, Voltstripe, Nimbusneck, Thunderpaw v2) are approved; their atlases are ready to upload.
- No previews are in git (the repo is public). The contact sheets and the before/after sheet stay on the Mac in `art-direction/renders_local/_sheets/`.

Build scripts (configs only, no pack data):
- `assets/art-direction/tools/creatures_new_species.py`. Run it in Blender after `turntable.py`, `addons.py` and the three `creatures_*.py` files; see its docstring. It never calls `purge_all()` and restores the active scene, because the live Blender is shared with other agents.
- `assets/art-direction/tools/atlas_value_remap.py`, for the Emberbrush and Voltstripe v2 atlases (see "Approved value fixes").

## Files on the Mac (git-ignored, never pushed)

Root: `/Users/cam77/Documents/Roblox/SplatAndTame/assets/`

| What | Path |
| --- | --- |
| Recoloured Base atlas (upload this) | `creatures/ours/<Id>/<Id>_Base.png` |
| Add-on parts and template scale | `creatures/ours/<Id>/<Id>_roblox.json` |
| Blender scene copy | `creatures/ours/<Id>/<Id>.blend` |
| Turntable frames, hero, per-creature sheet (1024 px) | `art-direction/renders_local/<Id>/<Id>_turn_0..7.png`, `_hero.png`, `_sheet.png` |
| Island contact sheets, before/after sheet and their scripts | `art-direction/renders_local/_sheets/` (`new_species_<island>_v1.png`, `recolours_v2.png`) |
| Mudlet v2 | `creatures/ours/Mudlet/v2/Mudlet_Base.png`, `Mudlet_roblox.json`, `Mudlet_v2.blend` |
| Mudlet v1 backup (unchanged originals) | `creatures/ours/Mudlet_v1_backup/` |
| Value-fix v2s | `creatures/ours/<Id>/v2/<Id>_Base.png` and `<Id>_roblox.json` for Emberbrush, Voltstripe, Nimbusneck and Thunderpaw |

No FBX was exported: the Roblox route clones the pack template and swaps the atlas, so it is not needed, and the old `finish()` export deletes every action in the shared Blender session.

## The add-on JSON (same format as the existing species)

Each `<Id>_roblox.json` has `id`, `templateAnimal`, `textureFile`, `scaleVsBlender`, `voxelStuds`, `parts` (name, parentPart, offset, size, colour, material, plus `note` or `motion` text for animated parts) and these new fields:
- `templateHeightStuds` and `templateGameScale`: from `_pack_docs/animals.csv`.
- `targetTemplateHeightStuds`: Common 3.4, Uncommon 3.8, Rare 4.0, Epic 5.0, Legendary 5.4. Times `Rarities.scale`, this gives 3.4 to 8.1 studs in the world (spec 4.3 asks for 3 to 8).
- `suggestedTemplateScale`: the `GetScale()` to give the template. Weld the parts at the default scale (the offsets assume it), then `ScaleTo(suggestedTemplateScale)`. Without this, the Deep Blue templates are 17 to 47 studs tall.
- `brief`, `island`, `rarity`; Legendaries also carry `aura` and `trail` text.

`scaleVsBlender` is the CSV `game_scale`. Some older JSONs use a different value (for example Rhino 1.5 against 1.81 in the CSV, and Lion 1.4 against 3.103). The orchestrator should check those offsets against the templates in Studio.

## Index and shop icons

These are made the same way as the existing icons (`icons.py` and `icons_post.py`): a transparent hero render, 512 x 512, a 6 px ink outline (`#1B1B2F`), plus a black locked silhouette. Thunderback gets the storm-yellow accent rim, and the v2s keep the rims that Thunderpaw and Voltstripe already had. One icon serves the Index, toasts, the reveal card and the shop, as in `Config/Icons.luau`.

The icons are pack-derived, so they stay on the Mac and are never committed.
- New species: `creatures/ours/<Id>/<Id>_Icon.png`, with copies at `creatures/icons_local/Icon_<Id>.png` and `Icon_<Id>_Locked.png`.
- v2 value fixes: `creatures/ours/<Id>/v2/<Id>_Icon.png` for Emberbrush, Voltstripe, Nimbusneck and Thunderpaw, with copies at `creatures/icons_local/Icon_<Id>V2.png`.
- Contact sheets: `creatures/icons_local/contact_sheet_new_64.png` and `contact_sheet_new_160.png`.

Scripts:
- Rendered by `icon_raw_new()` in `creatures_new_species.py`, which rebuilds each species from its config because the saved `.blend` copies hold the whole shared session. Rebuilds are deterministic: a rebuilt atlas is pixel-identical to the uploaded one (checked).
- Outlined by `assets/art-direction/tools/icons_post_new.py`.

## Readability (palettes.md R1)

The gap is the L* difference between the body base and the lawn (`grass`) of every stage the species spawns on, using the stage tables and the palette mapping. 15 is needed. Every new species passes with at least 21.7. Numbers come from `tools/voxel/palettes/validate.py` and `palkit`.

| Id | Island | Body base | L* | Stages | Lawn L* | Lowest gap | Result |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Hopsprout | Meadow | `#E4F59A` | 93.5 | 4-16 | 64.1-66.5 | 27.0 | PASS |
| Pebblit | Meadow | `#6E625A` | 42.4 | 11-20 | 64.1-67.2 | 21.7 | PASS (dark) |
| Burrowpup | Meadow | `#F6E7C8` | 92.1 | 7-20 | 64.1-67.2 | 24.9 | PASS |
| Mossloth | Meadow | `#EDE0C6` | 89.6 | 9-20 | 64.1-67.2 | 22.4 | PASS |
| Bloomtrunk | Meadow | `#FBEFE2` | 95.0 | 12-20 | 64.1-67.2 | 27.9 | PASS |
| Mudlet v2 | Meadow | `#FFCAD3` | 86.1 | 2-14 | 64.1-66.5 | 19.6 | PASS (v1: 9.8, HUE only) |
| Jellybob | Candy | `#FFC2DD` | 84.5 | 6-20 | 50.7-57.1 | 27.4 | PASS |
| Mallowseal | Candy | `#FFF0D8` | 95.4 | 7-20 | 50.7-57.1 | 38.3 | PASS |
| Swirlpus | Candy | `#A6F2D8` | 90.1 | 11-20 | 50.7-55.9 | 34.2 | PASS |
| Sugarsphinx | Candy | `#F2C98A` | 83.2 | 12-20 | 50.7-55.9 | 27.2 | PASS |
| Glintpip | Crystal | `#6FB4EE` | 71.0 | 1-12 | 94.0-96.4 | 23.0 | PASS |
| Spiralshell | Crystal | `#B9A4F0` | 71.7 | 8-20 | 93.5-96.4 | 21.9 | PASS |
| Lanternfin | Crystal | `#6F8FE8` | 60.6 | 10-20 | 93.5-96.4 | 32.9 | PASS |
| Geodeback | Crystal | `#8C80B5` | 56.4 | 12-20 | 93.5-96.4 | 37.1 | PASS |
| Zapwing | Storm | `#BFEFF2` | 91.3 | 1-12 | 20.4-25.1 | 66.2 | PASS |
| Rumblecrab | Storm | `#B4C5DA` | 78.9 | 6-20 | 20.4-26.1 | 52.7 | PASS |
| Gustfin | Storm | `#C8D8EA` | 85.7 | 9-20 | 20.4-26.1 | 59.5 | PASS |
| Thunderback | Storm | `#AFC0D8` | 77.1 | 12-20 | 20.4-26.1 | 51.0 | PASS |

Shade colours (undersides and backs) sit closer to the lawn: Mossloth's shade is only 4.9 L* from the lawn and Hopsprout's 13.4. Both read in the renders because the base and light tones carry the silhouette.

Request to the palette owner: add these base, shade and light values to `tools/voxel/palettes/creatures_ref.json` (I do not own that file), so the R1 warnings for "species without art" become real checks.

## Per species

Colour lists are base / shade / light. The paint dab grows with rarity as in the style sheet.

### Puffmeadow

**Hopsprout** (Common, TreeFrog, Walk hopper, pet trait Speed)
- Brief: pale spring-lime tree frog riding a little cloud tuft, with a two-leaf sprout on its crown.
- Sky-island feature: the pack's leaf seat repainted as a cloud tuft.
- Colours: body `#E4F59A` / `#B2D266` / `#F7FCD6`; throat cream `#FFF3D0`; cloud seat `#D8EAFF` / `#A3C0E6` / `#F6FAFF`; toes and dab peach `#FF9F6B`.
- Add-ons (4 parts): SproutStem, SproutLeafL and SproutLeafR on Head (SmoothPlastic greens), plus a 2x2 dab. Suggested template scale 1.79.

**Pebblit** (Common, Gecko, Walk, Luck)
- Brief: small pebble-brown gecko with moss-green speckles and a cloud puff on its head where the pack had a flower. It is the only dark Meadow creature, so it reads below the lawn rather than above it and adds value variety.
- Colours: body `#6E625A` / `#4C433E` / `#A89C90`; legs `#5E544D`; speckles `#8FD67F`; cloud puff `#E3EEFB`; a pale eye ring `#E2D8CC`, so the navy eyes read on the dark body.
- Add-ons (1 part): yellow `#FFD166` dab on the back. Scale 1.89.

**Burrowpup** (Uncommon, GuardDog, Walk, Luck)
- Brief: cream pup with earthy brown patches (the Uncommon pattern) and a sky-blue cloud scarf. It inverts the pack dog's brown-on-cream.
- Colours: body `#F6E7C8` / `#D9C29A` / `#FFF8EA`; patches and ears `#9A6644` / `#74492F` / `#C08A62`; scarf `#9AD8FF` / `#5DAEE6` / `#DDF2FF`.
- Add-ons (2 parts): dab with drip. "Digs when idle" is an animation note for Creatures; the pack has an Eat clip to reuse. Scale 1.64.

**Mossloth** (Rare, Sloth, Walk, Coins)
- Brief: oat-cream sloth in a moss cap, with moss growing on its back and arms. Its claws glow like fireflies (the Rare trim).
- Colours: body `#EDE0C6` / `#C4AE88` / `#FBF4E6`; face `#FFF2DA` with the mask shaded `#9C7A58`; moss `#4C9A44` / `#2F6E30` / `#7CC46A`; claw glow `#FFE06A` (Neon).
- Add-ons (8 parts): ClawGlowL_1-3 and ClawGlowR_1-3 (Neon), plus a dab. Scale 1.43.

**Bloomtrunk** (Legendary, Elephant, Walk, Coins)
- Brief: blossom-cream elephant with pink petal wings and a cloud halo. Glowing blossoms grow along the trunk and ears. Petal aura and trail.
- Colours: body `#FBEFE2` / `#DDC4B0` / `#FFFAF2`; wings `#FFC6D9` / `#F08DB0` / `#FFE8F0`; ears and accents `#FF9DB8`; halo `#CFE2FA` / `#8FAEDA` / `#F4F9FF`.
- Add-ons (9 parts): Blossom1-7 (Neon `#FF9DB8` and `#FFF1A0`, open and close in a 2.4 s cycle) and a Neon dab. The `aura` and `trail` JSON fields describe a petal haze PointLight with 10 orbiting petal motes, and petals dropping at each step. Scale 0.96.

### Sugar Shelf

**Jellybob** (Common, Jellyfish, Hover, Luck)
- Brief: bubblegum jelly bell with mint sprinkle streaks and lemon-cream ribbon tentacles. It bobs as it hovers.
- Face: the pack's angry yellow eyes are repainted as round navy eyes with glints, and the fangs under the rim as pale-pink icing drips.
- Colours: bell `#FFC2DD` / `#EE8FBA` / `#FFE6F1`; streaks `#9FF2D8`; tentacles `#FFF0BE` / `#EACF86` / `#FFFAE2`; drips `#FFD6EA`.
- Add-ons (1 part): mint dab. Scale 0.45 (the template is 23 studs).

**Mallowseal** (Uncommon, Seal, Walk, Paint)
- Brief: vanilla marshmallow seal twisted with pink candy stripes (the Uncommon pattern), with mint flippers and a pink icing cap that drips down its forehead.
- Colours: body `#FFF0D8` / `#E8CFA8` / `#FFFAF0`; stripes `#FFB8D8`; icing `#FF9CCB`; flippers `#A8F2DA` / `#6FD3B5` / `#D6FFF0`.
- Add-ons (2 parts): mint dab with drip on the back. Scale 2.71.

**Swirlpus** (Rare, Octopus, Hover, Luck)
- Brief: mint octopus with candy-cane tentacles glowing pink at the tips (the Rare trim). It wears a whipped-cream crown topped with a cherry, replacing the pack's gold crown and rainbow arms.
- Colours: body `#A6F2D8` / `#6CD3B4` / `#DAFFF0`; arm stripes `#FF9CCB` and `#FFF4E2`; cream crown `#FFF4E2`; cherry `#FF4F7A`; tip glow `#FF4FA8` (Neon).
- Add-ons (18 parts): TentTip1-8 boxes (Neon), Cherry, CherryStalk and a dab. Scale 0.57.

**Sugarsphinx** (Legendary, SandSphinx, Walk, Coins)
- Brief: caramel sphinx in a pink-and-vanilla icing headdress with dripping edges and glowing mint sugar gems. Sugar-sparkle aura and trail.
- Colours: body `#F2C98A` / `#D49A55` / `#FFE6BE`; headdress `#FFF2E4` banded `#FF9CCB`; charm `#8FF0D0`.
- Add-ons (14 parts): SugarGem1-4 (Neon), IcingDrip1-6 and a Neon dab. The `aura` and `trail` fields describe sugar crystals orbiting the body and a sprinkle ring at each step. Scale 1.08.

### Glassreach

**Glintpip** (Common, Penguin, Walk, Coins). Glassreach's first Common.
- Brief: ice-blue penguin with a frost-white face mask and belly, and a lilac scarf pinned with a cyan glint (the paint dab).
- Colours: body `#6FB4EE` / `#3F82C8` / `#EAF4FF`; scarf and beak `#C9B6FF` / `#9680E0` / `#E6DCFF`; feet `#9AD8FF`; glint `#7FE6FF`.
- Add-ons (1 part). Scale 2.0.

**Spiralshell** (Common, Nautilus, Hover, Luck)
- Brief: lilac ice-shell nautilus with frost-white studs and pale aqua tentacles. The pack's slit eyes are repainted as round navy eyes.
- Colours: shell `#B9A4F0` / `#8A72D8` / `#E2D8FF`; head and tentacles `#9FDCF8` / `#62AEDE` / `#D4F2FF`; studs `#EAF6FF`.
- Add-ons (1 part). Scale 0.43.

**Lanternfin** (Rare, Anglerfish, Hover, Reach)
- Brief: periwinkle sky-angler with lilac fins and tail, ice-shard dorsal spines, and a glowing crystal lantern lure (the Rare trim). The teeth are painted flat into the jaw colour.
- Colours: body `#6F8FE8` / `#4A62C0` / `#B4C6FF`; fins `#C9B6FF`; spines `#9AD8FF`; lantern `#D8FAFF` with a Neon core `#BFF6FF`.
- Add-ons (3 parts): LanternGlow (Neon, inside the star-shaped lure) and a dab. Scale 0.98.

**Geodeback** (Epic, GiantIsopod, Walk, Paint)
- Brief: lilac-stone sky isopod whose back splits into pink and lilac geodes that pulse (the Epic animated part). The face is repainted friendly, without brows or teeth.
- Colours: plates `#8C80B5` / `#5F558A` / `#BDB3DE`; legs `#6F64A0`; geodes `#E98AE0` / `#B65AB8` / `#FFC8F4`; tip glow `#FFB0EE`.
- Add-ons (7 parts): GeodeTip_1-4 (Neon; the motion text is in `note`: pulse 1 to 1.7 brightness over 1.8 s, staggered) and a dab. Scale 0.93.

### Thunderhead (light bodies)

**Zapwing** (Common, Meganeura, Fly, Speed)
- Brief: pale storm-teal dragonfly with cloud-white wings veined in electric yellow. The pack's red eyes are now navy with glints.
- Colours: body `#BFEFF2` / `#7FC9D6` / `#E8FDFF`; wings `#EEF3FA` with yellow `#FFD23A` veins; legs `#8AA0BA`.
- Add-ons (1 part). Scale 1.10.

**Rumblecrab** (Common, Crab, Walk, Coins)
- Brief: pale storm-slate crab with teal claws, carrying storm-cloud wisps with yellow tips on its back (the pack's kelp garden repainted).
- Colours: shell `#B4C5DA` / `#7A90AE` / `#DCE6F2`; claws `#3FE0D0` / `#22B0A5` / `#9CF5EC`; wisps `#E6ECF5`; tips `#FFE14D`.
- Add-ons (1 part). Scale 0.48.

**Gustfin** (Uncommon, Barracuda, Fly, Reach)
- Brief: sky-silver barracuda streaked with teal wind lines (the Uncommon pattern), with teal fins and a teal wind-sock pennant.
- Changes from the pack's pirate look: the eyepatch, the skull on the flag and the printed teeth are painted out, and the bandana becomes a teal band.
- Colours: body `#C8D8EA` / `#8FA6C4` / `#EEF4FB`; teal `#3FE0D0`.
- Add-ons (2 parts). Scale 0.78.

**Thunderback** (Epic, Silverback, Walk, Coins)
- Brief: light storm-silver gorilla with slate hands and a thundercloud cap. Yellow lightning crackles down its sloped back (the Epic animated part).
- Colours: body `#AFC0D8` / `#7A8EAE` / `#DCE6F2`; hands `#5B6E86`; cloud `#E6ECF5` / `#9CA8BA`; bolts `#FFE14D` (Neon).
- Add-ons (13 parts): BackBoltL_1-5 and BackBoltR_1-5 (Neon, strobe motion text) and a dab. Scale 0.91.

## Mudlet fix

- v1 body `#FFA3A8` (L* 76.2) was only 9.8 L* from the lawn on its stages (a HUE pass).
- v2 body is `#FFCAD3` (L* 86.1), with the same piglet and the same moss patches. The patches were deepened to `#5DB35A` / `#3F8A3F` / `#8FD67F` so they still read on the paler pink. The gap is now 19.6: a strict PASS on every stage from 2 to 14.
- The v2 files are in `ours/Mudlet/v2/`, with the id and texture name set to Mudlet. The v1 files in `ours/Mudlet/` were kept. Approved and uploaded.
- The Mudlet lift alone did not make Puffmeadow fully strict. Emberbrush (L* 55) was a hue-only pass on stages 3 to 16, and no single lawn value could clear both Emberbrush and Glimmerhorn (L* 82.6) on stages 5 to 16. That was fixed by darkening Emberbrush (next section).

## Approved value fixes (v2 atlases, add-on parts unchanged)

Approved by Cameron on 11 Dec 2026. Each v2 is atlas-only: its `<Id>_roblox.json` parts are byte-for-byte the same as v1's (checked), so only the TextureID changes. v1 files stay in `ours/<Id>/`.

| Id | v1 body (atlas median) | v2 body (atlas median) | Lawn | Gap v1 to v2 | How it was made |
| --- | --- | --- | --- | --- | --- |
| Emberbrush | `#E4582A`, L* 55.7 | `#C1461B`, L* 46.7 (target `#C4401E`) | Meadow 64.1-66.5 | 8.4 (hue only) to 17.4 PASS | uploaded v1 atlas, red-orange family remapped |
| Voltstripe | `#546984`, L* 43.7 | `#9FB0C9`, L* 71.3 (target `#9DB3CC`) | Storm today 20.4-25.1; proposed about 45 | at L* 45: 1.3 to 26.3; today: 46.2 | uploaded v1 atlas, slate family remapped |
| Nimbusneck | `#6683A3`, L* 53.7 | `#A6BCD6`, L* 75.4 | Storm today 20.4-26.1 | at L* 45: 8.7 to 30.4; today: 49.3 | config rebuild (identical to v1 apart from the ramps) |
| Thunderpaw | `#4E6480`, L* 41.7 | `#93AACB`, L* 68.9 (the light option) | Storm today 20.4-26.1 | at L* 45: 3.3 to 23.9; today: 42.8 | config rebuild (identical to v1 apart from the ramps) |

Stormmane stays as it is (L* 63.3, a gap of 18.3 at a L* 45 lawn).

Details:
- Emberbrush and Voltstripe come from the uploaded atlas rather than a rebuild. Today's configs do not reproduce their uploaded v1 atlases: about 27 percent of texels differ, so the approved v1s were built from an earlier tuning.
  - `atlas_value_remap.py` changes only the body-colour family, texel by texel, keeping the per-voxel jitter.
  - Emberbrush: a per-channel gain that takes `#E8512E` to `#C4401E`, weighted by saturation, so the cream belly, peach accents and dark patches stay put.
  - Voltstripe: slate hues lifted in value (0.55 to 0.80) and saturation cut to 0.6. The yellow stripes, teal mane and navy eyes fall outside the hue window.
  - Nimbusneck and Thunderpaw rebuild exactly to their v1 atlases (zero difference), so their v2s are config rebuilds with new body, ear, leg and cloud ramps.
- Emberbrush v2 is a real change on the atlas: the median red channel drops from 228 to 193. In the warm-lit Blender turntable, though, the red channel clips, so v1 and v2 look almost the same there. Judge it in Studio under Puffmeadow lighting.
- Unused `*_v2_config_rebuild_UNUSED.blend` files sit in `ours/Emberbrush/v2/` and `ours/Voltstripe/v2/` (deleting is not allowed from here). Ignore them.

## Thunderhead lawn: from proposal to plan

The new storm bodies are L* 77 to 91. A storm lawn at about L* 45 (for example a mid slate-teal) would need every storm creature at L* 60 or above, or 30 or below:

| Species | Base now | L* | Gap at lawn L* 45 | Proposal |
| --- | --- | --- | --- | --- |
| Zapwing, Rumblecrab, Gustfin, Thunderback | (new) | 77-91 | 32-46 | already fine |
| Stormmane | `#7E9CBE` | 63.3 | 18.3 | keep |
| Voltstripe | `#56708C` | 46.3 | 1.3 | lighten to `#9DB3CC` (L* 72.1); the yellow stripes stay |
| Nimbusneck | `#6683A3` | 53.7 | 8.7 | lighten to `#A6BCD6` (L* 75.4); the teal spots stay |
| Thunderpaw | `#4E6480` | 41.7 | 3.3 | lighten to `#93AACB` (L* 68.9), or go dark at `#2E3A4E` (L* 24.2, a gap of 20.8) |

Cameron approved the three recolours (light Thunderpaw option); see the table above.
- The v2 recolours also pass on today's dark lawns (gaps of 42.8 or more), so they can ship before the lawn is lifted. The lawn lift must not ship before them, because the v1 colours fail on a L* 45 lawn.
- The palette owner would raise the storm `grass` band in `validate.py` (R2, now 18 to 28) to about 40 to 48.
- The best lawn is L* 42 to 46: the lowest light body (Stormmane, 63.3) caps it at 48.3.

## Known weak spots (honest)

- Shape still follows the pack. Gustfin keeps the barracuda's protruding tooth geometry (painted body colour, but the blocks are still there). Jellybob keeps a spiky bell and Lanternfin a toothy jaw silhouette. Removing geometry would need a "hide parts" option in `build_creature_templates.luau` (orchestrator-owned).
- Rumblecrab's eyes read as grey goggles rather than navy dots. Thunderback's back bolts read as scattered sparks in stills; they are meant to strobe in game.
- Glow parts are lit dimly in Blender; Neon in Roblox is much brighter. Check them under the island lighting presets in Studio.
- Thunderback and Bloomtrunk are very pale overall. They pass readability, but they sit close to the cloud and halo colours they carry.
