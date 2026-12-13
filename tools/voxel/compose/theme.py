"""Kit themes: which KitIds the composer uses for each structural job. An island passes its own theme (a dict that
overrides DEFAULT_THEME key by key); recipes pick props themselves.

Cliff courses: `cliffs` maps a course height to a (straight, cornerOut) KitId stem; a variant letter is appended
("_A", "_B") from `variants`. The composer picks the fewest courses that cover a rise (cheapest triangles on ties),
tallest at the bottom, top flush with the higher level; a course may sink up to `max_sink` studs into the lower ground.
"""
from __future__ import annotations

DEFAULT_THEME = {
    # ground: 16-stud tiles (flat and detail pools), 32-stud tiles for big flat areas, rim tiles on outer edges
    "ground_flat": ["T_Ground_Flat_C", "T_Ground_Flat_D"],
    "ground_detail": ["T_Ground_Flat_A"],
    "ground_detail_frac": 0.2,
    "ground_32": ["T_Ground_Flat_32_C", "T_Ground_Flat_32_D"],
    "rim": ["T_Ground_Edge_Straight_A", "T_Ground_Edge_Straight_C"],
    "rim_corner": "T_Ground_Edge_CornerOut_A",
    "rim_corner_in": "T_Ground_Edge_CornerIn_A",
    # walls between levels: course height -> (straight stem, cornerOut stem, depth in studs)
    "cliffs": {
        4: ("T_Terrace_Edge_Straight", "T_Terrace_CornerOut", 4),
        8: ("T_Terrace8_Edge_Straight", "T_Terrace8_CornerOut", 8),
        12: ("T_Terrace12_Edge_Straight", "T_Terrace12_CornerOut", 8),
        16: ("T_Cliff_Straight_H16", "T_Cliff_CornerOut_H16", 6),
        24: ("T_Cliff_Straight_H24", "T_Cliff_CornerOut_H24", 6),
        32: ("T_Cliff_Straight_H32", "T_Cliff_CornerOut_H32", 8),
        48: ("T_Cliff_Straight_H48", "T_Cliff_CornerOut_H48", 8),
    },
    "max_sink": 8,
    "wall_heights": [48, 32, 24, 16, 12, 8],       # courses allowed in stage walls (big first)
    "bluff_heights": [48, 32],                      # courses allowed in outer bluffs
    "terraces": {4: ("T_Terrace_Edge_Straight", "T_Terrace_CornerOut"),
                 8: ("T_Terrace8_Edge_Straight", "T_Terrace8_CornerOut"),
                 12: ("T_Terrace12_Edge_Straight", "T_Terrace12_CornerOut")},
    "variants": ["A", "B"],
    "stairs": {5: "T_Ramp_Stairs_H5_A", 10: "T_Ramp_Stairs_H10_A", 15: "T_Ramp_Stairs_H15_A"},
    "steps": {4: ["O_Stairs_R4A", "O_Stairs_R4B"], 8: ["O_Stairs_R8A", "O_Stairs_R8B"]},
    "path": {"straight": "T_Path_Straight_{v}", "corner": "T_Path_Corner_{v}"},
    "parapet": ["T_Rim_Parapet_16_A", "T_Rim_Parapet_16_C"],
    "fence": ("F_Fence_8_A", "F_FencePost_A"),
    "pool": {"corner": "T_Water_Pool_Corner_A", "edge": "T_Water_Pool_Edge_A", "centre": "T_Water_Pool_Centre_A"},
    "stream": ["T_Stream_Straight_A", "T_Stream_Straight_B"],
    "stream_bend": "T_Stream_Bend_A",
    "stream_end_pool": "T_Stream_End_Pool_A",
    "waterfall": ["T_Waterfall_8x32_A", "T_Waterfall_8x32_B"],
    "waterfall_end": "T_Waterfall_8x32_C",
    "waterfall_lip": {8: "T_Waterfall_Lip_H8_A", 12: "T_Waterfall_Lip_H12_A"},
    "cave": ["T_Cliff_CaveMouth_H16_A", "T_Cliff_CaveMouth_H16_B"],
    # functional art
    "gate": "G_GateArch_{island}",
    "welcome_arch": "G_WelcomeArch_A",
    "sign": "G_Sign_Stage_A",
    "waypoint": "O_WaypointPad_A",
    "chest": "O_PaintChest_A",
    "bounce_pad": "O_BouncePad_A",
    "glider_pad": "O_GliderPad_A",
    "outpost": "O_OutpostHut_A",
    "stand": "O_UpgradeStand_{n}",
    "egg_altar": "O_EggAltar_A",
    # bluff dressing (outer cliffs): vines off course lips, small rocks on ledges
    "bluff_vine": "N_Vine_Hang_A",
    "bluff_ledge": "N_Rock_S_A",
    # island shell
    "underside": {48: "T_Underside_Chunk_64_H48_{v}", 96: "T_Underside_Chunk_64_H96_{v}",
                  144: "T_Underside_Chunk_64_H144_{v}"},
    "underside_variants": ["A", "B", "C", "D"],
    "keel": ["T_Underside_Keel_A", "T_Underside_Keel_B", "T_Underside_Keel_C"],
    "massif_mass": {"low": ["T_Massif_Mass_64_A", "T_Massif_Mass_64_B"], "high": ["T_Massif_Mass_64_C", "T_Massif_Mass_64_D"]},
    "massif_border": {"low": 16, "high": 28},
    # floating-island exterior kit (rock1): None keeps the classic rim tiles, bluffs and underside chunks. Set it to
    # compose.exterior.preset("<family>") (or a family name) to opt in: see compose/exterior.py and README "Exterior".
    "exterior": None,
}


def merged(theme: dict | None) -> dict:
    out = dict(DEFAULT_THEME)
    for k, v in (theme or {}).items():
        out[k] = v
    return out
