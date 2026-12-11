"""Palettes: named colour roles per island, with inheritance and derived shades.

Builders paint with role names ("grass", "rock.shade", "leaf.light"), never hex. A palette maps every role to a
colour, so one voxel asset re-skins for any island by baking its texture again with another palette. The mesh (and its
Roblox mesh id) stays the same; only the texture changes.

Palette files live in tools/voxel/palettes/ (owned by the palette agent; see docs/palettes.md). Spec role names from
world_spec 2.3 ("GroundTop", "RockShade", ...) are also accepted everywhere a role is: they resolve through
voxkit/roles.py to the kit name. atlas() renders the shared area atlas (1024 px, 256 slots; see roles.py) that kit pieces sample.
"""
from __future__ import annotations

import colorsys
import json
import os
from functools import lru_cache

import numpy as np

from . import roles as R

PALETTE_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "palettes")
ATLAS_SEED = 20261212  # one jitter pattern for every area atlas, so swapping palettes never shifts the texture

# fallback colours for spec slots no palette lists and no derive rule covers
NEUTRAL = "#9A9690"  # fills unused atlas slots
SLOT_DEFAULTS = {"Accent3": "#3DA5FF", "Cream": "#FFF1D6", "FoliageAlt": "#FFD166"}


def hex_to_rgb(h: str) -> tuple[float, float, float]:
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))  # type: ignore[return-value]


def rgb_to_hex(c) -> str:
    return "#%02X%02X%02X" % tuple(max(0, min(255, round(v * 255))) for v in c)


def derive(base: tuple[float, float, float], kind: str) -> tuple[float, float, float]:
    """Style-sheet rule: shade about 20% darker and slightly warmer, light about 25% lighter toward cream."""
    if kind == "shade":
        h, l, s = colorsys.rgb_to_hls(*base)
        dh = ((0.08 - h + 0.5) % 1.0) - 0.5  # nudge toward orange so shadows stay warm, never grey
        h = (h + dh * 0.06) % 1.0
        r, g, b = colorsys.hls_to_rgb(h, l * 0.80, min(1.0, s * 1.05))
        return (r, g, b)
    if kind == "light":
        cream = hex_to_rgb("#FFF8E8")
        return tuple(b + (c - b) * 0.30 for b, c in zip(base, cream))  # type: ignore[return-value]
    if kind == "dark":
        return tuple(v * 0.62 for v in base)  # type: ignore[return-value]
    raise ValueError(f"unknown shade kind {kind}")


# spec name -> kit names that may hold its colour in a palette file
_KIT_NAMES: dict[str, list[str]] = {}
for _alias, _canon in R.ALIASES.items():
    _KIT_NAMES.setdefault(_canon, []).append(_alias)


class Palette:
    def __init__(self, name: str, roles: dict[str, str], materials: dict[str, dict], jitter: float):
        self.name = name
        self._roles = {k: hex_to_rgb(v) for k, v in roles.items()}
        self.materials = materials
        self.jitter = jitter

    def rgb(self, role: str) -> tuple[float, float, float]:
        if role in self._roles:
            return self._roles[role]
        if role in R.SLOTS:  # spec name
            return self._slot_rgb(role)
        if "." in role:
            base, kind = role.rsplit(".", 1)
            if kind in ("shade", "light", "dark"):
                return derive(self.rgb(base), kind)
        if role in R.ALIASES:
            return self._slot_rgb(R.ALIASES[role])
        raise KeyError(f"palette {self.name!r} has no role {role!r}")

    def _slot_rgb(self, canon: str, depth: int = 0) -> tuple[float, float, float]:
        for k in _KIT_NAMES.get(canon, []):
            if k in self._roles:
                return self._roles[k]
        if canon in self._roles:
            return self._roles[canon]
        if canon in R.DERIVE and depth < 8:
            src, kind = R.DERIVE[canon]
            return derive(self._slot_rgb(src, depth + 1), kind)
        if canon in SLOT_DEFAULTS:
            return hex_to_rgb(SLOT_DEFAULTS[canon])
        raise KeyError(f"palette {self.name!r} has no colour for slot {canon!r}")

    def hex(self, role: str) -> str:
        return rgb_to_hex(self.rgb(role))

    def material(self, role: str) -> dict:
        """Roblox material for a role. Only the base role name is looked up ("glow.light" uses "glow")."""
        base = role.split(".")[0]
        if base in self.materials:
            return self.materials[base]
        if base in R.SLOTS:  # spec name: try its kit names
            for k in _KIT_NAMES.get(base, []):
                if k.split(".")[0] in self.materials and "." not in k:
                    return self.materials[k]
        return {"material": "SmoothPlastic"}

    def roles(self) -> list[str]:
        return sorted(self._roles)

    def slot_colours(self) -> np.ndarray:
        """Colour of every atlas slot (R.MAX_SLOTS x 3). Unused slots, and roles this palette cannot colour, are
        NEUTRAL (validate_kit fails a piece whose roles its palettes lack, so a neutral never ships)."""
        out = np.tile(np.array(hex_to_rgb(NEUTRAL)), (R.MAX_SLOTS, 1))
        for s, name in R.slot_table().items():
            try:
                out[s] = self._slot_rgb(name) if name in R.SLOTS else self.rgb(name)
            except KeyError:
                pass
        return out

    def atlas(self) -> np.ndarray:
        """Shared area atlas (world_spec 2.3, widened to 1024 px / 256 slots, see roles.py): 16 x 16 swatches of
        64 px, one per role slot; each swatch is 16 x 16 cells of 4 px, each cell the slot colour x (1 + j) with
        seeded j in [-jitter, +jitter]. The jitter pattern is the same for every palette."""
        key = len(R.slot_table())
        if getattr(self, "_atlas", (None, None))[0] == key:
            return self._atlas[1]
        cols = self.slot_colours()
        rng = np.random.default_rng(ATLAS_SEED)
        j = rng.uniform(-1, 1, size=(R.MAX_SLOTS, R.CELLS, R.CELLS)) * self.jitter
        cells = cols[:, None, None, :] * (1 + j)[..., None]                      # slot, cy, cx, rgb
        cells = np.repeat(np.repeat(cells, R.CELL_PX, 1), R.CELL_PX, 2)           # slot, 64, 64, rgb
        img = cells.reshape(R.PER_ROW, R.PER_ROW, R.SWATCH, R.SWATCH, 3).transpose(0, 2, 1, 3, 4)
        img = (np.clip(img.reshape(R.ATLAS, R.ATLAS, 3), 0, 1) * 255 + 0.5).astype(np.uint8)
        self._atlas = (key, img)
        return img


@lru_cache(maxsize=None)
def load(name: str) -> Palette:
    path = os.path.join(PALETTE_DIR, f"{name}.json")
    with open(path) as f:
        data = json.load(f)
    roles: dict[str, str] = {}
    materials: dict[str, dict] = {}
    jitter = None
    if data.get("extends"):
        parent = load(data["extends"])
        roles.update({k: rgb_to_hex(v) for k, v in parent._roles.items()})
        materials.update(parent.materials)
        jitter = parent.jitter
    roles.update(data.get("roles", {}))
    materials.update(data.get("materials", {}))
    jitter = data.get("jitter", jitter if jitter is not None else 0.05)
    return Palette(data.get("name", name), roles, materials, jitter)


def available() -> list[str]:
    return sorted(f[:-5] for f in os.listdir(PALETTE_DIR) if f.endswith(".json") and f != "creatures_ref.json")
