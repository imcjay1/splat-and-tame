# Island composer (tools/voxel/compose)

The composer builds a whole island's layouts from short per-stage recipes:
- the 20 stage JSONs (README "Layout format" in `tools/voxel/README.md`);
- `_island.json` (bluffs, massif, underside);
- the review renders.

Puffmeadow v2 and the hub are built with it.

```
python3 tools/voxel/compose/cli.py Meadow                         # every stage + _island.json, then validate_layout
python3 tools/voxel/compose/cli.py Meadow --stages Meadow_04      # one stage (no shell)
python3 tools/voxel/compose/cli.py Meadow --shell                 # _island.json only
python3 tools/voxel/compose/cli.py Meadow --views /tmp/rv         # per-stage PNGs: top-down, entry, three-quarter
python3 tools/voxel/compose/cli.py Meadow --review assets/world/layouts/Meadow/_review_v2.png
```

A whole-island run (and `islands/meadow_ext.py`; not the Hub) moves the terrace banks out to the tile edge
(`compose/banks.py`) and then seals the open piece sides a player could see
through (`compose/seal.py`, README "Holes" in `tools/voxel/README.md`; up to three rounds of `holecheck.py --fast`, about
5 minutes a round) into `_island.json`, then bakes the seals into one mesh per massif cell and palette
(`compose/sealmerge.py`); after a `--stages` run, run `compose/seal.py <Island>` and `compose/sealmerge.py <Island>`
yourself. The gate is
`python3 tools/voxel/holecheck.py --fast`: 0 holes on every island and the hub.

Every run ends with `zfight.fix_island` on the whole island (README "Z-fighting" in `tools/voxel/README.md`): pieces
whose faces share a plane get a small `nudge`, so what is on disk passes validate_layout `zfight`. `cli.py Hub` builds
the hub (`islands/hub.py`) the same way. Candy, Crystal, Storm and the hub reproduce their committed layouts exactly
(13 Dec 2026); Meadow does not (8 files have drifted from `islands/meadow.py`), so edit Meadow's JSON (scripted) rather
than re-composing it.

Rendering needs built meshes and the stage palettes baked. `build.py` bakes every palette the layouts on disk use, so
after you first write layouts, rebuild the pieces you place.

## Files

| File | What it holds |
| --- | --- |
| `spec.py` | `IslandSpec`: the 5 x 5 grid from `_stages.json` plus the island params. It answers cell kinds, floors, neighbour levels per 16-stud tile and stage origins. `bands()` makes massif level maps. |
| `theme.py` | `DEFAULT_THEME`: which KitIds do each structural job (ground, rims, cliff courses by height, terraces, stairs, steps, paths, water, falls, functional art, bluff dressing, underside, massif). An island overrides it key by key. |
| `core.py` | `Stage`, the composer for one stage (see below). |
| `shell.py` | `Shell`: bluffs, underside and massif into `_island.json`; `exterior()` for islands that opt in to the rock1 kit. |
| `exterior.py` | The rock1 exterior: presets per family, the no-repeat picker, corner detection, rim, lobes, core dome and extras (README "Exterior kit" in `tools/voxel/README.md`). |
| `render.py` | The island renderer, mirror-correct (`voxkit/scene.py`'s views are mirrored). It draws all stages, the shell and the landmark in island coordinates, each stage in its own palette. |
| `sheets.py` | Review sheets. |
| `cli.py` | The command line. |
| `islands/<island>.py` | The island module: `PARAMS`, one recipe per stage (`meadow_07(spec) -> Stage`), and `massif(stage)`. |

## What `Stage` does

- **Terrain.**
  - `h` is the 8 x 8 tile level map relative to floorY: 0, ±4, +8, +12 or −8.
  - `raise_rect` changes a block of it.
  - `set_tile`, `pool`, `stream` add water and special tiles.
  - `ground()` lays 32-stud tiles on flat 2 x 2 blocks, 16-stud tiles elsewhere, and rim tiles on outer edges. Terrace faces and outer corners between levels are automatic, at 4, 8 or 12 studs.
  - `steps(i, j, up)` places O_Stairs_R4 or R8, or T_Ramp_Stairs_H15 for a 12-stud rise.
- **Borders.**
  - `borders()` builds a wall toward every higher neighbour. Massif neighbours are handled per 16-stud segment.
  - The exit passage gets stairs; the entry gets the island's gate arch.
  - Drop edges get parapets or fences.
  - Exposed wall ends get corner caps.
  - Course choice: `courses(rise)` picks the fewest courses (cheapest on ties) from `theme["wall_heights"]`, top flush, sinking at most `max_sink`.
  - `wall(e, waterfall_at=x)` leaves a 16-stud slot for `falls()`.
- **Functional pieces.** These follow the official layout format: `waypoint`, `chest`, `vista`, `outpost` (stands, altar), `bounce_pad` (launch velocity) and `gate_funcs`. `finish()` adds spawn zones and fall barriers.
- **Props.**
  - `prop(kit, x, z, col=...)` places a prop. Collision is either the kit's own boxes or a simple prop slab: `"trunk"`, `"foot"`, `"low"`, or a list of boxes.
  - `scatter` places props at random.
  - `groves` places clusters of a tree with bushes where the lawn is emptiest.
  - `fill_open` fills empty floor to meet world_spec 2.7: low props in the vista, reeds in water.
  - `kit_ok` keeps the stage at 48 or fewer unique meshes.
- **Collision.** Terrain pieces are art. `collisionSlabs` hold merged floor boxes, one box per wall run, and prop slabs. Stairs and steps keep the kit's step boxes.
- **Budgets.** `stats()` (triangles, parts, unique meshes, slabs plus kit boxes, Neon, transparent parts) is tracked as you build, and `groves`, `scatter` and `fill_open` take a triangle budget.

## Shell (`shell.py`)

- **Bluffs.** Each outer edge of each stage cell gets one course from under the rim down to the cell's underside top: H32 for floor 16 to 39, H48 above that, none below 16. Pieces carry `role "bluff"` and no collision.
- **Underside.** A 10 x 10 grid of 64-stud chunks inset 8 studs from the island edge, `role "underside"` (Persistent).
  - The rim ring hangs from each cell's top. Each rim chunk is deep enough that its border wall (depth/3) closes the step to its neighbours.
  - The core hangs from `core_top`, H96 then H144 toward the centre, with keels under the middle.
- **Massif.** The island module's `massif(stage)` recipe runs per massif cell, with levels from `PARAMS["massif_levels"]`. Meadow uses 64-stud masses and walls up to higher neighbours. Pieces carry `role "massif"`, and their solid pieces get kit collision.
- **Palette.** The whole shell takes `PARAMS["massif_palette"]`, because BuildStages skins the shell with one palette.

## Writing an island

1. Write `_stages.json`. Copy Meadow's and change the cells, floors and palettes.
2. Write `islands/<island>.py`:
   - `PARAMS`: `massif_levels`, `massif_palette`, `summit_cells`, `entry_edge`, `theme`, and optionally `landmark_palette`, `core_top` and `keels`;
   - a recipe per stage, starting from `islands/meadow.py`;
   - `massif()`.
3. Run `cli.py <Island>`, fix what `validate_layout` reports, render `--views`, look, iterate.

A themed island overrides the theme for terrain and props. For example Candy sets `"rim"`, `"ground_flat"`, `"cliffs"` and `"path"` to its own pieces if it has them, and `"gate": "G_GateArch_{island}"` already resolves per island.

## Exterior kit (opt-in)

`theme["exterior"] = exterior.preset("meadow")` (or `"candy"`, `"crystal"`, `"storm"`) switches an island to the rock1
floating-island exterior: plain tiles to the edge, rock-cliff walls with turf lips, and `Shell.exterior()` for the rim,
underside and extras. Without the key nothing changes (the layouts come out identical). v2 (rock2) adds hanging
masses, step caps, rock massif tops and joins, and `Stage.rim_risers()` (in `core.py`, every island; Candy's old
copy stands down), and the hub's rock rim (`hub.py` `HUB_EXTERIOR`). `cli.py <Island> --exterior
<family> --exterior-views <prefix>` tries it and renders the review views. Details, budgets and knobs: README
"Exterior kit" in `tools/voxel/README.md`.
