"""Colour roles and their atlas slots (world_spec section 2.3).

The shared area atlas is 512 x 512: an 8 x 8 grid of 64 px swatches, one per role slot. Slots 0 to 30 are the spec's
roles; 31 to 63 were reserved by the spec and are given here to the extra shades the kit uses. Builders may paint with
either the spec names ("GroundTop", "RockShade") or the short kit names ("grass", "rock.shade"); both resolve to the
same slot. Never renumber a slot: atlases and uploaded meshes depend on the numbers.
"""
from __future__ import annotations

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
ATLAS = 512


def canonical(role: str) -> str:
    """Spec name for any accepted role name; raises KeyError for anything off-palette."""
    if role in SLOTS:
        return role
    if role in ALIASES:
        return ALIASES[role]
    raise KeyError(f"unknown colour role {role!r}: use a spec role (GroundTop, Rock, ...) or a kit alias (grass, rock.shade, ...)")


def slot(role: str) -> int:
    return SLOTS[canonical(role)]


def swatch_origin(s: int) -> tuple[int, int]:
    return (s % 8) * SWATCH, (s // 8) * SWATCH


def is_known(role: str) -> bool:
    return role in SLOTS or role in ALIASES
