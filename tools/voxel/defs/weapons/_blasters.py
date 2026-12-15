"""Shared shapes for the W_ paint-blaster line (pass 9, blasters9).

Held props, not world pieces: F tier (0.25 studs a voxel), built about twice the size they are held at; the rig
scales the model by Config.Blasters holdScale, so the voxels read as about 0.14 studs in the hand. Axes as every
def: +X right, +Y up, the nozzle points to the FRONT (-Z, row z = 0). Pivot = bottom centre of the grid.

Every blaster is clearly a toy paint blaster, never a firearm: a fat painted body, a glowing paint tank (role
`glow`, one Neon part that the game recolours to the tier's paint colour), a nozzle with a dark mouth, a pump
slide and a rounded grip. Colour roles come from the hub palette (its area atlas is already uploaded), so the six
pieces share one atlas.

`sockets(...)` gives the rig two points in piece-local studs (pivot = bottom centre, front -Z):
  grip    the centre of the hand on the grip
  muzzle  the centre of the nozzle mouth, where paint shots leave
"""
from __future__ import annotations

import numpy as np

V = 0.25  # studs per voxel (F tier)


def tube_z(g, cx, cy, z0, z1, r, role, ry=None):
    """Round tube along Z (the barrel axis), centre (cx, cy) in voxel units."""
    ry = r if ry is None else ry
    m = ((((g.X + 0.5 - cx) / r) ** 2 + ((g.Y + 0.5 - cy) / ry) ** 2) <= 1.0) & (g.Z >= z0) & (g.Z < z1)
    g.fill(m, role)
    return m


def cone_z(g, cx, cy, z0, z1, r0, r1, role):
    """Tube whose radius steps from r0 (at z0) to r1 (at z1 - 1): flared nozzles and funnels."""
    t = np.clip((g.Z - z0) / max(1, z1 - 1 - z0), 0, 1)
    r = r0 + (r1 - r0) * t
    m = (((g.X + 0.5 - cx) ** 2 + (g.Y + 0.5 - cy) ** 2) <= r ** 2) & (g.Z >= z0) & (g.Z < z1)
    g.fill(m, role)
    return m


def tube_y(g, cx, cz, y0, y1, r, role):
    m = (((g.X + 0.5 - cx) ** 2 + (g.Z + 0.5 - cz) ** 2) <= r ** 2) & (g.Y >= y0) & (g.Y < y1)
    g.fill(m, role)
    return m


def ball(g, cx, cy, cz, r, role):
    m = ((g.X + 0.5 - cx) ** 2 + (g.Y + 0.5 - cy) ** 2 + (g.Z + 0.5 - cz) ** 2) <= r ** 2
    g.fill(m, role)
    return m


def region(g, x0, y0, z0, x1, y1, z1):
    return (g.X >= x0) & (g.X < x1) & (g.Y >= y0) & (g.Y < y1) & (g.Z >= z0) & (g.Z < z1)


def grip(g, cx, z0, y0, y1, w, d, role, rake=3, cap=None):
    """Raked toy grip: each `rake` rows down it steps one voxel back (+Z). A rounded cap at the foot."""
    for y in range(y0, y1):
        back = (y1 - 1 - y) // rake
        g.box(cx - w // 2, y, z0 + back, cx - w // 2 + w, y + 1, z0 + back + d, role)
    if cap:
        back = (y1 - 1 - y0) // rake
        g.box(cx - w // 2, y0, z0 + back - 1, cx - w // 2 + w, y0 + 1, z0 + back + d + 1, cap)
    # round the four upright edges of the grip by one step
    edge = region(g, cx - w // 2, y0, 0, cx - w // 2 + 1, y1, g.D) | region(g, cx - w // 2 + w - 1, y0, 0, cx - w // 2 + w, y1, g.D)
    return edge


def ribs_z(g, mask, role_a, role_b, every=2):
    """Alternate two roles along Z inside mask (pump-slide grips, coil bands)."""
    g.paint(mask & ((g.Z // every) % 2 == 0), role_a)
    g.paint(mask & ((g.Z // every) % 2 == 1), role_b)


def mouth(g, cx, cy, r, depth=1, role="ink"):
    """Dark nozzle mouth at the very front."""
    m = (((g.X + 0.5 - cx) ** 2 + (g.Y + 0.5 - cy) ** 2) <= r ** 2) & (g.Z < depth)
    g.data[m] = g.role(role)
    return m


def sockets(W, D, grip_v, muzzle_v):
    """Voxel points (x, y, z, centre of cells) to piece-local studs around the bottom-centre pivot."""
    def studs(p):
        x, y, z = p
        return [round((x - W / 2) * V, 3), round(y * V, 3), round((z - D / 2) * V, 3)]
    return {
        "grip": {"centreStuds": studs(grip_v), "note": "centre of the hand on the grip"},
        "muzzle": {"centreStuds": studs(muzzle_v), "note": "nozzle mouth: paint shots leave here, along -Z"},
    }


def meta(name, size, grip_v, muzzle_v, budget=2500, note=""):
    W, H, D = size
    return {
        "name": name,
        "category": "weapon",
        "tags": ["weapon", "held", "blaster"],
        "palettes": ["hub"],
        "voxel": V,
        "size": size,
        "budget": budget,
        "collision": "none",
        "sockets": sockets(W, D, grip_v, muzzle_v),
        "spec": note,
    }


def drips(g, cx, y_lip, z, xs, lengths, role="glow"):
    """Paint drips hanging under the nozzle lip at row z: one voxel wide, `lengths` long."""
    for x, n in zip(xs, lengths):
        for k in range(n):
            g.set(int(cx + x), y_lip - 1 - k, z, role)


def splat(g, cx, cy, face_x, z_c, r, role):
    """A small paint splat decal (a lumpy disc) painted on the side faces at x = face_x."""
    dz, dy = g.Z + 0.5 - z_c, g.Y + 0.5 - cy
    ang = np.arctan2(dy, dz)
    rr = np.sqrt(dz ** 2 + dy ** 2)
    m = (rr < r * (1 + 0.25 * np.cos(ang * 5))) & ((g.X == face_x[0]) | (g.X == face_x[1]))
    g.paint(m, role)
