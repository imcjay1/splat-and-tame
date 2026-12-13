"""Storm basalt cliffs (St_BasaltCliff_<W>_H<H>): the stage and massif walls of Thunderhead (layout/storm5, review
pass 5 items 8 and 12), on the exterior kit's rock-cliff contract (tools/voxel/compose/exterior.py, _rock_wall):
W x H x 20 studs at 1-stud voxels, the face plane 8 studs behind the front (the jut zone), rock 12 behind it, the
pivot at the bottom centre. The turf lip (T_Rock_Lip) sits on the plane at the top.

Face: basalt columns 2 to 5 studs wide that stand 0 to 8 studs proud of the plane, set back in groups (a slow wave
along the run, so a run reads as bays and buttresses, not a line), with broken tops (columns stop 2 to 10 short of the
top in the jut zone: a jagged skyline under the lip) and a step in depth part way up some columns (broken columns).
The end columns share one depth (4) and full height, so pieces join without a notch at the seam.

Inside: a sealed cavity behind the plane lined with dark basalt. A camera that clips into the wall sees the cavity's
far walls (their faces point into the cavity, toward it): a solid dark face, not the open slats of the old 6-deep
St_CliffWall. The cavity is six inward quads per piece.
"""
from __future__ import annotations

import math

import numpy as np

from voxkit import noise  # noqa: F401

JUT, D = 8, 20
TONES = ["rock", "rock.light", "stone.shade", "rock", "stone", "rock.light", "rock.shade", "rock"]


def basalt_cliff(g, s: int):
    W, H = g.W, g.H
    rng = np.random.default_rng(s * 977 + W * 31 + H)
    g.box(0, 0, JUT, W, H, D, "rock")
    # columns: end columns 2 wide at depth 4, the rest 2 to 5 wide
    cols, x = [], 2
    while x < W - 2:
        w = int(rng.choice([3, 4, 4, 5, 2])) if W > 8 else 2
        w = min(w, W - 2 - x)
        cols.append((x, x + w))
        x += w
    cols = [(0, 2)] + cols + [(W - 2, W)]
    ph = rng.uniform(0, 2 * math.pi)
    per = rng.uniform(20, 36)
    for n, (x0, x1) in enumerate(cols):
        end = n in (0, len(cols) - 1)
        if end:
            f, top, brk = 4, H, None
        else:
            # set-back wave: bays (deep) and buttresses (proud) along the run, plus jitter
            wave = 0.5 + 0.5 * math.sin(ph + 2 * math.pi * (x0 + x1) / 2 / per)
            f = int(np.clip(round(1 + 6 * wave + rng.integers(-1, 2)), 1, JUT))   # never the grid front: a 1-stud margin
            if rng.random() < 0.12:
                f = JUT - 1                                   # a missing column: a slot in the face
            drop = int(rng.choice([0, 0, 2, 3, 4, 6, 8, 10]))
            top = H - min(drop, max(0, H // 3))
            brk = int(rng.integers(H // 3, 2 * H // 3)) if H >= 24 and rng.random() < 0.55 else None
        tone = TONES[(n + s) % len(TONES)] if not end else "rock"
        if brk is None:
            g.box(x0, 0, f, x1, top, JUT, tone)
        else:
            f2 = int(np.clip(f + int(rng.choice([-2, -1, 1, 2])), 1, JUT))
            g.box(x0, 0, f, x1, brk, JUT, tone)
            g.box(x0, brk, f2, x1, top, JUT, tone)
            g.paint((g.X >= x0) & (g.X < x1) & (g.Y == brk - 1) & (g.Z < JUT), "rock.shade")
        # prism edges: the front corners chamfered on wide columns (a hexagonal read), a lit left edge
        if not end and x1 - x0 >= 4:
            for xc in (x0, x1 - 1):
                g.data[xc, :, :][(np.arange(H)[:, None] < top) & (np.arange(D)[None, :] == min(f, JUT - 1))
                                 & (np.arange(D)[None, :] < JUT)] = 0
            g.paint((g.X == x0 + 1) & (g.Z < JUT) & g.solid, "stone.light" if tone in ("rock.light", "stone") else "rock.light")
        # column joints: shaded rows across the face every 6 to 12 studs (painted, no geometry)
        if not end:
            y = int(rng.integers(3, 9))
            while y < top - 2:
                g.paint((g.X >= x0) & (g.X < x1) & (g.Y == y) & (g.Z < JUT), "rock.shade")
                y += int(rng.integers(6, 13))
        # dark joint where the column meets the next (painted, no geometry)
        g.paint((g.X == x1 - 1) & (g.Z < JUT + 1) & g.solid, "rock.shade" if not end else "rock")
    # broken tops behind the plane stay full height (the lip and upper floor sit there); moss on column tops
    top = g.exposed_top()
    g.paint(top & (g.Z < JUT) & (noise.hash3(g.X, g.Y, g.Z, s + 7) < 0.6), "grass")
    g.paint(top & (g.Y == H - 1), "stone")
    # the sealed cavity: a dark lining one voxel round it, inside a rock skin one voxel thick (a voxel has one role
    # for all its faces, so the lining never shows outside)
    if W >= 6 and H >= 6:
        x0, x1, y0, y1, z0, z1 = 2, W - 2, 2, H - 2, JUT + 1, D - 2
        g.paint((g.X >= x0 - 1) & (g.X < x1 + 1) & (g.Y >= y0 - 1) & (g.Y < y1 + 1) & (g.Z >= z0 - 1) & (g.Z < z1 + 1)
                & g.solid & (g.Z >= JUT), "rock.dark")
        g.box(x0, y0, z0, x1, y1, z1, None)
        # the plane layer shows above broken column tops: keep it a shade, not the lining
        g.paint(g.solid & (g.Z == JUT) & (g.Y >= y1), "rock.shade")


def basalt_crown(g, s: int):
    """A cluster of basalt columns for the massif tops' edges: 2 to 4 studs wide, 6 to the full height tall, the
    front row lower than the back, moss on the tops. Pivot at the bottom centre; the composer sinks the foot."""
    W, H, Dd = g.W, g.H, g.D
    rng = np.random.default_rng(s * 613 + W * 7 + H)
    z = 0
    while z < Dd:
        dz = min(int(rng.integers(3, 5)), Dd - z)
        x = int(rng.integers(0, 2))
        while x < W:
            w = min(int(rng.integers(2, 5)), W - x)
            back = (z + dz / 2) / Dd                        # 0 front .. 1 back
            mid = 1.0 - abs((x + w / 2) / W - 0.5) * 2      # 1 centre .. 0 ends
            h = int(np.clip(H * (0.3 + 0.45 * mid + 0.25 * back) + rng.integers(-4, 5), 5, H))
            if rng.random() < 0.85:
                g.box(x, 0, z, x + w, h, z + dz, TONES[int(rng.integers(len(TONES)))])
                g.paint((g.X >= x) & (g.X < x + w) & (g.Z >= z) & (g.Z < z + dz) & (g.Y == h - 1), "grass"
                        if rng.random() < 0.5 else "stone.light")
            x += w + int(rng.integers(0, 2))
        z += dz
