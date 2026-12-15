"""H_PlazaTile_A/B/C: hub plaza paving, 16 x 16 studs, deck 2 studs (the ground tile height), S tier (0.5 stud voxels so
the flags read as stones). Tileable: every noise wraps at 32 voxels and the cut-in flags continue over the seams.
A = plain flags (a few sunken), B = kerb: the same paving with a raised kerb along the +X edge (use rotated for plaza
borders; closed on the other three sides), C = quarter of a gold-inlaid ring (4 rotated copies make the Golden Flock
gathering ring, 28 studs across). Walkable, ground_y = 2 studs."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_PlazaTile",
    "category": "tile",
    "tags": ["plaza", "walkable"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 8, 32),
    "ground_y": 4,
    "closed": ["+x", "-x", "+z", "-z"],
    "preview_tile": (2, 2),
    "budget": 450,
    "variants": {"A": {}, "B": {"meta": {"closed": ["-x", "+z", "-z"]}}, "C": {}},
}

N = 32


def flags(g, variant):
    """Staggered flagstones in rows 8 voxels deep, widths 8/12/10, wrapping at 32 in both axes."""
    row = g.Z // 8
    off = (H(g, row, 0, 0, 101) * 12).astype(int)
    wid = np.where(H(g, row, 1, 0, 102) < 0.5, 8, 16)
    colx = ((g.X + off) % N) // wid
    r = H(g, colx, row, 0, 103)
    return row, colx, r, wid, off


def build(g, ctx):
    v = ctx.params["variant"]
    row, colx, r, wid, off = flags(g, v)
    low = r < 0.2
    cob = (r >= 0.2) & (r < 0.42)                                  # small-sett flags: 4 x 4 checker of heights
    chk = ((g.X + off) // 4 + g.Z // 4) % 2 == 0
    top = np.where(low | (cob & ~chk), 3, 4)
    # the outer voxel ring stays at full height: a low flag on the edge left the next tile's closed side open above
    # it, a see-through line along the plaza joints (Meadow_20, pass 7 holecheck)
    rim = (g.X == 0) | (g.X == N - 1) | (g.Z == 0) | (g.Z == N - 1)
    top = np.where(rim, 4, top)
    g.fill(g.Y < top, "path")
    p = g.is_("path")
    # tone per flag
    g.paint(p & (r > 0.5) & (r < 0.78), "path.light")
    g.paint(p & (r >= 0.92), "path.shade")
    g.paint(p & cob & chk & (g.Y >= 3), "path.light")
    # joints: painted dark lines on the top face between flags (and 1-voxel inset bevel highlight on the near edge)
    edge_z = (g.Z % 8 == 0)
    edge_x = (((g.X + off) % N) % wid == 0)
    g.paint(p & (g.Y >= 3) & (edge_z | edge_x), "path.shade")
    g.paint(p & (g.Y == 3) & ~low & ~(edge_z | edge_x) & (H(g, g.X, g.Z, 0, 104) < 0.06), "stone")
    # pebbles / worn spots
    g.paint(p & (H(g, g.X, g.Y + g.Z * 0, g.Z, 105) < 0.035) & (g.Y >= 3), "stone.shade")
    if v == "B":
        # kerb on +X: 4 voxels wide, rises to 8 (2 studs above the paving... deck 2 + 2), cap lighter, with a groove
        g.box(N - 4, 0, 0, N, 8, N, "stone")
        k = region(g, N - 4, 0, 0, N, 8, N)
        ashlar(g, k & g.is_("stone"), course=2, lens=(5, 6, 4), seed=7, joint_chance=0.45)
        g.paint(region(g, N - 4, 7, 0, N, 8, N), "stone.light")
        g.paint(region(g, N - 4, 3, 0, N - 3, 4, N), "stone.shade")
    if v == "C":
        # quarter ring centred on the +X +Z corner: gold band, inner dot ring
        c = np.sqrt((g.X + 0.5 - N) ** 2 + (g.Z + 0.5 - N) ** 2)
        top_f = g.Y >= top - 1
        g.paint(p & top_f & (c > 25.0) & (c <= 27.5), "gold")
        g.paint(p & top_f & (c > 25.0) & (c <= 27.5) & (H(g, g.X, g.Z, 0, 106) < 0.2), "gold.light")
        g.paint(p & top_f & (c > 23.5) & (c <= 25.0), "path.shade")
        g.paint(p & top_f & (c > 27.5) & (c <= 29.0), "path.shade")
        g.paint(p & top_f & (c <= 23.5) & (c > 8.0), "path")
        g.paint(p & top_f & (c < 9.5), "path.light")
        g.paint(p & top_f & (c >= 9.5) & (c < 11.0), "gold")
