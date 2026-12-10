# Splat and Tame style sheet (for Cameron's approval)

Status: DRAFT v1, 10 Dec 2026. Nothing is approved until Cameron signs the checklist at the end. Numbers marked (pack) were measured from the pack's `animals.csv`; the rest are proposals.

## Decisions for Cameron (3)

1. **Creature colours muted, islands bright.** Creatures use the pack's warm, muted palettes (island colours pulled about 15 to 20 percent towards grey and slightly darker); terrain, props, UI and effects use the full island colours. Result: creatures sit in the same set as the pack and still pop against the scenery. Alternative: bright candy creatures everywhere (more thumbnail pop, but less cohesive and closer to a Roblox default look).
2. **Mythic and Secret may break the size rules.** Mythic up to 35 voxels tall; Secret may be longer than 35 (Tempest Whale about 56 long, Aurora Ray about 50 wingspan, height still 35 or less), with a triangle budget of 8,000. Also: rename Storm Leviathan to Tempest Whale (Snipe has a live Secret called Leviathan) and decide whether Halo Ram stays (Snipe has a Mythic Mountain Ram). My advice: yes to all three; see `rare-creature-study.md`.
3. **A signature paint dab on every creature.** A 2x2 voxel splat in the island accent colour on the flank or cheek (Common) that grows with rarity. It makes recolours read as ours, not the pack's, and ties to the blaster. Without it, PuffBun is a recoloured Bunny.

## 1. Voxel scale and proportions

- One block scale across the whole game: creatures, islands, pen, stands, blaster. No smooth meshes, bevels or spheres anywhere near voxels.
- Creature height 24 to 35 voxels whatever its size (pack). Pick the voxel count first, then scale. Voxel edge = height / count (Bunny is about 0.067 units per voxel, Mammoth about 0.14).
- Head 45 to 55 percent of height; stubby legs 3 to 5 voxels; small body; big readable ears, horns, tails.
- Within one scene, keep one voxel size per object but allow it to differ between creatures, as the pack does. Terrain voxels are bigger than any creature's.
- The file is built at the pack's file scale (Common about 1.6 to 2 units tall). Do not bake rarity scale into files; the game applies `Rarities.scale` with `ScaleTo` (Common 1.0, Rare 1.1, Epic 1.2, Legendary 1.5, Mythic 2.5, Secret 4.0).

## 2. Eyes and face

- Eyes 3x3 to 4x4 voxels, `#28213C` to `#2C2441` (use `#2A2340`), with a 1 to 2 voxel white `#FFFFFF` highlight in the upper corner nearest the key light. Same highlight corner on every creature.
- Small dark nose (`#3A2E3F`) and a minimal mouth. Always friendly: no angry brows, teeth or slit pupils, even on Secrets.
- Pink `#E8A0B0` inner ears and noses on mammals. Dark bodies get a pale eye patch (`#DCE6F0`, 5x5) so navy still reads.
- Mythic and Secret add a tier-colour glow voxel ring around each eye (Neon, 1 voxel).

## 3. Palette rules

- 3 to 4 colours per creature, each in 2 to 3 shades: base, darker for back/feet/underside (about 20 percent darker), lighter cream for belly/muzzle/chest.
- Per-voxel brightness jitter of plus or minus 3 to 6 percent, seeded so renders are repeatable.
- Muted island accent as the only saturated area; the paint dab (decision 3) is the one place a creature may use the full island accent.
- No pure black or pure white bodies. Darkest `#1E1F2E`, lightest `#FBF6EC`.
- Banned words and looks as finishes: Golden, Crystal, Rainbow, Shiny, Diamond, Huge, Titanic.

### Island palettes

Island colours come from `Islands.luau`; creature ramps below are muted.

| Island | Scene colours (full) | Creature ramp (muted) |
|---|---|---|
| Home | `#7BC96F` `#F4E3B5` `#6B4B3A` | `#8DBE7E` `#E6D6AE` `#7A5A48` |
| Meadow (Puffmeadow) | `#7BC96F` `#FFD166` `#FF9F6B` | `#8CBF7C` `#E8C679` `#E39C78` plus earth `#7A5A48` |
| Candy (Sugar Shelf) | `#FF8FC7` `#8FF0D0` `#FFF1A8` | `#E79BBD` `#9ADBC4` `#EFDF9C` plus cream `#F7EBD9` |
| Crystal (Glassreach) | `#9AD8FF` `#C9B6FF` `#FFFFFF` | `#9CC6E0` `#BBAEE0` `#EEF3F8` plus slate `#5E6F86` |
| Storm (Thunderhead) | `#3C4A5C` `#3FE0D0` `#FFE14D` | `#46566A` `#5FC9BD` `#E8CF66` plus deep `#2B3645` |

### Rarity palette and look

UI and paint colours are from `Rarities.luau`. Creature look escalates by add-ons, not size alone.

| Rarity | UI colour | Look rule | Example |
|---|---|---|---|
| Common | `#C9CED6` | Plain animal, one cute detail, paint dab 2x2 | PuffBun: cream, peach cheeks, cloud tuft tail |
| Uncommon | `#5BD46B` | Pattern or prop, paint dab | Mudlet: moss-green patches on pink |
| Rare | `#3DA5FF` | Glowing trim (Neon voxels on tips and edges) | Emberbrush: glowing tail tip and ears |
| Epic | `#B45CFF` | One animated part, faint ground ring | Glimmerhorn: antlers shed paint motes |
| Legendary | `#FFB31A` | Aura haze plus trail, themed armour or mane | Stormmane: storm-cloud mane |
| Mythic | `#FF4FA3` | Bespoke original, full treatment (aura, Highlight rim, 2+ animated parts, eye glow) | Ribbon Kite |
| Secret | `#1B1B2F` | Bespoke original, weather and sky takeover | Aurora Ray |

Glow means Neon-material voxels on a separate part, not a texture, so it survives phone lighting.

## 4. Finish looks

Finishes replace the pack's mutations and layer on any rarity. Built on the pack's atlas and Tint workflow.

| Finish | Look | Build |
|---|---|---|
| None | Matte voxel paint | Base atlas, roughness 0.85 |
| Wet Paint | Gloss with drips off the underside | Low roughness, specular, drip particles in the creature's accent colour |
| Prism | Colour shift across voxels as the camera moves | Tint atlas (black, alpha = inverse brightness) with a hue cycle, as the pack's Rainbow tint does; ours must never read as a rainbow, so keep saturation at 0.5 to 0.6 and hue range to about 120 degrees |
| Aurora | Slow colour flow plus glowing seams | Emissive Neon seams between blocks, slow gradient on the tint |
| Stormglass | Translucent glass body with lightning | Transparency about 0.4, flipbook lightning emitter inside, PointLight flicker |

## 5. Lighting and render setup (turntables and hero shots)

- Engine Eevee, view transform **Standard** (not Filmic or AgX, they wash out flat voxel colours), texture interpolation **Closest** (no filtering).
- Key: sun, colour `#FFB36B`, strength 3.5, elevation 18 degrees, azimuth 40 degrees to the creature's front-right. Warm sunset.
- Sky: world gradient from `#7FB8FF` at the zenith to `#FFD9A8` at the horizon, strength 0.9, with a few voxel cloud tufts out of focus behind.
- Rim: cool area light `#9AD8FF`, back-left, strength 120 W.
- Floor: a round voxel grass disc, soft contact shadow, no reflections.
- Hero: 3/4 angle, 35 degrees off front, 14 degrees above, 50 mm equivalent, creature fills about 70 percent of frame height, 1024 x 1024 PNG.
- Turntable: 8 frames, 45 degrees apart, same camera height, 1024 px, plus a contact sheet. Safe margin so ears, tails and effects never clip.
- Phone check: downscale hero to 40 px; the silhouette must still say what it is.
- Renders that show pack-derived models go in `renders_local/` on the Mac only, never in git.

## 6. Roblox export spec

- **Naming:** PascalCase Id equal to `modelKey` in `Creatures.luau` (PuffBun). Files `<Id>.blend`, `<Id>.fbx`, `<Id>_Base.png`, `<Id>_Tint.png`, `<Id>_Icon.png` (512).
- **Folders:** originals in `assets/creatures/original/<Id>/` (in git); anything derived from the pack in `assets/creatures/ours/<Id>/` (git-ignored by `assets/creatures/ours/.gitignore`).
- **Axes and scale:** Blender +Z up, faces -Y. FBX Y up, faces +Z (as the pack); Roblox faces -Z. Feet on 0, centred on X, pivot under the feet.
- **Rig:** `Armature`, a root bone `Root` that is never animated, one bone per voxel part, rigid weights 1.0, 30 fps. Part names follow the matching pack rig family so the pack's Voxel Animal Kit drives them.
- **Clips:** `Idle` (7 to 9 s, loops), `Walk` 0.8 s, `Run` 0.4 s, `Eat` 0.6 to 1.2 s, `Celebrate` 1.0 to 1.5 s, `Spawn` about 0.85 s, plus `Reveal` for Mythic and Secret. Exact names, no prefix.
- **Textures:** 512 px nearest-filter atlas of flat voxel colours, no compression, plus a Tint atlas. Glow parts use Neon material in Roblox; Stormglass uses Transparency. All parts MeshPart (atlas via TextureID or SurfaceAppearance); plain Parts only for effects hosts and the invisible `Root`.
- **Budgets** (pack medians for reference: Common 3,694, Uncommon 4,386, Rare 4,670, Epic 5,524, Legendary 5,156 tris; parts median 10 to 12). Proposed ceilings, mobile first:

| Rarity | Tris | MeshParts | Notes |
|---|---|---|---|
| Common | 2,500 | 6 to 10 | |
| Uncommon | 3,000 | 6 to 12 | |
| Rare | 3,500 | 7 to 12 | Neon trim is a separate part |
| Epic | 4,500 | 8 to 14 | |
| Legendary | 5,500 | 9 to 16 | |
| Mythic | 8,000 | 12 to 20 | Beams and particles not counted, under about 200 live particles |
| Secret | 8,000 | 12 to 20 | Same |

Pack recolours keep the pack mesh and may exceed these ceilings. Flag any over 4,500 for the orchestrator.

## 7. Approval checklist (per creature)

- [ ] Brief written: Id, island, rarity, rig, silhouette in one sentence, signature feature, 3 to 4 colours with shades, paint dab.
- [ ] Voxel height 24 to 35 (Mythic and Secret exceptions as approved); head 45 to 55 percent.
- [ ] Eyes, highlight corner, nose and mouth to the face rules.
- [ ] Rarity look rule met by an add-on, not size alone.
- [ ] Reads at 40 px (hero downscaled).
- [ ] Does not read as the pack animal: palette, pattern, add-on and paint dab all changed; no pack display name used.
- [ ] Side-by-side with 2 pack animals of the same rarity: same density, eyes, shading.
- [ ] Tris and parts under budget; all clips present with correct names and lengths.
- [ ] Finishes tested (None, Wet Paint, Prism, Aurora, Stormglass).
- [ ] Hero plus 8-frame turntable rendered to the setup above.
- [ ] Files in the right folder; pack-derived renders in `renders_local/` only.
- [ ] Cameron's approval recorded below.

Approved by Cameron: ______  Date: ______
