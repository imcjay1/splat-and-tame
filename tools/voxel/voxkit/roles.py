"""Colour roles and their atlas slots (world_spec section 2.3, widened).

The shared area atlas is 1024 x 1024: a 16 x 16 grid of 64 px swatches (256 slots), one per role; each swatch is
16 x 16 voxel cells of 4 px, as in the spec. The spec's 512 px / 64-slot table is too small for the kit: the defs paint
with 108 distinct roles (ramps such as "leaf.light.light", candy roles such as "choc" and "jelly_blue"), so:

- slots 0 to 30 are the spec's roles and 31 to 63 the kit's first extensions (SLOTS below, fixed);
- slots 64 and up are given out on first use, append only, from tools/voxel/atlas_slots.json (committed). A build that
  meets a new role registers it under a file lock, so parallel builds agree.

Builders may paint with the spec names ("GroundTop", "RockShade") or the kit names ("grass", "rock.shade"); both resolve
to the same slot. Never renumber or remove a slot: atlases and uploaded meshes depend on the numbers.
"""
from __future__ import annotations

import fcntl
import json
import os

SLOTS: dict[str, int] = {
    # spec 2.3, slots 0 to 30
    "GroundTop": 0, "GroundTopShade": 1, "GroundSide": 2, "Soil": 3, "SoilDeep": 4,
    "Rock": 5, "RockShade": 6, "RockLight": 7,
    "Foliage": 8, "FoliageShade": 9, "FoliageLight": 10, "Trunk": 11, "TrunkShade": 12,
    "Path": 13, "PathEdge": 14,
    "Accent1": 15, "Accent2": 16, "Accent3": 17, "Glow": 18, "Water": 19,
    "WoodPlank": 20, "WoodDark": 21, "Metal": 22, "Cloth1": 23, "Cloth2": 24, "Roof": 25, "Stone": 26,
    "StoneShade": 27, "SnowIcing": 28, "Ink": 29, "Cream": 30,
    # kit extensions in the reserved range (append only)
    "GroundTopLight": 31, "SoilLight": 32, "PathLight": 33, "WoodLight": 34, "StoneLight": 35,
    "RoofShade": 36, "RoofLight": 37, "FoliageAlt": 38, "Flower1": 39, "Flower2": 40, "Gold": 41,
    "Window": 42, "WindowLight": 43, "Accent1Shade": 44, "Accent1Light": 45, "TrunkLight": 46,
    "Cloth1Shade": 47, "MetalShade": 48, "FoliageAltShade": 49, "SnowIcingShade": 50, "CreamShade": 51,
    "Flower1Shade": 52, "Flower2Shade": 53, "Accent2Shade": 54, "Accent2Light": 55, "Accent3Shade": 56,
    "WaterShade": 57, "GlowShade": 58, "GoldShade": 59, "InkLight": 60, "Cloth2Shade": 61, "RockDeep": 62,
    "FoliageDeep": 63,
}

# kit short names -> spec names. "x.shade" / "x.light" forms are listed explicitly so every alias has one slot.
ALIASES: dict[str, str] = {
    "grass": "GroundTop", "grass.shade": "GroundTopShade", "grass.light": "GroundTopLight", "grass.side": "GroundSide",
    "soil": "Soil", "soil.shade": "SoilDeep", "soil.light": "SoilLight",
    "rock": "Rock", "rock.shade": "RockShade", "rock.light": "RockLight", "rock.dark": "RockDeep",
    "leaf": "Foliage", "leaf.shade": "FoliageShade", "leaf.light": "FoliageLight", "leaf.dark": "FoliageDeep",
    "leaf_alt": "FoliageAlt", "leaf_alt.shade": "FoliageAltShade",
    "bark": "Trunk", "bark.shade": "TrunkShade", "bark.light": "TrunkLight",
    "path": "Path", "path.shade": "PathEdge", "path.light": "PathLight",
    "accent": "Accent1", "accent.shade": "Accent1Shade", "accent.light": "Accent1Light",
    "accent2": "Accent2", "accent2.shade": "Accent2Shade", "accent2.light": "Accent2Light",
    "accent3": "Accent3", "accent3.shade": "Accent3Shade",
    "glow": "Glow", "glow.shade": "GlowShade", "water": "Water", "water.shade": "WaterShade",
    "wood": "WoodPlank", "wood.shade": "WoodDark", "wood.light": "WoodLight",
    "metal": "Metal", "metal.shade": "MetalShade",
    "cloth": "Cloth1", "cloth.shade": "Cloth1Shade", "cloth2": "Cloth2", "cloth2.shade": "Cloth2Shade",
    "roof": "Roof", "roof.shade": "RoofShade", "roof.light": "RoofLight",
    "stone": "Stone", "stone.shade": "StoneShade", "stone.light": "StoneLight",
    "snow": "SnowIcing", "snow.shade": "SnowIcingShade",
    "ink": "Ink", "ink.light": "InkLight", "trim": "Cream", "trim.shade": "CreamShade", "cream": "Cream",
    "flower_a": "Flower1", "flower_a.shade": "Flower1Shade", "flower_b": "Flower2", "flower_b.shade": "Flower2Shade",
    "gold": "Gold", "gold.shade": "GoldShade", "window": "Window", "window.light": "WindowLight",
}

# how a palette fills a slot it does not list: (source slot, ramp). Base slots have defaults in palettes/base.json.
DERIVE: dict[str, tuple[str, str]] = {
    "GroundTopShade": ("GroundTop", "shade"), "GroundTopLight": ("GroundTop", "light"),
    "GroundSide": ("GroundTop", "shade"),
    "SoilDeep": ("Soil", "shade"), "SoilLight": ("Soil", "light"),
    "RockShade": ("Rock", "shade"), "RockLight": ("Rock", "light"), "RockDeep": ("RockShade", "shade"),
    "FoliageShade": ("Foliage", "shade"), "FoliageLight": ("Foliage", "light"), "FoliageDeep": ("FoliageShade", "shade"),
    "FoliageAltShade": ("FoliageAlt", "shade"),
    "TrunkShade": ("Trunk", "shade"), "TrunkLight": ("Trunk", "light"),
    "PathEdge": ("Path", "shade"), "PathLight": ("Path", "light"),
    "Accent1Shade": ("Accent1", "shade"), "Accent1Light": ("Accent1", "light"),
    "Accent2Shade": ("Accent2", "shade"), "Accent2Light": ("Accent2", "light"), "Accent3Shade": ("Accent3", "shade"),
    "GlowShade": ("Glow", "shade"), "WaterShade": ("Water", "shade"),
    "WoodDark": ("WoodPlank", "shade"), "WoodLight": ("WoodPlank", "light"),
    "MetalShade": ("Metal", "shade"), "Cloth1Shade": ("Cloth1", "shade"), "Cloth2Shade": ("Cloth2", "shade"),
    "RoofShade": ("Roof", "shade"), "RoofLight": ("Roof", "light"),
    "StoneShade": ("Stone", "shade"), "StoneLight": ("Stone", "light"),
    "SnowIcingShade": ("SnowIcing", "shade"), "CreamShade": ("Cream", "shade"), "InkLight": ("Ink", "light"),
    "Flower1Shade": ("Flower1", "shade"), "Flower2Shade": ("Flower2", "shade"),
    "GoldShade": ("Gold", "shade"), "WindowLight": ("Window", "light"),
}

SWATCH = 64      # px per role swatch
CELLS = 16       # voxel cells per swatch edge
CELL_PX = 4      # px per voxel cell
ATLAS = 1024     # spec 2.3 says 512 (64 slots); widened to 256 slots, see the module note
PER_ROW = ATLAS // SWATCH
MAX_SLOTS = PER_ROW * PER_ROW
FIRST_DYNAMIC = 64

SLOT_FILE = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "atlas_slots.json")
_dyn: dict[str, int] = {}
_dyn_mtime = None


def _load_dynamic(force: bool = False) -> dict[str, int]:
    global _dyn, _dyn_mtime
    try:
        mt = os.path.getmtime(SLOT_FILE)
    except OSError:
        return _dyn
    if force or mt != _dyn_mtime:
        with open(SLOT_FILE) as f:
            data = json.load(f)
        _dyn = {r: FIRST_DYNAMIC + i for i, r in enumerate(data.get("slots", []))}
        _dyn_mtime = mt
    return _dyn


def canonical(role: str) -> str:
    """Spec name for a role with a fixed slot, else the role itself if it has a dynamic slot; KeyError otherwise."""
    if role in SLOTS:
        return role
    if role in ALIASES:
        return ALIASES[role]
    if role in _load_dynamic():
        return role
    raise KeyError(f"unknown colour role {role!r}: no atlas slot yet (build it once to register it, see voxkit/roles.py)")


def slot(role: str, register: bool = False) -> int:
    if role in SLOTS:
        return SLOTS[role]
    if role in ALIASES:
        return SLOTS[ALIASES[role]]
    dyn = _load_dynamic()
    if role in dyn:
        return dyn[role]
    if register:
        return _register(role)
    raise KeyError(f"unknown colour role {role!r}: no atlas slot yet (build it once to register it, see voxkit/roles.py)")


def _register(role: str) -> int:
    """Append a role to atlas_slots.json under an exclusive lock (parallel builds) and return its slot."""
    with open(SLOT_FILE + ".lock", "w") as lk:
        fcntl.flock(lk, fcntl.LOCK_EX)
        try:
            data = json.load(open(SLOT_FILE)) if os.path.exists(SLOT_FILE) else {}
            slots = data.get("slots", [])
            if role not in slots:
                if FIRST_DYNAMIC + len(slots) >= MAX_SLOTS:
                    raise RuntimeError(f"atlas full: {MAX_SLOTS} slots; cannot add role {role!r}")
                slots.append(role)
                data["slots"] = slots
                data.setdefault("note", "Atlas slots 64+ (voxkit/roles.py). Append only: never reorder or delete.")
                tmp = f"{SLOT_FILE}.{os.getpid()}.tmp"
                with open(tmp, "w") as f:
                    json.dump({"note": data["note"], "slots": slots}, f, indent=1)
                    f.write("\n")
                os.replace(tmp, SLOT_FILE)
        finally:
            fcntl.flock(lk, fcntl.LOCK_UN)
    return _load_dynamic(force=True)[role]


def slot_table() -> dict[int, str]:
    """slot -> the role name whose colour fills it (spec name for 0 to 63, the kit role for dynamic slots)."""
    out = {s: n for n, s in SLOTS.items()}
    out.update({s: r for r, s in _load_dynamic().items()})
    return out


def swatch_origin(s: int) -> tuple[int, int]:
    return (s % PER_ROW) * SWATCH, (s // PER_ROW) * SWATCH


def is_known(role: str) -> bool:
    return role in SLOTS or role in ALIASES or role in _load_dynamic()
