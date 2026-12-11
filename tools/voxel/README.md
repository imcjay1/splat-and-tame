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
| `validate_layout.py <layout.json ...>` | snap, yaw, walkable floor, path corridor and length, set-piece sightline, vista, clearances, open floor, per-stage budgets |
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
`studs(n)`. Other META keys: `budget`, `ground_y`, `closed`, `preview_tile` (nx, nz), `texture` ("unique" or
"shared"), `max_col_boxes`, `category`, `spec`.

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
`poisson`. These APIs only ever gain parameters.

Reference pieces: `tools/voxel/examples/` (terrain tiles, rim edge, path, fence, gate arch, outpost hut), built with
`build.py --examples` into `examples/_build/` (git-ignored), sheet in `examples/examples_sheet.png`. They never enter
`assets/kit` or the manifest; a modeller may copy one into their group as a starting point.

## Textures: unique (default) and shared

- **unique**: faces merge by shape only; each quad gets its own block in a per-piece atlas (4 texels per voxel,
  power of two, at most 1024) with per-voxel jitter, a slight directional shade and corner AO. Fewest triangles,
  richest look. Cost: one texture per piece per palette (memory on phones, and one Image upload each).
- **shared** (`META["texture"] = "shared"`, world_spec 2.3): pieces UV into one 512 px area atlas per palette
  (8 x 8 swatches, one per role slot, `voxkit/roles.py`; `Palette.atlas()` renders it). Merges are per role and capped
  at 16 x 16 on a 16-voxel lattice, so jitter survives. More triangles, but one texture per area for every piece and
  palette swaps are a TextureID change. Only roles with an atlas slot can be used.

Decision for the orchestrator: with unique textures, Puffmeadow's 10 palettes x about 100 pieces is about 1,000 Image
uploads and up to 50 distinct textures in view per stage. Shared is the spec's design and scales; unique is what the
merged nature kit uses today. Both work end to end.

## Upload (one upload agent, batches of up to 50)

Uploads go through the Studio MCP tool `open_cloud_invoke`, only for files inside the Mac folder
`/Users/cam77/Documents/Roblox/SplatAndTame/assets` (we use `assets/kit_upload/` there).

0. `python3 tools/voxel/build.py --all --jobs 2 --no-preview` (binaries are not in git; this recreates them).
1. `python3 tools/voxel/upload.py batch --limit 50 --stage --out /tmp/batch.json`
   Lists every piece whose Model or palette texture is new or changed (by geometry, GLB and texture hashes) and
   copies the files to `/mnt/user-data/outputs/kit_upload/`. Each job has `key`, `kind`, `staged`, `device`,
   `contentType` and the exact `body`. The primary palette's texture rides inside the Model (the importer uploads
   it), so it is not a separate job.
2. `device_commit_files` the staged files to their `device` paths (`force: true`, up to 50 per call).
3. `list_roblox_studios`, take the "Splat & Tame (placeId: 131029268201094)" id (it changes when Studio restarts),
   then per job: `open_cloud_invoke(POST, /assets/v1/assets, body = job.body, files = [{name: "fileContent", path:
   job.device, contentType: job.contentType}], scopes = ["asset:read", "asset:write"])`. Poll
   `GET /assets/v1/operations/<id>` until `done` (Models took 5 to 40 s, Images about 2 s). Collect
   `[{"key", "assetId", "operationId"}]` into `/tmp/results.json`; note any `moderationState` other than Approved.
4. `python3 tools/voxel/upload.py record-batch /tmp/results.json`
5. Mesh ids: for each Model, `GET /asset-delivery-api/v1/assetId/<modelId>` gives `location`; `curl -o
   /tmp/rbxm/<KitId>.rbxm "<location without encoding=zstd&>"` (gzip and plain are handled). Then
   `python3 tools/voxel/upload.py rbxm-batch /tmp/rbxm` records every part's mesh id and the importer's texture id.
6. `python3 tools/voxel/build.py --manifest-only` (record commands already do this). `upload.py status` summarises.

`assets/kit/uploaded_ids.json` keeps `geometryHash`, `glbHash` and per-palette `textureHash`; the manifest drops
any id whose art has changed, and `batch` queues it again.

## Into Studio

`studio/KitLoader.luau`: `KitLoader.spawn(manifest, kitId, palette, anchor, parent)`.
- Per part: `AssetService:CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. meshId))` once per mesh, cloned;
  `Size` from the manifest (flat Neon inlays keep the imported size), placed at `anchor * CFrame.new(part.centre)`.
- Textured part: `TextureID` = the palette's texture (unique) or `atlases[palette]` (shared); TextureID is
  scriptable at runtime, SurfaceAppearance is not.
- Neon and other special parts: `Material` and `Color` from the manifest. The importer leaves them Plastic, so a
  Model dragged in with `InsertService:LoadAsset` needs this step.
- Art: CanCollide, CanQuery, CanTouch false (spec 2.4); collision from the manifest's boxes as invisible Parts
  (`CanQuery` only on walkable ground).
- `model.WorldPivot = anchor`, so `PivotTo` snaps the footprint's bottom centre.

Checked in the Edit place on 11 Dec with G_GateArch_Meadow (model 121168691050753): meadow_a and candy_a skins
textured, runes Neon and on the front face; test instances deleted, place not saved.

## Layouts

`_stages.json` per island (layout builders; `layoutgen.py --example` prints one): island, massif cells, theme pools
(XL, L, M, S, ground, edge, path, cliff, stairs, parapet, gate, waypoint, chest, outpost, setPiece) and per stage:
`cell`, `floorY`, `palette` (`meadow_a` style), `prev`/`next` (or `entryEdge`/`exitEdge`), `setPiece`, `outpost`.
`layoutgen.py` writes the spec 7.3 JSON: 8 x 8 ground tiles with up to 2 terraces, rim parapets, cliffs toward higher
neighbours, stairs in the gate passages, a path on the half-tile node grid from gate to gate, the set-piece in the
entry cone (warns if it cannot fit), vista opening, chest, waypoint, outpost, Poisson scatter by class with a running
40k triangle budget and an open-floor fill pass. KitIds that are not built yet get an `est` size and show magenta in
previews. Then hand pass, `validate_layout.py`, `preview.py --stage`.

## Known limits

- T-junctions from greedy merging can show 1-pixel sparkles at some angles.
- The preview lighting only approximates Roblox's; Studio renders palette colours noticeably paler.
- `scene.py` falls back to a piece's primary texture when it was not baked for the stage's palette (listed under the
  preview).
