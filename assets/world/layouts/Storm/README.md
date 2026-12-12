# Thunderhead (Storm) layouts, v3

Built with the island composer: `python3 tools/voxel/compose/cli.py Storm` (recipes in `tools/voxel/compose/islands/storm.py`).
Review sheet: `_review_v3.png` (`_review_v2.png` is the v2 composer pass, `_review_v1.png` the first, hand-written pass).

v3 (11 Dec 2026):
- Brighter storm palettes (`tools/voxel/palettes/specs.py`, storm areas only): grounds held at L* 47.5 (the top the
  15-point gap to Stormmane at 63 allows), slate rock lifted from L* 22-27 to 40, paler stone, path and metal, darker
  water. All ten pass `palettes/validate.py`.
- Storm-skinned massif `St_Massif_Mass_64` (wet slate, dark moss drifts, pale wet mesa tops, a few rain pools) in the
  `Storm_C` shell palette: no mint or lavender tops.
- Storm waterfall `St_Waterfall_8x32` and stream tiles `St_Stream_Straight` / `St_Stream_Bend` (dark water, white foam).
  Falls: Massif Falls (Storm_01), Rod Falls (Storm_04), Rain Falls (Storm_06), Marsh Falls (Storm_08).
- Columnar slate cliff walls (`St_CliffWall_H16/H32/H48`, rewritten) in stages; the cheaper `St_BluffWall_H32/H48` on the
  outer bluffs and massif walls (bluffs 20k tris).
- Placed compositions (`group()` and friends in the module): rod arrays and rod rows, turbine rows, cloud groves, marsh
  pools, wrecked kites (`St_WreckedKite`), crackling pylons (`St_Pylon`), each anchored and slid to the nearest free spot.
  Path edges are dressed per stage before the open-floor fill.

One terrain idea per stage (module docstring). Neon-free lane, bolt and rock variants keep every stage at or under 20 Neon.
Stage 7 is one walkable cloud floor. Storm_20 carries `L_ThunderAnvil_Plinth` as a landmark placeholder (class landmark,
role setPiece): the assembly places the real landmark.

`python3 tools/voxel/compose/cli.py Storm --review` fails on main (sheets.stage_line reads `collisionSlabs`, which
layoutfmt now normalises to `collision`); `_review_v3.png` was rendered through the same `island_sheet` with that one
line patched. Request for the toolsmith: read `L.get("collision")` there.

v4 polish (12 Dec 2026, review sheet `_review_v4.png`):
- Upgrade stands: `St_UpgradeStandStorm_A` to `_D` each read as their upgrade (A Fire Rate blaster, B Range telescope,
  C Paint Power pails, D Pen Space pen and coop, each with its own trim and crest); every outpost uses A, B, C, D in
  standOrder (v3 used A twice and the three differed only in trim).
- Falls: an outer column each side spills over the wall lip (32 studs of water) plus spray and foam wisps at the foot;
  Rain Falls (Storm_06) keeps the 16-stud slot plus spray (triangle budget).
- Path dressing comes in clumps at irregular beats, not one rock every 16 studs.
- Storm_10 dais: flagstone top and columnar slate faces (`slate_faces()`).
- Storm_07 and Storm_17: more placed compositions (wind rows, weather stations, rod pairs, pylons, kites); Storm_07's
  three low clouds, which vanished against the white floor, gave up their space to them.
- `bake_safe()` swaps dressing that has no texture in its stage palette for a baked sibling, so a polish pass does not
  add uploads by accident.
