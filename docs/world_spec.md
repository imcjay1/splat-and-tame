# Splat and Tame: world design and production spec (v1)

Author: World Design Lead. Date: Fri 11 Dec 2026. Status: draft for Cameron's approval (decisions in section 0).
Appendix: `docs/world_spec_appendix.md` (stage tables for Sugar Shelf, Glassreach and Thunderhead, the full gate-cost table, and the pacing model).

Read with: `AGENTS.md`, `docs/DECISIONS.md`, `docs/ui_vfx_spec.md`, `assets/art-direction/style-sheet.md`, the `splat-voxel-creatures` skill.

---

## 0. Summary and decisions Cameron must make

**The plan in five lines.**
1. Rebuild every island as a large sky island of **20 stages** on a 5 x 5 grid of 128-stud cells (640 x 640 studs per island, 32 times today's total island area). The path spirals inwards and upwards round a central peak topped by one landmark 180 to 300 studs tall.
2. Stop building the world from thousands of hand-coloured Parts. Build it from a **reusable voxel kit**: about 70 launch pieces generated as voxel meshes from Python, at three fixed voxel sizes (0.25, 0.5 and 1 stud). Every piece samples one shared palette atlas layout. Each area's colours are a palette swap: one 1024 px atlas per area (16 x 16 swatches of 64 px, `tools/voxel/README.md`).
3. **Pens stay at the hub.** The 8 plots sit around a central plaza, linked by a short bridge to Puffmeadow stage 1, with portals to the other islands. Travel pads on every unlocked stage keep the hub one tap away.
4. **Pets.** Players can equip tamed creatures to follow them. Each pet gives one trait buff (paint, coins, luck, speed or reach), levels up from tames, and is unlocked through 5 slots won at stages 3, 8, 15, 21 and 30.
5. **Economy rebase.** A creature's income is its rarity rung times the scale of the stage where it was tamed (x1.16 per stage, and x3 at each new island since the 12 Dec rework), so every new stage has better creatures. Gate costs come from a pacing model. Island 1 takes about 70 minutes; all 80 stages take about 13 hours, then endgame rebirths.

**Key numbers.**

| Item | Value |
| --- | --- |
| Stages | 20 per island, 80 in total (plus the hub) |
| Stage cell | 128 x 128 studs (112 x 112 playable), floor rises 5 studs per stage on the outer ring and 10 to 15 on the inner ring |
| Island footprint | 640 x 640 studs, about 125 studs of walkable rise, landmark peak to about 300 above stage 1 |
| World footprint | about 2,240 x 1,984 studs, about 830 studs top to bottom |
| Minutes to reach | stage 2: 1.4; stage 5: 7.1; stage 10: 23.1; end of island 1: 70.4; end of island 2: 246.8; end of island 3: 487.2; end of island 4: about 767 (12 Dec rework; was 957) |
| Phone budget per stage | at most 40k triangles, 350 MeshParts, 50 unique meshes, 120 collision Parts |
| Streaming | StreamingTargetRadius 448, StreamingMinRadius 128; island undersides and landmarks Persistent as distant silhouettes |
| Launch kit | about 70 P0 pieces, 6 palette atlases (Puffmeadow A to E plus the hub), 6 more for Sugar Shelf (1024 px each) |

**Decisions made by Cameron, 11 Dec 2026 (these override anything below that disagrees).**

1. **Scope: all 4 islands (80 stages) at launch, launch about Tue 29 Dec.** Section 7.4 is replaced by section 7.6.
2. Pens stay at the hub: yes.
3. Pets at launch: yes, simple version (equip, follow, 5 traits, levels, 5 slots, 249 Robux slot pass). Fusion and evolution after launch.
4. Rebirth keeps stage progress: yes.
5. All 17 new species from the pack, including the restyled Deep Blue and Dino Valley ones: yes.
6. Mesh uploads by the orchestrator: yes (implied by the build; free).
7. Economy rebase: yes.

**Original decision list (kept for the record; my recommendation first).**

1. **Scope at launch (the big one).** At realistic agent speed, island 1 and island 2 can be complete to this standard by Sun 20 Dec. Islands 3 and 4 cannot. **Recommend:** launch Wed 23 Dec with Puffmeadow and Sugar Shelf (40 stages, about 4 hours of play). Glassreach and Thunderhead would be visible as locked islands, releasing Wed 30 Dec and Wed 6 Jan as the weekly updates. The model says a new player needs about 4.5 hours to finish island 2, so almost nobody hits the wall before 30 Dec, and the 4 Jan kill-gate data is unaffected. The alternative is all 4 islands at launch, which moves launch to about Tue 29 Dec and misses the Christmas peak. I do not recommend it. Shipping islands 3 and 4 at today's quality is the third option, and it repeats the problem Cameron asked to fix.
2. **Pens at the hub** rather than moving pens (section 3.5). Recommend yes.
3. **Pets at launch.** The build plan's scope table had "pets that follow you" out until March. Recommend a minimal pet system for 23 Dec (equip, follow, 5 traits, levels, slots, one game pass at 249 Robux), with fusion and evolution after launch (section 5).
4. **Rebirth keeps stage progress.** Today rebirth resets the islands; in this design it resets only coins and upgrades. Island 3 needs 1 rebirth and island 4 needs 2. Recommend yes.
5. **New species from the pack.** The plan needs 17 new recolours: 5 for Puffmeadow (needed by 18 Dec), 4 for Sugar Shelf, and 4 each for the two later islands. This includes 6 Deep Blue animals restyled as sky floaters and one Dino Valley insect, where the plan had said "no dinosaurs or ocean animals". Recommend yes. They fly or hover, so they read as sky creatures.
6. **Mesh uploads.** About 150 kit meshes and 12 atlases, uploaded under Cameron's account by the orchestrator (free, no credits). Recommend yes.
7. **Economy rebase** (section 4.3): creature incomes, gate costs, rebirth cost and the PaintStrength cap all change. Economy and data owns tuning after the change.

---

## 1. Diagnosis: why the current world looks cheap

Measured from `assets/world/*.json`, `tools/studio/world/BuildWorld.luau`, the renders in `assets/art-direction/renders/world/` and `qa/test2_art_content_early.md`.

### 1.1 Voxel size mismatch (the main cause)
- Island bodies are built from 5 to 6-stud cells (`world_scene.py` SPEC: Meadow cell 6, Candy 5, Crystal 5, Storm 5). The median smallest side of a MeadowIslandBody box is 6 studs.
- Dressing and props use 1 to 2-stud cells. Floor scatter uses boxes from 0.04 to 0.4 studs. Every one of the 1,401 floor boxes sits off a 0.5-stud grid, and so do the SpawnPad, GatePad and PenFloor boxes.
- Creatures are built from voxels of about 0.11 stud (PuffBun, 3.2 studs tall at about 28 voxels) up to about 0.3 stud (Legendary at x1.5).
- So one camera view shows block sizes from 0.04 to 6 studs, a factor of 150. The pack's rule is one voxel size per object, with every object 24 to 35 voxels tall. Our world breaks it on every island.

### 1.2 Too few voxels per object
- Tree: 8 boxes for 19 studs of height, a lollipop of 4 cubes.
- RockCluster: 4 boxes. IceBoulder: 4. StormCloudPuff: 4. FrostTree: 9. Cupcake: 8.
- A pack creature has 24 to 35 voxels on its long axis; our props have 2 to 10. Silhouettes read as primitive placeholders, which is what "cheap and basic" describes.

### 1.3 Flat colour and plastic finish
- Every box is one flat SmoothPlastic colour. Pack creatures carry per-voxel brightness jitter of plus or minus 3 to 6 percent. The world has none.
- Greedy merging by colour turns island sides into big flat planks: the brown 6-stud slabs in `style_frame_meadow.png`.
- Objects use 2 to 5 colours with no shade or light ramp, so they look like toy plastic next to the textured creatures.

### 1.4 Alignment
- `BuildWorld.place` puts props at anchors taken from grey-box parts. `facing()` then turns them with `CFrame.lookAt` toward the island centre, which gives arbitrary yaw angles. This breaks the "rotate in multiples of 90 degrees" rule in `assets/world/README.md`. Egg pedestals, the egg shop, stands, the chest, the shrine, the board and the ladder are all affected, so their voxel grids cross the ground grid at odd angles.
- Anchor positions are not snapped. Examples: the Meadow Gate at (48, 0, 20); the Sky Ladder pad on the midpoint between two stands; `StartSpawnZone` turned 30 degrees.
- The island top is a separate 6-stud-thick Ground Part whose colour is set to match the body's skirt. This leaves a visible seam and a different finish from the voxel body.
- Arch pillars straddle x = plus or minus 4 to 7 on a 10-stud pad, so the arch and pad footprints do not line up.

### 1.5 Scale and meaning
- Island sizes: Meadow 150, Candy 110, Crystal 95 and Storm 85 studs square, about 51,000 square studs in total. Blaster range runs from 40 to 128 studs, so a whole island fits inside one shot's reach. Crossing one takes about 9 seconds at walk speed 16.
- Later islands are **smaller** than earlier ones, so the reward for progressing is less world.
- The game has 4 progression beats in total (Candy at 3 tames, Crystal at 1,500 coins, Storm at 40,000 coins, then rebirth), with nothing in between.

### 1.6 Composition, silhouette and lighting
- Every island is the same square slab over an inverted cone. Dressing is one ring round the edge; the middle is an empty lawn (`style_frame_meadow.png`). There are no paths, no height changes (the ground is flat at y = 0) and no focal point.
- The tallest dressing is 34 to 35 studs (Lollipop, SkyLadder). No landmark can be read from another island. The islands sit on one diagonal line.
- One Lighting setup is shared by every island; only the Atmosphere was tuned once, for a blue horizon. The renders are pale and low in contrast.
- Neon is used on large areas (SkyLadder: 35 of 37 boxes; each GatePad: 26 of 29 boxes), which blooms out on phones.

### 1.7 What to keep
- The palettes in `Islands.luau` and the style sheet, the stepped-underside idea, the drips, and the cloud motif.
- The functional names and tags in `World.luau`.
- The `world.py` greedy-merge `Grid`, which becomes the core of the new toolchain (section 6.1).

---

## 2. Voxel art standard for the environment

### 2.1 Voxel sizes (the only three allowed)

| Tier | Voxel edge | Use | Object size on its longest axis |
| --- | --- | --- | --- |
| F (fine) | 0.25 stud | flowers, grass tufts, chests, signs, small pickups, lily pads | 2 to 8 studs (8 to 32 voxels) |
| S (standard) | 0.5 stud | trees, rocks, fences, gates, stands, huts, candy, crystal and storm props | 4 to 40 studs (8 to 80 voxels) |
| T (terrain) | 1.0 stud | ground tiles, cliffs, undersides, massif, landmarks, objects over 40 studs | 16 studs and up |

How this matches the pack:
- The pack's rule is density per object: 24 to 35 voxels on the main axis, with the voxel size scaling to the object.
- Our rule is the same: **every kit object spans 16 to 80 voxels on its longest axis**. Terrain tiles and landmarks are exempt, because they tile or are seen from a distance.
- The tiers keep this density while staying on a shared lattice: 0.25 x 4 = 0.5 x 2 = 1.0, so every tier snaps to the 1-stud world grid.
- Creatures (0.1 to 0.3-stud voxels) stay finer than any terrain, as the style sheet requires ("terrain voxels are bigger than any creature's").

### 2.2 Grid and snapping rules
1. Every mesh vertex lies on its tier's lattice: coordinates are whole multiples of 0.25, 0.5 or 1.0 studs. The kit validator checks this.
2. The kit pivot is the base centre, on the lattice, with the footprint centred. Footprints are whole studs on S and T tiers and multiples of 0.5 on F.
3. Placed instances:
   - X and Z snap to 1 stud (0.5 for F-tier pieces). Y snaps to 0.5.
   - Yaw is only 0, 90, 180 or 270 degrees. No pitch or roll.
   - Exceptions: creatures, pets, VFX hosts and the clouds in the sky backdrop.
4. Terrain tiles sit on a 16-stud lattice, aligned to the island origin. Cliffs sit on tile edges. Paths overlay tiles exactly.
5. No Part or mesh in the environment may be thinner than 0.25 studs. The 0.04 to 0.2-stud floor boxes are retired.
6. Functional parts (StageZone, SpawnZone, Waypoint, gate pads) snap to the same grid and are invisible. Art never relies on them for looks.

### 2.3 Palettes, atlases and texture variants

**Atlas layout (shared by every piece and island).**
- 1024 x 1024 PNG, split into a 16 x 16 grid of 64 x 64 px swatches (the pipeline's layout, `tools/voxel/README.md`; the original 512 px 8 x 8 plan below maps onto it by role).
- Each swatch holds 16 x 16 voxel cells of 4 x 4 px. Each cell is the role colour times (1 + j), where j is a seeded random value between -0.05 and +0.05.
- Greedy merges are capped at 16 x 16 voxels and aligned to a 16-voxel lattice. That way each voxel face maps to exactly one atlas cell, and per-voxel jitter survives greedy meshing at no triangle cost.
- 4 px cells keep the colour crisp under Roblox's bilinear filtering.
- Swapping an area's palette means swapping the MeshPart `TextureID`, so the meshes never change.

**Colour roles (atlas slot index: role).**
- 0 GroundTop, 1 GroundTopShade, 2 GroundSide, 3 Soil, 4 SoilDeep
- 5 Rock, 6 RockShade, 7 RockLight
- 8 Foliage, 9 FoliageShade, 10 FoliageLight, 11 Trunk, 12 TrunkShade
- 13 Path, 14 PathEdge
- 15 Accent1, 16 Accent2, 17 Accent3, 18 Glow (reference only: Neon parts use `Color`, not a texture), 19 Water
- 20 WoodPlank, 21 WoodDark, 22 Metal, 23 Cloth1, 24 Cloth2, 25 Roof, 26 Stone, 27 StoneShade
- 28 SnowIcing, 29 Ink `#2A2340`, 30 Cream `#FFF1D6`, 31 to 63 reserved

**Ramps.** Shade roles are 20 percent darker and slightly warmer than their base. Light roles are 25 percent lighter. Darkest allowed `#1E1F2E`, lightest `#FBF6EC`, the same limits as the creatures.

**Area palettes.** Five per island, one per band of 4 stages (A: stages 1 to 4, B: 5 to 8, C: 9 to 12, D: 13 to 16, E: 17 to 20). Each area also gets a "b" sub-variant: GroundTop and Foliage shifted by plus or minus 6 degrees of hue and plus or minus 4 percent of lightness. Odd stages use the main palette and even stages the sub-variant, so neighbouring stages never look identical. These atlas jobs are the "extra texture jobs per area": 40 atlases for 4 islands, 20 of them needed for launch.

| Palette | GroundTop | GroundSide or Soil | Rock | Foliage | Path | Accent1 | Accent2 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Hub | `#7BC96F` | `#A86F45` | `#B9B2A6` | `#5DBB5A` | `#E9DEC6` (plaza stone) | `#FF8FC7` | `#3DA5FF` |
| Meadow_A Spring Green | `#7BC96F` | `#A86F45` | `#B9B2A6` | `#5DBB5A` | `#E8D3A0` | `#FF9F6B` | `#FFD166` |
| Meadow_B Sunflower | `#9BD26A` | `#B07A48` | `#C2B49A` | `#6CC24F` | `#F0D99A` | `#FFD166` | `#FF9F6B` |
| Meadow_C Old Oak | `#5FAE5A` | `#8E5E3C` | `#9FA29A` | `#3F9A4E` | `#D9C08C` | `#FF8F6B` | `#FFE9A0` |
| Meadow_D Blossom | `#6FC27E` | `#9A6A4A` | `#B3AFA8` | `#4FAE6A` | `#E3D2AE` | `#FFB0A0` (blossom) | `#FFE9A0` |
| Meadow_E Golden Crown | `#8CCF6A` | `#B5804F` | `#D6CBB5` | `#66BE58` | `#FFE6A8` | `#FFD166` | `#FFF3B0` glow |
| Candy_A Sprinkle Shore | `#FFB3D1` | `#F07FB4` icing / `#C98A5A` biscuit | `#FFF1A8` | `#FF8FC7` | `#FFF1D6` | `#8FF0D0` | `#9AD8FF` |
| Candy_B Mint Garden | `#A9F2DA` | `#6FD9B8` / `#D6A06A` | `#FFE2B8` | `#FFB3D1` | `#FFF6E0` | `#FF8FC7` | `#FFF1A8` |
| Candy_C Cocoa | `#E8A2C3` | `#8A5A44` / `#6E4433` | `#B07A5A` | `#FF9FCB` | `#FFE2B8` | `#8FF0D0` | `#FFF1A8` |
| Candy_D Lemon Fizz | `#FFF1A8` | `#FFD36E` / `#D69B5E` | `#FFE9C9` | `#8FF0D0` | `#FFF8E8` | `#FF8FC7` | `#9AD8FF` |
| Candy_E Sugarloaf | `#FFC9E4` | `#FF8FC7` / `#B9805A` | `#FFF1D6` | `#C4FFEC` | `#FFF1D6` | `#FFF1A8` | `#FFFFFF` glow |
| Crystal_A Frostgate | `#EEF6FF` snow | `#BFE3FF` | `#8FB3D9` | `#9AD8FF` ice | `#D8E6F5` | `#C9B6FF` | `#FFFFFF` |
| Crystal_B Glint Pools | `#E3F2FF` | `#A9D6FF` | `#7FA6D0` | `#7EC8FF` | `#CFE0F2` | `#9AD8FF` glow | `#C9B6FF` |
| Crystal_C Lilac Ice | `#F1ECFF` | `#D6C9FF` | `#9A8CC8` | `#C9B6FF` | `#E6DCFF` | `#9AD8FF` | `#FFFFFF` |
| Crystal_D Mirror Deep | `#DDEBFA` | `#8FBDE8` | `#5D7FA6` | `#5DAEE6` | `#C2D6EC` | `#E6DCFF` | `#9AD8FF` |
| Crystal_E Glass Crown | `#F7FBFF` | `#CDEBFF` | `#A3B8D6` | `#C9B6FF` | `#E8F1FB` | `#9AD8FF` | `#FFFFFF` glow |
| Storm_A Squall | `#5B6E86` | `#3C4A5C` | `#2B3645` | `#3E8C7E` | `#8C9AAE` | `#3FE0D0` | `#FFE14D` |
| Storm_B Rod Fields | `#667A8F` | `#45556B` | `#33404F` | `#2FB3A6` | `#98A6B8` | `#FFE14D` | `#3FE0D0` |
| Storm_C Static Marsh | `#4F6A72` | `#3A4E58` | `#2A3943` | `#3FE0D0` water | `#7E909C` | `#9CF5EC` | `#FFE14D` |
| Storm_D Downpour | `#5A6478` | `#3E475A` | `#2C3242` | `#4F7F8A` | `#8A93A8` | `#FFE14D` | `#9CF5EC` |
| Storm_E Thunder Anvil | `#6B7A94` | `#3C4A5C` | `#232C3A` | `#3E8C7E` | `#A7B3C6` | `#FFE14D` | `#3FE0D0` |

**Cohesion rule.** Every role colour in an area palette must be one of:
- within 30 degrees of hue of one of the island's three `Islands.palette` colours;
- a warm neutral, with saturation of 25 percent or less;
- the stage's one named accent.

The palette agent's validator checks this.

### 2.4 Texture and material rules
1. Visual meshes are MeshParts with:
   - `Material = SmoothPlastic` and `TextureID` set to the area atlas;
   - `CanCollide = false`, `CanQuery = false`, `CanTouch = false`;
   - `CollisionFidelity = Box`, `RenderFidelity = Automatic`;
   - `CastShadow` true only for pieces over 4 studs tall.
   No SurfaceAppearance on environment pieces, which keeps phone shader cost down.
2. **Glow** voxels are separate small MeshParts with `Material = Neon` and `Color` from the palette's Glow role.
   - Per stage, at most 20 Neon parts and at most 2 percent of the visible surface.
   - No Neon face larger than 4 x 4 studs.
   - Never Neon on walkable surfaces.
3. **Translucency** (water, jelly, ice) uses `Transparency` 0.25 to 0.4 on SmoothPlastic, at most 30 transparent parts per stage. Hero crystals may use `Material = Glass` at `Transparency` 0.15: at most 8 per stage, Glassreach only.
4. `Reflectance` stays 0 everywhere, except Thunderhead puddles (0.05).
5. No AI-generated textures on voxel kit pieces: they smear voxels and break the palette rules. AI image jobs are allowed only for:
   - the per-island skybox (6 faces, 1024 px, our palette);
   - the cloud-sea texture under the islands;
   - sign art.
   Each needs Cameron's approval if a paid service is used.
6. Text on signs goes through SurfaceGui on a blank sign plate, never as voxel letters, so copy can change without a re-upload.

### 2.5 Silhouette and landmark rules
1. **Island landmark** (one per island, T tier), on the central massif:

   | Island | Landmark | Size (studs) |
   | --- | --- | --- |
   | Puffmeadow | Great Puff Tree | 200 tall, 64 x 64 canopy |
   | Sugar Shelf | Sugarloaf Spire | 220 tall |
   | Glassreach | Glass Crown | 220 tall |
   | Thunderhead | Thunder Anvil | 240 tall, with a cloud anvil 120 wide |

   - Each must read as a unique shape at 40 px from the hub; the tester checks a downscaled screenshot.
   - Persistent streaming, at most 30k triangles in at most 8 meshes.
2. **Stage set-piece.** One per stage, at least 24 studs tall, unique within the island. Place it inside a 60-degree cone centred on the view from the entry gate, so it reads on arrival.
3. **Skyline.** Each stage has at least 3 elements over 16 studs tall. The island rim never runs more than 32 studs at a constant height: vary the edge tiles by 1 to 6 voxels.
4. **Underside.** Stepped inverted massif, at least 120 studs deep under the centre, falling to 24 to 48 studs at the rim. Hanging drips, icicles or vines go every 16 to 32 studs of rim.
5. **Vistas.** Each stage keeps one rim opening at least 32 studs wide with nothing taller than 3 studs in it, facing outward or toward the next island. At least 80 percent of each stage's walkable points need line of sight to the island landmark, so props taller than 16 studs stay off the inner, massif-side edge of a stage.

### 2.6 Lighting and atmosphere per island
- Lighting is client-local and set by `src/Client/Ambient`. It crossfades over 2.0 s when the camera enters an island's bounds (from `Config.Islands[i].bounds`, not model bounding boxes, because models stream).
- Global settings: `Technology = ShadowMap`, `GlobalShadows = true`, `ShadowSoftness = 0.2`, `EnvironmentDiffuseScale = 0.4`, `EnvironmentSpecularScale = 0.2`.

| Preset | ClockTime | Brightness | OutdoorAmbient | ColorShift_Top | Atmosphere (Density, Offset, Color, Decay, Glare, Haze) | ColorCorrection (Saturation, Contrast, Tint) | Bloom (Intensity, Size, Threshold) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Hub, Puffmeadow | 15.3 | 2.6 | `#8C8FA8` | `#FFE2B8` | 0.28, 0.15, `#CFE6FF`, `#9FC4FF`, 0.1, 1.2 | 0.12, 0.08, `#FFF7EC` | 0.35, 22, 1.6 |
| Sugar Shelf | 17.2 | 2.3 | `#A48CA8` | `#FFD0E4` | 0.32, 0.2, `#FFD3E8`, `#FF9CC8`, 0.15, 1.6 | 0.18, 0.06, `#FFF0F6` | 0.4, 24, 1.5 |
| Glassreach | 10.5 | 3.0 | `#9AA8C8` | `#E6F2FF` | 0.30, 0.1, `#DDF0FF`, `#A9C8FF`, 0.3, 0.8 | 0.05, 0.12, `#F2F8FF` | 0.5, 20, 1.4 |
| Thunderhead | 18.6 | 1.6 | `#56627E` | `#B8C8E6` | 0.42, 0.05, `#8A9AB4`, `#3C4A5C`, 0.0, 2.4 | -0.05, 0.15, `#E6F0FF` | 0.6, 18, 1.2 |

- A stage may add `Stage.lighting` tweaks on top of its island preset, crossfaded over 1.5 s on entry and capped at:
  - ClockTime plus or minus 2.5;
  - Saturation plus or minus 0.1;
  - Atmosphere Density plus or minus 0.1;
  - a tint colour of its own.
  Example: Lantern Grove uses ClockTime 18.2 and Density +0.06.
- Reduced motion and photosensitivity rules from `ui_vfx_spec.md` section 6.3 still apply.

### 2.7 Do and don't (each has a measurable check)

| Do | Check |
| --- | --- |
| Use only F, S and T tiers | Validator: every vertex is on the 0.25, 0.5 or 1.0 lattice for the piece's declared tier |
| Keep 16 to 80 voxels on an object's longest axis | Validator reads `meta.voxels`; terrain and landmarks exempt |
| Colour only through palette roles | Validator: every UV falls inside a role swatch; no `Color` set except on Neon glow parts |
| Rotate in 90-degree steps | Layout validator: yaw in {0, 90, 180, 270}; no pitch or roll |
| Snap placements | Layout validator: X and Z modulo 1 = 0 (0.5 on F); Y modulo 0.5 = 0 |
| Give every stage a set-piece of 24 studs or more, visible from the entry gate | Layout validator: a raycast from the gate at 5 studs high reaches the set-piece bounding box |
| Keep the path clear | Layout validator: an 8-stud corridor from entry to exit has no solid piece; path length is at most 1.6 x the straight distance |
| Leave a vista | Rim opening of 32 studs or more with no piece taller than 3 studs |
| Stay inside the budget | Per-stage triangles, MeshParts, unique meshes, Neon and transparent counts (section 3.4) |
| Match shade ramps | Palette validator: shade = base x 0.80 (plus or minus 0.03) in lightness; light = base x 1.25 (plus or minus 0.05) |

| Don't | Check |
| --- | --- |
| Mix block sizes inside one object | One tier per piece in `meta.json` |
| Make parts under 0.25 studs | Validator: the smallest box edge is at least 0.25 |
| Use flat untextured colour on kit pieces | Validator: every non-Neon piece has an atlas UV set |
| Put Neon on big faces | No Neon face over 16 square studs; Neon count per stage at most 20 |
| Leave open floor | At most 20 percent of the walkable pad more than 12 studs from a prop of 2 studs or taller (spawn space still counts as props-allowed) |
| Use AI textures on voxels | Every texture on a kit piece must be a palette atlas id |
| Face props at the island centre | No `lookAt` placement in build scripts; yaw comes from the layout |
| Use Roblox smooth Terrain | No `Workspace.Terrain` voxels in the place |

---

## 3. World structure

### 3.1 Islands and stage grid
- Islands keep their ids and display names: Meadow (Puffmeadow), Candy (Sugar Shelf), Crystal (Glassreach), Storm (Thunderhead).
- Each island is a 5 x 5 grid of 128 x 128-stud cells. Columns run 0 to 4 west to east; rows run 0 to 4 north to south. The origin is the north-west corner at floor level.
- **Path.** It spirals clockwise and inwards. The outer ring holds stages 1 to 16, starting at the south-middle cell next to the hub or glider pad. The inner ring holds stages 17 to 19. Stage 20 (Summit) takes two cells: (2,1) and the centre (2,2).
- The four remaining inner cells, (1,1), (1,2), (1,3) and (2,3), are the **central massif**: stepped cliffs, a waterfall or fall, and the landmark's base. They are not walkable, but they are the vista core every stage looks toward.

```
row\col   0      1      2      3      4
  0      S7     S8     S9     S10    S11
  1      S6     ##     S20    S19    S12        ## = massif (landmark)
  2      S5     ##     S20*   S18    S13        S20* = summit plaza
  3      S4     ##     ##     S17    S14
  4      S3     S2     S1     S16    S15
                        ^ from hub bridge or glider pad
```

- **Floor heights** above the island origin:
  - stages 1 to 16: y = 5 x (stage - 1), so 0 to 75;
  - stage 17: 90; 18: 100; 19: 110; 20: 125;
  - massif top: 150 to 180; landmark tip: about 300 to 380.
- **Rises between stages:**
  - 5 studs between outer-ring stages: T_Ramp_Stairs_H5 in the gate passage, 1-stud steps.
  - 15 studs from 16 to 17: H15.
  - 10 studs on the inner ring: H10.
  - 15 studs at the summit: H15.
- **Cell anatomy:**
  - a 112 x 112 playable pad;
  - an 8-stud border band of cliff steps and rim between cells;
  - a gate passage 16 studs wide, centred on the shared edge between consecutive stages.
  Outer edges get the island rim: edge tiles, a low parapet, and an invisible 12-stud fall barrier (CanCollide, CanQuery false). Falling below `floorY - 30` sends the player to the stage waypoint.
- **Inside a stage pad:**
  - At least 60 percent of the pad is walkable within 1 stud of `floorY` (creature space). Up to 2 terraces may sit within plus or minus 4 studs.
  - Spawn zones cover at least 50 percent of the pad, with 12 studs of clearance around gates and the waypoint.

### 3.2 World layout and footprint

| Area | Origin (NW corner, floor) | Extent (studs) | Notes |
| --- | --- | --- | --- |
| Hub (Skyport) | centre (0, 0, 0) | 288 x 288 (3 x 3 cells of 96) | Plaza in the centre cell, 8 plots (64 x 64) in the 8 outer cells, all axis-aligned |
| Puffmeadow | (-320, 0, -880) | x -320 to 320, z -880 to -240 | Stage 1 is the south-middle cell, 96 studs north of the hub across the Puff Bridge (6 s walk) |
| Sugar Shelf | (480, 40, -1360) | x 480 to 1120, z -1360 to -720 | North-east of the hub, higher |
| Glassreach | (-1120, 80, -1360) | x -1120 to -480, z -1360 to -720 | North-west, higher still |
| Thunderhead | (-320, 140, -1840) | x -320 to 320, z -1840 to -1200 | Due north behind Puffmeadow, highest and darkest; looms over the skyline |

- **Total footprint:** x -1,120 to 1,120 and z -1,840 to 144, about 2,240 x 1,984 studs. Vertically, from about -260 (deepest underside) to about 560 (Thunder Anvil tip).
- **Gaps:** 160 studs between neighbouring islands, 96 between the hub and Puffmeadow. All islands can be seen from the hub plaza.
- **Travel:**
  - Hub to Puffmeadow stage 1: a walkable bridge.
  - Hub to other islands: a portal arch per island on the plaza, lit once that island's stage 1 is unlocked.
  - Summit to the next island: a glider pad, a 4 s scripted glide to the next island's stage 1 landing pad.
  - Any unlocked stage: waypoint travel (section 3.6).

### 3.3 Hub layout
- **Plaza** (centre cell, 96 x 96):
  - 4 island portal arches on its north half;
  - the Egg Shop (the existing restock shop) on the west side;
  - a "Highest stage" leaderboard board on the east side;
  - the Golden Flock gathering ring in the middle.
- **Plots** keep today's functions: Spawn, Pen, StartSpawnZone, stands, DailyGift, Rebirth, Index. Each is rebuilt from the kit at S tier.
  - The Sky Ladder is retired: the Puff Bridge and portals replace it.
  - `StartSpawnZone` is re-aligned to 0 degrees, keeping the first creature 15 studs from spawn.
- Hub upgrade stands stay on each plot.

### 3.4 Streaming and phone budgets
- **Workspace:**
  - `StreamingEnabled = true`, `StreamingMinRadius = 128`, `StreamingTargetRadius = 448`;
  - `StreamOutBehavior = Opportunistic`, `ModelStreamingBehavior = Improved`.
- **Per stage:** `Workspace.Islands.<Island>.Stages.<StageId>` holds:
  - Art chunks: 4 quadrant Models of 64 x 64, `ModelStreamingMode = Atomic`, so a quadrant never half-loads.
  - Collision: Default streaming.
  - Functional parts (gates, barrier anchors, waypoint, signs): a small Model with `ModelStreamingMode = Persistent`, at most 30 parts.
- **Per island:**
  - Underside and massif shell: up to 120 meshes, at most 160k triangles. Persistent, so islands always show as silhouettes.
  - Landmark: at most 30k triangles in at most 8 meshes. Persistent.
- `Islands` stop being Persistent as whole models; the DECISIONS 10 Dec rule changes to "plots, landmarks and island shells Persistent". Plots stay Persistent.

| Budget | Per stage | Per island shell | Landmark | Hub (plaza and 8 plots) |
| --- | --- | --- | --- | --- |
| Triangles (LOD0) | 40,000 | 160,000 | 30,000 | 60,000 |
| Visual MeshParts | 350 | 120 | 8 | 900 |
| Unique MeshIds | 50 (instancing) | 24 | 8 | 60 |
| Collision Parts | 120 | 60 | 8 | 200 |
| Neon parts | 20 | 30 | 20 | 40 |
| Transparent parts | 30 | 10 | 10 | 20 |
| PointLights | 6 | 0 | 4 | 12 |
| World particle emitters (not creatures) | 4 | 0 | 2 | 6 |

**Worst-case view** (radius 448, about 12 stages in range):

| Contribution | Triangles |
| --- | --- |
| 12 stages x 40k | 480k |
| 2 island shells | 320k |
| 4 landmarks | 120k |
| **Total at LOD0** | **about 920k** |

- Roblox LODs mesh detail at distance automatically. At the target radius, about 8 of those stages are past 200 studs, so the target is about 350k rendered triangles.
- Phone acceptance:
  - iPhone 14 class: 55 fps or more at the worst viewpoint (summit, looking at the hub).
  - iPhone 11 class: 30 fps or more at the same viewpoint.
  - Client memory 1,200 MB or less on the Developer Console.
  - Draw calls 1,500 or fewer.
- The tester measures all of these on Tue 15 Dec on the first finished Puffmeadow quarter. If they fail, cut to 30k triangles per stage and a target radius of 352.
- **Server creature budget:**
  - A stage spawns creatures only while a player is inside its StageZone or within 64 studs of it. It despawns its creatures 30 s after it empties.
  - `maxAlive` per stage: 8 to 12.
  - Server-wide cap: 120 live wild creatures (8 players x up to 2 active stages x 8, plus flock and Alphas).

### 3.5 Pens stay at the hub (decision and justification)
**Decision:** all 8 player plots and pens stay at the hub. Stages are where you hunt; the hub is where you collect, upgrade, rebirth and show off.

Why this is the better choice:
- **Multiplayer and flex.** Every pen in the server sits in one 288-stud space that everyone passes through. The Golden Flock gathers there and the leaderboard stands there. Moving pens out to stages would scatter 8 players over 80 cells, and nobody would see anybody's collection.
- **The return ritual.** Each session starts on your own plot: offline earnings, daily gift, egg-shop restock, the Index board. This is the "come back tomorrow" loop from the plan. A HUD button, "Continue: Windmill Rise", then takes you to your last stage in one tap.
- **Retention through visible progress.**
  - From the hub you see Puffmeadow's whole spiral climbing to the Great Puff Tree, and the other three islands behind it.
  - Portal arches light up as islands unlock.
  - Your pets bring a piece of the pen with you onto the stages, so you never feel cut off from your collection.
- **Build risk.** Plots, pens, stands, save data and the first-three-minutes script all assume one home plot. Moving pens would need 8 plot slots per island, or a portable pen with no visible flex, and would rework Economy, UI and QA in the last 12 days.
- **Friction is solved by travel.** Waypoint travel takes at most 3 s. Upgrade stands are copied to outposts (stages 5, 10, 15, 20 and each island's stage 1), so players rarely need the hub mid-run.

### 3.6 Gates, travel and stage tracking
- **Gate.** Each stage has one entry gate on the edge it shares with the previous stage. The gate has:
  - a kit arch (`G_GateArch_<Island>`);
  - a stage sign showing the name, stage number and requirement lines with ticks;
  - a paint barrier (`G_GateBarrier`, 16 x 20 studs).
- **Barrier.** Each client creates its own barrier locally for gates it has not unlocked: CanCollide true locally, which works because the client owns its character's physics.
- **Server enforcement.** Every 1 s the server checks each character's position against StageZones. A player inside a stage they have not unlocked is moved to the waypoint of their highest unlocked stage. Hitting this counts as a soft exploit; log it.
- **Unlock.**
  - The player walks to within 24 studs of the gate and taps the prompt (ProximityPrompt; on PC also E).
  - The client calls `UnlockStage`; the server checks every requirement, spends the coins and patches `stages`.
  - The client plays the barrier splat-burst (1.0 s), a fanfare, and the "NEW STAGE" banner on first entry.
- **First entry.** The server detects the first time a character's root enters the StageZone, grants `firstEntry` once (`stageVisited`), and sends `Notify("StageFirstEntry", { stageId })`.
- **Waypoints.**
  - Each stage has a pad near its entry gate.
  - A first visit "attunes" it: waypoint travel is available only to stages you have reached on foot, like the Bubble Gum Simulator Infinity portals.
  - The travel map panel lists attuned stages by island. `TravelToStage` has a 3 s cooldown and is blocked during cinematics. "Home" is a travel target too.
- **Player attributes:**
  - `CurrentStage`: the StageId whose zone holds the root, updated every 0.5 s on the server;
  - `HighestStage`: the order number;
  - `lastStage`: saved on change for "Continue".
- **Golden Flock.** The flock arrives at every occupied stage at once: `perPlayer` = 2 creatures spawn in each player's current stage (or the hub ring if they are home), capped at 12 in total. It uses each stage's `incomeScale`. The server-wide warning stays.

---

## 4. Stages, pacing and economy

### 4.1 Rules shared by all stages
- **Spawn rarity weights** by local index k (1 to 20) within an island, with t = (k - 1) / 19:

  | Rarity | Weight | Available from |
  | --- | --- | --- |
  | Common | 60 - 35t | k = 1 |
  | Uncommon | 25 + 5t | k = 1 |
  | Rare | 10 + 12t | k = 1 |
  | Epic | 4 + 10t | k = 3 |
  | Legendary | 0.8 + 3.2t | k = 6, and only where a Legendary species is in that stage's list |

  - Weights for rarities with no species on the stage are dropped.
  - 12 Dec rework: on islands 2 to 4 Epic is available from k = 1, and stages 1 to 4 carry the island's Rare and Epic species, so a new island does not start on Commons alone.
  - `spotlight` triples one species' weight within its rarity.
  - Luck multiplies Rare and above, as today.
- **Income scale:** `incomeScale = 1.16 ^ (order - 1) x 3 ^ (island - 1)`, where order is the global stage number 1 to 80 and island is 1 to 4 (`Economy.stage.islandIncomeStep`, 12 Dec rework). Stage 20: 16.8; stage 21: 58; stage 40: 979; stage 60: 57,200.0; stage 80: 3.3 x 10^6. Without the island step a new island's Commons were worth less than the old pen, and income stayed flat for 5 stages after every island gate.
- **Toughness:** `toughness = 1.05 ^ (order - 1)`. Paint needed = `Rarities.hitsToTame` x toughness. Stage 80 needs 47 x base, so a Legendary needs 282 paint.
- **Alpha** (stages 10 and 20 of each island, first entry only):
  - a reserved creature (`ReservedFor` = the player), scale x1.6, with a ground ring and nameplate;
  - 3 x the hits;
  - stage 10 gets the island's best Epic species, stage 20 its Legendary;
  - the tame is guaranteed when the paint fills and plays the Reveal cinematic.
  It reuses the Lucky Lure path.
- **Chest:** one hidden Paint Chest per stage (ProximityPrompt).
  - The first open pays a fraction of the next gate's coins: 30 percent at stage 1 rising to 45 percent at stage 80 (`Economy.chest`, minimum 50). It was 120 s of income, which paid 207 percent of the next gate on Meadow_04 and 5 percent on Storm_02.
  - The Index shows "Chests 14/20" per island. All 20 adds +5 percent income for that island.
- **Outpost** (stages 5, 10, 15, 20 and each island's stage 1): 4 shared upgrade stands, an egg altar and a waypoint. Meadow_01 has the waypoint only, because the hub stands are 96 studs away. The altar egg on stage 1 of islands 2 to 4 is that island's first-band pod.
- **Late stages (local 13 to 20):** every tame there rolls its finish twice and keeps the better (`Stage.finishLuck` 1.5 rising to 3), so the end of each island has something new to chase without new species.
- **FlockNest:** a decorative flock perch. The flock spawn picks a nest stage when the player's current stage has none nearby (cosmetic only for launch).

### 4.2 Stage table: Puffmeadow (island 1)
Columns:
- Cell: the 5 x 5 grid position (col, row).
- Floor: studs above the island origin.
- Spawns: bold marks the first stage a species appears on.
- Reach: average minutes from a fresh account to first entering the stage, from the pacing model (section 4.4).

Sugar Shelf, Glassreach and Thunderhead are in the appendix.

| # | Stage id | Name | Theme | Cell, floor | Spawns (bold = first appears) | Unlock | First-entry reward | New or exciting | Mechanics | Reach (min) |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Meadow_01 | Burrow Green | start lawn, rabbit burrows, the bridge from the hub | (2,4), y 0 | **PuffBun** (C) | start | 50 coins (15% of next gate) | First stage; the bridge walk from the hub | Chest, Outpost (waypoint only) | 0 |
| 2 | Meadow_02 | Clover Steps | 3 low clover terraces, 2-stud steps | (1,4), y 5 | PuffBun (C), **Mudlet** (U) | 250 coins | 106 coins (15% of next gate) | First Uncommon (Mudlet flees) | Chest | 1.4 |
| 3 | Meadow_03 | Mushroom Hollow | giant 20 to 30-stud mushrooms, shade | (0,4), y 10 | PuffBun (C), Mudlet (U), **Emberbrush** (R), **Glimmerhorn** (E) | 700 coins + 3 tames | Pet slot 1 | First Rare; pets unlocked | Chest, BouncePads (mushroom caps) | 2.7 |
| 4 | Meadow_04 | Pebble Brook | shallow stream with stepping stones | (0,3), y 15 | PuffBun (C), **Hopsprout** (C), Mudlet (U), Emberbrush (R), Glimmerhorn (E) | 3.3k coins | 1.6k coins (16% of next gate) | New species Hopsprout | Chest, Spotlight Hopsprout | 4.8 |
| 5 | Meadow_05 | Windmill Rise | hilltop outpost, windmill set-piece | (0,2), y 20 | PuffBun (C), Hopsprout (C), Mudlet (U), Emberbrush (R), Glimmerhorn (E) | 10k coins + 10 tames | Free Windmill Pod, 6k coins (16% of next gate) | First Epic; first outpost and egg altar | Chest, Outpost | 7.1 |
| 6 | Meadow_06 | Sunflower Rows | farm rows of 12 to 18-stud sunflowers | (0,1), y 25 | PuffBun (C), Hopsprout (C), Mudlet (U), Emberbrush (R), Glimmerhorn (E) | 38k coins | 13k coins (16% of next gate) | Tall maze-like rows | Chest | 9.7 |
| 7 | Meadow_07 | Beehive Orchard | fruit-tree rows, giant beehive tree | (0,0), y 30 | PuffBun (C), Hopsprout (C), Mudlet (U), **Burrowpup** (U), Emberbrush (R), Glimmerhorn (E) | 79k coins | Luck Boost 10 min, 23k coins (16% of next gate) | New species Burrowpup; Golden Flock nest | Chest, FlockNest, Spotlight Burrowpup | 13.3 |
| 8 | Meadow_08 | Bramble Maze | hedge maze, 3-stud walls (shots pass over) | (1,0), y 35 | PuffBun (C), Hopsprout (C), Mudlet (U), Burrowpup (U), Emberbrush (R), Glimmerhorn (E), **Bloomtrunk** (L) | 140k coins + Index 5 Meadow | Pet slot 2, 46k coins (16% of next gate) | Second pet slot | Chest | 16.2 |
| 9 | Meadow_09 | Lily Pond | round pond, lily pads, reeds | (2,0), y 40 | PuffBun (C), Hopsprout (C), Mudlet (U), Burrowpup (U), Emberbrush (R), **Mossloth** (R), Glimmerhorn (E), Bloomtrunk (L) | 280k coins | 86k coins (17% of next gate) | New species Mossloth | Chest, Spotlight Mossloth | 19.4 |
| 10 | Meadow_10 | Old Oak Glade | milestone glade under a 60-stud oak | (3,0), y 45 | PuffBun (C), Hopsprout (C), Mudlet (U), Burrowpup (U), Emberbrush (R), Mossloth (R), Glimmerhorn (E), Bloomtrunk (L) | 520k coins + 25 tames | Free Orchard Pod, Epic Alpha (Glimmerhorn), 150k coins (17% of next gate) | First Alpha fight; outpost | Chest, Outpost, Alpha | 23.1 |
| 11 | Meadow_11 | Fern Dell | sunken fern hollow, fox dens | (4,0), y 50 | Hopsprout (C), **Pebblit** (C), Mudlet (U), Burrowpup (U), Emberbrush (R), Mossloth (R), Glimmerhorn (E), Bloomtrunk (L) | 900k coins | 220k coins (17% of next gate) | New species Pebblit | Chest, Spotlight Pebblit | 26.6 |
| 12 | Meadow_12 | Hay Bale Farm | barn, hay bales, fences | (4,1), y 55 | Hopsprout (C), Pebblit (C), Mudlet (U), Burrowpup (U), Emberbrush (R), Mossloth (R), Glimmerhorn (E), Bloomtrunk (L) | 1.3M coins | Luck Boost 15 min, 308k coins (17% of next gate) | First Legendary on the island (Bloomtrunk) | Chest, FlockNest | 31.9 |
| 13 | Meadow_13 | Blossom Hills | pink blossom trees, petal drift | (4,2), y 60 | Hopsprout (C), Pebblit (C), Mudlet (U), Burrowpup (U), Emberbrush (R), Mossloth (R), Glimmerhorn (E), Bloomtrunk (L) | 1.8M coins + Index 7 Meadow | 363k coins (17% of next gate), Pet XP 50, finish chance x1.5 | Palette shift to blossom pinks | Chest, Weather (petal rate x2) | 34.8 |
| 14 | Meadow_14 | Waterfall Ledge | ledge beside the massif waterfall | (4,3), y 65 | Hopsprout (C), Pebblit (C), Mudlet (U), Burrowpup (U), Emberbrush (R), Mossloth (R), Glimmerhorn (E), Bloomtrunk (L) | 2.1M coins | 524k coins (17% of next gate), finish chance x1.5 | Biggest vista: waterfall drop | Chest | 38.9 |
| 15 | Meadow_15 | Cloudberry Bluffs | outpost on the south-east bluff, sea of cloud | (4,4), y 70 | Hopsprout (C), Pebblit (C), Burrowpup (U), Emberbrush (R), Mossloth (R), Glimmerhorn (E), Bloomtrunk (L) | 3M coins + 50 tames | Pet slot 3, Free Bluff Pod, 742k coins (18% of next gate), finish chance x2 | Third pet slot; outpost | Chest, Outpost | 43.5 |
| 16 | Meadow_16 | Kite Hill | windy hill, kites, bounce pads to sky ledges | (3,4), y 75 | Hopsprout (C), Pebblit (C), Burrowpup (U), Emberbrush (R), Mossloth (R), Glimmerhorn (E), Bloomtrunk (L) | 4.2M coins + Range 6 | 928k coins (18% of next gate), finish chance x2 | Bounce pads to floating ledges (chest on the top ledge) | Chest, BouncePads | 48.9 |
| 17 | Meadow_17 | Mossy Ruins | ruined stone arches, moss | (3,3), y 90 | Pebblit (C), Burrowpup (U), Mossloth (R), Glimmerhorn (E), Bloomtrunk (L) | 5.2M coins | 1.1M coins (18% of next gate), Pet XP 50, finish chance x2.5 | Ruins set-piece; first inner-ring stage | Chest | 52.7 |
| 18 | Meadow_18 | Lantern Grove | dusk grove, paper lanterns | (3,2), y 100 | Pebblit (C), Burrowpup (U), Mossloth (R), Glimmerhorn (E), Bloomtrunk (L) | 6.3M coins | Luck Boost 15 min, 1.7M coins (18% of next gate), finish chance x2.5 | Dusk lighting (ClockTime 18.2) | Chest, Weather | 58 |
| 19 | Meadow_19 | Puff Tree Roots | climb through the landmark's roots | (3,1), y 110 | Pebblit (C), Burrowpup (U), Mossloth (R), Glimmerhorn (E), Bloomtrunk (L) | 9.2M coins + Index 8 Meadow | 2M coins (18% of next gate), finish chance x3 | Inside the landmark | Chest | 64.3 |
| 20 | Meadow_20 | Puff Tree Crown | summit plaza under the Great Puff Tree | (2,1)+(2,2), y 125 | Pebblit (C), Burrowpup (U), Mossloth (R), Glimmerhorn (E), Bloomtrunk (L) | 11M coins + 100 tames | Free Crown Pod, Legendary Alpha (Bloomtrunk), badge, 2.8M coins (19% of next gate), finish chance x3 | Island finale: Legendary Alpha, glider to Sugar Shelf | Chest, Alpha, Outpost, Summit, FlockNest | 70.4 |

Island 2 gate (Candy_01): 15,000,000 coins and Index 7 Meadow, reached at about 77 minutes.

Columns Spawns, Unlock, First-entry reward and Reach were regenerated from Config on 12 Dec (economy rework). Coin rewards are shown at their value (a fraction of the next gate, the same for every player); "finish chance" marks the late-stage finish bonus.

### 4.3 New species needed
All are pack recolours (`source = "pack:<Id>"`), built with the existing recolour pipeline and approved by turntable. Sizes are template-scaled so that in-world height (template x `Rarities.scale`) is 3 to 8 studs for Common to Legendary.

| Id | Display name | Rarity | Island | Pack source | Movement | Pet trait | Priority |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Hopsprout | Hopsprout | Common | Meadow | TreeFrog | Walk (hopper) | Speed | P0 (18 Dec) |
| Pebblit | Pebblit | Common | Meadow | Gecko | Walk | Luck | P0 |
| Burrowpup | Burrowpup | Uncommon | Meadow | GuardDog | Walk | Luck | P0 |
| Mossloth | Mossloth | Rare | Meadow | Sloth | Walk | Coins | P0 |
| Bloomtrunk | Bloomtrunk | Legendary | Meadow | Elephant | Walk | Coins | P0 |
| Jellybob | Jellybob | Common | Candy | Jellyfish | Hover | Luck | P0 if Sugar Shelf launches |
| Mallowseal | Mallowseal | Uncommon | Candy | Seal | Walk | Paint | P0 if Sugar Shelf launches |
| Swirlpus | Swirlpus | Rare | Candy | Octopus | Hover | Luck | P0 if Sugar Shelf launches |
| Sugarsphinx | Sugarsphinx | Legendary | Candy | SandSphinx | Walk | Coins | P0 if Sugar Shelf launches |
| Glintpip | Glintpip | Common | Crystal | Penguin | Walk | Coins | P0 (launch 29 Dec) |
| Spiralshell | Spiralshell | Common | Crystal | Nautilus | Hover | Luck | P1 |
| Lanternfin | Lanternfin | Rare | Crystal | Anglerfish | Hover | Reach | P1 |
| Geodeback | Geodeback | Epic | Crystal | GiantIsopod | Walk | Paint | P1 |
| Zapwing | Zapwing | Common | Storm | Meganeura | Fly | Speed | P0 (launch 29 Dec) |
| Rumblecrab | Rumblecrab | Common | Storm | Crab | Walk | Coins | P1 |
| Gustfin | Gustfin | Uncommon | Storm | Barracuda | Fly | Reach | P1 |
| Thunderback | Thunderback | Epic | Storm | Silverback | Walk | Coins | P1 |

- Glassreach gains its first Common; today it starts at Uncommon. Puffmeadow and Sugar Shelf gain their first Legendary.
- Existing species keep their ids. Their `incomePerSecond` is rebased (section 4.5).

### 4.4 Pacing targets (from the model)
**The model** (appendix A3): one modelled free player with no purchases, no offline earnings and no flock.
- Active-play efficiency 70 percent. A tame takes 5 s of seeking, plus the shots at the current FireRate with 75 percent accuracy, plus 2 s of chase for non-Commons.
- The player picks the best of 4 visible creatures, fills the pen and replaces the weakest.
- Upgrades are bought when one costs no more than 30 percent of the next goal.
- Pet buffs are modelled as +25 percent paint from stage 3, +50 percent from stage 25, and +15 percent coins from stage 8.

Results are averaged over 8 seeds (spread about plus or minus 10 percent).

| Milestone | Reach (active minutes, 12 Dec rework) | Sessions at 15 min |
| --- | --- | --- |
| Stage 2 | 1.4 | first session |
| Stage 3 (pets unlocked) | 2.7 | first session |
| Stage 5 (first outpost, first Epic) | 7.1 | first session |
| Stage 7 | 13.3 | end of first session |
| Stage 10 (first Alpha) | 23.1 | session 2 |
| Stage 15 | 43.5 | session 3 |
| End of Puffmeadow (stage 20) | 70.4 | session 5 |
| Sugar Shelf unlocked (21) | 77.1 | session 6 |
| End of Sugar Shelf (40) | 246.8 | about day 5 to 7 |
| Rebirth 1 (needed for Glassreach) | 247 | on entering Candy_20 |
| End of Glassreach (60) | 487.2 | |
| Rebirth 2 (needed for Thunderhead) | 492 | on entering Crystal_20 |
| End of Thunderhead (80) | 767.4 | about 13 hours |
| Endgame rebirths 3+ | 19 to 51 minutes each | repeat for ever |

Longest gap between gates (model): Puffmeadow 6.3, Sugar Shelf 10.9, Glassreach 13.9 (the rebirth gate; 13.5 otherwise), Thunderhead 16.5 minutes. Islands 1 to 3 end within 5 percent of the 11 Dec targets (69.5, 247, 503). Thunderhead ends at about 767 instead of 957: the 957 needed 20 to 27-minute gates, which the 12 Dec audit ruled out (cap about 15).

What this means for retention:
- A new player passes 6 to 7 gates in a 12-minute first session, an unlock about every 2 minutes, with a reward on every first entry.
- After that, an unlock comes every 3 to 6 minutes on island 1, every 7 to 11 minutes on island 2, about 12 on island 3 and 12 to 16 on island 4.
- Something that is not coins (pet slot, free pod, luck boost, pet XP, Alpha, badge) is never more than 2 stages away from stage 30 on (tested).
- This matches the research: Pet Simulator 99's first areas cost 900, 2.5k, 8k, 20k, 60k, 150k and 400k coins, rising 2.5 to 3.2 times per area. Our early ratios are 4.8, 3.8, 2.4 and 3.2, then they flatten to 1.3 to 1.5.
- The 4 Jan kill gate needs a 12-minute session and 12 percent D1. A short goal (the next gate) is always on screen, and the D1 hook is a visible half-climbed spiral with the next pet slot two stages away.

### 4.5 Economy changes (numbers for Economy and data)
1. **Income = rarity rung x stage scale.**
   - Base `incomePerSecond` by rarity, the same for every island: Common 1, Uncommon 2.5, Rare 6, Epic 15, Legendary 40, Mythic 400, Secret 4,000.
   - `OwnedCreature` records `stageOrder`, the stage where it was tamed. Its income is `base x Stages[stageOrder].incomeScale x finish x boosts` (`incomeScale` = 1.16 ^ (order - 1) x 3 ^ (island - 1) since 12 Dec).
   - Egg and flock tames use the stage they came from. Hub eggs use the player's highest stage minus 2, kept inside the pod's own island (a Meadow Pod is at most a Meadow_20 creature).
   - Why: with today's per-island incomes, island 2's Commons (5/s) are worse than island 1's late Legendaries, so a new island looked useless for its first several stages. In the model, income stayed flat for 6 stages after each island gate.
2. **Toughness** `1.05 ^ (stageOrder - 1)` multiplies paint needed. `Rarities.hitsToTame` (1 to 8) is unchanged as the base.
3. **Gate costs:** the exact table is in appendix A2 (12 Dec rework: tuned by `tests/lib/pacing_tune.luau` against the target curve, with the rewards below included).
   - Displayed costs are rounded to 2 significant figures. They rise with order, except that a gate needing a rebirth may cost less than the one before it.
4. **Rebirth** (12 Dec rework: a goal, not a toll):
   - Costs 1,800,000,000, 500,000,000,000 and 170,000,000,000,000 for rebirths 1 to 3 (`Economy.rebirth.costSchedule`), then x 2.2 each. Available once `highestStage` is 40 or more.
   - Resets coins and upgrade levels only, except Pen Space (`keepUpgrades`): the pen never shrinks under the creatures in it. Keeps stages, waypoints, pen, index, pets and pet levels.
   - Income x2 per rebirth (`multiplierGrowth`; was +0.5).
   - Each rebirth levels one permanent perk the player picks (the `Rebirth` remote's `perkId`; Income if none): Income +25 percent, Luck +10 percent, Paint +10 percent per level (max 20, 10, 10) or Pen +1 slot (max 10).
   - Glassreach's gate needs 1 rebirth; Thunderhead's needs 2. After stage 80 rebirths repeat for ever as the endgame, about 20 to 50 minutes each in the model.
   - A pen over capacity (old saves, a lost BiggerPen pass) keeps every creature; only the best `penCapacity` earn, the rest rest until there is room.
5. **Upgrades:**
   - PaintStrength `maxLevel` 15 to 40 and `costGrowth` 1.65 to 1.42. Others unchanged.
   - In the model, upgrades stop mattering as a cost after island 2. Economy should review an upgrade-cost scale tied to `highestStage` after launch, using real data.
6. **Islands:** `Islands.unlock` is replaced by the first stage's gate. Keep `Islands` for `displayName`, `palette`, `music`, and the new `origin`, `bounds` and `lightingPreset`.
7. **Stage eggs:**
   - Sold at outpost altars: 4 per island (stages 5, 10, 15, 20).
   - Price = 0.4 x that stage's gate cost. Pool = that stage's species list.
   - `luckBonus` 1, or 1.5 on the summit pod. Stock 3 per restock, using the global restock clock.
   - The hub Egg Shop keeps its 4 slots, rolling from unlocked islands' pools. 12 Dec: a pod costs 0.35 x the gate after the player's highest stage (an older island's pod: after that island's last stage + 2), never below its `Eggs` price; the Prism rare slot costs 1.0 x the player's next gate. Island stage-1 altars sell the island's pod at 0.4 x that stage's gate. The audit found a 150-coin pod gave a near top-tier creature late in the game and Prism was the cheapest Mythic fishing.
8. **Offline earnings, release value and flock:** unchanged, but they use the new income formula.
9. **Rewards** (12 Dec rework, `Logic/Progress`):
   - First entry: every stage but Meadow_03 pays coins = a fraction of the next gate, 15 percent at stage 1 rising to 30 percent at stage 80. Chests pay 30 rising to 45 percent. Both used to be seconds of income, which ran inverted.
   - Non-coin rewards: pet slots (3, 8, 15, 21, 30), free pods (every outpost and every island's stage 1), luck boosts (local 4, 7, 12, 18), Pet XP to every equipped pet (local 3, 8, 13, 17; 50, 100, 150, 200 XP by island), Alphas and badges. From stage 30 something that is not coins is always within 2 stages.
   - Index: the first catch of a species pays a share of the player's current gate (2 percent for a Common up to 10 percent for a Legendary, 25 and 50 percent for Mythic and Secret), and every 3 species is a milestone (coins 20 percent, Luck Boost 15 min, coins 30 percent, Pet XP 100, repeating), granted automatically and counted in `PlayerData.indexMilestone`.
   - Pets: trait strength x the island tier of where the pet was tamed (Puffmeadow 1, Sugar Shelf 1.2, Glassreach 1.4, Thunderhead 1.6).
10. **Spawns** scale with the players in a stage (`Logic/Spawning`, `Economy.spawn`): maxAlive +50 percent of the stage's value per extra player up to 24, respawn / (1 + 0.5 per extra player), never under 1 s. The stage values are the one-player ones. Creatures applies it.
11. **Session lock:** a lock is stale after 4 minutes (was 15); autosave every 60 s is the heartbeat; a load that finds a live lock retries for 4 min 45 s instead of kicking after 30 s.
12. **Offers:** add a "GateStuck" trigger. If a player stands within 24 studs of a locked gate with less than 50 percent of its cost for 60 s, the server may offer 2x Coins. This respects the 8-minute and pen-full rules.

---

## 5. Pets and companions

### 5.1 What a pet is (P0 for launch)
- Any creature in the pen can be **equipped**. An equipped creature:
  - still counts in the pen and keeps earning;
  - is protected from auto-replace;
  - is hidden from the pen display;
  - follows its owner.
- **Slots** come from stage first-entry rewards:

  | Stage | Slots after |
  | --- | --- |
  | 3 | 1 |
  | 8 | 2 |
  | 15 | 3 |
  | 21 | 4 |
  | 30 | 5 |

  The new game pass **Pet Slots +2** (249 Robux) raises the maximum to 7.
- **Traits.** Each species has one trait (column in section 4.3; existing species in section 5.4). Trait strength:
  `traitBase[rarity] x finishMultiplier x (1 + 0.04 x (level - 1)) x islandTier[island it was tamed on]` (12 Dec: Puffmeadow 1, Sugar Shelf 1.2, Glassreach 1.4, Thunderhead 1.6).

  | Rarity | traitBase |
  | --- | --- |
  | Common | 3% |
  | Uncommon | 5% |
  | Rare | 8% |
  | Epic | 12% |
  | Legendary | 18% |
  | Mythic | 30% |
  | Secret | 50% |

  | Finish | Multiplier |
  | --- | --- |
  | None | 1 |
  | Wet Paint | 1.25 |
  | Prism | 1.6 |
  | Aurora | 2.2 |
  | Stormglass | 3 |

  Equipped pets' values add up per trait, then the cap applies:

  | Trait | Effect | Cap |
  | --- | --- | --- |
  | Paint | paint per hit | +200% |
  | Coins | all income, including offline | +150% |
  | Luck | multiplies luck; the global luck cap of 10 still applies | +100% |
  | Speed | WalkSpeed, from 16 | +40% (22.4) |
  | Reach | blaster range | +30% |

  Example: 3 Epic Paint pets at level 10 give 3 x 0.12 x 1.36 = +49 percent paint.
- **Levels 1 to 25.** Each tame by the owner gives every equipped pet XP equal to the tamed creature's rarity rank (1 to 7).
  - XP to the next level = 6 + 4 x level. Level 25 needs 1,344 XP in total, about 700 tames or 3 hours.
  - Level-ups pop a small toast and a ring on the pet.
- **Follow.** Client-side rendering for every player, from the Player attribute `EquippedPets`.
  - Pets sit on an arc 5 studs behind the owner, 3 studs apart. Hover and Fly species float 2 studs up.
  - Each pet's CFrame is lerped every frame. Ground height is re-sampled every 0.2 s by raycast against WorldGround.
  - The Walk clip plays above 2 studs/s, Idle below.
  - Pet height cap: 3.5 studs (Common to Epic), 4.5 (Legendary), 6 (Mythic and Secret).
  - Render caps per client: phone 12 pets in total (own first, then the nearest others within 80 studs), tablet 20, desktop 32. `lowEffects` halves these.
- **UI** (Interface):
  - a Pets tab in the Pen panel, with Equip, Unequip, trait and level shown;
  - "Equip best" (one tap: highest trait value per slot);
  - a HUD chip showing the summed buffs.

### 5.2 How pets drive progression and money
- A pet slot is the first-entry reward on 5 stages, so the "next stage" goal always has a reason beyond coins.
- Pets bring the pen's best creatures into the field. A Legendary following you is the flex that moves with the player, which pens at the hub cannot do.
- Paint and Reach pets cut tame time on tough late stages. Coins and Luck pets speed up gates and rare rolls. Every tame levels your pets, so tagging is never wasted, even with a full pen.
- **Monetisation at launch:**
  - Pet Slots +2 pass (249 Robux).
  - Existing Luck Boost and Lucky Lure work on stage eggs and the current stage.
  - The GateStuck offer (section 4.5).
- **After launch:**
  - Fusion: 3 of the same species and finish make the next finish tier, for coins.
  - Evolution: at level 25, a cosmetic "Elder" form.
  - Egg x3 open pass, pet storage, and a Pet XP potion product.

### 5.3 Build scope by 23 Dec
- **P0:** equip and unequip, slots, traits applied server-side, levels and XP, follow rendering, the Pets tab, the Pet Slots pass, save fields.
- **P1 (after launch):** fusion, evolution, pet-specific abilities, pets on the leaderboard, trading.
- **Estimate:**

  | Role | Work | Time |
  | --- | --- | --- |
  | Pets builder | `src/Server/Pets`, `src/Client/Pets` | 1.5 days |
  | Economy | buff maths in `src/Shared/Logic/PetMath.luau`, with a Lune test | 0.5 day |
  | Interface | Pets tab and HUD chip | 1 day |
  | Commerce | the pass | 0.25 day |

### 5.4 Traits of existing species

| Trait | Species |
| --- | --- |
| Coins | PuffBun, Mudlet, Gumdrop, Glacier, TempestWhale |
| Paint | Emberbrush, Glimmerhorn, Taffycat, Shardhorn, Thunderpaw, Stormmane, AuroraRay |
| Speed | Sherbet, Frostnip, Voltstripe |
| Reach | Sugarflick |
| Luck | Tundrabell, Nimbusneck, HaloRam |

---

## 6. Reusable asset kit

### 6.1 Toolchain (built first, by the kit toolsmith)
Everything is pure Python 3 with numpy and Pillow, so it runs in the cloud with no Blender. Files go under `assets/world/tools/`:
- `voxelkit.py`:
  - `VoxelGrid(tier)`; fill helpers (box, sphere-stepped, cone-stepped, noise relief);
  - role painting;
  - a greedy mesher capped at 16 x 16 and lattice-aligned;
  - OBJ export with atlas UVs, collision-box export (greedy at 1-stud resolution for T, at most 12 boxes per prop) and `meta.json`.
  Built on the existing `world.py` `Grid`.
- `palette.py`: palette JSON to 1024 px atlas PNG (seeded jitter cells); runs the cohesion and ramp checks.
- `validate_kit.py`: lattice, tier, voxel span, triangles, UV-in-swatch, pivot, smallest box. Exit code 1 on failure.
- `preview.py`: a software rasteriser (numpy) for 3/4 contact sheets at 512 px with the area atlas applied, for Cameron's daily approval sheet.
- `layoutgen.py`: stage layout generator (section 7.3) and `validate_layout.py` (section 2.7 checks and section 3.4 budgets).
- **Output per piece:** `assets/world/kit/<category>/<KitId>/` containing `<KitId>.obj`, `<KitId>.col.json`, `<KitId>.meta.json` and `<KitId>.vox.json` (the source grid, so pieces can be regenerated). Previews go to `assets/world/kit/_previews/<KitId>.png`.
- **Studio:** the orchestrator uploads each `.obj` as a mesh and records it in `assets/world/kit/uploaded_ids.json`:
  `{ KitId: { meshId, tris, uploadedAt } }` and `{ PaletteId: imageId }`.
  `tools/studio/world/BuildStages.luau` (orchestrator, new) builds `ServerStorage.WorldKit.<KitId>` MeshPart templates, then places layouts.

### 6.2 Naming and folders
- **KitId** = `<Prefix>_<Name>[_<Size>][_<Variant>]`.
  - Name is PascalCase. Size is S, M, L, XL, a number of studs, or H8/H16/H24 for heights. Variant is A to D.
  - Examples: `T_Ground_Flat_A`, `T_Cliff_Straight_H16_B`, `N_Tree_Puff_L_C`, `G_GateArch_Meadow`.
- **Prefixes:**

  | Prefix | Category | Prefix | Category |
  | --- | --- | --- | --- |
  | T | terrain | O | outposts and interactables |
  | N | nature | H | hub |
  | C | candy | P | plot |
  | X | crystal | L | landmarks |
  | St | storm | K | sky |
  | G | gates and signs | B | bridges |
  | F | fences and rails | | |

- **PaletteId** = `<Island>_<A..E>[b]` or `Hub`, for example `Meadow_C`, `Meadow_Cb`.
- **StageId** = `<IslandId>_<NN>`, for example `Meadow_07`.
- **Folders:**
  - `assets/world/kit/terrain/`, `nature/`, `candy/`, `crystal/`, `storm/`, `structures/`, `landmarks/`, `sky/`, `hub/` (one owner each, section 7.1)
  - `assets/world/palettes/<PaletteId>.json`, `<PaletteId>.png`
  - `assets/world/layouts/<Island>/<StageId>.json`, plus `_island.json` (shell, massif, landmark, rim)
  - `assets/world/layouts/Hub/hub.json`
  - `assets/world/tools/`
  - `assets/world/legacy/`: today's box JSON moves here once Puffmeadow ships (BuildWorld keeps working until then)
- **In Studio:**
  - Each placed instance is named after its KitId, with attributes `KitId`, `Palette` and tag `KitPiece`.
  - `Workspace.Islands.<Island>.Stages.<StageId>.{Art, Collision, Functional}`, plus `Workspace.Islands.<Island>.{Shell, Landmark}`.

### 6.3 Kit list
- Tier: F 0.25, S 0.5 or T 1.0 studs per voxel.
- Footprint is W x D x H, given in voxels, then studs.
- Triangle figures are ceilings per variant.
- Priority:

  | Priority | Meaning |
  | --- | --- |
  | P0 | needed for Puffmeadow and the hub by Test 2 (18 Dec) |
  | P0c | needed for Sugar Shelf by Test 3 (20 Dec) |
  | P1 | Glassreach and Thunderhead (all 4 islands ship at launch, Tue 29 Dec; section 7.6) |
  | P2 | nice-to-have |

**Terrain (T tier)**

| KitId | What | Footprint vox / studs | Variants | Islands | Tris | Priority |
| --- | --- | --- | --- | --- | --- | --- |
| T_Ground_Flat | ground tile, 2-voxel top layer, micro-relief of 1 voxel | 16x16x4 / 16x16x4 | A-D relief | all | 500 | P0 |
| T_Ground_Edge_Straight | rim tile: top, stepped overhang, drips | 16x16x14 / same | A-C x drip style (grass, icing, icicle, rain) | all | 900 | P0 (grass), P0c (icing) |
| T_Ground_Edge_CornerOut | rim outer corner | 16x16x14 | A-B x drip style | all | 900 | P0 |
| T_Ground_Edge_CornerIn | rim inner corner | 16x16x14 | A-B x drip style | all | 900 | P0 |
| T_Cliff_Straight_H8/H16/H24 | stepped cliff face between levels, 4-6 voxels deep | 16x6x8/16/24 | A-B roughness | all | 1,200 | P0 |
| T_Cliff_CornerOut / CornerIn (per height) | cliff corners | 6x6xH / 16x16xH | A | all | 1,000 | P0 |
| T_Ramp_Stairs_H5 / H10 / H15 | 1-stud steps, 16 wide (gate passages) | 16x10x5 / 16x20x10 / 16x30x15 | A-B | all | 600 | P0 |
| T_Path_Straight / Corner / Tee / Cross / End | inlaid path 8 wide, 1 voxel proud (S tier) | 32x32x1 / 16x16x0.5 | A-B edge | all | 400 | P0 |
| T_Stream_Straight / Bend | 8-wide stream inlay, translucent water layer | 16x16x2 | A | Meadow | 600 | P0 |
| T_Water_Pool (edge, corner, centre) | pond set, 2 deep | 16x16x2 | A | Meadow, Candy, Storm | 600 | P0 (Meadow_09), P0c |
| T_Waterfall_8x32 | stepped translucent fall | 8x4x32 | A-B | Meadow, Candy, Crystal | 1,500 | P0 |
| T_Underside_Chunk_32 | hanging underside block | 32x32x24/48/72 | A-D shape x 3 depths | all | 2,500 | P0 |
| T_Underside_Tip | final stalactite | 16x16x40 | A-C | all | 1,500 | P1 |
| T_Massif_Block_32 | central peak mass, stepped | 32x32x32 | A-D | all | 2,500 | P0 |
| T_Rim_Parapet_16 | low rim wall, fall-barrier anchor | 16x2x3 | A-C | all | 300 | P0 |
| T_GapFill_8 | 8-stud border band between cells | 8x16x4 | A-B | all | 400 | P0 |

**Nature (S tier unless noted)**

| KitId | What | Footprint vox / studs | Variants | Islands | Tris | Priority |
| --- | --- | --- | --- | --- | --- | --- |
| N_Tree_Puff_S / M / L | round puff-canopy tree | 12x12x24 / 6x6x12; 20x20x40 / 10x10x20; 32x32x64 / 16x16x32 | A-C each | Meadow (Hub) | 900 / 1,800 / 3,000 | P0 |
| N_Tree_Fruit_M | orchard tree with fruit voxels | 16x16x28 / 8x8x14 | A-B | Meadow | 1,500 | P0 |
| N_Tree_Blossom_M / L | blossom canopy | as Puff M / L | A-B | Meadow | 1,800 / 3,000 | P0 |
| N_Tree_Oak_XL (T) | 60-stud milestone oak | 48x48x60 / same | A | Meadow_10 | 8,000 | P0 |
| N_Bush_S / M | bush | 6x6x4 / 3x3x2; 10x10x6 / 5x5x3 | A-C | all (palette) | 300 / 600 | P0 |
| N_Hedge_Wall_8 | maze hedge wall, 3 tall | 16x4x6 / 8x2x3 | A-B | Meadow | 300 | P0 |
| N_Flowers_Patch (F) | flower cluster | 16x16x4 / 4x4x1 | A-D (accent roles) | Meadow, Hub | 400 | P0 |
| N_GrassTuft (F) | tuft | 8x8x6 / 2x2x1.5 | A-C | Meadow, Storm | 150 | P0 |
| N_Mushroom_S / L | mushroom | 8x8x10 / 4x4x5; 16x16x20 / 8x8x10 | A-B | Meadow | 500 / 1,200 | P0 |
| N_Mushroom_XL (T) | giant mushroom with bounce cap | 20x20x28 / same | A-B | Meadow_03 | 2,500 | P0 |
| N_Rock_S / M / L | rocks | 4x4x3 / 2x2x1.5; 8x8x6 / 4x4x3; 16x12x10 / 8x6x5 | A-C each | all | 200 / 400 / 900 | P0 |
| N_Boulder_XL (T) | big boulder | 12x10x8 | A-B | all | 900 | P1 |
| N_Sunflower | sunflower | 4x4x24-36 / 2x2x12-18 | A-C heights | Meadow | 400 | P0 |
| N_Reeds / N_LilyPad (F) | pond edge | 8x8x12 / 2x2x3; 12x12x1 / 3x3x0.25 | A-C | Meadow | 200 | P0 |
| N_Fern (F) | fern | 12x12x8 / 3x3x2 | A-B | Meadow | 300 | P1 |
| N_Log | fallen log | 16x4x4 / 8x2x2 | A-B | Meadow | 300 | P1 |
| N_HayBale | bale | 6x4x4 / 3x2x2 | A-B | Meadow | 120 | P0 (Meadow_12) |
| N_Vine_Hang | hanging vine under rims | 2x2x16 / 1x1x8 | A-C | Meadow, Candy | 150 | P0 |

**Candy (S tier)**

| KitId | What | Footprint vox / studs | Variants | Tris | Priority |
| --- | --- | --- | --- | --- | --- |
| C_Lollipop_M / L | lollipop | 4x4x24 / 2x2x12; 8x8x48 / 4x4x24 | A-C swirl | 600 / 1,000 | P0c |
| C_Lollipop_XL (T) | 30-stud spire lollipop | 10x10x30 | A-B | 1,500 | P0c |
| C_CandyCane_M / L | cane | 6x2x24 / 3x1x12; 10x4x48 / 5x2x24 | A-B | 600 / 900 | P0c |
| C_CottonCandyTree_M / L | tree replacement | as N_Tree_Puff M / L | A-C | 1,800 / 3,000 | P0c |
| C_GumdropBush | gumdrop cluster | 10x10x6 / 5x5x3 | A-C | 500 | P0c |
| C_WaferBlock | wafer block | 8x8x4 / 4x4x2 | A-B | 300 | P0c |
| C_MarshmallowStack | marshmallow stack | 8x8x16 / 4x4x8 | A-C | 500 | P0c |
| C_ChocolateRock_S / M / L | chocolate rocks | as N_Rock | A-C | 200-900 | P0c |
| C_JellyCube | translucent jelly cube | 8x8x8 / 4x4x4 | A-C colours | 150 | P0c |
| C_DonutArch | donut arch | 32x8x24 / 16x4x12 | A-B | 1,500 | P0c |
| C_Sprinkles (F) | sprinkle scatter | 16x16x1 / 4x4x0.25 | A-C | 300 | P0c |
| C_CupcakeHouse | outpost building | 24x24x28 / 12x12x14 | A | 3,500 | P0c |
| C_TaffyMachine, C_SphinxStatue (T), C_SodaGeyser | set-pieces | about 20x20x24 studs | A | 6,000 each | P0c (Taffy, Sphinx), P1 |

**Crystal and Storm sets (S tier, P1)**

| Set | Pieces |
| --- | --- |
| Crystal | X_Crystal_S/M/L, X_IceSpire_L, X_FrostPine_M/L, X_IceBoulder, X_Geode_Split, X_IcicleRow, X_SnowDrift, X_IceBridge_16, X_FrostbellChapel (set-piece) |
| Storm | St_LightningRod_M/L, St_SlateSpire, St_BoltStone, St_CloudShelf_16 (T, walkable), St_StormFlower (F), St_Puddle (F), St_Turbine (set-piece), St_AnvilForge (set-piece), St_Dock |

Footprints follow the Nature size classes: S 2 to 6 studs, M 8 to 14, L 16 to 24. Triangles: 400 to 3,000; set-pieces 6,000.

**Structures, interactables, hub and plot (S tier unless noted)**

| KitId | What | Footprint vox / studs | Variants | Islands | Tris | Priority |
| --- | --- | --- | --- | --- | --- | --- |
| G_GateArch_<Island> | stage gate arch, 16-wide passage | 40x8x48 / 20x4x24 | Meadow, Candy, Crystal, Storm | per island | 2,500 | P0, P0c, P1 |
| G_GateBarrier | paint wall (client-local), Transparency 0.25 | 32x1x40 / 16x0.5x20 | A | all | 200 | P0 |
| G_Sign_Stage | sign plate with SurfaceGui | 12x2x8 / 6x1x4 on a post 10 tall | A-B per island | all | 300 | P0 |
| G_Sign_Arrow (F) | direction arrow | 12x2x6 / 3x0.5x1.5 | A | all | 120 | P1 |
| B_Bridge_16 / B_Bridge_End | plank bridge, 8 wide, rope rails | 32x16x12 / 16x8x6 | A-B | all | 900 | P0 (Puff Bridge 96 studs = 6 segments) |
| F_Fence_8 / F_FencePost / F_FenceGate | wooden fence | 16x1x6 / 8x0.5x3 | A-B | Meadow, Hub | 200 | P0 |
| F_Rail_Rim | rim railing | 32x1x4 / 16x0.5x2 | A-B | all | 200 | P1 |
| O_WaypointPad | travel pad with island rune (8 small Neon voxels) | 16x16x2 / 8x8x1 | per island accent | all | 400 | P0 |
| O_OutpostHut | outpost hut | 24x24x28 / 12x12x14 | A per island | all | 3,500 | P0 |
| O_UpgradeStand_1-4 | stand rebuilt at S tier; 6x4 sign on +Z | 12x12x20 / 6x6x10 | 4 | all, Hub | 900 | P0 |
| O_EggAltar | egg altar | 12x12x16 / 6x6x8 | per island | all | 900 | P0 |
| O_PaintChest (F) | hidden chest | 12x8x10 / 3x2x2.5 | per island | all | 500 | P0 |
| O_BouncePad | bounce pad | 12x12x3 / 6x6x1.5 | per island | all | 300 | P0 |
| O_GliderPad | summit glider pad and kite | 32x32x12 / 16x16x6 | per island | all | 2,000 | P0 |
| O_Lantern_Post | lantern post | 2x2x12 / 1x1x6 | A-B | all | 150 | P0 |
| O_Banner | banner pole | 2x8x20 / 1x4x10 | island colours | all | 200 | P1 |
| O_Windmill | Meadow_05 set-piece | 32x32x60 / 16x16x30 | A | Meadow | 5,000 | P0 |
| O_Barn | Meadow_12 set-piece | 40x32x32 / 20x16x16 | A | Meadow | 4,000 | P0 |
| O_RuinArch | ruined arch | 24x8x28 / 12x4x14 | A-C | Meadow, Crystal | 1,500 | P0 |
| O_BeehiveTree | Meadow_07 set-piece | 32x32x60 / 16x16x30 | A | Meadow | 5,000 | P0 |
| O_KiteTower | Meadow_16 set-piece | 16x16x60 / 8x8x30 | A | Meadow | 3,000 | P0 |
| H_PlazaTile (T) | plaza paving | 16x16x2 | A-C | Hub | 300 | P0 |
| H_Portal_<Island> | island portal arch | 48x12x56 / 24x6x28 | 4 | Hub | 3,000 | P0 (Meadow, Candy), P1 |
| H_Leaderboard | leaderboard board | 24x4x20 / 12x2x10 | A | Hub | 800 | P0 |
| P_PenFence / P_PenFloor / P_SpawnPad / P_IndexBoard / P_GiftChest / P_RebirthShrine | plot props rebuilt at S tier to their current footprints (26x26 pen, 6x6 bases) | as today, in S voxels | A | Hub | 300-1,500 | P0 |

**Landmarks (T tier)**

| KitId | Size (studs) | Meshes | Tris | Priority |
| --- | --- | --- | --- | --- |
| L_GreatPuffTree | 64x64x200 | 8 | 30,000 | P0 |
| L_SugarloafSpire | 56x56x220 | 8 | 30,000 | P0c |
| L_GlassCrown | 72x72x220 | 8 | 30,000 | P1 |
| L_ThunderAnvil | 120x80x240 | 8 | 30,000 | P1 |

**Sky (S tier)**

| KitId | What | Footprint (studs) | Variants | Tris | Priority |
| --- | --- | --- | --- | --- | --- |
| K_Cloud_S / M / L | clouds | 12x8x6 / 24x14x8 / 48x24x12 | A-F | 600-2,000 | P0 |
| K_SkyRock_S / M | floating islets near rims (T) | 8-24 | A-D | 600-1,500 | P1 |
| K_CloudSea | flat translucent cloud layer under the world, textured | 2,400x2,000 | | 2 tris | P1 |

**Launch count:** about 70 P0 pieces (Puffmeadow and hub), plus about 25 P0c pieces (Sugar Shelf). With A to D variants, that is about 150 meshes.

---

## 7. Production plan

### 7.1 Agents and folder ownership (no overlaps)
These are new rows for `AGENTS.md`; the orchestrator adds them. Every role is on its own branch.

| Role | Owns (writes only here) | Delivers |
| --- | --- | --- |
| Kit toolsmith | `assets/world/tools/` | voxelkit, palette, validators, preview, layoutgen (day 1, blocks everyone) |
| Kit modeller: terrain | `assets/world/kit/terrain/`, `assets/world/kit/sky/` | terrain and sky pieces |
| Kit modeller: nature | `assets/world/kit/nature/` | trees, rocks, flowers, mushrooms |
| Kit modeller: structures | `assets/world/kit/structures/`, `assets/world/kit/hub/` | gates, bridges, fences, outposts, interactables, hub and plot props |
| Kit modeller: themes | `assets/world/kit/candy/` (then `crystal/`, `storm/`) | island-themed props |
| Landmark modeller | `assets/world/kit/landmarks/` | 4 landmarks and set-pieces listed as landmarks |
| Palette and texture | `assets/world/palettes/` | atlases A to E plus b variants per island, the hub atlas, skybox briefs |
| Layout builder: Puffmeadow | `assets/world/layouts/Meadow/`, `assets/world/layouts/Hub/` | 20 stage layouts, island shell, hub |
| Layout builder: Sugar Shelf | `assets/world/layouts/Candy/` | 20 stage layouts, shell |
| Creature art (existing art lead) | `assets/creatures/`, `assets/art-direction/` | 17 new species recolours, turntables |
| World systems (new) | `src/Server/World/`, `src/Client/World/` | StageZones, gates, client barriers, server enforcement, waypoints, travel, chests, bounce pads, glider, first-entry detection, CurrentStage |
| Pets (new) | `src/Server/Pets/`, `src/Client/Pets/` | equip, follow rendering, XP, buff hand-off to Logic |
| Economy and data | `src/Server/Data`, `src/Shared/Config`, `src/Shared/Logic` | `Config/Stages.luau`, `Config/Pets.luau`, the rebase, gate checks, PetMath, migration v2 (in Data), Lune tests |
| Creatures and combat | `src/Server/Creatures`, `src/Client/Blaster` | per-stage spawning, activity rules, Alphas, toughness, flock per stage |
| Interface | `src/Client/UI` | stage banner, stage HUD strip, gate sign UI, travel map panel, Pets tab, Continue button |
| World VFX (Ambient) | `src/Client/Ambient` | island lighting presets, stage tweaks, barrier splat-burst FX |
| Monetisation and analytics | `src/Server/Commerce`, `src/Server/Analytics` | Pet Slots pass, stage progression events, GateStuck offer |
| Orchestrator | `src/Shared/Contracts`, `tools/studio/`, `default.project.json`, `AGENTS.md`, Studio | contracts (section 8), BuildStages, uploads, streaming settings, merges |
| Independent tester | `qa/` | phone performance, walkthrough of every stage, visual checks against section 2.7 |

### 7.2 Order of work and dependencies
1. **Contracts first** (orchestrator, Fri 11 Dec evening): the section 8 types, PlayerData v2, World names, remotes. Everything in code depends on these.
2. **Toolchain** (toolsmith, Sat 12 Dec): `voxelkit.py`, `palette.py`, `validate_kit.py`, `preview.py`. Modellers start once `voxelkit` and `validate_kit` exist, about midday Sat. Palettes start the same day.
3. **P0 kit** (four modellers in parallel, Sat 12 to Mon 14 Dec).
   - The orchestrator uploads in batches twice a day.
   - Cameron approves one contact sheet a day (about 10 minutes).
   - Landmark (Great Puff Tree) by Mon 14 Dec.
4. **Layouts:**
   - `layoutgen.py` by Sun 13 Dec.
   - Puffmeadow layouts Mon 14 to Tue 15 Dec, using the P0 kit as it lands; missing pieces get placeholder ids in the JSON.
   - BuildStages builds them in Studio on Tue 15 Dec.
5. **Systems** (World systems, Pets, Economy, Creatures, Interface, Ambient) build in parallel against contracts from Sat 12 Dec, with Lune tests. They meet in Studio on Wed 16 Dec.
6. **Island 1 ships first:** Puffmeadow complete and play-tested before any Sugar Shelf layout starts. Candy kit and palettes run alongside from Tue 15 Dec. Candy layouts run Thu 17 to Sat 19 Dec.
7. **Performance gate:** the tester runs phone checks on Tue 15 Dec (the first 5 Puffmeadow stages) and again on Fri 18 Dec. If they fail, the section 3.4 fallbacks apply before more layouts are built.

### 7.3 How a stage layout is made (layout builders)
1. Run `layoutgen.py <StageId>`:
   - Reads Config-like stage data (cell, floorY, palette, mechanics) from `assets/world/layouts/<Island>/_stages.json`, which is kept in step with `Config/Stages.luau` by the layout builder.
   - Generates:
     - an 8 x 8 terrain tile height map with up to 2 terraces;
     - border cliffs to neighbours at their floor heights;
     - an 8-stud path from the entry gate to the exit gate along a smoothed polyline;
     - Poisson-disk prop scatter in 4 size classes (minimum spacing: XL 24, L 12, M 6, S 3 studs);
     - placements for the set-piece, waypoint, chest, outpost and functional parts.
   - Seeded by StageId.
2. Hand pass in JSON: move the set-piece into the entry cone, add the theme props, tune density.
3. Run `validate_layout.py`: grid, yaw, path corridor, set-piece sightline, vista opening, budgets. It must pass.
4. Run `preview.py --stage`: top-down and entry-gate views go into the daily approval sheet.

Layout JSON format:

```json
{ "stageId": "Meadow_07", "palette": "Meadow_B", "cell": [0, 0], "floorY": 30,
  "pieces": [ { "kit": "N_Tree_Fruit_M_A", "p": [12, 0, -20], "yaw": 90, "solid": true } ],
  "functional": { "waypoint": [ -40, 0, 44 ], "gateIn": { "p": [0, 0, 60], "yaw": 0 },
                  "spawnZones": [ { "p": [0, 0, 0], "size": [96, 12, 80] } ],
                  "chest": { "p": [48, 0, -50], "yaw": 180 }, "eggAltar": null, "stands": null } }
```

Coordinates are stage-local: the origin is the cell centre at `floorY`, -Z is north, in studs.

### 7.4 What fits before each gate (honest estimate)

Superseded by section 7.6 (Cameron, 11 Dec: all 4 islands at launch, Tue 29 Dec). Kept for the record.

| Gate | Date | Realistic content |
| --- | --- | --- |
| Test 2 (art and content) | Fri 18 Dec | Puffmeadow 20/20 stages built and dressed; hub rebuilt; Great Puff Tree; gates, waypoints, chests, first-entry rewards, Alphas; 5 new Meadow species; pets equip and follow (traits on, UI basic); economy rebase live. Sugar Shelf kit 70 percent, layouts not started. Old islands still in the place but hidden from travel. |
| Test 3 (feature complete) | Sun 20 Dec | Sugar Shelf 20/20 stages built (dressing at about 85 percent of Puffmeadow's density); 4 Candy species; Sugarloaf Spire; pets full P0 (levels, Pets tab, pass); GateStuck offer; analytics; phone performance pass. Glassreach and Thunderhead are locked shells with landmark silhouettes (Persistent shells only, no stages). |
| Friends test | 21 to 22 Dec | Fixes only. |
| Launch | Wed 23 Dec | Puffmeadow and Sugar Shelf, 40 stages, about 4 hours of content to the end of island 2. Islands 3 and 4 signed "Opens 30 Dec" and "Opens 6 Jan". |
| Update 1 | Wed 30 Dec | Glassreach 20 stages and 4 species (kit and layouts built 23 to 29 Dec). |
| Update 2 | Wed 6 Jan | Thunderhead 20 stages and 4 species. This comes after the 4 Jan kill gate: build it only if the gate says continue. |

**Effort behind this.**

| Item | Agent-days |
| --- | --- |
| Toolchain | 1.0 |
| P0 kit: about 70 pieces at 20 to 40 minutes each with validation, over 4 modellers | 2.5 |
| Candy kit | 1.5 |
| Two landmarks | 2.0 |
| 40 layouts at about 45 minutes each with a hand pass, over 2 layout builders | 2.0 each |
| World systems | 2.5 |
| Pets | 1.5 |
| Economy | 1.5 |
| Interface | 2.0 |
| Creatures | 1.0 |
| Ambient | 0.5 |

**What would break this plan:**
- Mesh upload or moderation delays. Mitigation: upload in batches from Sat, and keep the box-JSON path as a fallback for any piece stuck over 12 hours.
- Cameron's approval bandwidth. Mitigation: one contact sheet a day, with approvals by exception.
- Phone performance below target on Tue 15 Dec. Mitigation: the section 3.4 fallback.
- Studio being a serial step for the orchestrator.

**If Cameron wants all 4 islands at launch:** add about 5 days for kit sets, landmarks and 40 more layouts, which means launching around Tue 29 Dec. I recommend against it (section 0, decision 1).

**Cut order if behind on 18 Dec** (keep the stage count, cut density and extras):
1. b sub-variant atlases (use the A to E atlases only);
2. Candy set-pieces beyond Taffy and Sphinx;
3. BouncePads and the Weather tweaks;
4. Hand-pass density on Candy stages 11 to 19 (generator output only).

Never cut: gates, the 20-stage count, landmarks, the vista and sightline rules.

### 7.6 Schedule for all 4 islands at launch (Cameron's decision, replaces 7.4 dates)

Island order stays: each island is complete and play-tested before its layouts are signed off, but kit and palettes for islands 3 and 4 start now, in parallel, so they are ready when layout builders reach them.

| Gate | Date | Content |
| --- | --- | --- |
| Test 2 | Fri 18 Dec | Puffmeadow 20/20 and hub dressed, Great Puff Tree, all world systems, pets equip and follow, economy rebase, 5 Meadow species. Candy and Crystal kit at least 70 percent. |
| Test 3 | Tue 22 Dec | Sugar Shelf 20/20 and Glassreach 20/20 built; Sugarloaf Spire and the Glassreach landmark; 8 more species; pets full P0 and pass; analytics. Storm kit complete. |
| Test 4 (feature complete) | Sat 26 Dec | Thunderhead 20/20 and landmark; 4 Storm species; phone performance pass on all 80 stages. |
| Friends test | 27 to 28 Dec | Fixes only. |
| Launch | Tue 29 Dec | 80 stages, about 16 hours to finish. |

Extra agents this needs, all running in parallel from 12 Dec: a themes modeller per island set (candy, crystal, storm), a landmark modeller, and four layout builders (one per island). The 7.4 cut order still applies, island by island.

### 7.5 Changes to existing work
- `tools/studio/world/BuildWorld.luau` stays in use until BuildStages replaces it. The old `Workspace.Islands.<Island>` grey-box and art move to `ServerStorage.LegacyWorld` (not deleted) after Test 2.
- `Analytics.Funnel` step 10 `SecondIslandUnlocked` (180 s) becomes `Stage3Unlocked` (180 s). Add the custom events `StageUnlocked { value = stageOrder, fields = { stageId, minutesPlayed } }` and `GateStuck { value = coinsShortFraction, fields = { stageId } }`. `LogProgressionEvent` fires per stage.
- The first-three-minutes script keeps the first tame on the plot. The goal card "Tame 3 to unlock the Sky Ladder" becomes "Cross the Puff Bridge", then "Tame 3 to open Mushroom Hollow".
- Upgrade-stand range checks must accept any `UpgradeStand` with that `UpgradeId` (hub or outpost).

---

## 8. Data contracts to add (orchestrator)
These are exact Luau proposals. File names follow today's layout. Every new field is a contract change, and PlayerData goes to version 2.

### 8.1 `Contracts/Types.luau` additions

```lua
export type IslandId = "Home" | "Meadow" | "Candy" | "Crystal" | "Storm" -- unchanged
export type StageId = string -- "<IslandId>_<NN>", NN = 01..20, e.g. "Meadow_07"; "Home" = hub (travel target only)
export type PetTrait = "Paint" | "Coins" | "Luck" | "Speed" | "Reach"
export type StageMechanic = "Outpost" | "Alpha" | "Chest" | "FlockNest" | "BouncePads" | "Spotlight" | "Weather" | "Summit"

export type GateRequirement =
	{ kind: "Coins", amount: number } -- spent when the gate opens; every other kind is only checked
	| { kind: "Tames", count: number } -- lifetime tames (stats.tames)
	| { kind: "IndexSpecies", islandId: IslandId, count: number } -- distinct Common..Legendary species of that island in the index
	| { kind: "Rebirths", count: number }
	| { kind: "Upgrade", upgradeId: UpgradeId, level: number }
-- The previous stage (order - 1) must always be unlocked; it is implicit, never listed.

export type FirstEntryReward =
	{ kind: "Coins", incomeSeconds: number, min: number } -- seconds of current income, never below min
	| { kind: "Egg", eggId: string } -- free egg roll (TameResult source "Egg")
	| { kind: "LuckBoost", minutes: number }
	| { kind: "PetSlot" } -- +1 pet slot, up to Config.Pets.slotsMax
	| { kind: "Alpha", creatureId: CreatureId } -- reserved Alpha spawn on this stage
	| { kind: "Badge", badgeKey: string } -- Roblox badge, id in Config.Products-style table

-- OwnedCreature gains two fields (mirror in PlayerData.luau):
export type OwnedCreature = {
	uid: CreatureUid,
	creatureId: CreatureId,
	rarity: RarityId,
	finish: FinishId,
	tamedAt: number,
	islandId: IslandId,
	stageOrder: number, -- NEW: Stage.order where tamed (eggs: the altar's stage; hub eggs: max(1, highestStage - 2))
	petXp: number, -- NEW: lifetime pet XP; level derives from Config.Pets
}

export type ResultCode = -- adds "NoSlot" and "TooFar"
	"Ok" | "NotEnoughCoins" | "MaxLevel" | "Locked" | "PenFull" | "AlreadyClaimed" | "NotReady"
	| "OutOfStock" | "Invalid" | "RateLimited" | "Busy" | "NoSlot" | "TooFar"

-- TameResult.source adds "Alpha" (chests pay coins only, so they never produce a TameResult):
--   source: "Tag" | "Egg" | "Flock" | "Lure" | "Pity" | "Alpha"
```

### 8.2 `Config/Stages.luau` (new, owned by Economy and data)

```lua
--!strict
export type StageLighting = {
	clockTime: number?, -- absolute, within +-2.5 h of the island preset
	saturationAdd: number?, -- -0.1..0.1
	tint: number?, -- 0xRRGGBB ColorCorrection tint
	atmosphereDensityAdd: number?, -- -0.1..0.1
}

export type Stage = {
	id: string, -- StageId
	island: string, -- IslandId
	index: number, -- 1..20 within the island
	order: number, -- 1..80, global unlock order (Meadow_01 = 1)
	displayName: string, -- plain English, shown on signs and banners
	theme: string, -- layout brief, never shown to players
	palette: string, -- PaletteId, e.g. "Meadow_B" (odd index) or "Meadow_Bb" (even index)
	cell: { col: number, row: number }, -- 5x5 grid, 128-stud cells; Summit also covers (2,2)
	floorY: number, -- studs above Islands[island].origin.Y
	gate: { any }, -- { GateRequirement }; empty only for Meadow_01
	firstEntry: { any }, -- { FirstEntryReward }
	species: { string }, -- CreatureIds that spawn here (Common..Legendary)
	rarityWeights: { [string]: number }, -- RarityId -> weight; rarities with no species are ignored
	spotlight: string?, -- CreatureId, x3 weight within its rarity
	maxAlive: number, -- 8..12
	respawnSeconds: number,
	incomeScale: number, -- 1.16 ^ (order - 1); Schema checks it to 1e-6
	toughness: number, -- 1.05 ^ (order - 1)
	mechanics: { string }, -- { StageMechanic }
	eggId: string?, -- altar egg (Outpost and Summit stages)
	lighting: StageLighting?,
	music: string?, -- overrides the island track
}

local Stages: { Stage } = { --[[ 80 rows, generated from the tables in docs/world_spec.md ]] }
return Stages
```

**Schema checks to add:**
- ids are unique and match `<island>_<NN>`;
- `order` runs 1 to 80 with no gaps;
- `index` runs 1 to 20 per island;
- every species exists and belongs to the island;
- every `eggId` exists;
- `gate` kinds are known;
- gate coin costs rise strictly with `order`;
- `incomeScale` and `toughness` match their formulas;
- `firstEntry` grants exactly 5 PetSlot rewards in total;
- Alpha creatureIds are in the stage's species.

### 8.3 `Config/Islands.luau` additions

```lua
export type Island = {
	-- existing: id, order, displayName, maxAlive (now unused: per stage), respawnSeconds, palette, music
	unlock: { tames: number?, blasterRangeLevel: number?, coins: number? }, -- DEPRECATED: derived from <id>_01's gate; keep empty
	origin: { x: number, y: number, z: number }, -- NW corner at stage-1 floor level (section 3.2)
	cellSize: number, -- 128
	bounds: { min: { x: number, y: number, z: number }, max: { x: number, y: number, z: number } }, -- for Ambient and fall checks
	lightingPreset: string, -- "Meadow" | "Candy" | "Crystal" | "Storm" | "Hub"
	opensAt: number?, -- os.time() when the island becomes playable; nil = now (all 4 islands ship at launch, 29 Dec)
}
```

### 8.4 `Config/Pets.luau` (new) and `Creatures` field

```lua
--!strict
export type PetsConfig = {
	traitBase: { [string]: number }, -- RarityId -> fraction at level 1: Common 0.03, Uncommon 0.05, Rare 0.08, Epic 0.12, Legendary 0.18, Mythic 0.30, Secret 0.50
	finishMultiplier: { [string]: number }, -- None 1, WetPaint 1.25, Prism 1.6, Aurora 2.2, Stormglass 3
	levelBonus: number, -- 0.04 per level above 1
	maxLevel: number, -- 25
	xpBase: number, -- 6   (xp to next = xpBase + xpStep * level)
	xpStep: number, -- 4
	caps: { [string]: number }, -- PetTrait -> max summed bonus: Paint 2.0, Coins 1.5, Luck 1.0, Speed 0.4, Reach 0.3
	slotsMax: number, -- 5 from stages
	passSlots: number, -- +2 from the PetSlots pass
	renderCap: { phone: number, tablet: number, desktop: number }, -- 12, 20, 32
	followRadius: number, -- 5
	followSpacing: number, -- 3
	heightCap: { [string]: number }, -- RarityId -> studs: Common..Epic 3.5, Legendary 4.5, Mythic/Secret 6
}
-- Creatures.luau: every creature gains   petTrait: "Paint" | "Coins" | "Luck" | "Speed" | "Reach"
-- Products.luau: add { id = "PetSlots", kind = "Pass", displayName = "+2 Pet Slots", priceRobux = 249, robloxId = 0, grants = "+2 pet slots." }
```

### 8.5 `Contracts/PlayerData.luau` version 2

```lua
PlayerData.VERSION = 2
-- Data gains:
	stages: { [string]: boolean }, -- StageId -> unlocked (Meadow_01 true by default)
	stageVisited: { [string]: boolean }, -- StageId -> first-entry reward granted (also = waypoint attuned)
	chests: { [string]: boolean }, -- StageId -> chest opened
	highestStage: number, -- highest unlocked Stage.order (1 by default)
	lastStage: string, -- StageId for "Continue" ("Meadow_01" by default)
	pets: { equipped: { string }, slots: number }, -- CreatureUids (each must be in pen); slots 0 by default
-- islands: kept and maintained by Economy (island unlocked = its _01 stage unlocked) so old readers still work.

-- MIGRATIONS[1] (v1 -> v2), pre-launch data only:
--   stages = { Meadow_01 = true }; for each island in data.islands (except Home, Meadow) also <id>_01 = true
--   stageVisited = {}; chests = {}; highestStage = highest order granted; lastStage = "Meadow_01"
--   pets = { equipped = {}, slots = 0 }
--   every pen entry: stageOrder = order of <islandId>_01 (Home -> 1), petXp = 0
-- ClientState gains: stages, stageVisited, chests, highestStage, lastStage, pets (all cloned), petBuffs (derived:
--   { Paint: number, Coins: number, Luck: number, Speed: number, Reach: number } after caps).
```

Rebirth changes: it resets `coins` and `upgrades` only; `islands`, `stages` and `pets` are kept.

### 8.6 `Contracts/Remotes.luau` additions

```lua
UnlockStage = { kind = "Function", dir = "C2S", args = { { name = "stageId", type = "string" } },
	limit = { perSecond = 2, burst = 3 }, owner = "Economy", returns = "{ stageId: StageId, coins: number }",
	notes = "Codes: Locked (a requirement unmet, data = { missing = { GateRequirement } }), NotEnoughCoins, TooFar (> 24 studs from that stage's StageGate), Invalid." },
TravelToStage = { kind = "Function", dir = "C2S", args = { { name = "stageId", type = "string" } },
	limit = { perSecond = 1, burst = 2 }, owner = "World", returns = "{ stageId: StageId }",
	notes = "Teleports to the stage Waypoint (or the player's plot Spawn for 'Home'). Codes: Locked (not visited), Busy (3 s cooldown, or a cinematic/tame in progress), Invalid." },
EquipPet = { kind = "Function", dir = "C2S", args = { { name = "uid", type = "string" }, { name = "equip", type = "boolean" } },
	limit = { perSecond = 4, burst = 6 }, owner = "Pets", returns = "{ equipped: { CreatureUid } }",
	notes = "Codes: NoSlot, Invalid (uid not in pen). Unequip never fails for a valid uid." },
EquipBestPets = { kind = "Function", dir = "C2S", args = {}, limit = { perSecond = 1, burst = 2 }, owner = "Pets",
	returns = "{ equipped: { CreatureUid } }", notes = "Fills slots with the highest trait value, one per slot, ties by rarity." },
BuyStageEgg = { kind = "Function", dir = "C2S", args = { { name = "stageId", type = "string" } },
	limit = { perSecond = 2, burst = 3 }, owner = "Economy", returns = "TameResult",
	notes = "Altar egg on Outpost/Summit stages. Codes: Locked, NotEnoughCoins, OutOfStock, PenFull, TooFar (> 14 studs from the EggAltar), Invalid." },
-- Chests, bounce pads and the glider use ProximityPrompt/Touched handled on the server by World: no remote.
-- Notify keys added (UI copy): StageUnlocked, StageFirstEntry, ChestFound, PetSlotGained, PetLevelUp, AlphaAppeared, IslandOpensSoon.
```

### 8.7 `Contracts/Events.luau` additions

```lua
StageUnlocked = "StageUnlocked", -- Economy. { player, stageId, order, cost }
StageEntered = "StageEntered", -- World. { player, stageId, first: boolean }
ChestOpened = "ChestOpened", -- World. { player, stageId, coins }
PetEquipped = "PetEquipped", -- Pets. { player, uid, equipped: boolean }
PetLevelUp = "PetLevelUp", -- Pets. { player, uid, level }
AlphaSpawned = "AlphaSpawned", -- Creatures. { player, stageId, uid }
-- CoinReason adds: StageUnlock (sink), StageReward (source), Chest (source), StageEgg (sink)
```

### 8.8 `Contracts/World.luau` additions

```lua
World.Folders.Stages = "Stages" -- Workspace.Islands.<IslandId>.Stages.<StageId> (Model)
World.IslandParts.Shell = "Shell" -- Model: underside, massif, rim (Persistent)
World.IslandParts.Landmark = "Landmark" -- Model (Persistent)
World.IslandParts.GliderPad = "GliderPad" -- Part on the summit; launches to the next island's Waypoint

World.StageParts = {
	Art = "Art", -- Folder of 4 quadrant Models (Atomic)
	Collision = "Collision", -- Folder of invisible Parts (CollisionGroup WorldGround or WorldProp)
	Functional = "Functional", -- Model (Persistent): everything below
	StageZone = "StageZone", -- Part, invisible, CanCollide false, covers the playable volume (112 x 60 x 112 above floorY - 10)
	SpawnZone = "SpawnZone", -- one or more Parts, as today
	Waypoint = "Waypoint", -- Part: arrival and travel point (8x8 pad top)
	Gate = "Gate", -- Model: arch anchor + Barrier anchor Part + Sign; attribute StageId = this stage
	Chest = "Chest", -- Model with ProximityPrompt
	EggAltar = "EggAltar", -- Model (Outpost/Summit only)
	Stands = "Stands", -- Folder of UpgradeStand Models (Outpost only)
	BouncePad = "BouncePad", -- Parts, attribute LaunchVelocity (Vector3)
}

World.Tags.StageZone = "StageZone" -- attribute StageId
World.Tags.StageGate = "StageGate" -- attribute StageId (the stage it opens)
World.Tags.Waypoint = "Waypoint" -- attribute StageId
World.Tags.StageChest = "StageChest" -- attribute StageId
World.Tags.EggAltar = "EggAltar" -- attribute StageId
World.Tags.BouncePad = "BouncePad"
World.Tags.KitPiece = "KitPiece" -- attributes KitId, Palette
World.Tags.Landmark = "Landmark" -- attribute IslandId

World.StageAttributes = { StageId = "StageId", Order = "Order", IslandId = "IslandId", Palette = "Palette" } -- on the stage Model
World.CreatureAttributes.StageId = "StageId" -- string
World.CreatureAttributes.Alpha = "Alpha" -- boolean
World.PlayerAttributes.CurrentStage = "CurrentStage" -- string StageId or "Home"
World.PlayerAttributes.HighestStage = "HighestStage" -- integer order
World.PlayerAttributes.EquippedPets = "EquippedPets" -- string "creatureId:rarity:finish:level;..." (max 7 entries)

World.CollisionGroups = {
	WorldGround = "WorldGround", -- terrain collision: players and creatures collide; blaster and spawn raycasts hit
	WorldProp = "WorldProp", -- prop collision: players collide; creatures collide; blaster passes through
	Creatures = "Creatures",
	Players = "Players",
}

World.Streaming = { minRadius = 128, targetRadius = 448 } -- the orchestrator sets Workspace properties to these
World.FallBelowFloor = 30 -- studs under the current stage floorY: send to its Waypoint
World.MaxLiveCreatures = 120
```

---

## 9. Research notes (brief)
Sources were fetched on 11 Dec 2026. Lines marked [D] are my design conclusions.

- **Pet Simulator 99** has 63 areas after its Christmas update. You cannot walk between zones; you spend coins to unlock each one, and both prices and earnings rise per area (The Nerd Stash, https://thenerdstash.com/how-many-areas-are-in-pet-simulator-99-answered).
  - Unlock costs for areas 1 to 8: free, 900, 2.5k, 8k, 20k, 60k, 150k and 400k coins.
  - The currency changes to Gold Bars at area 9 and to Platinum at area 26.
  - Rebirths unlock at areas 25, 50 and 75 (Pro Game Guides, https://progameguides.com/roblox/all-areas-in-pet-simulator-99-roblox/).
  - [D] Early gates rise 2.5 to 3.2 times per area and gate a fresh zone every few minutes. A new currency or tier marks each big chapter. Our island gates play that role.
- **Bee Swarm Simulator** has 23 fields, gated by bee count: 5 free fields, then 5-bee (3), 10-bee (6), 15-bee (4), 20-bee (2), 25-bee (1) and 35-bee (2) (Of Zen and Computing, https://www.ofzenandcomputing.com/bee-swarm-simulator-fields-guide/).
  - [D] Gates on a collection count (not coins) make the collection feel like the key. Our IndexSpecies and Tames requirements copy this.
- **Bubble Gum Simulator Infinity:** the Overworld has 6 islands stacked by height (0, 410, 2,650, 6,850, 10,130 and 15,960 m). Each adds a new egg or feature (for example, Floating Island adds the Giant Chest, Wheel Spin and Spikey Egg). Teleport portals unlock only once you have reached an island by hand (Sportskeeda, https://www.sportskeeda.com/roblox-news/bubble-gum-simulator-infinity-overworld-guide).
  - [D] Every new area should introduce something (an egg, a feature, a species). Fast travel is earned by visiting. Height is a progress meter you can see. Our spiral climbs for this reason.
- **Snipe For Animals** (our closest competitor) has zones Starting, Savanna, Jungle and Desert, gated by a Range stat (750, 3K, 15K) earned at training dummies, not by cash. The next zone shows as "NEXT: SAVANNA" with its number. Plot slots go 8 to 10 for $20K and 10 to 12 for $40M (allthings.how, https://allthings.how/snipe-for-animals-starter-guide-savanna-to-desert/).
  - [D] It has only 4 zones, so 80 stages is a clear point of difference. We copy the always-visible "next" label on gate signs and the HUD.
- **Grow a Garden** pets: 3 active pet slots by default, up to 8. Extra slots are unlocked in order by giving up pets that reached levels 20, 30, 45, 60 and 75, or with Robux (Of Zen and Computing, https://ofzenandcomputing.com/unlock-extra-pet-equip-slots-in-grow-a-garden/).
  - [D] Pet slots work as progression rewards and as a Robux item. We give slots on stages and sell +2 as a pass.
- **Market context** (from `docs/research/rare-pet-presentation.md`, 10 Dec): the hit formula is "shoot or throw at animals, roll a reveal, earn on your plot". New game names using "egg" (1,042 since September) far outnumber "brainrot" (62).
