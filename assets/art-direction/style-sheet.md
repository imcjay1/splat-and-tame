# Splat and Tame style sheet (for Cameron's approval)

Status: v2, 10 Dec 2026 (v1 decisions applied). Creature approvals still need Cameron's sign-off on the checklist at the end. Numbers marked (pack) were measured from the pack's `animals.csv`; the rest are proposals.

## Decisions (made by Cameron, 10 Dec 2026; also in docs/DECISIONS.md)

1. **Bright creatures, not muted.** Creature ramps use the full island saturation, with 2 to 3 shades each, per-voxel jitter, and no pure black or white. Cohesion rule: only hues from the island's own palette plus warm neutrals, so brights are never random.
2. **Mythic and Secret may exceed the 35-voxel rule**, with an 8,000-triangle budget. Storm Leviathan is now **Tempest Whale** (`TempestWhale`). **Halo Ram stays.**
3. **Signature paint dab on every creature**: 2x2 voxel splat in the island accent colour that grows with rarity (section 3). Added as a modelling step so the rig drives it.
4. `Rarities.scale` is applied in game with `ScaleTo` on top of the file scale (confirmed).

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

- 3 to 4 colours per creature, each in 2 to 3 shades: base, darker for back/feet/underside (about 20 percent darker), lighter for belly/muzzle/chest. Colours sit at the island palette's own saturation (bright), not toned down.
- Per-voxel brightness jitter of plus or minus 3 to 6 percent, seeded so renders are repeatable.
- Cohesion: hues come from the island palette (base, secondary, accent) plus warm neutrals (cream `#FFF1D6`, earth `#6B4B3A`). No off-palette brights. Inner ears, noses and mouths use the island accent.
- The paint dab (decision 3) uses the island's dab colour: Meadow `#7BC96F`, Candy `#FF8FC7` (or `#8FF0D0` on pink bodies), Crystal `#C9B6FF`, Storm `#FFE14D`.
- No pure black or pure white bodies. Darkest `#1E1F2E`, lightest `#FBF6EC`.
- Banned words and looks as finishes: Golden, Crystal, Rainbow, Shiny, Diamond, Huge, Titanic.

### Island palettes

Island colours come from `Islands.luau`. Creature ramps are the same colours, each with a shade (about 20 percent darker, slightly warmer) and a light (about 25 percent lighter).

| Island | Colour (base / shade / light) |
|---|---|
| Home | `#7BC96F` `#4FA24F` `#A9E59A`; `#F4E3B5` `#D9BE82` `#FFF3D6`; `#6B4B3A` `#4A3226` `#8C6A55` |
| Meadow (Puffmeadow) | `#7BC96F` `#4FA24F` `#A9E59A`; `#FFD166` `#E6A93E` `#FFE9A0`; `#FF9F6B` `#E0764A` `#FFC09A` |
| Candy (Sugar Shelf) | `#FF8FC7` `#E05FA3` `#FFC0E0`; `#8FF0D0` `#52C9A6` `#C4FFEC`; `#FFF1A8` `#E8CC6A` `#FFF8D6` |
| Crystal (Glassreach) | `#9AD8FF` `#5DAEE6` `#CDEBFF`; `#C9B6FF` `#9680E0` `#E6DCFF`; `#FFFFFF` `#DCE8F5` (use `#F4F8FF` for bodies) |
| Storm (Thunderhead) | `#3C4A5C` `#2B3645` `#5B6E86`; `#3FE0D0` `#22B0A5` `#9CF5EC`; `#FFE14D` `#E0B826` `#FFF0A0` |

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

**Paint dab growth** (modelled as voxel cubes the size of the creature's own voxel, half buried in the surface, joined to a body part so the rig drives it): Common 2x2; Uncommon 2x2 plus 1 drip voxel; Rare 3x2 plus 1 drip; Epic 3x3 plus 2 drips; Legendary 3x3 plus 3 splatter voxels, glowing; Mythic and Secret 4x3 plus drips, Neon, and designed into the body. Cost: 4 voxels add 48 triangles.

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
- Key: sun, colour `#FFB36B`, strength 3.6, elevation 18 degrees, azimuth 40 degrees to the creature's front-right. Warm sunset.
- Sky: default is a pale blue gradient (`blue`) so warm and cream creatures keep contrast; the warm `#7FB8FF` to `#FFD9A8` gradient (`sunset`, strength 0.85) is kept only for Sherbet's approved hero. Decision needed: unify on blue for the shop and hero set.
- Shading: pale creatures use contrast 0.6 to 0.7 in the recolour ramps and a deeper shade colour (about 20 percent darker); dark fur (Capuchin) is recoloured with the dark_fur option, navy eye pixels stay.
- Rim: cool area light `#9AD8FF`, back-left, strength 120 W.
- Floor: a round grass disc `#6FBF5F` (radius about 1.35 times the creature's half-width), soft contact shadow, no reflections.
- Hero: 3/4 angle, 35 degrees off front, 14 degrees above, 50 mm equivalent, creature fills about 80 percent of frame height (framing radius uses the xy diagonal x 0.95 so wide ears never clip), 1024 x 1024 PNG.
- Turntable: 8 frames, 45 degrees apart, same camera height, 1024 px, plus a contact sheet. Safe margin so ears, tails and effects never clip.
- Phone check: downscale hero to 40 px; the silhouette must still say what it is.
- Renders that show pack-derived models go in `renders_local/` on the Mac only, never in git.

## 6. Roblox export spec

- **Naming:** PascalCase Id equal to `modelKey` in `Creatures.luau` (PuffBun). Files `<Id>.blend`, `<Id>.fbx`, `<Id>_Base.png`, `<Id>_Tint.png`, `<Id>_Icon.png` (512).
- **Folders:** originals in `assets/creatures/original/<Id>/` (in git); anything derived from the pack in `assets/creatures/ours/<Id>/` (git-ignored by `assets/creatures/ours/.gitignore`).
- **Axes and scale:** Blender +Z up, faces -Y. FBX Y up, faces +Z (as the pack); Roblox faces -Z. Feet on 0, centred on X, pivot under the feet.
- **Rig:** `Armature`, a root bone `Root` that is never animated, one bone per voxel part, rigid weights 1.0, 30 fps. Part names follow the matching pack rig family so the pack's Voxel Animal Kit drives them.
- **Clips:** `Idle` (7 to 9 s, loops), `Walk` 0.8 s, `Run` 0.4 s, `Eat` 0.6 to 1.2 s, `Celebrate` 1.0 to 1.5 s, `Spawn` about 0.85 s, plus `Reveal` for Mythic and Secret. Exact names. Blender's FBX export prefixes take names with `Armature|`; strip it on import or accept it in the Kit.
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
