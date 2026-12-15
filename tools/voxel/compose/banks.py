"""Terrace banks that meet the tile above them (pass 7, holes7).

The composer puts a terrace edge (T_Terrace*_Edge_Straight, and T_Terrace*_CornerOut at outer corners) inside the upper
cell, its foot on the cell boundary, under the upper cell's full 16-stud ground tile. The bank's steps recede going up,
so in the top 4 to 4.5 studs (the tile's thickness) they lie behind the tile's edge: the tile overhangs them, and since
a tile mesh leaves its sides out, you looked through the wedge between the top steps and the tile edge (holecheck:
thin see-through lines along every terrace top). Pass 7 first closed those with soil seals in front of the bank, which
hid the steps behind a flat wall (Meadow_13, Cameron's blossom hill).

Fixed here, at the source: every terrace edge and outer corner moves out by SHIFT studs (its kit's largest setback in
the top 4.5 studs, measured on the built meshes), so its top row meets the tile edge and the steps run down into the
lower cell. Nothing is left to see through, and no seal is needed. The bank now stands on the lower floor, so it gets a
collision slab (tag ground, note "bank") over its whole footprint, top flush with the upper floor: feet stop at the
bank's foot instead of sinking into its steps, and the top is the upper floor carried out to the bank's edge. One slab
per bank, not the kit's boxes: the 4-stud bank has six, which broke the 120-part stage budget, and the boxes' nudged
tops made 0.1-stud seams on the walked floor. A bank whose stretch outside the boundary would run into stairs (O_Stairs, T_Ramp_Stairs: they
climb against the old face), or would not stand on a ground tile at its foot (the rim, a drop, the next stage's cell:
it would hang its end and underside in the air), keeps its place; seal.py closes the wedge there.

Pieces carry "shift": studs once moved, so a second run (meadow_ext re-splicing the committed Meadow layouts) leaves them.
"""
from __future__ import annotations

import numpy as np

from .core import foot, rot

SHIFT = {"T_Terrace_": 2, "T_Terrace8_": 4, "T_Terrace12_": 6}
STAIRS = ("O_Stairs", "T_Ramp_Stairs")


def _shift_of(kid: str) -> int:
    for k, v in SHIFT.items():
        if kid.startswith(k) and ("_Edge_Straight_" in kid or "_CornerOut_" in kid):
            return v
    return 0


def _rect(p, kid, yaw):
    w, _h, d = foot(kid)
    R = rot(yaw)
    hx = abs(R[0, 0]) * w / 2 + abs(R[0, 2]) * d / 2
    hz = abs(R[2, 0]) * w / 2 + abs(R[2, 2]) * d / 2
    return p[0] - hx, p[2] - hz, p[0] + hx, p[2] + hz


def shift_terraces(pieces: list[dict], slabs: list[dict] | None = None) -> int:
    """Move every terrace edge and outer corner in `pieces` (one stage, stage-local) out by its SHIFT, unless stairs stand
    where it would go, and add its collision slab to `slabs` (the stage's collisionSlabs); returns how many moved.
    Idempotent (moved pieces carry "shift"; slabs noted "bank" are rebuilt from them)."""
    stairs = [_rect(np.asarray(pc["p"], float), pc["kit"], pc.get("yaw", 0)) for pc in pieces
              if pc["kit"].startswith(STAIRS)]
    tiles = []
    for pc in pieces:
        if pc.get("class") == "ground" and "GroundAccent" not in pc["kit"]:
            p = np.asarray(pc["p"], float) - np.asarray(pc.get("nudge") or [0, 0, 0], float)
            tiles.append((_rect(p, pc["kit"], pc.get("yaw", 0)), p[1] + foot(pc["kit"])[1]))

    def on_floor(old, new, base) -> bool:
        """Every point of the new footprint outside the old one (2-stud grid) lies on a ground tile of this stage
        whose top is at the bank's foot: the bank steps down onto the lower floor, not out over the rim or a drop."""
        for x in np.arange(new[0] + 1, new[2], 2.0):
            for z in np.arange(new[1] + 1, new[3], 2.0):
                if old[0] < x < old[2] and old[1] < z < old[3]:
                    continue
                if not any(r[0] - 1e-3 <= x <= r[2] + 1e-3 and r[1] - 1e-3 <= z <= r[3] + 1e-3 and abs(top - base) <= 1.5
                           for r, top in tiles):
                    return False
        return True
    n = 0
    for pc in pieces:
        s = _shift_of(pc["kit"])
        if not s:
            continue
        R = rot(pc.get("yaw", 0))
        out = R @ np.array([0.0, 0.0, -1.0])            # the bank's front: local -Z
        if "_CornerOut_" in pc["kit"]:
            out = out + R @ np.array([-1.0, 0.0, 0.0])   # and its other face: local -X (yaw_two((0,-1),(-1,0), ...))
        out = np.round(out)
        p = np.asarray(pc["p"], float) - np.asarray(pc.get("nudge") or [0, 0, 0], float)
        p = p - out * float(pc.get("shift", 0))         # the composer's place (an earlier run may have moved it)
        q = p + out * s
        a = _rect(q, pc["kit"], pc.get("yaw", 0))
        ok = not any(a[0] < b[2] - 0.5 and b[0] < a[2] - 0.5 and a[1] < b[3] - 0.5 and b[1] < a[3] - 0.5 for b in stairs)
        ok = ok and on_floor(_rect(p, pc["kit"], pc.get("yaw", 0)), a, p[1])
        if ok and pc.get("shift") == s:
            n += 1
            continue
        pc.pop("nudge", None)
        if ok:
            pc["p"], pc["shift"] = [float(v) for v in q], s
            n += 1
        elif "shift" in pc:                              # moved by an earlier rule: back to the composer's place
            pc["p"] = [float(v) for v in p]
            pc.pop("shift")
    if slabs is not None:
        slabs[:] = [b for b in slabs if b.get("note") != "bank"]
        for pc in pieces:
            if "shift" not in pc:
                continue
            p = np.asarray(pc["p"], float) - np.asarray(pc.get("nudge") or [0, 0, 0], float)
            x0, z0, x1, z1 = _rect(p, pc["kit"], pc.get("yaw", 0))
            rise = foot(pc["kit"])[1]
            slabs.append({"tag": "ground", "c": [round((x0 + x1) / 2, 2), round(p[1] + rise / 2, 2), round((z0 + z1) / 2, 2)],
                          "s": [round(x1 - x0, 2), round(rise, 2), round(z1 - z0, 2)], "note": "bank"})
    return n
