"""Read-only view of src/Shared/Config (Stages.luau, Islands.luau, Upgrades.luau) for the layout validator.

The Config modules are plain Luau tables owned by Economy and data. Parsing them here (a few regexes over the entry
blocks) keeps the validator in step with the live Config without a JSON export that could drift.
"""
from __future__ import annotations

import os
import re

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
CONFIG = os.path.join(REPO, "src", "Shared", "Config")

_cache: dict = {}


def _read(name: str) -> str:
    p = os.path.join(CONFIG, name)
    return open(p).read() if os.path.exists(p) else ""


def stages() -> dict[str, dict]:
    """{StageId: {island, index, floorY, cell, eggId, alpha (CreatureId or None), mechanics}}."""
    if "stages" in _cache:
        return _cache["stages"]
    src = _read("Stages.luau")
    out = {}
    starts = [m.start() for m in re.finditer(r'\bid\s*=\s*"[A-Za-z]+_\d\d"', src)]
    for k, a in enumerate(starts):
        block = src[a:starts[k + 1] if k + 1 < len(starts) else len(src)]
        sid = re.match(r'id\s*=\s*"([^"]+)"', block).group(1)
        alpha = re.search(r'kind\s*=\s*"Alpha"\s*,\s*creatureId\s*=\s*"([^"]+)"', block)
        # the stage's own eggId is a field of the entry; firstEntry eggIds sit inside that line's braces
        body = "\n".join(ln for ln in block.splitlines() if "firstEntry" not in ln)
        egg = re.search(r'\beggId\s*=\s*"([^"]+)"', body)
        mech = re.search(r'mechanics\s*=\s*\{([^}]*)\}', block)
        cell = re.search(r'cell\s*=\s*\{\s*col\s*=\s*(\d+)\s*,\s*row\s*=\s*(\d+)', block)
        fy = re.search(r'floorY\s*=\s*(-?[\d.]+)', block)
        out[sid] = {
            "island": sid.split("_")[0],
            "eggId": egg.group(1) if egg else None,
            "alpha": alpha.group(1) if alpha else None,
            "mechanics": re.findall(r'"([^"]+)"', mech.group(1)) if mech else [],
            "cell": [int(cell.group(1)), int(cell.group(2))] if cell else None,
            "floorY": float(fy.group(1)) if fy else None,
        }
    _cache["stages"] = out
    return out


def island_origins() -> dict[str, tuple[float, float, float]]:
    if "islands" in _cache:
        return _cache["islands"]
    src = _read("Islands.luau")
    out = {}
    for m in re.finditer(r'id\s*=\s*"(\w+)".*?origin\s*=\s*\{\s*x\s*=\s*(-?[\d.]+)\s*,\s*y\s*=\s*(-?[\d.]+)\s*,\s*z\s*=\s*(-?[\d.]+)',
                         src, re.S):
        out[m.group(1)] = (float(m.group(2)), float(m.group(3)), float(m.group(4)))
    _cache["islands"] = out
    return out


def stand_order() -> list[str]:
    """Config.Upgrades ids sorted by standOrder (1 first)."""
    if "upgrades" in _cache:
        return _cache["upgrades"]
    src = _read("Upgrades.luau")
    items = [(int(m.group(2)), m.group(1)) for m in
             re.finditer(r'id\s*=\s*"(\w+)".*?standOrder\s*=\s*(\d+)', src, re.S)]
    _cache["upgrades"] = [u for _, u in sorted(items)] or ["FireRate", "BlasterRange", "PaintStrength", "PenSpace"]
    return _cache["upgrades"]
