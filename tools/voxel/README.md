# Voxel kit pipeline (voxkit)

Turns voxel defs (small Python builders) into textured, low-poly meshes that import into Roblox as MeshParts,
re-skinned per palette, recorded in a kit manifest; plus stage layouts, validators and previews. Pure Python 3 with
numpy and Pillow; gcc (optional) compiles the mesher and the stage rasteriser on first use.

Modellers: read `MODELLERS.md` (one page). This file is the reference.

```
tools/voxel/defs/<group>/<KitId>.py     --build.py-->  assets/kit/meshes/<KitId>.glb            upload as Model
                                                       assets/kit/textures/<KitId>__<pal>.png   one per palette
                                                       assets/kit/previews/<KitId>__<pal>.png   review
                                                       assets/kit/entries/<KitId>.json          build record
assets/kit/uploaded_ids.json  (upload agent)  +  entries  --build.py --manifest-only-->  assets/kit/manifest.json
assets/world/layouts/<Island>/_stages.json  --layoutgen.py-->  <StageId>.json  --validate_layout.py, preview.py
```

**What goes in git.** Sources only: defs and helpers, `assets/kit/entries/*.json`, `assemblies/*.json`,
`manifest.json`, `uploaded_ids.json` and the named sheets in `assets/kit/previews/` (`contact_*`, `vignette_*`,
`grove_*`, `palettes_*`, `landmarks_*`). Meshes, textures and per-piece previews are ignored (`assets/kit/.gitignore`)
and rebuilt with `python3 tools/voxel/build.py --all` (deterministic; the upload agent runs it before `upload.py
batch`). Add new sheet families to the `!previews/...` lines there, or they will be ignored too.

| Command | What it does |
| --- | --- |
| `build.py [groups, defs, KitIds]` | build (all groups by default), `--all` (every group plus group drivers such as landmarks), `--jobs 2`, `--check`, `--validate`, `--contact <png>`, `--primary-preview`, `--no-preview`, `--examples`, `--manifest-only` |
| `validate_kit.py [names]` | world_spec 2.1/2.2/2.4/2.7/6.2 checks per tier, plus mesher and freshness rebuild checks (`--fast` skips those) |
| `selftest.py [names]` | C vs Python mesher, face coverage, GLB, pivot, seams, budget |
| `layoutgen.py <StageId>` | stage layout generator (spec 7.3); `--preview`; `--example` prints a sample `_stages.json` |
| `validate_layout.py <layout.json ...>` | snap, yaw, walkable floor, path corridor and length, set-piece sightline, vista, clearances, open floor, per-stage budgets; world checks: entry-clear, gate-steps, bridge-walk, reach, walk-steps, zfight, alpha-spot, egg-id, stand-spacing (below); `hub.json` gets the hub checks |
| `zfight.py [islands] [--list N] [--json f] [--fix]` | z-fighting audit (coplanar, same-facing, overlapping faces of different placed pieces, real meshes) per island and stage, and the hub; `--fix` settles them in the layout files with `nudge` offsets ("Z-fighting" below) |
| `holecheck.py [islands] [--fast] [--json f] [--shots dir] [--sides f]` | map holes: renders each island and the hub from rings, edge close-ups, below and a player's eye on every cell, and flags see-through pixels (a culled back face with the far side showing) and slits (sky or a third piece in a narrow gap between two pieces); exit 1 on any hole. **Required gate** with `--fast` ("Holes" below) |
| `compose/seal.py <islands> [--sides f]` | closes the open piece sides holecheck sees through, and every open ground-tile side and terrace end, with stepped banks, terrace ends and rough rock in `_island.json` (the composer runs it) |
| `compose/sealmerge.py <islands> [--undo]` | bakes an island's seals into one mesh per massif cell and palette (the composer runs it) |
| `flatwall.py [islands] [--json f]` | flat seal faces over 24 studs2 a player can see; exit 1 on any ("Holes" below) |
| `preview.py --stage <layout.json ...>` | overhead and entry-gate views of stages; `preview.py <names> --palette <p>` for piece sheets |
| `upload.py batch / record-batch / rbxm-batch / record / status` | upload bookkeeping (below) |
| `rbxm_ids.py <file.rbxm>` | mesh and texture ids inside an uploaded Model |

All tools re-run themselves with `PYTHONHASHSEED=0`: a def that used `hash(str)` produced different textures on every
run (found in `defs/nature/_trees.py`, `variant.__hash__()`); builds are now reproducible, but defs should not
depend on it.

## Conventions

| Thing | Rule |
| --- | --- |
| Tiers (spec 2.1) | `META["voxel"]` 0.25 / 0.5 / 1.0 or `META["tier"]` F / S / T; default S. Longest axis F 8 to 32 voxels, S 16 to 80; T exempt. |
| Grid | Footprints whole studs (S, T) or multiples of 0.5 (F): keep W and D even. Every vertex lands on the tier lattice. |
| Axes | Roblox axes in the def: +X right, +Y up, **front -Z** (grid row z = 0). Yaw in 90-degree steps. |
| Pivot | Bottom centre of the whole grid footprint. `pivotOffset` in the entry turns the MeshPart's bounds centre into that anchor. |
| groundY | Walkable pieces (`tags` "walkable" + `ground_y`) record their walkable top; place with `anchor.Y = floor - groundY`. |
| Closed sides | `META["closed"]` drops faces on those grid sides (tiled neighbours hide them); wrap noise with `period=`. |
| GLB | 1 unit = 1 stud. The writer pre-turns geometry 180 degrees about Y because Roblox's importer turns glTF that way (measured with EditableMesh, 11 Dec); `glb.py` undoes it when reading. |
| KitId | `<Prefix>_<Name>[_<Size>][_<Variant A-D>]` (spec 6.2); `META["variants"]` makes `_A.._D`. |

## Writing a def

```python
from voxkit import shapes
META = {"tier": "S", "size": (20, 40, 20), "tags": ["tree", "solid"], "palettes": ["meadow_a", "meadow_b"],
        "variants": {"A": {...}, "B": {...}}}
def build(g, ctx):
    shapes.trunk(g, 10, 10, 0, 14, w=6)
    shapes.puff(g, 10, 24, 10, 9)
```

Group drivers: assembly pieces without `META["size"]` (landmarks) are built by their group's driver, which
`build.py --all` runs (`DRIVERS` in build.py). A group can add `defs/<group>/_extras.py` with
`after_build(results)` for extra outputs (sheets, sockets); `META["sockets"]` is copied into the entry.

`ctx`: `params` (variant dict, with `variant`), `voxel`, `tier`, `tile` (voxels per 16 studs), `rng`, `seed`,
`studs(n)`. Other META keys: `budget`, `ground_y`, `closed`, `preview_tile` (nx, nz), `texture` ("shared", the
default, or "unique"; see Textures), `max_col_boxes`, `collision` ("layout": the layout's collisionSlabs own this
piece's collision, for large walkable tiles; "none": never collides; a list is a note only), `category`, `spec`.
Collision box limits: `max_col_boxes`, else `kit_config.json` `collisionBoxLimits` by KitId prefix (`T_Massif_` 24),
else 12; `noCollisionPrefixes` (`T_Underside_`, which covers the keel) get no boxes. The entry records
`collisionMode` and `collisionLimit`.

Paint with palette roles (`docs/palettes.md`): `grass`, `soil`, `rock`, `stone`, `path`, `wood`, `bark`, `leaf`,
`leaf_alt`, `roof`, `cloth`, `cloth2`, `metal`, `gold`, `trim`, `accent`, `accent2`, `glow`, `water`, `snow`,
`flower_a`, `flower_b`, `window`, `ink`, each with `.shade`, `.light`, `.dark`. Spec names (`GroundTop`,
`RockShade` ...) also resolve. `glow` becomes a separate Neon part (Color from the palette); `water` its own part
with the palette's material and transparency.

Helpers: `VoxelGrid` (`voxkit/grid.py`: box, chamfer_box, ellipsoid, cylinder, stepped_frustum, heightfield, paste,
mirror_x, grass_cap, strata, bricks, planks, speckle, patches, exposed_top/side) and `voxkit/shapes.py`:
`disc_mask`, `stepped_sphere_mask`, `puff` (stepped dome, lit crown, shaded underside), `paint_lit_and_shaded`,
`trunk` (chunky, chamfered, stepped root flare, root stubs), `branch`, `fruit`, `fruit_cluster`, `tuft`, `flower`,
`boulder` (stacked faceted slabs), `crack`, `moss_cap`, `carve_glyph` (rune grooves with Neon backs, `RUNES`),
`bevel` (stepped chamfer of exposed top, bottom or upright edges, any depth; `closed` keeps tile seams flush; clears
or repaints with a rim role; made for T-tier shell pieces), `poisson`. These APIs only ever gain parameters.

Reference pieces: `tools/voxel/examples/` (terrain tiles, rim edge, path, fence, gate arch, outpost hut), built with
`build.py --examples` into `examples/_build/` (git-ignored), sheet in `examples/examples_sheet.png`. They never enter
`assets/kit` or the manifest; a modeller may copy one into their group as a starting point.

## Textures: shared area atlas (default) and unique (opt-in)

- **shared** (the default for every def, world_spec 2.3 and 2.4): pieces UV into one area atlas per palette, so a
  palette swap is a TextureID change and every piece in an area shares one texture. The atlas is 1024 px: 16 x 16
  swatches of 64 px (256 role slots), each 16 x 16 cells of 4 px with seeded jitter (`Palette.atlas()`). The spec's
  512 px, 64-slot table is too small (the defs paint with 108 roles, ramps such as `leaf.light.light` and candy roles
  such as `choc`), so slots 0 to 63 keep the spec and kit numbers (`voxkit/roles.py`) and slots 64 and up are given
  out on first use, append only, in `tools/voxel/atlas_slots.json` (commit it with your entries; never edit or
  reorder it). Merges are per role, capped at 16 x 16 on a 16-voxel lattice, so the jitter survives. Shared GLBs
  carry UVs but no image: `upload.py` uploads each palette's atlas once (`assets/kit/textures/atlas__<palette>.png`)
  and KitLoader sets `TextureID = atlases[palette]`, so a palette edit never re-uploads a mesh.
- **unique**: faces merge by shape only; each quad gets its own block in a per-piece atlas (4 texels per voxel, at
  most 1024) with jitter, directional shade and corner AO. Fewest triangles; one texture per piece per palette.
  A piece gets it when its def sets `META["texture"] = "unique"`, when its KitId matches a `kit_config.json`
  `textureUnique` prefix (empty today), or automatically when it is over its triangle budget only with the atlas
  (`uniqueWhenOverBudget`, on). The entry records `texture`, `textureReason` and `sharedTris`.
  `uniqueWhenTrisRatio` (off) also switches a piece whose atlas mesh costs more than that many times the triangles.

Cost of the atlas, measured on 873 pieces: hand-painted mottling (grass.light clumps, cliff strata) becomes geometry,
so triangles are 2.25 times the unique total (terrain tiles 3 to 9 times). With the budget fallback, 599 pieces are
shared and 274 unique, and the kit is 1.5 times its unique triangle count. Stages built by the budget-aware
`layoutgen.py` hold fewer props for the same 40k.

Every build also bakes each piece for every palette the committed layouts place it with (`bakeLayoutPalettes`,
scanned from `assets/world/layouts/` by `layoutfmt.placements()`: a piece's own `palette`, else its chunk's or its
file's), so unique pieces always have their stage's or area's texture; `build.py --all` writes every palette's atlas.

## Upload (one upload agent; packed: one Model upload per pack)

Uploads go through the Studio MCP tool `open_cloud_invoke`, only for files inside the Mac folder
`/Users/cam77/Documents/Roblox/SplatAndTame/assets` (we use `assets/kit_upload/` there).

A Model upload of a GLB returns one asset id, but the importer still makes a mesh asset per mesh node and an Image
asset per embedded texture, and the downloaded Model (.rbxm) lists every MeshPart with its mesh id and texture id. So
`upload.py pack` puts many pieces and many textures into one GLB (`voxkit/pack.py`):
- every piece's own nodes, copied unchanged from its built GLB, under a parent node `KIT__<KitId>` (a unique piece's
  primary texture is embedded, as before);
- every other image (a unique piece's other palettes, each area atlas) as a texture carrier: a 1-stud cube named
  `TX__<KitId>__<palette>` or `TX__atlas__<palette>` whose material embeds the PNG, under `Textures`;
- a sidecar `<pack>.json` mapping every node name back to its KitId or (KitId, palette).

Proved 11 Dec 2026 with `proof_001` (10 hub pieces, 10 per-palette textures and the hub atlas: 28 meshes, 0.9 MB):
one upload, approved in about 30 s. Every mesh came back at its exact size (MeshSize = the manifest part size),
every texture is its own Image asset (`assetType Image`, `moderationState Approved`, so moderation still applies per
image), and the ids work on new MeshParts: KitLoader spawned all 10 pieces from the recorded ids in both palettes
(hub from carriers, meadow from the embedded primaries) and all 20 TextureIDs loaded. The importer renamed a MeshPart
that shared its parent's name by appending "2" (hence `KIT__` parents; `record-pack` also accepts the suffix).

0. `python3 tools/voxel/build.py --all --jobs 2 --no-preview` and `build.py farlod` (binaries are not in git).
1. `python3 tools/voxel/upload.py pack --layouts assets/world/layouts/<Island> --prefix <Island> --out /tmp/packs.json`
   writes the packs to `/mnt/user-data/outputs/kit_upload/packs/` (`--dir` to change). Limits per pack:
   `--max-mb 18` (Open Cloud takes 20 MB per asset), `--max-meshes 300`, `--max-tris 400000`; a single mesh over
   20,000 triangles is refused (the importer decimates above that; no kit mesh is near it, the largest is 9,092).
   Only the 28-mesh proof size is tested: if the importer rejects a full pack, lower `--max-meshes` and `--max-mb`.
2. `device_commit_files` each pack GLB to its `device` path (`.../assets/kit_upload/packs/<pack>.glb`, `force: true`).
3. `list_roblox_studios` for the "Splat & Tame" id, then per pack: `open_cloud_invoke(POST, /assets/v1/assets,
   body = pack.body, files = [{name: "fileContent", path: pack.device, contentType: "model/gltf-binary"}], scopes =
   ["asset:read", "asset:write"])`; poll `GET /assets/v1/operations/<id>` (about every 20 s) until `done`.
4. `GET /asset-delivery-api/v1/assetId/<modelId>` gives `location`; from the sandbox, `curl -o /tmp/rbxm/<pack>.rbxm
   "<location without encoding=zstd&>"` (fts.rbxcdn.com is reachable; otherwise curl it on the Mac with device_bash).
5. `python3 tools/voxel/upload.py record-pack <pack>.json <modelId> /tmp/rbxm/<pack>.rbxm --op <operationId>`
   records every piece (Model id, part mesh ids, the embedded primary texture) and then every carrier texture, and
   regenerates the manifest. It exits non-zero if a node is missing from the .rbxm or a carrier has no texture.
6. `upload.py status` summarises.

Calls per pack: one POST, two to four polls, one asset-delivery GET (the file copy is one device_commit_files call
for all packs). Packing with the defaults (local build, 11 Dec):

| Batch | Upload jobs (models + images) | Packs | open_cloud_invoke calls, about |
| --- | --- | --- | --- |
| Meadow | 750 (239 + 511) | 3 | 15 to 18 |
| Candy | 721 (193 + 528) | 3 | 15 to 18 |
| Crystal | 586 (144 + 442) | 3 | 15 to 18 |
| Storm | 511 (177 + 334) | 3 | 15 to 18 |
| Hub | 81 (41 + 40) | 1 | 5 to 6 |
| All | 2,649 | 13 | 65 to 80 (per-job: 2,649 uploads, about 5,300 polls and 239+ downloads) |

The first pack of an island carries the pieces (about 18 MB, 220 to 285 meshes); the rest are carriers. The old
per-job flow still works for single fixes: `upload.py batch ...`, `record-batch`, `rbxm-batch` (below).

Per-job flow: `upload.py batch --limit 50 --stage --out /tmp/batch.json` lists every changed or never-uploaded piece
(Model), per-palette Image and area atlas with `key`, `kind`, `staged`, `device`, `contentType` and the exact `body`;
upload each with the call in step 3, collect `[{"key", "assetId", "operationId"}]` and run `upload.py record-batch`;
then download each Model's .rbxm into one folder and run `upload.py rbxm-batch <folder>`.

`assets/kit/uploaded_ids.json` keeps `geometryHash`, `glbHash` and per-palette `textureHash` per piece, and
`images.<palette>` (`imageId`, `atlasHash`) per area atlas; the manifest drops any id whose art has changed, and
`batch` queues it again. `upload.py record <palette> atlas <assetId>` records one atlas by hand.

Gate: validate_layout `kit-uploaded` fails a stage (and the hub) when a KitId it places, or for an island's first
stage any piece of its `_island.json`, is stale in `manifest.json` or has no meshId: a rebuilt piece nobody uploaded
spawns as a grey box (172 T_Rock and St_ rim pieces on main 2116a0ff, rebuilt by the holes7 exterior paint fix and
never uploaded). Upload them, run `record-pack`, then validate again.

## Into Studio

Rojo (`default.project.json`) maps `ServerStorage.Kit`: `KitLoader` (`tools/voxel/studio/KitLoader.luau`),
`BuildStages` (`tools/studio/BuildStages.luau`), `Manifest` (`assets/kit/Manifest.luau`), `Assemblies`
(`assets/kit/assemblies/*.json`) and `Layouts` (`assets/kit/Layouts/<Island>.luau`: every layout of an island,
normalised by `voxkit/layoutfmt.py`, pieces packed as numbers and unpacked by the module). `build.py` writes the
layout modules with the manifest (`--manifest-only` refreshes both), so a layout edit reaches Studio after that run
and a Rojo sync; BuildStages never reads the raw JSON.
`Manifest.luau` is the compact form of `manifest.json` that `build.py` writes next to it (about 340 KB instead of
1.3 MB): ids, sizes, pivots, sockets, collision, materials and tags, with flat-part colours in one
`colours[palette][role]` table. Short forms: a part with no `name` is named after the KitId, no `material` means
SmoothPlastic, `variants` holds only the primary palette, `collision` is a flat `{cx, cy, cz, sx, sy, sz, ...}`.
`KitLoader.asset()` expands them, so KitLoader and BuildStages read either form.

`KitLoader.spawn(manifest, kitId, palette, anchor, parent, opts)`:
- Per part: `AssetService:CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. meshId))` once per mesh, cloned;
  `Size` from the manifest (flat Neon inlays keep the imported size), placed at `anchor * CFrame.new(part.centre)`.
- Textured part: `TextureID` = `atlases[palette]` (shared) or the palette's texture (unique); grey with attribute
  `NeedsTexture` while that atlas is not uploaded. TextureID is scriptable at runtime, SurfaceAppearance is not.
- Neon and other flat parts: `Material` and `Color` from the manifest. The importer leaves them Plastic, so a
  Model dragged in with `InsertService:LoadAsset` needs this step.
- `opts.placeholder`: a piece with no mesh yet becomes boxes of its parts' real sizes, tagged `KitPlaceholder`.
  `opts.collision = false` leaves collision to the caller (`KitLoader.collisionBoxes`).
- Art: CanCollide, CanQuery, CanTouch false (spec 2.4); collision from the manifest's boxes as invisible Parts
  (`CanQuery` only on walkable ground). Tag `KitPiece`, attributes `KitId` and `Palette`.
- `model.WorldPivot = anchor`, so `PivotTo` snaps the footprint's bottom centre.

`BuildStages` (Edit mode command tool; header comment lists the calls): `buildStage(id)` rebuilds one stage,
`buildIsland(island)` every stage plus Shell, Landmark and FarLod, `buildShell`, `buildLandmark`, `buildFarLod`,
`migrateFarLod()` (moves an old `Islands.<I>.FarLod` into `ReplicatedStorage.WorldLod`; `buildFarLod` runs it), `buildAll`, `buildHub`/`clearHub`, `swapPlaceholders()` after an upload batch, `clearStage`/`clearIsland` (only what
it built, attribute `BuiltBy = "BuildStages"`), `setStreaming()`. Output follows `src/Shared/Contracts/World.luau`:
- `Islands.<Island>.Stages.<StageId>` (attributes StageId, Order, IslandId, Palette): `Art` (quadrant Models NW,
  NE, SW, SE, Atomic; a piece outside the cell goes to the quadrant on its side), `Collision` (manifest boxes
  of pieces with `boxes` and the layout's axis-aligned `collision` boxes, merged together where they share a face
  (13 Dec 2026: the layout boxes used to stay separate, a seam each); wedges, cylinders, turned boxes; fall barriers) and `Functional` (Persistent: StageZone,
  SpawnZone, Waypoint, Gate with the arch, Barrier and Sign + SurfaceGui, Chest and EggAltar (EggId: the layout's, else Config.Stages eggId) with a
  ProximityPrompt, Stands (UpgradeId, Slot, Kit), BouncePad (LaunchVelocity), GliderPad (To), AlphaSpot (Radius),
  FlockNest, Summit (tag Summit, Badge)).
- `Islands.<Island>.Shell`: `Underside` (Persistent; every shell piece in its own palette, no collision), `Rim`
  (Persistent, the `_island.json` pieces with role `bluff`: rim cliffs, lips, corners, hangs; no collision), one Atomic
  `Massif_<col>_<row>` per cell for massif pieces (merged WorldGround collision), and the island's chunks, each built
  like a stage without a StageZone.
- `Islands.<Island>.Landmark` (Atomic) and `LandmarkFar` (Persistent) from the landmark assembly.
- `ReplicatedStorage.WorldLod.<Island>` (tag IslandFarLod, attribute IslandId; never in Workspace): see "Island far LOD".
- `Workspace.Hub` (`buildHub`, from `Kit.Layouts.Hub`; hub-local = world): `Art` quadrants (Atomic), `Collision`
  (collisionSlabs, fall barriers split at the Puff Bridge gap), `Underside` (Persistent) and `Functional`
  (Persistent): `Portals.Portal_<Island>` (arch + `Pad` 10 x 17 x 2 in the passage, tag IslandGate, IslandId: the
  Travel.luau gate), `EggShop` (shop art + `EggSlot1..4` Models, tag EggStand, Slot, with a Prompt anchor part),
  `Leaderboard` (tag Leaderboard, Board = HighestStage; a `Screen` Part on the art's plateFront socket, front face
  out, for the board SurfaceGui), `Fountain` with `FlockRing` (tag FlockRing, Radius), `PuffBridge` (ToStage).
- `Workspace.Plots.Plot1..8` (`buildHub`), per World.PlotParts: `Art.Plot` (Atomic), `Spawn` (SpawnLocation on the
  pad top, Neutral, invisible), `Pen` (invisible, top at the pen floor), `StartSpawnZone`, `Stands` (one Model per
  stand, named `<UpgradeId>Stand`, tag UpgradeStand, attributes UpgradeId, Slot, Kit; the kit piece inside),
  `DailyGift`, `Rebirth`, `Index` (tags DailyGiftChest, RebirthStand, IndexBoard; art + Prompt anchor). A stand's
  UpgradeId is the layout's `upgradeId`, else by distance to the spawn pad in `Config.Upgrades` standOrder (nearest
  = 1). An existing PlotN that BuildStages did not build (the legacy grey-box plots) is skipped with a warning.
It yields every 20 pieces and returns per-stage budget counts.

### Island far LOD

render5 (13 Dec 2026, review of v112: "still blocky, smeared pastel boxes, a huge plain pink block"): a 4-stud grid
everywhere, full 4-stud heights within 160 studs of the hub-facing edge (the silhouette the hub sees; the band
narrows to fit `--tris`), 8-stud block heights elsewhere; walls merged along their plane; one 1024 x 1024 texture with
the tops at 1 stud a texel from the real top-down render and every wall in its own atlas rectangle painted from a
side render of the art just behind it (cliff and strata atlases, trunks, wall paint), falling back to the shaded top
colour only where nothing stands there. The "plain pink block" was the Candy massif's walls painted one colour per
band; they now carry the massif art. Today: Meadow 19,692 tris, Candy 15,296, Crystal 15,962, Storm 17,564.
The swap distance is still tied to the streaming radius (448): beyond it the stages are not streamed, so a wider
swap on the facing side would show holes; `streamcost.py` puts 512 at +15 MB mean and 640 at +40 MB (+102 worst).

From the hub most of an island is beyond StreamingTargetRadius (448), so only Persistent models show: the island's
outside (`Shell.Rim`, `Shell.Underside`), LandmarkFar, and the far LOD. `python3 tools/voxel/build.py farlod
<Island> [--tris 20000] [--skirt 8] [--inset 1.5]` (no island: all) rasterises what the far mesh stands in for (the
stages, the massif interior and chunks; not the rim, role `bluff`, which stays drawn) straight down with the real
textures and area atlases, keeps only the island's footprint (128-stud cells at least half covered, so rim
waterfalls and jetties outside it are left out), reduces the height into square cells (4 studs, doubling to 8, 16,
32 until the mesh is within the triangle target; today 8), merges equal heights into top quads, closes every step
between cells, and bakes one texture.

Detail (render3, 13 Dec 2026, the review's "blocky from spawn" item 1; before: 16-stud cells, one flat colour per
cell, about 5k triangles): each 4- or 8-stud cell takes the 90th percentile of its heights (1-stud steps), so tree
crowns, huts, lollipops and crystals keep a stepped silhouette instead of averaging into the ground. The texture's
left half is the top raster itself at 2 studs per texel (grass, path, icing, ice and rock variation exactly as
painted), the right half one block per cell whose rows are height bands from the cell's top down to its lowest wall,
sampled from the side faces of the art in that cell (turf at the lip, rock, bark, wall paint below; a shaded top colour
where a cell has no side art). It reads whatever the layouts and built meshes hold, so rebuild it after any layout or
kit change (the orchestrator does after merging). It writes the kit entry `FarLod_<Island>` (island-local, anchor = the
island origin, unique texture in the island's first palette), so the manifest, `upload.py` (a `--layouts` batch
includes it) and KitLoader treat it like any piece. Re-run it after layout changes.

At the rim (13 Dec 2026, render2): the outer edges stop `--inset` studs inside the island boundary, under the rim's
turf lips, and drop a skirt `--skirt` studs deep (default 8; 0: none), and always at least 2 below the cell's lowest
art and 1 below the lowest rim top in that cell, so it tucks behind the rim cliffs (their tops are 0.5 below the
floor) whatever stands in the edge cell. No far-mesh face can be coplanar with a kit face: every kit face lies on the
0.25-stud lattice, and the far mesh keeps off it (tops 0.15 below their 2-stud steps, the cell grid shifted 0.125,
outer edges 1.625 or 1.375 in). `zfight.py` checks both (`far mesh: overlaps, gaps`; validate_layout `far-lod`). Today
(render3): Meadow 17,254 tris, Candy 17,366, Crystal 17,254, Storm 16,432, all at 8-stud cells, 768 x 384 textures
(at 4-stud cells they would be about 40 to 46k).

Where it lives (13 Dec 2026): `ReplicatedStorage.WorldLod.<Island>`, not Workspace. In Workspace it drew at full
strength in Edit mode (and in any client before the swap ran) as big flat untextured blocks sitting on the islands,
coplanar with the real ground and z-fighting with it. ReplicatedStorage replicates whole, so every client has it;
nothing draws it there. `BuildStages.migrateFarLod()` moves an old `Islands.<I>.FarLod` across (only what BuildStages
built; `buildFarLod` runs it first).

Client swap (World systems, `src/Client/World/FarLodSwap.luau`, rules and tests in `FarLodLogic.luau`): each island's
far mesh is cloned into `Workspace.ClientWorldLod` (a folder the client makes, so it never replicates) and parented
in only while the camera is farther than the show distance from `Config.Islands[id].bounds`; it leaves again inside
the hide distance, the hysteresis band. Both follow `World.Streaming.targetRadius` (`FarLodLogic.thresholds`: 40
inside it and 10 outside: 448 gives 408 / 458, 640 would give 600 / 650), so the far mesh and the streamed stages
hand over where the stages stream in and out; fixed numbers (380 / 420 against 448) had drifted before render3.

Streaming radius (render3): `python3 tools/voxel/streamcost.py --radii 448 640` estimates what a client holds at
each radius from the layouts (Atomic stage quadrants and massif cells in range, plus the Persistent base) at every
hub spawn and stage waypoint. 13 Dec 2026: 448 holds about 109 MB (140 worst) and 1.47M triangles; 640 about 147 MB
(221 worst, Meadow_09) and 1.77M; 512 about 124 MB. 640 is +38 MB on average and +92 MB at worst, +21 MB at the hub
spawns: too much for phones, so the radius stays 448 and the better far meshes carry the distant view. These are
estimates from rough engine figures; measure in Studio before changing the radius. Checked twice a second. While the far mesh is in, that island's own
detail is hidden locally (`LocalTransparencyModifier = 1`) on every part under `Stages`, `Landmark` and the Shell's
massif cells and chunks (what the far mesh contains); `Shell.Rim` and `Shell.Underside` (the island's outside) stay
drawn: once on the swap, then on each part that streams in (`DescendantAdded`), so the far mesh and the detail are
never drawn together. When the far mesh leaves,
the detail is restored to 0. `LandmarkFar` is shown with the far mesh and hidden near the island once the `Landmark`
has parts on the client. `Transparency` is never changed.

## Layouts

`_stages.json` per island (layout builders; `layoutgen.py --example` prints one): island, massif cells, theme pools
(XL, L, M, S, ground, edge, path, cliff, stairs, parapet, gate, waypoint, chest, outpost, setPiece) and per stage:
`cell`, `floorY`, `palette` (`meadow_a` style), `prev`/`next` (or `entryEdge`/`exitEdge`), `setPiece`, `outpost`.
`layoutgen.py` writes the layout JSON below: 8 x 8 ground tiles with up to 2 terraces, an island rim on outer edges
(edge tiles dropping outward, parapets and `fallBarriers`), walls toward higher neighbours stacked from the
neighbour's floor down (H8 to H48, so the top is flush: a 5-stud rise is one H8 at y -3), path corners turned for
the mesh (it opens north and east at yaw 0), stairs in the gate passages, a path on the half-tile node grid from gate to gate, the set-piece in
the entry cone (warns if it cannot fit), vista opening, chest, waypoint, outpost, Poisson scatter by class with a
running 40k triangle budget and an open-floor fill pass. KitIds that are not built yet get an `est` size and show
magenta in previews. Then hand pass, `validate_layout.py`, `preview.py --stage`.

### Layout format (the single reference)

Every island's layouts go through one normaliser, `voxkit/layoutfmt.py` (`normalise`, `normalise_island`,
`load_island`, `normalise_hub`, `placements`), used by `validate_layout.py`, `preview.py`, `build.py farlod` and the Studio layout modules that
BuildStages reads. The table lists what a layout may say; "becomes" is the normalised form. Layout builders can keep
the spelling they used in v1: the aliases are accepted, but new files should use the normalised names.

Stage files `assets/world/layouts/<Island>/<StageId>.json`. Stage-local studs: origin at the cell centre at
`floorY` (or the island's `stageOrigins` entry), -Z north, +Y up; every `p` is a bottom centre; `yaw` in degrees
(0, 90, 180, 270), applied as `CFrame.Angles(0, rad(yaw), 0)`.

| Key | Meaning |
| --- | --- |
| `stageId`, `name`, `palette`, `cell` [col, row], `floorY`, `generator`, `notes` | as world_spec 7.3 (`palette` as in Config, e.g. `Meadow_Ab`) |
| `pieces[]` | `{kit, p, yaw, solid, class}` plus optional `role`, `est` [w, h, d], `palette`, `colliderInLayout`, `skipBuild`, `landmarkAssembly`, `assembly`, and free flags (`terrace`, `rim`, `bluff`, `inlay`, `water`, `fringe`, `note`) |
| `pieces[].palette` | optional PaletteId (Config spelling, e.g. `Meadow_B`) for this piece only, in any file (stage, `_island.json` pieces, shell, chunks, hub): area colours on shell parts, a neighbour's colours on a border. Without it a piece takes its chunk's, stage's, island's or hub's palette. Build bakes every (KitId, palette) pair the layouts place, `upload.py --layouts` sends them, `validate_layout.py` checks them (`palettes`) |
| `pieces[].solid` | false: the piece takes no manifest collision boxes. Normalised `boxes` = solid and not `colliderInLayout` |
| `pieces[].nudge` | [dx, dy, dz], each 0, ±0.05 or ±0.1: the anti-z-fight offset `zfight.py --fix` gave the piece, already included in `p` (BuildStages places `p` as it is). `p - nudge` is on the grid (validate_layout `snap`); `build.py farlod` leaves it out. Never hand-edit: re-run `zfight.py --fix` (the composer runs it) |
| `pieces[].colliderInLayout` | its collider is in the stage `collision` list: no manifest boxes, but it still counts as an obstacle for the validator |
| `pieces[].skipBuild`, `landmarkAssembly`, `assembly`, role `landmarkAssembly`, or a kit of the island's landmark assembly | preview and validation only: becomes `landmarkPieces`; BuildStages never spawns it (the island Landmark holds it) |
| `pieces[].role` | `gateIn`, `gateSign`, `waypoint`, `chest`, `eggAltar`, `stand`, `bouncePad`, `gliderPad`, `gliderLanding`, `flockNest`, `setPiece`, `outpost`, `stairs`; functional roles are adopted into their functional model |
| pieces outside the cell | allowed (bluffs, rim falls, clouds, floating rocks): built into the quadrant on their side |
| `pieces[].class` | `ground`, `path`, `border`, `detail`, `XL`, `L`, `M`, `S`, `gate`, `func`: `border` and `detail` are non-walkable art; class colours the placeholder boxes |
| `collision[]` | stage-local colliders `{c, s, shape: box, wedge or cylinder, yaw?, group, note?}`, c = centre. `group` is a World.CollisionGroups name. A wedge is a WedgePart in its default orientation (high side toward local +Z), then `yaw` |
| `collisionSlabs[]` (or `functional.collisionSlabs`) | becomes `collision`: `{c, s}` or `{tag, p, size}` (p = bottom centre); `tag` containing "prop" means WorldProp, anything else WorldGround |
| `functional.gateIn`, `gateOut` | `{p, yaw}`; a stage builds its own gateIn (Gate with arch, Barrier, Sign) |
| `functional.gateSign` | `{p, yaw, kit?}`: where the stage sign stands (front faces the approach); a role `gateSign` piece wins; without either the sign goes beside the arch |
| `functional.waypoint` | [x, y, z]; the Waypoint Part sits on the role `waypoint` pad's top |
| `functional.spawnZones[]` | `{p, size, yaw?}` |
| `functional.chest` | `{p, yaw}` (p.y may be above the floor); the role `chest` piece is the art, else O_PaintChest_A |
| `functional.eggAltar` | `{p, yaw, eggId?, kit?}` -> EggAltar Model (tag EggAltar, attributes StageId, EggId) |
| `functional.stands[]` | `{p, yaw, kit?, upgradeId?, slot?}`; adopts the role `stand` piece within 1.5 studs, else spawns `kit` or O_UpgradeStand_<slot>. UpgradeId: `upgradeId`, else the O_UpgradeStand_<n> art's upgrade, else the slot's, both by Config.Upgrades standOrder (1 Fire Rate, 2 Range, 3 Paint Power, 4 Pen Space) |
| `functional.bouncePads[]` | `{p, yaw?, kit?, launch}`; `launchVelocity` becomes `launch`; role `bouncePad` pieces without an entry get (0, 70, 0) |
| `functional.gliderPad` (alias `glider`) | `{p, yaw?, to?}` -> GliderPad Part (attribute To); a role `gliderPad` piece alone also makes one |
| `functional.alphaSpot` (aliases `alpha`, `alphaSpawn`) | `{p, radius?}` (`ring` becomes `radius`) -> AlphaSpot Part |
| `functional.flockNest` | `{p}` (or a role `flockNest` piece) -> FlockNest Part |
| `functional.summit` | `{p, badge?}` -> Summit marker Part |
| `functional.fallBarriers[]` | `{c, s, edge?}` invisible colliding walls on the outer rim (CanQuery false); layoutgen writes them |
| `functional.bridgeLanding`, `vista`, `outpost`, `landmark`, `stageZone` | hints for layout tools; `stageZone {p, size}` overrides the default 112 x 60 x 112 zone |

Island file `assets/world/layouts/<Island>/_island.json`. Island-local studs: origin at the island's NW corner at
`Config.Islands[id].origin.y`; a stage's position is `(col * 128 + 64, floorY, row * 128 + 64)` unless
`stageOrigins` says otherwise.

| Key | Meaning |
| --- | --- |
| `palette` | island palette (else the `_01` stage's) |
| `stageOrigins` | `{StageId: [x, y, z]}` island-local stage origins |
| `landmark` | `{assembly or kit, islandLocal or origin or p, yaw}`; with a `stage` key, `p` is stage-local and the assembly's own placement is used |
| `pieces[]` | island-local `{kit, p, yaw, role, palette?}`: role `shell`, `underside`, `keel`, `skyCloud` or `cloud` becomes `shell`, anything else (`massif`, `massifCrown`) becomes `massif` |
| `shell {origin, palette, pieces}` | becomes `shell` (pieces offset by `origin`, each keeps its own `palette`) |
| `chunks[]` | `{id, origin, palette, pieces, collision}`: massif cells laid out like stages (chunk-local pieces and collision), built under Shell |
| anything else (`massif`, `budgets`, `notes`, `schemaExtensions`) | descriptive only |

Hub file `assets/world/layouts/Hub/hub.json` (`normalise_hub`, written to `assets/kit/Layouts/Hub.luau`). Hub-local
studs = world studs: (0, 0, 0) is the plaza floor centre, -Z north.

| Key | Meaning |
| --- | --- |
| `hubId`, `palette` | `Hub`, the hub palette |
| `pieces[]` | as stage pieces; a `plot` field (`Plot1`..`Plot8`) moves the piece into that plot's art. Roles: `fountain`, `portal`, `eggShop`, `eggStand`, `leaderboard`, `bridge`, `pier`; in plots `spawn`, `stand1`..`stand4`, `dailyGift`, `rebirth`, `index`, `penFence` |
| `collisionSlabs[]` | as in stage files (floor, bridge and pier decks, one box per prop) |
| `functional.plots.PlotN` | `{centre, yaw, front, spawn {p, yaw}, dailyGift, rebirth, index, pen {p, size} (p = pen floor top centre), startSpawnZone {p, size} (p = zone centre), stands[] {slot, p, yaw, kit, upgradeId?}}` |
| `functional.portals[]` | `{islandId, p, yaw}`: arch piece (role `portal`) and the IslandGate Pad |
| `functional.eggShop` | `{p, yaw, eggStands[] {slot, p, yaw}}` |
| `functional.leaderboard`, `flockRing {p, radius}`, `puffBridge {from, to, toStage}` | as named |
| `functional.fallBarriers[]` | `{c, s, gap?}`: `gap {x: [a, b]}` or `{z: [a, b]}` leaves an opening (the Puff Bridge); normalised into the boxes either side |
| `shell {streaming, pieces}` | hub underside and keel: Persistent, no collision |

### World checks (validate_layout.py, voxkit/reach.py)

Walkability is modelled from the colliders BuildStages builds (layout collision, manifest boxes of pieces that take
them, fall barriers): a 1-stud column grid of surfaces with 5 studs of head room, walked by a 2 x 2 stud body from knee
height (2 studs) up, rising at most 6 studs a move (a jump), dropping any amount, plus each bounce pad's ballistic
path under gravity 196.2. KitLoader.isWalkable counts kits tagged "stairs" as walkable: the T_Ramp_Stairs_H5/H10/H15
gate ramps carry "stairs" and "ramp" but neither "walkable" nor solid, so until 12 Dec 2026 they got no collision and
every stage gate was a bare 5 to 15 stud step.

| Check | Fails when |
| --- | --- |
| `entry-clear` | a fall barrier or prop collider cuts the 6-stud corridor (16 long) through a gateIn, gateOut, the Puff Bridge landing or a glider landing (an island's first gate on an open rim is checked inward only); hub: portals and both bridge ends |
| `gate-steps` | the walk from the previous stage through this stage's gateIn (both stages' colliders, island space, 6-stud strip) needs a rise over 2 studs |
| `bridge-walk` | (Meadow_01, hub) the walk from the plaza over the Puff Bridge onto Meadow_01 needs a rise over 2 studs |
| `reach` | from the waypoint, by walking and bounce pads, nothing gets the root within 9 of the chest or egg altar prompt, or onto a stand's approach (3 studs in front of its board, at its floor); hub: plot stands from the spawn pad |
| `alpha-spot` | Config.Stages gives the stage an Alpha and there is no functional.alphaSpot on its floor |
| `egg-id` | the egg altar's eggId differs from Config.Stages eggId (or a stage with one has no altar) |
| `stand-spacing` | two stands are closer than 16 studs |
| `walk-steps` | two neighbouring 1-stud columns of the walked floor (reached from the waypoint; hub: from the spawn pads and portals) differ by 0.1 to 0.6 studs: a seam the Humanoid hitches on (slabs or walkable kit boxes not flush). Columns under a wedge ramp are slopes and left out |
| `far-lod` | `FarLod_<Island>` (built locally) has a face coplanar with the rim, underside or LandmarkFar, or an outer edge with no rim under it or a rim top below its skirt (a band of sky from the hub); per stage by cell. Passes with a note when the far mesh is not built |
| `zfight` | a piece of this stage shares a face plane with another piece (any stage, the shell, massif, chunks or the landmark), both facing the same way and overlapping by 0.05 square studs or more (see "Z-fighting"); shell-against-shell conflicts count for the stage whose cell holds them |
| hub `stand-kit`, `stand-order`, `stand-view` | a plot stand is not the O_UpgradeStand_<standOrder>, the standOrder does not run left to right then front to back from the spawn pad, or a stand stands in the 90-degree view ahead of a spawn pad |

`voxkit/stagecfg.py` reads Config Stages, Islands and Upgrades straight from the Luau files.

## Z-fighting (zfight.py)

Two faces in the same plane, facing the same way, overlapping: the depth buffer cannot order them, so the surface
shimmers between the two textures as the camera moves (Cameron, 13 Dec 2026: "majority of blocks are z-clipping").
`zfight.py` finds them with the real meshes (`assets/kit/meshes/*.glb`, so run `build.py --all` first) placed as
BuildStages places them: a whole island at once in island space (every stage, massif, chunks, shell and the landmark
assembly; pieces of the landmark assembly are not checked against each other), and the hub with its plots and shell.
voxkit meshes are axis-aligned quads, compared as rectangles; planes within 0.02 studs are the same plane.

Audit on 13 Dec 2026 (main 81e2e936), conflicts per island: Candy 4,841, Crystal 3,341, Meadow 3,256, Storm 2,942,
Hub 191. The bulk: terrace faces lying inside the upper ground tile (tops and fronts coplanar with the tile's), outer
corner caps over the straights they cap, gate-passage wall segments shifted 8 studs over their neighbours, stacked
and overlapping H32/H48 bluffs, the 64-stud underside chunks overlapping each other, overlapping scatter decals and
props, the hub's 64-wide H24 cliffs over its ground.

`zfight.py --fix` (and the composer, after every run) settles them at placement. Every kit face lies on the 0.25-stud
lattice, so offsets of at most 0.1 can only part faces that already shared a plane, never make new ones. Per axis,
pieces that share a plane take different offsets (0, ±0.05, ±0.1), in priority order: ground tiles first, then gate
and functional art, terraces and cliffs (corner caps over straights), props, massif, bluffs, undersides; each takes
the offset nearest 0 that puts its shared face behind the other's (a top sinks, a side steps back), except an overlay
(path tile, decal, scatter) on a top, which rises above what it lies on. A piece whose walkable kit boxes are walked on
keeps its height (walk surfaces stay flush), the landmark never moves, exact duplicates are dropped. An offset can open
a sliver where two pieces only touched, so it plans again with every conflict seen until none is left. The result is
written as `nudge` on the piece (Layout format). It is idempotent. The far mesh is checked too (`far mesh: overlaps, gaps` per island, validate_layout `far-lod`):
`FarLod_<Island>` against what stays drawn with it from afar (the rim, the underside, LandmarkFar) for coplanar faces,
and every 4 studs of its outer edge for a rim whose top reaches its skirt (no band of sky). Meadow's layouts have drifted from
`compose/islands/meadow.py`, so they were fixed with `zfight.py --fix Meadow` on the JSON, not by re-composing.

## Holes (holecheck.py, compose/seal.py)

Cameron, 14 Dec 2026: "There are multiple holes in the map still, in all of them". Most were piece sides the kit
leaves out on purpose (`closed` in the def META: ground tiles all four, terrace edges their ends and back, massif
quarters all four, basalt cliffs their back, canyon walls and cave mouths their ends, paths their ends) because the
next piece is meant to cover them; where it never comes, Roblox culls the piece's back faces and you look straight
through the island. The rest were slits between pieces.

Gate (required, like zfight): `python3 tools/voxel/holecheck.py --fast --baseline tools/voxel/holecheck_residuals.json`
must exit 0: no hole on Meadow, Candy, Crystal, Storm or the Hub that is not one of the accepted residuals in that file
(same kind within 8 studs, at most 1.5 x its area + 4). The target is 0 holes; the residual list may only shrink:
after a fix, rewrite it with `--write-baseline tools/voxel/holecheck_residuals.json` (the plain run, without
`--baseline`, exits 1 on any hole). It takes about 4 minutes an island on two cores (needs built meshes, gcc
for `voxkit/csrc/idbuf.c`, scipy). Without `--fast` it uses about four times the views. `--shots <dir>` writes one
image per hole (red: see-through, yellow: slit); `--json` the clusters with the pieces round them.

Residuals (pass 7, 16 Dec 2026; before, on main a98582b9 with this detector: Meadow 66 (51 visible from a player's
eye), Candy 49, Crystal 55, Storm 76, Hub 0): Meadow 8, Candy 3, Crystal 6, Storm 5, Hub 0, slits and specks of 1 to 12
square studs at rim lip, cliff and corner joints, terrace corners and stair sides. `--player` (always on with
`--baseline`) tests every hole from a player's eye, 5 studs over the walkable tops within 180 studs and along the Puff
Bridge deck. Visible: Meadow 5, Candy 3, Crystal 3, Storm 3 (open work, except two). Two of Meadow's (north rim,
246,38,0 and 124,32,8) are sky under the overhanging lip of the rim headland at the island's edge, show no hole from 12
studs, and carry an `acceptVisible` reason; the other visible ones are not in `holecheck_residuals.json`, so the gate
reports them. holecheck also draws the Puff Bridge deck, which BuildStages builds from the hub's `functional.puffBridge`
and no layout holds. Fixed at the source in this pass: terrace banks never rise in zfight (a raised bank showed its
closed back over the tile, zfight.TERRACE_KIT), plaza tiles keep their outer voxel ring at full height (H_PlazaTile).

What it counts: an id buffer of the structural pieces only (terrain, rims, walls, cliffs, massif, underside; props,
trees, water, falls and clouds are left out, so a bush never hides a hole), all faces and front faces only. A pixel
whose nearest face is a back face is a hole when what Roblox draws instead is more than 10 studs further on. A slit
is a band up to 3 studs wide, 24 studs deeper than the same surface either side, between two different pieces, with
the sky or a third piece behind; loose dressing (`N_` rocks and trees on an islet or rim) is drawn but never a slit's
flank. Clusters seen in fewer than 2 views or under 40 pixels in their best view are noise.

The fix is at the source first. Terrace banks (`T_Terrace*_Edge_Straight`, `_CornerOut`) used to sit inside the
upper cell under its full 16-stud tile, so their steps receded under the tile edge and left a see-through wedge and a
flat soil face. `compose/banks.py` (`shift_terraces`, run by `core.Stage.write` and `meadow_ext.py`, never on the Hub)
moves each one outward by its measured setback (T4 2 studs, T8 4, T12 6; not where the moved footprint meets stairs) so
the steps meet the tile edge and step down with it, and gives it one ground collision slab over its footprint with its
top flush with the upper floor (`note: bank`), so feet stand on the steps instead of sinking into the art.

Then `compose/seal.py`, which the composer (`cli.py`, `meadow_ext.py`) runs after writing the layouts and
before `zfight.fix_island`: every side holecheck sees through, plus every open ground-tile side and terrace end found
from the piece boxes, gets a seal (and what seals cannot reach, a slit or the odd see-through spot, gets a plug: a
rough rock course across the view through it, below the crack's top, turned across the line a player sees it along,
in the crack itself when the sky shows behind it and off the walked floor; `seal.plug`). A terrace end not carried on by
another bank or a stair gets its end cap even against a rim lip, and a bank that stops short of the ground under it
gets a rough rock course beneath it (`seal.plan`): `T_Seal_Bank_W<w>H<h>` (a stepped
turf bank, 1, 2, 5 or 8 high to reach the ground outside, steps 2 to 6 deep, 8 only over open air, top flush with it;
solid where it stands on a walkable floor, tagged walkable so zfight never nudges its height), the terrace's own end
profile `T_Seal_Terrace_H<rise>`, or rough-cut rock courses in the island's cliff palette `T_Seal_Rock_W<w>H<h><T|L>`
(brick-bond blocks, no flat panel over 24 studs2; T has a turf top). All are shared-atlas pieces (one mesh for every
palette), class `border`, role `seal`, in `_island.json` top-level pieces (streamed with their 128-stud cell),
carrying the sealed piece's palette; they stay out of the stage files because many stages sit at the 50 unique-mesh
budget. validate_layout's entry, gate and reach checks include the solid ones, so a bank never blocks a spawn, gate or
quest path. Seal again after a `--stages` compose (`python3 tools/voxel/compose/seal.py <Island>`).

Phone cost (`compose/sealmerge.py`): the seals are hundreds of small shared-atlas pieces with no collision (Crystal
980, +37% MeshParts over main), so the composer bakes them, as placed, into one mesh per 128-stud massif cell and
palette, `T_Seal_Cell_<Island>_<cx>_<cz>_<palette>_<k>` (at most 19,000 triangles a mesh, the palette's area atlas as
its texture, streamed with its cell). The single seals stay in `_island.json` under `sealPieces` (not spawned);
`seal.seal()` puts them back first (`sealmerge.unmerge`), and the composer merges again after `zfight` and
`seal.settle`. After a hand edit of the single seals: `python3 tools/voxel/compose/sealmerge.py <Island>`.

Flat walls (`flatwall.py [islands] [--json f] [--max-area 24]`, Cameron rejected a flat brown soil wall over the
stepped blossom terrace): from a player's eye (every second walkable top, and the Puff Bridge) it renders the seals
and counts, per seal, the visible area of side-facing flat quads at least 3 by 3 studs; a seal showing a flat face
over 24 studs2 is a hit; exit 1 on any. Pass 7 milestone 1 (flat soil and banded rock seals): Meadow 124, Candy 197,
Crystal 155, Storm 163; now 0 on all four (stepped banks with a recessed back, rock blocks in the front or back layer by
turns, terraces moved out to the tile edge).

## Exterior kit (rock1): floating-island rims and undersides

One premium exterior for all four islands (13 Dec 2026, Cameron: "very blocky around the outside", "under the islands
... more rocky and island like"). Defs: `tools/voxel/defs/terrain/exterior/` (shapes in `_exterior.py`; the def files
are written by `_gen_defs.py`, so change sizes or budgets there and rerun it). Composer: `compose/exterior.py`, opt-in.
Every piece is T tier (1 stud) except lips and dressing (S tier), unique texture (strata, cracks, moss and rain
stains are texture, not triangles), no collision (`"collision": "none"`: the layout's slabs and fall barriers do it).
Shared pieces are skinned by the island palettes: `grass` is turf, pink icing, snow or storm turf; `rock` and `stone`
the island's stone. Contact sheets: `assets/kit/previews/contact_rock1_<meadow|candy|crystal|storm>.png`.

| Family | KitIds (variants) | Count | Triangles (typical) |
| --- | --- | --- | --- |
| Rim cliffs | `T_Rock_Cliff_<8,16,32,64>_H<8,16,24,32,48>` (A B C) | 60 | 64 x H48 850 to 1,200; 64 x H24 about 600 |
| Outer corners | `T_Rock_CornerOut_H<h>` (A B C): a rounded bulge over the square corner | 15 | H48 about 900 |
| Inner corners | `T_Rock_CornerIn_H<h>` (A B C): a filleted cove | 15 | H32 about 800 |
| Turf lips | `T_Rock_Lip_<8,16,32,64>`, `T_Rock_LipOut`, `T_Rock_LipIn` (A B C) | 18 | 64-wide about 300; corners 600 to 1,000 |
| Under-rim lobes | `T_Rock_UnderRim_64_H<48,72,96,120>`, `T_Rock_UnderRimOut_H<h>` (A B C) | 24 | 600 to 1,100 |
| Core dome | `T_Rock_Core_<Centre,EdgeA,EdgeB,Corner>` (A B C), 128 x 128 cells | 12 | about 1,800 |
| Hero pinnacles | `T_Rock_Pinnacle_<L,XL>` (A B C) | 6 | L 1,600 to 1,800; XL 3,400 to 4,300 |
| Stalactite clusters | `T_Rock_Stalactites_<S,M>` (A B C) | 6 | S 300 to 500; M 1,200 to 1,600 |
| Floating fragments | `T_Rock_Fragment_<S,M,L>` (A B) | 6 | 200 to 1,700 |
| Rim dressing | `T_Rock_Hang<Roots,Drips,Icicles,Storm>` (A B), per family | 8 | 130 to 360 |
| Underside dressing | `T_Rock_UnderHang<Roots,Drips,Crystals,Storm>` (A B), per family | 8 | 300 to 700 |

Geometry contract (piece-local, front -Z, n = outward from the face plane):
- Cliffs are 20 deep: the face plane is 8 behind the front (buttresses jut up to 8), rock runs 12 back. The composer puts
  the plane on the cell boundary with the top 0.5 below the floor; columns more than 1 behind the plane stop 5 below
  the top, under the 4-stud ground tiles, so no top is coplanar with a ground top. Ends are on the plane and open
  (not `closed`), so a run of different heights stays closed. Stacked wall courses touch top to bottom (opposite
  faces), never side by side. Variants: A buttresses, B strata overhangs, C caves and broken ledges.
- Corners: CornerOut is a 24 box with the island corner 8 in from -X and -Z, CornerIn a 28 box with the inside corner
  16 in; on both, straights attach 16 studs from the corner point.
- Lips: top 1 stud above the floor (pivot y = floor - 5). The mat is half a stud thick over the ground (its underside
  meets the ground tiles' half-stud hummocks face to face; nothing standing on the floor shares its plane), the roll
  overhangs the face plane by 1.5 to 3 studs and hangs 2 down over the cliff top, drips run 0 to 4 studs.
- Lobes hang from a rim cliff's bottom: 72 deep (n = +8 to -64), the top edge bulging 6 past and 10 behind the plane,
  then sweeping in under the island to full depth at n = -64, where the core starts.
- Core masses sample one island-wide inverted dome (40 deep at the core rim, 130 at the centre, below `core_top`) and
  one rotation-symmetric relief field, so any variant turned into any cell meets its neighbours on the same surface.
- Nothing hangs below `floor` (-255, inside Config.Islands bounds).

### Using it on an island (island agents)

1. Opt in through the theme: `PARAMS["theme"]["exterior"] = exterior.preset("<family>")` (`from compose import
   exterior`). Every theme your recipes pass to `Stage(..., theme=...)` needs the same key, or those stages keep their
   rim tiles under the new cliffs (Storm passes BASE and variants: add it there).
2. What changes: `Stage.ground()` lays plain tiles to the cell edge on outer edges (the shell's cliffs and lips are
   the rim); `Stage.wall()` builds rock-cliff walls with lips (each stage draws from one variant, widths 64 and 32,
   fillers of 16 and 8, so runs never overlap); `borders()` drops parapets on drop edges (the lower stage's wall lip
   is there); `cli.build_shell()` calls `Shell.exterior()` instead of `bluffs()` and `underside()`.
3. `Shell.exterior()` lays, island-wide: rim cliffs and lips round every outer cell edge (seeded no-repeat picker:
   never the same width and variant as either of the last two pieces), CornerOut or CornerIn wherever the perimeter
   turns (convex, concave or straight-on, detected from the cells), a family hang under every few lips, a lobe under
   every 64 studs of rim (corner lobes at convex corners), the 4 x 4 core dome, then 3 pinnacles near the centre,
   stalactites and family dressing on the underside (placed on the real underside surface) and fragments round the
   rim and under the island. Roles: rim pieces `bluff`, the rest `underside` (Persistent), as before.
4. Knobs (override in `preset(family, **over)`): `bluff_height` [(floor at least, cliff height)], `n_pinnacles`,
   `n_stalactites`, `n_fragments`, `n_under_hang`, `rim_hang_every`, `walls` (False keeps the island's own walls),
   `wall_variants`, `wall_widths`, `keepout` [(x, z, r)] island-local columns kept free of fragments (the Puff
   Bridge, glide lanes), `floor`. `preset(family, lite=True)` is about 15k triangles cheaper (cliffs at most H32,
   fewer extras).
5. Try it without touching the island module: `python3 tools/voxel/compose/cli.py Meadow --exterior meadow
   --exterior-views /tmp/m` (writes the layouts like any run, then `<prefix>_side.png`, `_below.png`, `_hub.png` and
   `_corner.png`). Rebuild the T_Rock pieces after writing layouts so their stage palettes are baked (validate_layout
   `palettes`).
6. Check: anything you placed on an outer edge within 8 studs outside the boundary (rim waterfalls at x = -66, sky
   jetties, view platforms) now sits in the cliffs' jut zone: move it out to 9 or more, or accept rock around it.

### Budgets (measured 13 Dec 2026, `--exterior` on today's layouts)

Shell = bluff + underside + massif in `_island.json`. Today's shells: Meadow 206.5k, Candy 160.9k, Crystal 201.8k,
Storm 149.1k, each with an 83.8k underside; the stages also carried about 30k of rim tiles each, which the exterior
removes.

| Island | Rim (cliffs, lips, corners, hangs) | Lobes + core | Extras | Shell, today -> exterior | Whole island (stages + shell) |
| --- | --- | --- | --- | --- | --- |
| Meadow | 69.2k | 58.1k | 20.6k | 206.5k -> 258.1k (+25%) | 750.5k -> 769.9k (+2.6%) |
| Candy | 65.7k | 60.1k | 21.8k | 160.9k -> 201.3k (+25%) | 625.6k -> 658.3k (+5%) * |
| Crystal | 66.0k | 59.6k | 15.6k | 201.8k -> 230.3k (+14%) | 686.5k -> 705.6k (+3%) * |
| Storm, `lite=True, walls=False` | 58.8k | 61.8k | 13.2k | 149.1k -> 179.1k (+20%) | (+20% of shell) * |

* Candy, Crystal and Storm rows are trial runs from earlier in the day (within about 2k of the final pieces). They pass their own stage themes, so the trial run left their stage rim tiles in: once they
opt in properly the island totals drop by roughly the rim tiles. Plan per island: rim about 70k, underside about 60k,
extras about 15 to 20k (the camera sees the rim from the hub and spawn, the underside from the glide paths; the core
is in 4-stud plan blocks and 8-stud strata, the lobes in 4-stud blocks and 6-stud strata). Storm's shell is the
tightest: use `lite=True` and keep its own St_BluffWall massif walls (`walls=False` in the shell theme).

Z-fighting (Meadow trial, before the composer's fix): 1,976 coplanar overlaps island-wide, against 3,256 for today's
Meadow; none of them are between two exterior pieces of the same run, lip and floor props, lips and ground tops, or
stacked courses. The remainder are mostly older pieces (terraces over ground tiles) and stage walls meeting the
massif masses' faces on the cell boundary; `zfight.fix_island` settles them to 0, as for every island.

### Exterior kit v2 (rock2, 13 Dec 2026)

Same API (theme key, `Shell.exterior()`, cli flags); the changes are in shapes, materials and composer internals.

- Material: every T_Rock piece is `"texture": "shared"` on the island's area atlas (`_exterior.SHARED = True`). Paint
  is coarse and geometry-aligned: a value ramp by depth below the rim (soil, light stone, stone, rock down to a dark
  base), 6 to 8 stud strata that drift by region, turf on ledges with a one-row spill, moss in 4-column blocks under
  lips and in hollows, dark hollow floors. No speckle, cracks or streaks (the swatch grain does the mottling).
  `SHARED = False` brings back the per-piece painting for unique textures. The atlas splits faces on its 16-voxel
  lattice, so shared pieces cost about 1.4x the triangles of the same shape in unique mode: `_gen_defs.ATLAS_FACTOR`
  (1.5) scales every budget.
- Underside: concave lobes (`T_Rock_UnderRim_<32,64>_H<48..120>`, 32-wide added for step fillers), a core dome with
  lumpier relief, hollows and spires, and 2 to 3 hanging masses (`T_Rock_Mass_<M,L,XL>`, A B C: bulbous sub-lobes,
  drum-lip overhangs, a flank hollow and tips) tucked 14 to 34 studs into the dome, so an island reads as a floating
  mountain with 3 to 5 masses at different depths.
- Step caps: where a rim cell stands `step_min` (12) or more above its neighbour along the edge, the rim treats the
  end as convex (CornerOut and LipOut, straights shortened by 16) and the underside adds a filler lobe facing the
  lower cell; no flat end faces. (Crystal's `step_corner()` and Meadow's `step_caps()` stand down when `step_min` is
  set.)
- Massif: with the exterior on, `Shell.massif()` lays `T_Rock_MassifTop_64` (A B low, C D high; turf top, rock sides,
  2 to 4 outcrops, collision) instead of `T_Massif_Mass_*`, and `exterior.massif_joins()` puts rock walls between
  massif quarters of different heights.
- Rim risers: `Stage.rim_risers()` (in `core.py`, called by `borders()` with the exterior on) is Candy's riser logic
  for every island: rock courses and lips under raised tiles on outer edges, CornerOut and LipOut at island corners,
  and a CornerOut turned in along a mid-edge drop (closes the notch beside the terrace face). Idempotent; `riser`
  pieces make `Shell.exterior()` drop the rim lips they bury.
- Hub: `compose/islands/hub.py` `HUB_EXTERIOR = True` gives the hub H24 rock cliffs, lips (none at the Puff Bridge
  exit), CornerOut and LipOut, H48 lobes and `T_Rock_Mass_XL_B` under the centre, all in the hub shell, in the hub
  palette; the old edge, underside chunks and keel go.
- New BASE keys: `masses`, `n_masses` (3; LITE 2), `step_min` (12), `massif_top` {low, high}, `wall_caps` (False:
  CornerOut caps where a tall stage wall meets the rim; on, they can push a stage past its unique-mesh cap).
- Contact sheets: `assets/kit/previews/contact_rock2_<meadow|candy|crystal|storm|hub>.png`.

Rock texture memory (13 Dec 2026, layouts on main daae8bd4 vs v2):

| Island | Before: unique T_Rock textures | v2 |
| --- | --- | --- |
| Meadow | 180, 229 MB RGBA | 0; 210 placements on its 10 area atlases |
| Candy | 198, 209.5 MB | 0; 5 atlases |
| Crystal | 214, 228 MB | 0; 10 atlases |
| Storm | 77, 118.5 MB | 0; 5 atlases |
| Hub | 0 | 0; the hub atlas |

(Mips add a third to the before figures. The atlases are already loaded for the islands' other pieces.)

Triangles (main's entries and layouts vs v2, both after the composer):

| Island | Shell | Whole island |
| --- | --- | --- |
| Meadow | 269.1k -> 317.0k (+18%) | 801.0k -> 863.7k (+8%) |
| Candy | 218.8k -> 284.4k (+30%) | 724.5k -> 824.1k (+14%) |
| Crystal | 237.0k -> 302.9k (+28%) | 737.2k -> 836.4k (+13%) |
| Storm | 190.1k -> 250.4k (+32%) | 721.3k -> 795.3k (+10%) |
| Hub | shell 20.6k -> 60.0k | pieces 59.7k -> 55.7k |

World spec section 3.4 caps a shell at 160k: every island was over it on main and v2 adds to that. Levers, cheapest
first: `preset(family, lite=True)`, fewer `n_masses`, `SHARED = False` (back to unique textures, about 30% fewer
triangles, at the texture memory above).

### Known limits of the exterior

- Shells are over the world spec's 160k (above).
- From straight below, the core dome's outer ring reads as a broad flat shelf between the lobes and the masses; the
  relief is strongest near the centre.
- The hub from below is a square slab with one mass: the H48 lobes stop short of a full mountain inside 60k.
- Moss blocks on the cliffs read as scattered squares at mid distance.
- The preview renderer has no fog; Studio's haze will soften the underside's strata from far away.

## Known limits

- T-junctions from greedy merging can show 1-pixel sparkles at some angles.
- The preview lighting only approximates Roblox's; Studio renders palette colours noticeably paler.
- `scene.py` falls back to a piece's primary texture when it was not baked for the stage's palette (listed under the
  preview).
