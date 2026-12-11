"""Palettes: named colour roles per island, with inheritance and derived shades.

Builders paint with role names ("grass", "rock.shade", "leaf.light"), never hex. A palette maps every role to a
colour, so one voxel asset re-skins for any island by baking its texture again with another palette. The mesh (and its
Roblox mesh id) stays the same; only the texture changes.
"""
from __future__ import annotations

import colorsys
import json
import os
from functools import lru_cache

PALETTE_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "palettes")


def hex_to_rgb(h: str) -> tuple[float, float, float]:
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))  # type: ignore[return-value]


def rgb_to_hex(c) -> str:
    return "#%02X%02X%02X" % tuple(max(0, min(255, round(v * 255))) for v in c)


def derive(base: tuple[float, float, float], kind: str) -> tuple[float, float, float]:
    """Style-sheet rule: shade about 20% darker and slightly warmer, light about 25% lighter toward cream."""
    if kind == "shade":
        h, l, s = colorsys.rgb_to_hls(*base)
        # nudge hue a little toward orange (0.08) so shadows stay warm, never grey
        dh = ((0.08 - h + 0.5) % 1.0) - 0.5
        h = (h + dh * 0.06) % 1.0
        r, g, b = colorsys.hls_to_rgb(h, l * 0.80, min(1.0, s * 1.05))
        return (r, g, b)
    if kind == "light":
        cream = hex_to_rgb("#FFF8E8")
        return tuple(b + (c - b) * 0.30 for b, c in zip(base, cream))  # type: ignore[return-value]
    if kind == "dark":
        return tuple(v * 0.62 for v in base)  # type: ignore[return-value]
    raise ValueError(f"unknown shade kind {kind}")


class Palette:
    def __init__(self, name: str, roles: dict[str, str], materials: dict[str, dict], jitter: float):
        self.name = name
        self._roles = {k: hex_to_rgb(v) for k, v in roles.items()}
        self.materials = materials
        self.jitter = jitter

    def rgb(self, role: str) -> tuple[float, float, float]:
        if role in self._roles:
            return self._roles[role]
        if "." in role:
            base, kind = role.rsplit(".", 1)
            return derive(self.rgb(base), kind)
        raise KeyError(f"palette {self.name!r} has no role {role!r}")

    def hex(self, role: str) -> str:
        return rgb_to_hex(self.rgb(role))

    def material(self, role: str) -> dict:
        """Roblox material for a role. Only the base role name is looked up ("glow.light" uses "glow")."""
        return self.materials.get(role.split(".")[0], {"material": "SmoothPlastic"})

    def roles(self) -> list[str]:
        return sorted(self._roles)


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
    return sorted(f[:-5] for f in os.listdir(PALETTE_DIR) if f.endswith(".json"))
