#!/usr/bin/env python3
"""Streaming cost estimate: what a client holds at a given StreamingTargetRadius, from the layouts and the kit.

  python3 tools/voxel/streamcost.py                 # 448 against 640, at the hub spawns and across every island
  python3 tools/voxel/streamcost.py --radii 448 512 640

Models are streamed as BuildStages builds them (README "Into Studio"): each stage's four Art quadrants and each
massif cell are Atomic (all or nothing: in when any of it is within the radius), the hub's Art quadrants and plots
likewise; Shell.Rim, Shell.Underside, LandmarkFar, the far meshes (ReplicatedStorage) and Functional models are
Persistent, so they cost the same at any radius and are counted once as the base. For every sample position (each
hub spawn pad, each stage's waypoint) it adds up the MeshParts, triangles, distinct meshes and distinct textures in
range, then turns them into bytes with rough engine figures (below). It is an estimate to compare radii, not a
measurement: measure in Studio (Stats.GetTotalMemoryUsageMb, MemoryCategory "Graphics*") before shipping a change.
"""
from __future__ import annotations

import argparse
import json
import math
import os
import sys

import numpy as np

if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from voxkit import kit, layoutfmt  # noqa: E402

CELL = 128
ORIGINS = {"Meadow": (-320, 0, -880), "Candy": (480, 40, -1360), "Crystal": (-1120, 80, -1360), "Storm": (-320, 140, -1840)}
# Rough engine figures (bytes). Geometry is held once per distinct mesh asset: about 2 vertices per triangle on
# voxel quads at 32 bytes each plus 6 bytes of indices. Textures are held once per asset, block-compressed (about
# 1 byte per texel, one third more with mips). Each MeshPart instance costs about 1.5 KB of instance and render data.
B_PER_TRI = 70
B_PER_TEXEL = 1.33
B_PER_PART = 1500


class Unit:
    """One streamed model: the pieces it holds and its world-space box."""

    def __init__(self, name):
        self.name, self.pieces, self.lo, self.hi = name, [], np.full(3, np.inf), np.full(3, -np.inf)

    def add(self, kid, pal, p, e):
        self.pieces.append((kid, pal))
        fp = np.array((e or {}).get("footprintStuds") or [4, 4, 4], float)
        h = np.array([max(fp[0], fp[2]) / 2, 0, max(fp[0], fp[2]) / 2])
        self.lo = np.minimum(self.lo, np.asarray(p) - h)
        self.hi = np.maximum(self.hi, np.asarray(p) + h + np.array([0, fp[1], 0]))

    def dist(self, q):
        d = np.maximum(np.maximum(self.lo - q, 0), q - self.hi)
        return float(np.linalg.norm(d))


def texel_key(kid, pal, e):
    """The texture asset a placed piece needs: its own (unique) or its palette's area atlas (shared)."""
    if not e:
        return None, 0
    if e.get("texture") == "shared":
        return ("atlas", pal), 1024 * 1024
    a = e.get("atlas") or {}
    return (kid, pal), int(a.get("width") or 256) * int(a.get("height") or 256)


def units_and_base(index):
    units, base = [], Unit("persistent")
    for isl, org in ORIGINS.items():
        o = np.array(org, float)
        I, stages = layoutfmt.load_island(isl)
        for sid, L in stages.items():
            so = o + np.array(L.get("origin") or [L["cell"][0] * CELL + 64, L.get("floorY", 0), L["cell"][1] * CELL + 64], float)
            quads = {}
            for pc in L["pieces"]:
                q = ("N" if pc["p"][2] < 0 else "S") + ("W" if pc["p"][0] < 0 else "E")
                u = quads.setdefault(q, Unit(f"{sid}.{q}"))
                u.add(pc["kit"], (pc.get("palette") or L.get("palette") or "").lower(), so + pc["p"], index.get(pc["kit"]))
            units += list(quads.values())
        cells = {}
        for pc in I["massif"]:
            e = index.get(pc["kit"])
            pal = (pc.get("palette") or I.get("palette") or "").lower()
            if pc.get("role") == "bluff":
                base.add(pc["kit"], pal, o + pc["p"], e)
                continue
            key = (math.floor(pc["p"][0] / CELL), math.floor(pc["p"][2] / CELL))
            cells.setdefault(key, Unit(f"{isl}.Massif_{key[0]}_{key[1]}")).add(pc["kit"], pal, o + pc["p"], e)
        units += list(cells.values())
        for pc in I["shell"]:
            base.add(pc["kit"], (pc.get("palette") or I.get("palette") or "").lower(), o + pc["p"], index.get(pc["kit"]))
        base.add(f"FarLod_{isl}", (I.get("palette") or "").lower(), o, index.get(f"FarLod_{isl}"))
    H = layoutfmt.load_hub()
    if H:
        quads = {}
        for pc in H["pieces"]:
            q = ("N" if pc["p"][2] < 0 else "S") + ("W" if pc["p"][0] < 0 else "E")
            quads.setdefault(q, Unit(f"Hub.{q}")).add(pc["kit"], (pc.get("palette") or H["palette"]).lower(), pc["p"], index.get(pc["kit"]))
        for pid, pl in H["plots"].items():
            u = Unit(pid)
            for pc in pl["pieces"]:
                u.add(pc["kit"], (pc.get("palette") or H["palette"]).lower(), pc["p"], index.get(pc["kit"]))
            quads[pid] = u
        units += list(quads.values())
        for pc in H["shell"]:
            base.add(pc["kit"], (pc.get("palette") or H["palette"]).lower(), pc["p"], index.get(pc["kit"]))
    return units, base


def cost(units, index):
    parts = tris = 0
    meshes, texes = {}, {}
    for u in units:
        for kid, pal in u.pieces:
            e = index.get(kid)
            if not e:
                continue
            parts += len(e.get("parts") or [1])
            tris += int(e.get("tris") or 0)
            meshes[kid] = int(e.get("tris") or 0)
            k, n = texel_key(kid, pal, e)
            if k:
                texes[k] = n
    mem = sum(meshes.values()) * B_PER_TRI + sum(texes.values()) * B_PER_TEXEL + parts * B_PER_PART
    return {"parts": parts, "tris": tris, "meshes": len(meshes), "textures": len(texes), "mb": mem / 2 ** 20}


def samples():
    out = []
    H = layoutfmt.load_hub()
    for pid, pl in sorted((H or {}).get("plots", {}).items()):
        out.append((f"hub {pid}", np.array(pl["spawn"]["p"], float) + [0, 3, 0]))
    for isl, org in ORIGINS.items():
        _, stages = layoutfmt.load_island(isl)
        for sid, L in sorted(stages.items()):
            so = np.array(org, float) + np.array(L.get("origin") or [L["cell"][0] * CELL + 64, L.get("floorY", 0), L["cell"][1] * CELL + 64], float)
            wp = (L.get("functional") or {}).get("waypoint") or [0, 0, 0]
            out.append((sid, so + np.array(wp, float) + [0, 3, 0]))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--radii", type=float, nargs="*", default=[448, 640])
    a = ap.parse_args()
    index = kit.all_entries(include_examples=True)
    units, base = units_and_base(index)
    b = cost([base], index)
    print(f"persistent base (rim, underside, far meshes, hub shell): {b['parts']} parts, {b['tris']:,} tris, "
          f"{b['meshes']} meshes, {b['textures']} textures, about {b['mb']:.0f} MB")
    rows = {}
    for name, q in samples():
        rows[name] = [cost([base] + [u for u in units if u.dist(q) <= r], index) for r in a.radii]
    for k, r in enumerate(a.radii):
        mb = [v[k]["mb"] for v in rows.values()]
        tr = [v[k]["tris"] for v in rows.values()]
        print(f"radius {r:g}: memory {np.mean(mb):.0f} MB mean, {max(mb):.0f} MB max; streamed triangles "
              f"{np.mean(tr) / 1e3:.0f}k mean, {max(tr) / 1e3:.0f}k max")
    if len(a.radii) > 1:
        d = [v[-1]["mb"] - v[0]["mb"] for v in rows.values()]
        worst = max(rows, key=lambda n: rows[n][-1]["mb"] - rows[n][0]["mb"])
        hub = [rows[n][-1]["mb"] - rows[n][0]["mb"] for n in rows if n.startswith("hub")]
        print(f"delta {a.radii[0]:g} -> {a.radii[-1]:g}: {np.mean(d):+.0f} MB mean, {max(d):+.0f} MB worst ({worst}), "
              f"{np.mean(hub):+.0f} MB at the hub spawns")


if __name__ == "__main__":
    main()
