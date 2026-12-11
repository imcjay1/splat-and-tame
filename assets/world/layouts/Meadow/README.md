# Puffmeadow layouts (v2)

These are built by the island composer: `python3 tools/voxel/compose/cli.py Meadow`. The recipes are in
`tools/voxel/compose/islands/meadow.py` and the hub is in `tools/voxel/compose/islands/hub.py`.

The files follow the official layout format (`tools/voxel/README.md` "Layout format"):
- `Meadow_01.json` to `Meadow_20.json`;
- `_island.json`: bluffs, massif and underside, in island coordinates, palette `Meadow_A`;
- `_stages.json`;
- `_review_v2.png`.

All 20 stages pass `validate_layout.py` against kit entries rebuilt with the current `kit_config`
(`uniqueWhenTrisRatio 1.5`). The entries committed on main predate that rule. Against them, triangle counts read 1.5x to
2.5x higher and every stage fails `budget-tris`. Rebuild with `build.py --all` before judging budgets.

## Notes for BuildStages

- **Collision.** Terrain pieces are art: `solid` is false. `collisionSlabs` hold the merged floor boxes, one box per
  wall run (tag `ground`), and prop boxes (tag `prop`). Stairs, terrace steps, gate arches and the massif masses are
  `solid: true` and use their kit boxes.
- **Extra `functional` keys,** read as hints:
  - `fallBarriers`: boxes on the outer rims;
  - `bridgeLanding` (Meadow_01);
  - `summit` (Meadow_20);
  - `eggAltar.eggId`.
- **Meadow_20 covers two cells** and sets `functional.stageZone` (112 x 60 x 240).
  - Its Great Puff Tree pieces are `landmarkAssembly` references 40 studs west of the assembly anchor.
  - **Request (landmark owner):** move the anchor to islandLocal (280, 125, 192). At (320, 125, 192) the roots reach
    the east gate, so the entry view is a wall of roots.
- **_island.json piece roles.** `role "underside"` pieces are Persistent. `bluff` and `massif` pieces go into the
  per-cell chunks. Bluff pieces are `solid: false`.
- **Pieces outside the cell.** Rim falls (Meadow_04, Meadow_14, Meadow_15) and clouds hang outside the cell. Put them
  in the nearest quadrant.
