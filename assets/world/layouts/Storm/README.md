# Thunderhead (Storm) layouts, v2

Built with the island composer: `python3 tools/voxel/compose/cli.py Storm` (recipes in `tools/voxel/compose/islands/storm.py`).
Review sheet: `_review_v2.png` (`_review_v1.png` is the first, hand-written pass).

One terrain idea per stage and no set-piece on more than two stages (see the module docstring).
Neon-free lane, bolt and rock variants keep every stage at or under 20 Neon. Stage 7 is one walkable cloud floor.
Storm_20 carries `L_ThunderAnvil_Plinth` as a landmark placeholder (class landmark, role setPiece): the assembly places the real landmark.
