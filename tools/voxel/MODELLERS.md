# Kit modellers: the workflow

One page. Everything runs from the repo root with python3, numpy and Pillow (gcc makes it faster; not required).
Read `docs/world_spec.md` 2.1 to 2.7 and 6.2 once, and `tools/voxel/README.md` "Writing a def" for the helpers.

## Your folders (AGENTS.md)

- Defs: `tools/voxel/defs/<your group>/` only (terrain and sky, nature, structures and hub, candy, crystal, storm,
  landmarks). Helper modules in that folder start with `_` (`_trees.py`); `_` files and folders are never built.
- Built files: the shared `assets/kit/{meshes,textures,previews,entries}/`, only under your own KitId prefixes.
- **Commit sources only**: defs, helpers, `assets/kit/entries/<KitId>.json` and named sheets
  (`assets/kit/previews/contact_*`, `vignette_*`, `grove_*`, `palettes_*`, `landmarks_*`). Never commit meshes,
  textures or per-piece previews: `assets/kit/.gitignore` excludes them and `build.py --all` rebuilds them.
- Never commit `assets/kit/manifest.json` or `assets/kit/uploaded_ids.json`; the orchestrator and the upload agent
  own those. Never edit `tools/voxel/voxkit/` or another group's folder: ask the toolsmith or the owner.

## 1. Write a def

`tools/voxel/defs/<group>/<KitId>.py`, file name = KitId without the variant letter:

```python
"""N_Bush_M: what it is, in one or two sentences."""
from voxkit import shapes            # puff, trunk, boulder, fruit_cluster, tuft, flower, carve_glyph, poisson ...

META = {
    "tier": "S",                      # F 0.25, S 0.5, T 1.0 studs per voxel (or "voxel": 0.5)
    "size": (10, 6, 10),              # W, H, D in voxels; W and D even so the footprint is whole studs
    "tags": ["decor", "solid"],       # "solid" = gets collision; "walkable" + "ground_y" for ground pieces
    "palettes": ["meadow_a", "meadow_b"],   # first one is in the GLB; one texture per palette
    "variants": {"A": {}, "B": {"lean": 1}},  # A to D; each becomes N_Bush_M_A, N_Bush_M_B
}


def build(g, ctx):                    # g is the voxel grid, ctx.params is the variant dict
    shapes.puff(g, 5, 3, 5, 4.5)
```

Rules the validator enforces (spec 2.1, 2.2, 2.7):
- KitId `<Prefix>_<Name>[_<Size>][_<Variant>]`, prefix matching your folder (T, K, N, C, X, St, G, F, O, B, H, P, L).
- Longest axis 8 to 32 voxels on F, 16 to 80 on S; T, terrain, landmarks and tileable pieces are exempt.
- Footprint whole studs (S, T) or multiples of 0.5 (F). Pivot = base centre: the art touches y = 0 (tag
  `floating` for hanging pieces), nothing outside the grid.
- Triangles within the budget: `META["budget"]`, else the spec ceiling for your KitId (`kit_config.json`).
- Paint with palette roles only (`grass`, `leaf.light`, `rock.shade` ... see `docs/palettes.md`). Every role you
  use must exist in every palette you list. Neon (`glow`) faces at most 4 x 4 studs.
- Textures: pieces use the shared area atlas by default (README "Textures"): each colour role is its own merge, so
  mottling with many ramp roles costs triangles. A piece over budget only because of that gets a per-piece texture
  automatically; ask the toolsmith before setting `META["texture"]`. A role no palette lists gets a new atlas slot in
  `tools/voxel/atlas_slots.json` on your first build: commit that file with your entries and, on a merge conflict,
  keep every line from both sides (append only).
- Deterministic: use `ctx.rng`, `g.seed` or `voxkit.noise`; never Python's `hash()` or `random`, never iterate a
  set. (The tools run with a fixed hash seed, but your def must not depend on one.)

Shape helpers (stable, additive): `voxkit/shapes.py` (puff canopies, chunky trunks and branches, faceted boulders,
fruit clusters, tufts, flowers, moss caps, cracks, carved glowing runes, stepped bevels for T-tier edges, Poisson
placement) and the `VoxelGrid`
methods in `voxkit/grid.py` (box, chamfer_box, ellipsoid, cylinder, stepped_frustum, heightfield, grass_cap, strata,
bricks, planks, speckle, patches, mirror_x, paste). Reference pieces using them: `tools/voxel/examples/`
(sheet: `tools/voxel/examples/examples_sheet.png`).

## 2. Build

```
python3 tools/voxel/build.py N_Bush_M                 # one def, all variants (or N_Bush_M_A for one)
python3 tools/voxel/build.py nature --jobs 2          # your whole group
python3 tools/voxel/build.py N_Bush_M --check         # in memory only: tris and budget, writes nothing
```

Writes `assets/kit/meshes/<KitId>.glb`, `textures/<KitId>__<palette>.png`, `previews/<KitId>__<palette>.png` and
`entries/<KitId>.json` (sizes, pivot, parts, tris, collision boxes, hashes). Rebuilding an unchanged def gives
identical files.

## 3. Preview

Open `assets/kit/previews/<KitId>__<palette>.png` (three-quarter view, sky backdrop, grey 2 x 5 stud player block
for scale). Sheets: `python3 tools/voxel/build.py nature --primary-preview --contact assets/kit/previews/contact_nature.png`
or `python3 tools/voxel/preview.py nature --palette meadow_c`. In a stage: `python3 tools/voxel/layoutgen.py
Meadow_01 --preview` (see README "Layouts").

## 4. Validate

```
python3 tools/voxel/validate_kit.py nature            # your group; exit code 1 on any failure
python3 tools/voxel/build.py nature --validate        # build then validate in one go
python3 tools/voxel/selftest.py nature                # mesher and GLB self-test
```

Fix every `x` line. `!` lines are warnings (for example Neon over 2 percent of the surface).

## 5. Entry json and hand-back

The entry json is written by build.py: never hand-edit it. Commit the def, the helper files, the entries for your
KitIds and any named sheet (not meshes, textures or per-piece previews; `git status` will not even show them), then
hand back: the KitIds, their tris against budget, the contact sheet path, and anything the
validator warned about. The upload agent picks up every new or changed piece with `upload.py batch`.
