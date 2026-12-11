# Voxel kit pipeline (voxkit)

Turns voxel asset definitions (small Python builders) into textured, low-poly meshes that import into Roblox as
MeshParts, re-skinned per island, saved as a reusable kit. Built for many agents working in parallel in the cloud.

```
tools/voxel/defs/<Name>.py  --build.py-->  assets/kit/meshes/<Name>.glb          (upload this: Model)
                                           assets/kit/textures/<Name>__<pal>.png (upload per extra palette: Image)
                                           assets/kit/previews/<Name>__<pal>.png (art review)
                                           assets/kit/entries/<Name>.json        (per-asset record + Roblox ids)
                                           assets/kit/manifest.json              (merged; what Studio reads)
```

Quick start (from the repo root; needs python3, numpy, Pillow; gcc is optional and only makes meshing faster):

```
python3 tools/voxel/build.py                 # build every def (2 processes by default on 2 cores)
python3 tools/voxel/build.py Tree --obj      # one def, plus OBJ/MTL in tools/voxel/build/ for Blender
python3 tools/voxel/build.py --check         # build in memory, print tris and budgets, write nothing
python3 tools/voxel/selftest.py              # mesher, GLB and seam checks for every def (under 1 s)
```

## Conventions (read these before writing a def)

| Thing | Rule |
| --- | --- |
| Voxel size | **0.5 studs** by default (`kit_config.json` `voxelSize`, or `--voxel`). One size for the whole kit, so everything aligns. |
| Why 0.5 | The splat-voxel-creatures skill sets hero objects at 24 to 35 voxels on their main axis; at 0.5 a 14-stud tree is 28 voxels. It keeps world voxels about 5 times a Common creature's (style sheet: terrain voxels are bigger than any creature's) and sits on the existing half-stud grid. If `docs/world_spec.md` fixes a different unit, change `voxelSize` and rebuild. Defs written in voxels change stud size with it; use `ctx.studs(n)` for anything that must keep a stud size (door heights, passage widths). |
| Tile | `tileVoxels` = 32, so a tile is 16 x 16 studs. Ground pieces use `size: lambda p, tile: (tile, h, tile)`. |
| Axes | Roblox axes: +X right, +Y up, **front is -Z** (grid row z = 0). Rotate placements in 90 degree steps. |
| Pivot | Bottom centre of the **whole grid footprint** (W/2, 0, D/2), whether or not the art fills it. Keep the grid exactly the nominal footprint. |
| groundY | For walkable pieces, `ground_y` (voxels) is the walkable surface height. Place so `anchor.Y = ground - groundY`. GrassTile and PathTile have groundY 2 studs, CliffEdge 20 studs. |
| Closed sides | `closed: ["+x", "-x", ...]` drops faces on those grid boundaries (hidden by neighbours in a tiled run). Tileable defs must wrap every noise with `period=` the tile size so neighbours match. |
| Units in files | 1 GLB unit = 1 stud (verified: the imported Tree MeshPart came in at exactly the manifest size, 11.5 x 14 x 10). |

## Writing a def

One file per asset in `tools/voxel/defs/`, PascalCase name. It needs `META` and `build(g, ctx)`:

```python
META = {
    "name": "Tree",
    "category": "foliage",            # picks the triangle budget (kit_config.json budgets)
    "tags": ["tree", "decor"],        # "walkable" makes KitLoader add a flat collider; "solid" makes art collide
    "island": "any",
    "islands": ["meadow", "candy", "crystal", "storm"],   # palettes to bake; the first is primary (in the GLB)
    "size": (26, 30, 26),             # W, H, D in voxels, or lambda params, tile: (...)
    "ground_y": None,                 # walkable surface height in voxels (tiles)
    "closed": [],                     # see above
    "preview_tile": (2, 2),           # tileable pieces: preview as a tiled patch to show the seams
    "variants": {"A": {...}, "B": {...}},   # optional GEOMETRY variants -> Name_A, Name_B (separate meshes)
    "budget": 3000,                   # optional override
}

def build(g, ctx):
    g.box(0, 0, 0, 4, 16, 4, "bark")
    ...
```

`ctx` has `params` (the variant dict, with `variant`), `voxel`, `tile`, `rng` (seeded from the asset name, so builds are
deterministic), `seed`, and `studs(n)`.

### Paint with roles, never hex

Cells hold **role names** from the palette: `grass`, `soil`, `stone`, `rock`, `path`, `wood`, `bark`, `leaf`,
`leaf_alt`, `roof`, `cloth`, `metal`, `gold`, `trim`, `accent` (island accent / paint dab), `glow` (Neon),
`water` (Glass), `snow`, `flower_a`, `flower_b`, `window`, `ink`. Add `.shade` (about 20% darker, warmer) or `.light`
(about 25% lighter) to any role; palettes derive them unless they list them. This is what lets one mesh re-skin for
every island: the geometry, mesh id and UV layout never change, only the PNG.

Palettes live in `tools/voxel/palettes/*.json` and inherit (`"extends": "meadow"`). Island palettes: `meadow`,
`candy`, `crystal`, `storm` (ramps from `assets/art-direction/style-sheet.md`); variant example: `meadow_autumn`
(only the changed roles). A new area skin is a new JSON file, then `build.py --palettes ...`.

Roles whose palette `materials` entry is not SmoothPlastic (`glow` = Neon, `water` = Glass) become separate flat-colour
parts (`<Name>_Glow`), because a Roblox MeshPart has one material. Their colour per palette is in the manifest.

### Grid helpers (`voxkit/grid.py`)

Shapes: `box`, `chamfer_box` (stepped vertical edges and top/bottom bevels: the pack's blocky-round look), `ellipsoid`
(with `wobble` noise), `cylinder`, `stepped_frustum` (island bodies, root flares), `heightfield`, `paste`,
`mirror_x`, `set`, `fill(mask, role)`, `paint(mask, role)` (recolour solid cells only).
Surfaces: `grass_cap` (2-voxel cap that drips down exposed sides, light/shade flecks), `strata` (wobbly horizontal
layers), `bricks` (masonry courses), `planks` (boards), `speckle`, `patches` (low-frequency 2D patches; pass
`period=` on tiles). Masks: `g.X/g.Y/g.Z` index arrays, `g.solid`, `g.is_(role)`, `g.is_any(...)`, `exposed_top()`,
`exposed_side()`. Noise: `voxkit.noise.value2d/value3d/hash3` (deterministic, optional `period`).

### Style rules (from the splat-voxel-creatures skill and the style sheet, applied to props)

- Flat colours with per-voxel brightness jitter of about 5% (palette `jitter`), done by the baker. Do not add extra
  high-contrast salt-and-pepper speckle on top; use `patches` for larger tone variation and keep `speckle` under
  about 10% and to `.shade`/`.light` of the same role.
- 3 to 4 main colours per asset, each with 2 to 3 shades. Hues only from the island palette plus warm neutrals.
  Masonry and boards mix shades of ONE role (`stone`, `stone.light`, `stone.shade`), not two different roles, or
  the crystal and candy skins turn into camouflage.
- Stepped, chunky silhouettes: no smooth curves, every rounded edge is voxel steps. 2-voxel grass tops that drip.
- Bright and friendly (decision 10 Dec: bright, not muted), never neon except Neon parts; no pure black or white.
- Size hero props by voxel count first (24 to 35 on the main axis), then the voxel size gives the studs.

### Triangle budgets

Greedy meshing merges faces by geometry only; colour lives in the texture, so tris depend only on shape.
Budgets per category are in `kit_config.json` (tile 600, path 900, fence 800, cliff/rock 2,500, foliage 3,000,
gate 4,000, building 6,000; hard cap 10,000 per asset). `build.py` flags and exits non-zero on anything over.
Noisy round shapes cost the most (Tree 1,670); flat, boxy ones almost nothing (Hut 918). If an asset goes over:
reduce `wobble`, use larger steps, or split it into parts.

### Textures

Each merged quad gets its own block in a texture atlas at 4 texels per voxel (so Roblox's bilinear filtering only
softens a 1-texel border, not whole voxels), padded by 1 texel. Baked in: per-voxel jitter, a slight directional
shade (top 1.0, Z sides 0.94, X sides 0.89, bottom 0.76) and soft corner AO. Atlases are power-of-two and at most
1024 px (Roblox's render limit); the baker drops to 3, 2, then 1 texel per voxel if a big asset would not fit. A
128 x 48 x 128 terrain chunk still fits (1024 x 1024 at 3 texels) but is 14,800 tris: split chunks that large.

## Parallel work (many agents)

- Each agent owns its defs. Commit only your `tools/voxel/defs/<Name>.py` and your own
  `assets/kit/{meshes,textures,previews,entries}/<Name>*` files. Do **not** commit `assets/kit/manifest.json`:
  the orchestrator runs `python3 tools/voxel/build.py --manifest-only` after merging, so entries never conflict.
- Builds are deterministic (seeded by asset name). Rebuilding an unchanged def gives byte-identical output and keeps
  its Roblox ids. If the geometry changes, the entry drops the stale model id; if a palette's texture changes, that
  palette's image id is dropped. `upload.py plan` then lists exactly what to re-upload.
- Speed (2 cores): mesh 1 to 10 ms, bake 5 to 50 ms per palette, preview render 0.1 to 0.4 s per palette. The 9
  proof assets with all their palettes (40 previews) build in about 5 s; 300 assets x 4 palettes is about 3 minutes.

## Upload (Open Cloud, through the Studio MCP)

Only the Studio MCP tool `open_cloud_invoke` can reach Open Cloud, and it only uploads files inside the approved Mac
folder `/Users/cam77/Documents/Roblox/SplatAndTame/assets`. We use `assets/kit_upload/` there (not git-synced).

1. `python3 tools/voxel/upload.py plan [Names]` lists what is missing, with the request body for each.
   `python3 tools/voxel/upload.py stage [Names]` copies those files to `/mnt/user-data/outputs/kit_upload/`.
2. `device_commit_files` each file: `stagedPath` `/mnt/user-data/outputs/kit_upload/<file>` to `devicePath`
   `/Users/cam77/Documents/Roblox/SplatAndTame/assets/kit_upload/<file>`, `force: true`.
3. Find the Splat & Tame studio id with `list_roblox_studios` (it changes when Studio restarts; match the name
   "Splat & Tame (placeId: 131029268201094)"). Then:
   ```
   open_cloud_invoke(method "POST", endpoint "/assets/v1/assets", scopes ["asset:read","asset:write"],
     body '{"request":{"assetType":"Model","displayName":"Kit_Tree","description":"...",
            "creationContext":{"creator":{"userId":"442654982"}}}}',
     files [{"name":"fileContent","path":"/Users/cam77/.../assets/kit_upload/Tree.glb","contentType":"model/gltf-binary"}])
   ```
   Images: `assetType "Image"`, `contentType "image/png"`. (Open Cloud's "Mesh" type only accepts Roblox's own mesh
   format, and OBJ is not an allowed upload type, so geometry always goes up as a GLB Model.)
4. Poll `GET /assets/v1/operations/<operationId>` until `done`; the asset id is `response.assetId`. Models finished
   in under 5 s in testing. Check `moderationResult.moderationState`: Approved, or Reviewing (usable once approved).
5. Record: `python3 tools/voxel/upload.py record Tree model <assetId> --op <operationId>` (or
   `record Tree image candy <assetId> ...`).
6. Mesh ids. The Model upload imports the GLB into MeshParts and creates the mesh assets, plus an image for the
   embedded primary-palette atlas, but only returns the Model id. To get them:
   `GET /asset-delivery-api/v1/assetId/<modelId>` (no extra scope) returns `location`; download it with curl
   **after deleting `encoding=zstd&` from the URL** (then it is a plain binary .rbxm), and run
   `python3 tools/voxel/rbxm_ids.py model.rbxm --record Tree`. That stores each part's mesh id and the primary
   palette's image id, and regenerates the manifest.

## Into Studio

`tools/voxel/studio/KitLoader.luau` (untested in Studio: written while Cameron was play-testing, Open Cloud calls
only) builds an asset from the manifest:

```lua
local tree = KitLoader.spawn(manifest, "Tree", "candy", CFrame.new(x, groundTop, z), workspace.Map)
```

Per part it does `AssetService:CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. meshId), {CollisionFidelity
= Box, RenderFidelity = Precise})` once per mesh and clones it, sets `Size` from the manifest, places it at
`anchor * CFrame.new(part.centre)`, then:
- textured part: `TextureID = "rbxassetid://" .. textures[palette]`, SmoothPlastic, white Color. TextureID is
  scriptable at runtime; SurfaceAppearance.ColorMap is not, so a runtime re-skin must use TextureID. A
  SurfaceAppearance with ColorMap set in Studio (edit time) also works and is what the creature templates use.
- flat part (Neon runes, Glass water): no texture; `Material` and `Color` from the manifest for that palette.
- walkable assets: art never collides (tufts would make players float); an invisible collider Part of
  footprint x groundY does. `CanQuery = false` on art, as in BuildWorld.
- `model.WorldPivot = anchor`, so `PivotTo` snaps the footprint's bottom centre to the grid.

Alternative for a one-off drag-in at edit time: `InsertService:LoadAsset(modelAssetId)` returns the imported Model
with the primary palette already applied (the importer sets the part's texture). Neon parts still need their
Material and Color set from the manifest; the importer does not know about Neon.

Wiring the manifest into the place is an orchestrator change: map `assets/kit/manifest.json` in
`default.project.json` (Rojo turns JSON into a ModuleScript table), and copy KitLoader next to BuildWorld.

## Known limits

- Greedy meshing leaves T-junctions where quads of different sizes meet; at some angles a 1-pixel sparkle can show
  along those seams. Not visible in the software render; check in Studio.
- Roblox mipmaps the atlas at distance, so far-away assets blend neighbouring quad blocks slightly (1-texel padding).
- The preview renderer is a stand-in for Roblox lighting; judge final colour in Studio.
- No corner pieces yet for CliffEdge (outer and inner corners are the obvious next defs), and PathTile has only the
  straight piece.
