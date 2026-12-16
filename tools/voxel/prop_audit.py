#!/usr/bin/env python3
"""Layout check: no decorative prop footprint may overlap a stair/ramp tile or the walking core of a path tile, and
solid-looking props (rocks, logs, crates, benches, stumps, hay, boulders) must block the player.

  python3 tools/voxel/prop_audit.py            check every stage layout, exit 1 on a problem
  python3 tools/voxel/prop_audit.py --fix      remove offending props and add the missing prop slabs in place

The policy lives in kit_config.json (propCollision), so a new prop is covered by its KitId prefix, never one by one.
Plants, grass, flowers, reeds and bushes stay non-colliding."""
from __future__ import annotations

import glob
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
CFG = json.load(open(os.path.join(HERE, "kit_config.json")))["propCollision"]
_fp: dict = {}


def meta(k):
    return json.load(open(os.path.join(ROOT, "assets", "kit", "entries", k + ".json")))


def footprint(k):
    if k not in _fp:
        m = meta(k)
        _fp[k] = (m["footprintStuds"][0], m["meshSizeStuds"][1], m["footprintStuds"][2])
    return _fp[k]


def rect(p, shrink=0.0):
    w, _, d = footprint(p["kit"])
    if p.get("yaw", 0) % 180 == 90:
        w, d = d, w
    x, _, z = p["p"]
    w, d = max(w - 2 * shrink, 0.1), max(d - 2 * shrink, 0.1)
    return (x - w / 2, z - d / 2, x + w / 2, z + d / 2)


def overlap(a, b, m=0.3):
    return a[0] < b[2] - m and a[2] > b[0] + m and a[1] < b[3] - m and a[3] > b[1] + m


def is_deco(p):
    k = p["kit"]
    return k.startswith(tuple(CFG["decorPrefixes"])) and not k.startswith(tuple(CFG["decorExempt"])) and p.get("class") != "ground" and not p.get("role")


def zones(pieces):
    out = []
    for p in pieces:
        k = p["kit"]
        if k.startswith(tuple(CFG["stairPrefixes"])):
            out.append(rect(p))
        elif k.startswith(tuple(CFG["pathPrefixes"])):
            out.append(rect(p, CFG["pathMargin"]))
    return out


def offenders(layout):
    z = zones(layout["pieces"])
    return [i for i, p in enumerate(layout["pieces"]) if is_deco(p) and any(overlap(rect(p), r) for r in z)]


def slab_for(p):
    """One simple slab like compose.core prop_slabs 'low' (rocks, logs, crates, benches)."""
    w, hh, d = footprint(p["kit"])
    x, y, zc = p["p"]
    if p.get("yaw", 0) % 180 == 90:
        w, d = d, w
    h = min(hh, CFG["maxSlabHeight"])
    return {"tag": "prop", "c": [round(x, 2), round(y + h / 2, 2), round(zc, 2)], "s": [round(w * 0.85, 2), round(h, 2), round(d * 0.85, 2)], "note": p["kit"]}


def wants_slab(p):
    return p["kit"].startswith(tuple(CFG["solidPrefixes"]))


def has_slab(layout, p):
    x, _, z = p["p"]
    return any(s.get("tag") == "prop" and s.get("note") == p["kit"] and abs(s["c"][0] - x) < 0.6 and abs(s["c"][2] - z) < 0.6 for s in layout["collisionSlabs"])


def missing(layout):
    return [i for i, p in enumerate(layout["pieces"]) if wants_slab(p) and not p.get("solid") and not has_slab(layout, p)]


def main():
    fix = "--fix" in sys.argv
    files = sorted(glob.glob(os.path.join(ROOT, "assets/world/layouts/*/*_[0-9][0-9].json")))
    bad = 0
    for f in files:
        L = json.load(open(f))
        off, miss = offenders(L), missing(L)
        if fix and (off or miss):
            drop = set(off)
            for i in off:  # the removed prop's own slab goes with it
                p = L["pieces"][i]
                L["collisionSlabs"] = [s for s in L["collisionSlabs"] if not (s.get("tag") == "prop" and s.get("note") == p["kit"] and abs(s["c"][0] - p["p"][0]) < 0.6 and abs(s["c"][2] - p["p"][2]) < 0.6)]
            L["pieces"] = [p for i, p in enumerate(L["pieces"]) if i not in drop]
            for p in L["pieces"]:
                if wants_slab(p) and not p.get("solid") and not has_slab(L, p):
                    L["collisionSlabs"].append(slab_for(p))
            json.dump(L, open(f, "w"), indent=1)
            open(f, "a").write("\n")
            print(f"{os.path.basename(f)}: removed {len(off)}, added {len(miss)} slabs")
        elif off or miss:
            bad += len(off) + len(miss)
            print(f"{os.path.basename(f)}: {len(off)} props on stairs/paths, {len(miss)} solid props without collision")
    print("prop audit:", "FIXED" if fix else ("OK" if not bad else f"{bad} problems"))
    return 0 if fix or not bad else 1


if __name__ == "__main__":
    sys.exit(main())
