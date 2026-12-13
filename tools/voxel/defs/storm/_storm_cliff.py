"""Storm cliff walls (St_CliffWall_H16/H32/H48): 16 studs long, 6 deep, S tier. Columnar slate: eight 2-stud columns
standing proud of the face by 0 to 2 voxels, broken into stacked blocks by recessed joints, alternate columns in
rock and pale slate, one or two mossy ledges, dark wet streaks, a rubble plinth and a pale cap with moss on the lip.
Face is -Z (the lower level), the upper land is behind (+Z). The end columns share one depth and joint pattern, so
runs join without a seam. Rotate in 90 degree steps. No Neon."""
from __future__ import annotations

import numpy as np

from voxkit import noise  # noqa: F401


def storm_cliff(g, H2, s, lite=False):
    """lite: the outer-bluff version (no block joints, streaks or rubble, one ledge), about a third of the triangles."""
    rng = np.random.default_rng(s * 31 + H2)
    W = g.W
    g.box(0, 0, 4, W, H2, 12, "rock")                             # core, set back
    cols = W // 4
    depth = [1] + [int(rng.integers(0, 4)) for _ in range(cols - 2)] + [1]
    tone = ["rock.light", "stone.shade", "rock", "stone.shade", "rock.light", "rock", "stone.shade", "rock.light"]
    ledges = sorted({int(rng.integers(H2 // 4, H2 // 2)) // 2 * 2} | ({int(rng.integers(H2 // 2 + 4, H2 - 10)) // 2 * 2} if H2 >= 48 else set()))
    for c in range(cols):
        x0, x1 = c * 4, c * 4 + 4
        z0 = 1 + depth[c]
        role = tone[(c + s) % len(tone)] if 0 < c < cols - 1 else "rock.light"
        g.box(x0, 5, z0, x1, H2 - 4, 12, role)
        # joints: recessed rows; end columns use the same fixed rows so the seam matches
        if lite:
            continue
        step = 16 if c in (0, cols - 1) else int(rng.integers(13, 21))
        off = 3 if c in (0, cols - 1) else int(rng.integers(0, step))
        for y in range(7 + off, H2 - 6, step):
            g.box(x0, y, z0, x1, y + 1, z0 + 1, None)
            g.box(x0, y, z0 + 1, x1, y + 1, z0 + 2, "rock.shade")
        # wet streak down part of the column face
        if 0 < c < cols - 1 and rng.random() < 0.3:
            sx = x0 + int(rng.integers(1, 3))
            y1 = int(rng.integers(H2 // 2, H2 - 6))
            g.paint((g.X == sx) & (g.Y < y1) & (g.Y > y1 - int(rng.integers(8, 20))) & (g.Z <= z0), "rock.dark")
    for ly in (ledges[:1] if lite else ledges):                                                   # mossy ledges across the whole run
        g.box(0, ly, 0, W, ly + 2, 12, "stone")
        g.box(0, ly + 2, 0, W, ly + 3, 3, "grass")
        g.paint((g.Y == ly + 1) & (g.Z == 0) & (noise.hash3(g.X, g.Y, g.Z, s + 3) < 0.35), "grass.shade")
    g.box(0, 0, 0, W, 5, 12, "rock.shade")                            # plinth and rubble
    for x in range(1, W - 3, 5):
        if not lite and rng.random() < 0.6:
            g.box(x, 5, 0, x + int(rng.integers(2, 4)), 5 + int(rng.integers(1, 3)), 2, "rock")
    g.box(0, H2 - 4, 1, W, H2 - 2, 12, "stone.shade")                  # cap with a lip
    g.box(0, H2 - 2, 0, W, H2, 12, "stone")
    top = g.exposed_top()
    g.paint(top & (g.Y == H2 - 1), "stone")
    g.paint(top & (g.Y == H2 - 1) & (g.Z < 2), "stone.light")
    lip = (g.Y == H2 - 1) & (g.Z >= 2) & (g.Z < 5) & (noise.hash3(g.X // 2, g.Y, g.Z, s + 5) < 0.5)
    g.paint(lip, "grass")
    g.paint((g.Y == H2 - 2) & (g.Z == 0) & (noise.hash3(g.X, g.Y, g.Z, s + 6) < 0.3), "grass.shade")
    # solid back (pass 5): the +Z side is meshed (no longer "closed"), one flat dark face, so a camera that clips into
    # or behind the wall sees dark rock, not the hollow grid of column sides
    g.paint((g.Z == g.D - 1) & (g.Y < H2 - 4), "rock.dark")
