# Puffmeadow layouts (v2)

These were built by the island composer (`tools/voxel/compose/cli.py`; recipes in
`tools/voxel/compose/islands/meadow.py`, the hub in `islands/hub.py`). The stage files have since had hand passes
(Meadow_01's view-line tree, Meadow_09's willow, Meadow_11's fern budget pass), so do not re-compose them with
`cli.py Meadow`: that would move props in every stage.

## Exterior (rock1 kit, 13 Dec 2026)

Puffmeadow uses the rock1 floating-island exterior (`tools/voxel/README.md` "Exterior kit"). Apply or refresh it with

    python3 tools/voxel/compose/islands/meadow_ext.py

which keeps every stage interior as it is on disk and swaps only what the exterior owns: rim tiles become plain tiles,
the stage walls become rock walls with turf lips (lips in the upper cell's palette, rock in `Meadow_A`), drop-edge parapets go (not on the
summit), `_island.json` is rebuilt with the exterior, then z-fighting is settled and every stage validated. Rebuild the
T_Rock pieces afterwards (`build.py <the exterior defs> --no-preview`) so new palettes are baked. Meadow specifics:
- `PARAMS["core_top"]` -14 (default -30): shorter lobes under the high east and south cells;
- only the turf changes colour by area: the lips (rim, wall and massif-wall lips, LipOut and LipIn) take the palette of
  the stage cell they lie on; every rock piece (rim and stage-wall cliffs, corners, the step cap, lobes, core and
  extras) is `Meadow_A`, so the rock reads as one island with no colour seams at area borders;
- the Puff Bridge has a 16-stud opening in the lip (island x 360 to 376); fragments keep out of the bridge and the
  glide lane toward Sugar Shelf (`keepout`);
- a corner stack caps the 75-stud rim step of Meadow_16 over Meadow_01 (the kit has no step cap);
- roots hang from the ledge at the foot of every second tall (H48) rim cliff, and six hand-placed grassy fragments
  float off the south-east and east faces (seen from the hub, the bridge and the glide lane);
- moved for the cliffs' jut zone: Meadow_09's sky jetty 8 studs out (it now overhangs the lip), Meadow_14's lower two
  rim-fall pieces 7 studs out (clear of the lobe ledge). Meadow_04's brook fall stays at x = -66: it reads as a gully
  between the buttresses.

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
