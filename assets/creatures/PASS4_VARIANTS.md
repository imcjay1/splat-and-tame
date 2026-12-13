# Pass 4 pets: Shiny and Gold variants, fuse tiers, files (13 Dec 2026)

Owner: art lead (pet art), branch `art/pets4`. The machine-readable versions are `pass4_variants.json` (variant FX numbers) and `pass4_manifest.json` (every new pet, its files and its suggested island and rarity). The design director assigns the final island and rarity; the orchestrator uploads.

Cameron asked for Shiny and Gold versions on 13 Dec. That overrides the old "never name anything Golden or Shiny" note in the creature skill for these two variants. The finish names (Wet Paint, Prism, Aurora, Stormglass) are unchanged.

## What was built

| Group | Count | Where (Mac, git-ignored) |
| --- | --- | --- |
| Pack-based pets (unused pack animals recoloured for the sky islands) | 40 | `assets/creatures/pass4/<Id>/` |
| Burrowpup evolution forms (pack helper dogs recoloured) | 2 | `assets/creatures/pass4/BurrowpupT2`, `BurrowpupT3` |
| Original pets (4 island mascots and their evolved forms) | 8 | `assets/creatures/original/<Id>/` |
| Fuse tier add-on sets for 6 live pets (tier 2 and tier 3) | 12 | `assets/creatures/pass4/fuse/<Id>T<n>_roblox.json` |
| Shiny and Gold atlases for the 37 live species | 74 | `assets/creatures/pass4/live/<Id>/` |

Each pet folder holds `<Id>_Base.png`, `<Id>_Shiny.png`, `<Id>_Gold.png`, `<Id>_roblox.json` (add-on parts, dab, aura text, scale) and `<Id>.fbx` (armature, skinned mesh, add-ons and the six clips as takes: Idle, Walk, Run, Eat, Celebrate, Spawn).

Every pet has the signature paint dab. Add-ons escalate with rarity:
- Uncommon: spots or stripes.
- Rare: glowing trim tips, or a daisy or ice crown.
- Epic: pulsing Neon shards along the back.
- Legendary: wings, a halo or crown, plus an aura and trail brief.

Renders are on the Mac only, in `assets/art-direction/renders_local/pass4/`:
- per pet: hero, 8-frame turntable sheet, Shiny and Gold heroes;
- island contact sheets in `_sheets/`.

Review copies are in the session outputs (`pets4_*.jpg`), never in the repo.

## Getting a pack-based pet into Roblox (recommended route)

This is the same route as the 17 world-spec species. It needs one image upload per pet, with no mesh upload.
1. Insert the pack template (the pack's `.rbxm` for `templateAnimal`) into `ReplicatedStorage.CreatureModels`, renamed to the pet id.
2. Set every MeshPart `TextureID` to the uploaded `<Id>_Base.png`.
3. Hide any MeshPart listed in `hideTemplateParts`. Puddlepaw drops the otter's bubble.
4. Weld the parts from `<Id>_roblox.json` at the template's default scale, then call `ScaleTo(suggestedTemplateScale)`.
5. The rig and the six clips come with the template.

Originals have no template, so they upload `<Id>.fbx` plus `<Id>_Base.png`. The pack-based FBX files are there too if a mesh upload is ever preferred.

## Shiny and Gold: runtime, no extra meshes

The variant is a property of the owned pet (data and rolls belong to the design and economy roles). The pets builder applies it in code when the model is cloned. Order of preference:

1. **Baked atlas swap (recommended).** Set `TextureID` to `<Id>_Shiny.png` or `<Id>_Gold.png`, then add the FX below. The cost is 2 image uploads per species (86 species: 172 images, no meshes). The atlases already exist for every pass-4 pet, every original and the 37 live species.
   - Shiny: hue rotated by +0.42 of a turn and slightly brighter.
   - Gold: a 5-stop metallic gold ramp mapped by luminance, so the pack's per-voxel jitter and baked shading read as metal.
   - Both keep the navy eyes and white glints.
2. **No-upload fallback,** usable on day one before the atlases are uploaded.
   - Shiny: keep the Base texture and add a tinted `Highlight` (equipped pets only, because of the 31-Highlight limit).
   - Gold: clear `TextureID`, then set Colour `E6AE2E` and Material Metal.

FX per variant: one `Attachment` named VariantFX, one `ParticleEmitter` and one `PointLight`. Gold also gets a glint sweep part.
- Shiny: white and aqua sparkles at rate 6, a soft white light that pulses every 3.5 s, and Neon add-ons hue-rotated to match.
- Gold: warm gold motes at rate 3, a gold light, a white glint that sweeps across every 4 s, and Neon add-ons in `FFD86A`.

Phone and low-effects rates are in the JSON. Pause the FX for pets that are off screen or beyond `Pets.renderRadius`.

Suggestion for the design director: variants stack with finishes (for example, a Gold pet with Wet Paint drips). Gold should be rarer than Shiny, and both should be rarer on Puffmeadow than on Thunderhead.

## Fuse and evolution tiers

These are runtime add-ons, so no new mesh is needed. Tier forms are the live pet's model plus extra parts, at a larger scale:

| Tier | Scale | Add-ons |
| --- | --- | --- |
| 2 | x1.15 | crown, plus glowing trim or back shards |
| 3 | x1.3 | crown, wings and halo, plus the island's aura and trail |

| Live pet | Tier 2 | Tier 3 | Aura |
| --- | --- | --- | --- |
| PuffBun | gold crown, glowing ear tips | crown, cloud wings, halo | Meadow petals |
| Emberbrush | ember crown, ember back shards | crown, ember wings, halo | Meadow petals |
| Glintpip | ice crown, ice shards | crown, frost wings, halo | Crystal shards |
| Sugarflick | lemon crown, pink sugar shards | crown, candy wings, halo | Candy sparkle |
| Thunderpaw | bolt crown, bolt shards | crown, cloud wings, halo | Storm |
| Glimmerhorn | blossom crown, gold shards | crown, cream wings, halo | Meadow petals |

Mesh evolution lines (separate models):
- Burrowpup, then Burrowpup Scout (goggles, scarf, backpack), then Burrowpup Chief (crown, cape, pendant).
- Puffling to Puffram.
- Gummiboo to Gummigrizz.
- Facetkit to Facetfox.
- Boltcub to Boltking.

Every pet without a listed tier set can use the generic recipe: tier 2 is a crown on Head plus shards on Body; tier 3 adds wings and a halo. `build_fuse()` in `art-direction/tools/creatures_pass4.py` makes the add-on JSON for any live pet in about 2 s.

## Rebuilding

The scripts hold configs only, never pack data: `assets/art-direction/tools/creatures_pass4.py` and `creatures_pass4_original.py`. See their docstrings for the exec order.

Session-safe, because the live Blender is shared:
- no `purge_all()`;
- no session `.blend` copies;
- each FBX bakes only its own armature's NLA strips.

## Known gaps (honest list)

- Turntables are not yet approved by Cameron. Nothing goes in until he signs off.
- Several dino and deep-sea templates keep the pack's toothy grins (Thunderbeak, Sparkfrill, Stormsail, Voltjaw, Lumicoil). Eyes are repainted navy, but the teeth stay.
- Thunderhead Shiny variants all rotate towards pink, because silver bodies have little hue. A per-island Shiny hue table would fix this.
- Tier 2 crowns are small on some templates.
- The original mascots are first passes: Boltking's cloud mane and Puffram's horns are subtle.
- R1 readability (the lawn L* gap) was not measured for the new pets. The palette owner's validator needs the new base colours.
- Not checked in Studio: weld offsets, ScaleTo values and FBX imports.
