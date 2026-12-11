"""Storm stream tiles (St_Stream_*): an 8-stud channel cut through slate flagstones, dark water with white foam over
rapids. Same contract as the terrain kit's T_Stream_* tiles (32 x 8 x 32 voxels at 0.5, walkable top at row 8), so the
composer's stream() takes them through the island theme."""
from __future__ import annotations

import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "terrain"))
from _helpers_terrain import path_mask, dilate  # noqa: E402
from voxkit import noise  # noqa: E402


def storm_stream(g, ctx, arms):
    var = ctx.params.get("variant", "A")
    T = g.W
    X, Y, Z = g.X, g.Y, g.Z
    w = path_mask(arms, T, "A" if var == "A" else "B", ctx.seed)
    bank = dilate(w, 2) & ~w
    top = np.full((T, T), 8, int)
    top[bank] = 6
    top[w] = 2
    g.fill(Y < top[:, None, :], "soil")
    # flagstone lawn: offset flags in the grass tones with pale seams (matches St_Ground_Flags)
    lawn = (top == 8)[:, None, :] & (Y >= 5) & (Y < 8)
    g.fill(lawn, "grass")
    cell = 8
    row = Z // cell
    col = ((X + (row % 2) * (cell // 2)) % T) // cell
    r = noise.hash3(col, row, np.zeros_like(col), g.seed + 5)
    g.paint(lawn & (r < 0.28), "grass.light")
    g.paint(lawn & (r >= 0.28) & (r < 0.5), "grass.shade")
    seam = (Z % cell == 0) | (((X + (row % 2) * (cell // 2)) % cell) == 0)
    g.paint(lawn & seam, "rock.light")
    # slate kerb and a lower wet shelf, then the channel walls and bed
    kerb = dilate(bank | w, 1) & (top == 8)
    g.paint(kerb[:, None, :] & (Y >= 6) & (Y < 8), "stone")
    g.paint(kerb[:, None, :] & (Y == 7) & (noise.hash3(X, Y, Z, g.seed + 6) < 0.3), "stone.light")
    g.fill((top == 6)[:, None, :] & (Y >= 3) & (Y < 6), "rock")
    g.fill((top == 6)[:, None, :] & (Y == 5), "rock.light")
    g.fill(w[:, None, :] & (Y < 2), "rock.shade")
    # dark water up to row 5 (one stud under the lawn), foam over the rapids and against the banks
    water = dilate(w, 2)[:, None, :] & (Y >= top[:, None, :]) & (Y < 5)
    g.fill(water, "water")
    rapids = w[:, None, :] & (Y == 4) & (noise.value2d(T, T, 4.0, g.seed + 8, octaves=2, period=T)[:, None, :] > 0.66)
    edge = (dilate(w, 1) & ~w)[:, None, :] & (Y == 4) & (noise.hash3(X, Y, Z, g.seed + 9) < 0.45)
    g.fill(rapids | edge, "snow")
    stones = w[:, None, :] & (Y >= 2) & (Y < 5) & (noise.hash3(X // 2, 0 * Y, Z // 2, g.seed + 10) < 0.05)
    g.fill(stones, "rock")
    g.fill(stones & (Y == 4), "rock.light")
