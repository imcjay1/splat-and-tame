# Puffmeadow layouts (v1)

Files: `Meadow_01.json` to `Meadow_20.json` (stage-local, spec 7.3 format), `_island.json` (massif cells, underside shell,
landmark anchor), `_stages.json` (in step with `Config/Stages.luau`), `_review_v1.png`. Hub: `../Hub/hub.json`, `_hub_v1.png`.
All 20 stages pass `tools/voxel/validate_layout.py`.

## Additions to the spec 7.3 format that BuildStages needs

1. **`collision` (stage level).** Pieces are art. Terrain (ground, rim, cliffs, stairs) and most props are `"solid": false`;
   their collision is this list of stage-local boxes and wedges: `{c, s, shape: "box" | "wedge", yaw?, group, note}`.
   - `group` is a `World.CollisionGroups` name.
   - A wedge uses the WedgePart default orientation, with the high side toward local +Z, then `yaw`.
   - It holds merged floor boxes, one box per wall run, one trunk or footprint box per tree, building or hedge, mushroom-cap
     and sky-ledge tops, and gate pillars.
   - Why: the kit's own boxes are 1 per ground tile and 5 to 12 per tree or cliff, so a solid stage came to 200 to 400 parts
     against the 120 budget. Every layoutgen baseline failed on this.
   - Pieces with `"solid": true` still take their manifest boxes. With both counted, every stage is at or under 56 parts.
   - Pieces whose collider is in the list carry `"colliderInLayout": true`.
2. **`skipBuild: true`** (Meadow_20 only). The Trunk, Roots and Hollow pieces of the Great Puff Tree are listed so the
   validator and previews see the set-piece. The landmark itself is built from its assembly as `Islands.Meadow.Landmark`.
3. **Extra `functional` keys.** These are `gateSign`, `bouncePads` (with `launchVelocity`), `flockNest`, `alphaSpawn`,
   `gliderPad`, `summit`, `fallBarriers` (boxes on the outer rims), `bridgeLanding`, and `stands` (list) and `eggAltar`
   (`{p, yaw, eggId}`).
   - `chest.p.y` can be above the floor: on the Mushroom Hollow cap (26), the Kite Hill top ledge (36), and the Clover
     Steps terrace.
4. **Pieces outside the cell.** Some pieces sit outside the 128-stud cell:
   - bluff courses below the rim (to island y = -24);
   - rim waterfalls hanging off the edge (Meadow_04, 14 and 15);
   - clouds, and the floating rock off Meadow_15.
   Put them in the nearest quadrant.
5. **Classes.** `border` (walls, bluffs, terrace edges, steps) and `detail` (footbridges, falls, ledges) are
   non-walkable art.

## _island.json

- **Frame.** Island-local, origin = `Config.Islands.Meadow.origin`. A stage's island position is
  `(col*128+64, floorY, row*128+64)`.
- **`chunks`.** The 4 massif cells, built and streamed like stages (no StageZone), each with its own `collision`. The
  massif steps up toward the summit in three bands (levels 24 to 94 above stage 1). That is below spec 3.1's 150 to 180
  on purpose: the summit and tree stay the peak and every stage keeps the landmark in view. The Massif Falls cascade
  runs from the summit spring down to Burrow Green.
- **`shell`.** Persistent underside: 104 meshes, 157k triangles. Each piece carries its own `palette` (the stage above
  it).
- **`landmark`.** Anchor and pieces for previews only. The orchestrator builds it from
  `assets/kit/assemblies/L_GreatPuffTree.json`.

## Palettes

Stage palettes follow `Config.Stages` (`Meadow_A`..`Meadow_Eb`). Most kit defs (T_, N_, O_, B_, G_, H_, P_, K_) are still
baked only for the proof-batch `meadow` palette, not `meadow_a`..`meadow_eb`. Until the defs list the area palettes,
Studio will show every stage in the `meadow` skin. The review sheets were rendered from a local build with
`--palettes meadow_a .. meadow_eb hub`.
