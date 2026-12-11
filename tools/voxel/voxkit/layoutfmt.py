"""Stage layout format (world_spec 7.3 plus the extensions the layout builders use), read the same way by
validate_layout.py, preview.py and tools/studio/BuildStages.luau. README "Layout format" documents it.

normalise(layout, path) returns a copy where:
- collisionSlabs is top level (also accepted under functional.collisionSlabs) and every slab is {tag, c, s}: c is the
  box centre. Input may be {c, s} (centre) or {tag, p, size} (p is the bottom centre, like every placement);
- pieces that belong to the island's landmark assembly are moved to "landmarkPieces": the island Landmark model holds
  them (flag landmarkAssembly: true, role "landmarkAssembly", or a kit listed by the island's landmark assembly);
- functional.alpha is read as functional.alphaSpot and functional.glider as functional.gliderPad.
"""
from __future__ import annotations

import copy
import json
import os

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
ASSEMBLIES = os.path.join(REPO, "assets", "kit", "assemblies")


def slab(s: dict) -> dict:
    if "c" in s:
        return {"tag": s.get("tag"), "c": list(s["c"]), "s": list(s["s"])}
    p, size = s["p"], s["size"]
    return {"tag": s.get("tag"), "c": [p[0], p[1] + size[1] / 2, p[2]], "s": list(size)}


def landmark_kits(island: str) -> set[str]:
    """KitIds of the island's landmark assembly (its pieces and far mesh)."""
    out: set[str] = set()
    if not os.path.isdir(ASSEMBLIES):
        return out
    for f in os.listdir(ASSEMBLIES):
        if f.startswith("L_") and f.endswith(".json"):
            a = json.load(open(os.path.join(ASSEMBLIES, f)))
            if str(a.get("island") or (a.get("placement") or {}).get("island") or "").lower() == island.lower():
                out |= {p["kit"] for p in a.get("pieces") or []}
                if (a.get("far") or {}).get("kit"):
                    out.add(a["far"]["kit"])
    return out


def is_landmark_piece(pc: dict, kits: set[str]) -> bool:
    return bool(pc.get("landmarkAssembly")) or pc.get("role") == "landmarkAssembly" or pc.get("kit") in kits


def normalise(layout: dict, path: str | None = None) -> dict:
    L = copy.deepcopy(layout)
    f = L.get("functional") or {}
    slabs = list(L.get("collisionSlabs") or []) + list(f.pop("collisionSlabs", None) or [])
    L["collisionSlabs"] = [slab(s) for s in slabs]
    if "alpha" in f and "alphaSpot" not in f:
        f["alphaSpot"] = f.pop("alpha")
    if "glider" in f and "gliderPad" not in f:
        f["gliderPad"] = f.pop("glider")
    L["functional"] = f
    island = str(L.get("stageId", "")).split("_")[0]
    kits = landmark_kits(island) if island else set()
    keep, lm = [], []
    for pc in L.get("pieces") or []:
        (lm if is_landmark_piece(pc, kits) else keep).append(pc)
    L["pieces"], L["landmarkPieces"] = keep, lm
    return L


def load(path: str) -> dict:
    return normalise(json.load(open(path)), path)
