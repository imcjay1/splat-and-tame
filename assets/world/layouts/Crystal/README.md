# Glassreach layouts (v3)

Built with the island composer: `python3 tools/voxel/compose/cli.py Crystal` writes `Crystal_01.json` to `Crystal_20.json` and `_island.json`, then runs `validate_layout.py`. The island module is `tools/voxel/compose/islands/crystal.py` (parameters, 20 recipes, massif recipe). `_stages.json` is kept in step with `src/Shared/Config/Stages.luau`.

Review sheet: `python3 tools/voxel/compose/cli.py Crystal --review assets/world/layouts/Crystal/_review_v3.png` (needs built meshes and baked crystal palettes: `python3 tools/voxel/build.py --all`).

## Terrain idea per stage

| Stage | Idea | Set-piece |
| --- | --- | --- |
| 01 Frostgate Landing | ice runway, +8 bluff with steps, lagoon, outpost | X_PrismArch_A |
| 02 Icicle Terrace | three terraces (+8, +12) with icicle lips | X_IceSpire_L_A |
| 03 Snowdrift Steps | snow hills (+8, +12), sledges | X_IceSpire_L_B |
| 04 Glint Pools | four sunken ice pools (X_IcePool) in ice rims | X_AuroraPylon_A |
| 05 Shard Gardens | lilac garden terrace (+8) with outpost, crystal clusters | X_Crystal_XL_A |
| 06 Frozen Falls | frozen fall off the massif into a lagoon | X_FrozenFallWall_A |
| 07 Geode Hollows | lilac hollow, geode splits, flock nest | X_CathedralSpire_B |
| 08 Prism Bridges | two +8 plateaus of pillars | X_PrismPillar_A |
| 09 Aurora Flats | violet ice sheet, sunken mirror pool north, +8 lilac dais south, pylons, bounce pads | X_AuroraPylon_B |
| 10 Glass Grove | glass-tree grove, outpost, Alpha ring | X_GlassTree_L_A |
| 11 Lilac Ice Fields | lilac fields, cracked-ice bluff (+8) | X_CathedralSpire_A |
| 12 Echo Canyon | two +8 shelves wall the path, cavern arch | X_CavernArch_A |
| 13 Mirror Lake | lake on the east side, rim cliffs | X_MirrorLakeRim_A |
| 14 Hoarfrost Woods | frost-pine slope (+8) | X_GlassTree_L_B |
| 15 Shard Quarry | quarry pit (-8), cranes, carts, outpost | X_QuarryCrane_A |
| 16 Frostbell Chapel | chapel on a +8 knoll inside a path loop | X_FrostbellChapel_A |
| 17 Glacier Stair | three glacier tiers (+4, +8, +12) | X_GlacierStep_A |
| 18 Lantern Ice Caves | shelves, lamp avenue | X_Crystal_XL_B |
| 19 Starfrost Ridge | lilac ridge (+8), prism pillars | X_PrismPillar_B |
| 20 Glass Crown | crown over (2,1); plaza in (2,2) | L_GlassCrown |

No set-piece KitId family is used on more than two stages.

## Notes for the builder

- Collision follows the composer's format: terrain is art, floors and walls are merged into `collisionSlabs`.
- Gates use `G_GateArch_Crystal`. Stage 20's crown pieces are `landmarkAssembly` references only; `Islands.Crystal.Landmark` is built from `L_GlassCrown`.
- Neon stays at 19 or fewer per stage: crystal L, M, lamps and pylons are counted, S crystals and bushes are Neon-free.

## v4 polish (12 Dec 2026)
- Gate views: Crystal_01's Prism Arch stands free past the turn (82 studs in), Crystal_05's giant crystal sits 80 in and
  26 off the axis, Crystal_10's outpost moved to the north lawn; each first view now shows the stage and its whole
  set-piece. Review sheet: `_review_v4.png`.
- Crystal_06: `lagoon()` lays a staggered seven-tile lagoon under the Frozen Falls with `shore()` dressing.

## v5 exterior (13 Dec 2026): rock1 floating-island rim and underside
Cameron: "very blocky around the outside", "under the islands ... more rocky and island like". Glassreach opts in to
the rock1 exterior kit (`tools/voxel/README.md` "Exterior kit") through `PARAMS["theme"]["exterior"]` in
`islands/crystal.py`; every stage uses that theme, so no stage keeps its old rim tiles.
- Rim: rock cliffs, turf (snow) lips and rounded corners round the whole perimeter, all H24 (`bluff_height`), with
  the lobes carrying the height. From the hub only the far LOD (24-stud edge skirt) and the Persistent underside
  draw, so taller cliffs would leave a band of sky between the two there.
- Underside: lobes, the core dome, 5 hero pinnacles (XL first, for the silhouette from the hub and the glide),
  stalactites, 8 crystal clusters and icicle hangs under every third lip, 10 fragments kept out of the glide in from
  Sugar Shelf (east, onto Crystal_01) and the glide out to Thunderhead.
- Floating crystal islets (`islets()`): a rock fragment with a crystal or shard cluster on its crown, 12+ studs off
  the outer edges of stages 02, 03, 05, 06, 07, 09, 10 and 13 (05's and 09's sit in their vista openings at eye
  level). Stage pieces, so they stream with the stage and count toward its budgets.
- `step_corner()`: Crystal_16 stands 75 studs over Crystal_01; two outer-corner pieces and a lip in the shell palette
  round its south-west corner over the arrival stage (the shell's rim ran straight through it).
- Fallout fixed: Crystal_15's crane moved 1 stud (a zfight nudge put a path tile into its base box), a keep-out on
  Crystal_12's east vista (a drift on the +8 shelf), and `fill_greedy()` after `fill2()` (with ground to the cell edge
  the band along the rim needed props; Crystal_09 was at 22% open floor).
- Budgets: stages 484.7k -> 500.2k (max Crystal_10, 35.7k); shell 201.8k -> 237.0k (rim 58.8k, lobes and core 61.6k,
  extras 27.4k, massif 89.1k); island 686.5k -> 737.2k.
- Review renders: `/mnt/user-data/outputs/s/ext_crystal_{before,after}_*.png` (not in git).
