"""VoxelGrid: the authoring surface for kit assets.

Axes follow Roblox: +X right, +Y up, -Z is the FRONT. Index (x, y, z) with 0 <= x < W, 0 <= y < H, 0 <= z < D.
z = 0 is the front row. Each cell holds a role index (0 = empty); role names come from the palette
("grass", "rock.shade", ...). All box ranges are half-open: box(0, 0, 0, 4, 2, 4) fills x 0..3, y 0..1, z 0..3.

The mesher puts the pivot at the bottom centre of the full grid footprint, (W/2, 0, D/2), so keep the grid exactly
the nominal footprint of the asset (a 32 x 32 tile is a 32-wide, 32-deep grid even if the art does not fill it).
"""
from __future__ import annotations

import numpy as np

from . import noise


class VoxelGrid:
    def __init__(self, w: int, h: int, d: int, seed: int = 0):
        self.shape = (w, h, d)
        self.W, self.H, self.D = w, h, d
        self.data = np.zeros(self.shape, dtype=np.uint8)
        self.roles: list[str] = ["<empty>"]
        self._role_ix: dict[str, int] = {}
        self.seed = seed
        self.rng = np.random.default_rng(seed)
        X, Y, Z = np.meshgrid(np.arange(w), np.arange(h), np.arange(d), indexing="ij")
        self.X, self.Y, self.Z = X, Y, Z

    # ---- roles -------------------------------------------------------------------------------------------------
    def role(self, name: str) -> int:
        if name not in self._role_ix:
            if len(self.roles) >= 255:
                raise ValueError("more than 254 roles in one asset")
            self._role_ix[name] = len(self.roles)
            self.roles.append(name)
        return self._role_ix[name]

    def is_(self, name: str) -> np.ndarray:
        """Mask of cells painted with exactly this role."""
        ix = self._role_ix.get(name)
        return np.zeros(self.shape, bool) if ix is None else self.data == ix

    def is_any(self, *names: str) -> np.ndarray:
        m = np.zeros(self.shape, bool)
        for n in names:
            m |= self.is_(n)
        return m

    @property
    def solid(self) -> np.ndarray:
        return self.data > 0

    # ---- primitive fills ---------------------------------------------------------------------------------------
    def fill(self, mask: np.ndarray, role: str | None):
        """Set every cell in mask to role (None clears)."""
        self.data[mask] = 0 if role is None else self.role(role)

    def paint(self, mask: np.ndarray, role: str):
        """Recolour solid cells inside mask; empty cells stay empty."""
        self.data[mask & self.solid] = self.role(role)

    def set(self, x: int, y: int, z: int, role: str | None):
        if 0 <= x < self.W and 0 <= y < self.H and 0 <= z < self.D:
            self.data[x, y, z] = 0 if role is None else self.role(role)

    def box(self, x0, y0, z0, x1, y1, z1, role: str | None):
        x0, y0, z0 = max(0, x0), max(0, y0), max(0, z0)
        x1, y1, z1 = min(self.W, x1), min(self.H, y1), min(self.D, z1)
        if x1 > x0 and y1 > y0 and z1 > z0:
            self.data[x0:x1, y0:y1, z0:z1] = 0 if role is None else self.role(role)

    def ellipsoid(self, cx, cy, cz, rx, ry, rz, role: str | None, wobble: float = 0.0, wobble_scale: float = 4.0,
                  seed: int | None = None):
        """Filled ellipsoid; wobble (0..0.5) roughens the surface with 3D noise so blobs stop looking like spheres."""
        d2 = ((self.X + 0.5 - cx) / rx) ** 2 + ((self.Y + 0.5 - cy) / ry) ** 2 + ((self.Z + 0.5 - cz) / rz) ** 2
        lim = 1.0
        if wobble:
            n = noise.value3d(self.shape, wobble_scale, self.seed if seed is None else seed, octaves=2)
            lim = 1.0 + (n - 0.5) * 2 * wobble
        self.fill(d2 <= lim, role)
        return d2 <= lim

    def cylinder(self, cx, cz, r, y0, y1, role: str | None, rz: float | None = None):
        rz = r if rz is None else rz
        m = (((self.X + 0.5 - cx) / r) ** 2 + ((self.Z + 0.5 - cz) / rz) ** 2 <= 1.0) & (self.Y >= y0) & (self.Y < y1)
        self.fill(m, role)
        return m

    def chamfer_box(self, x0, y0, z0, x1, y1, z1, role: str | None, corner: int = 1, top: int = 0, bottom: int = 0):
        """Box with its four vertical edges cut back in voxel steps (corner) and optional stepped top/bottom bevels.

        corner=2 removes a 2-step staircase from each vertical edge; top=1 insets the top layer by 1 on every side.
        This is the pack's rounded-but-blocky look: no smooth bevels, just steps.
        """
        X, Y, Z = self.X, self.Y, self.Z
        inside = (X >= x0) & (X < x1) & (Y >= y0) & (Y < y1) & (Z >= z0) & (Z < z1)
        dx = np.minimum(X - x0, x1 - 1 - X)
        dz = np.minimum(Z - z0, z1 - 1 - Z)
        dy_top = (y1 - 1) - Y
        dy_bot = Y - y0
        inset = np.zeros(self.shape, dtype=np.int32)
        if top:
            inset = np.maximum(inset, top - dy_top)
        if bottom:
            inset = np.maximum(inset, bottom - dy_bot)
        keep = inside & (dx >= inset) & (dz >= inset) & (dx + dz >= corner + 2 * inset)
        self.fill(keep, role)
        return keep

    def stepped_frustum(self, cx, cz, r0, r1, y0, y1, role: str | None, rz_ratio: float = 1.0, wobble: float = 0.0,
                        seed: int | None = None):
        """Round column whose radius goes r0 (at y0) to r1 (at y1-1) in whole-voxel steps: island bodies, roots,
        stepped rock bases. wobble adds per-angle noise to the radius."""
        X, Y, Z = self.X + 0.5 - cx, self.Y, (self.Z + 0.5 - cz) / rz_ratio
        t = np.clip((Y - y0) / max(1, (y1 - 1 - y0)), 0, 1)
        r = np.round(r0 + (r1 - r0) * t)
        if wobble:
            ang = np.arctan2(Z, X)
            s = self.seed if seed is None else seed
            n = noise.value2d(64, self.H, 6, s, octaves=2, period=64)
            ai = ((ang + np.pi) / (2 * np.pi) * 64).astype(int) % 64
            r = r * (1 + (n[ai, np.clip(Y, 0, self.H - 1)] - 0.5) * 2 * wobble)
        m = (X ** 2 + Z ** 2 <= r ** 2) & (Y >= y0) & (Y < y1)
        self.fill(m, role)
        return m

    def heightfield(self, heights: np.ndarray, role: str, y0: int = 0):
        """Fill each (x, z) column from y0 up to heights[x, z] (exclusive)."""
        hm = np.asarray(heights)[:, None, :]
        self.fill((self.Y >= y0) & (self.Y < hm), role)

    def paste(self, other: "VoxelGrid", ox: int, oy: int, oz: int, overwrite: bool = True):
        """Copy another grid's solid cells in at an offset (roles are remapped by name)."""
        remap = np.zeros(256, dtype=np.uint8)
        for i, name in enumerate(other.roles[1:], start=1):
            remap[i] = self.role(name)
        sx = slice(max(0, ox), min(self.W, ox + other.W))
        sy = slice(max(0, oy), min(self.H, oy + other.H))
        sz = slice(max(0, oz), min(self.D, oz + other.D))
        src = other.data[sx.start - ox:sx.stop - ox, sy.start - oy:sy.stop - oy, sz.start - oz:sz.stop - oz]
        dst = self.data[sx, sy, sz]
        m = src > 0
        if not overwrite:
            m &= dst == 0
        dst[m] = remap[src[m]]

    def mirror_x(self):
        """Make the asset symmetric: copy the left half onto the right."""
        half = self.W // 2
        self.data[self.W - half:, :, :] = self.data[:half, :, :][::-1, :, :]

    # ---- surface treatments ------------------------------------------------------------------------------------
    def exposed_top(self) -> np.ndarray:
        """Solid cells with empty sky directly above."""
        above = np.zeros(self.shape, bool)
        above[:, :-1, :] = self.solid[:, 1:, :]
        return self.solid & ~above

    def exposed_side(self) -> np.ndarray:
        """Solid cells with at least one empty horizontal neighbour (inside the grid)."""
        s = self.solid
        e = np.zeros(self.shape, bool)
        e[1:, :, :] |= ~s[:-1, :, :]
        e[:-1, :, :] |= ~s[1:, :, :]
        e[:, :, 1:] |= ~s[:, :, :-1]
        e[:, :, :-1] |= ~s[:, :, 1:]
        return s & e

    def grass_cap(self, role: str = "grass", depth: int = 2, drip: int = 3, drip_chance: float = 0.45,
                  under: tuple[str, ...] | None = None, light_chance: float = 0.05, shade_chance: float = 0.04,
                  period: int | None = None):
        """Paint the top `depth` voxels of every sky-facing surface with role, then let it drip down exposed sides by
        0..drip voxels (the pack's grass skirt), and sprinkle .light/.shade cells for the hand-made look.
        `under` limits the cap to cells currently painted with those roles."""
        top = self.exposed_top()
        rng = np.random.default_rng(self.seed + 17)
        allowed = self.solid if under is None else self.is_any(*under)
        cap = np.zeros(self.shape, bool)
        cur = top & allowed
        for _ in range(depth):
            cap |= cur
            nxt = np.zeros(self.shape, bool)
            nxt[:, :-1, :] = cur[:, 1:, :]
            cur = nxt & allowed
        if drip:
            side = self.exposed_side()
            # per-column drip length, from wrapped noise so neighbouring tiles agree at the seam
            # smooth runs (neighbouring columns drip together, like icing) broken up by per-column jitter
            smooth = noise.value2d(self.W, self.D, 3.0, self.seed + 3, period=period)
            jit = noise.hash3(self.X[:, 0, :], 0 * self.X[:, 0, :], self.Z[:, 0, :], self.seed + 4)
            n = smooth * 0.7 + jit * 0.3
            lengths = np.where(n > 1 - drip_chance, np.round((n - (1 - drip_chance)) / max(drip_chance, 1e-6)
                                                              * drip + 0.5), 0).astype(int)
            cur = cap.copy()
            for i in range(drip):
                nxt = np.zeros(self.shape, bool)
                nxt[:, :-1, :] = cur[:, 1:, :]
                cur = nxt & side & allowed & (lengths[:, None, :] > i)
                cap |= cur
        self.fill(cap, role)
        r = noise.hash3(self.X, self.Y, self.Z, self.seed + 29)
        self.fill(cap & top & (r < light_chance), role + ".light")
        self.fill(cap & (r > 1 - shade_chance), role + ".shade")
        return cap

    def strata(self, bands: list[tuple[int, str]], wobble: int = 1, under: tuple[str, ...] | None = None,
               scale: float = 6.0, period: int | None = None):
        """Recolour solid cells in horizontal layers. bands = [(y_top_exclusive, role), ...] from the bottom up.
        Each band edge wobbles by up to `wobble` voxels with 2D noise so layers read as rock, not stripes."""
        n = noise.value2d(self.W, self.D, scale, self.seed + 5, period=period)
        off = np.round((n - 0.5) * 2 * wobble).astype(int)[:, None, :]
        y = self.Y + off
        allowed = self.solid if under is None else self.is_any(*under)
        lo = -10 ** 6
        for top, role in bands:
            self.fill(allowed & (y >= lo) & (y < top), role)
            lo = top
        return self

    def speckle(self, mask: np.ndarray, role: str, chance: float, seed: int = 0):
        """Paint a random fraction of the solid cells in mask (moss on rock, knots in wood)."""
        r = noise.hash3(self.X, self.Y, self.Z, self.seed + 101 + seed)
        self.paint(mask & (r < chance), role)

    def patches(self, mask: np.ndarray, role: str, scale: float = 6.0, threshold: float = 0.62, seed: int = 0,
                period: int | None = None):
        """Paint low-frequency 2D patches (by x, z) over the cells in mask: lighter grass, worn path, moss."""
        n = noise.value2d(self.W, self.D, scale, self.seed + 211 + seed, octaves=2, period=period)
        self.paint(mask & (n[:, None, :] > threshold), role)

    def bricks(self, mask: np.ndarray, roles: tuple[str, ...], length: int = 4, height: int = 2, seed: int = 0):
        """Masonry: courses `height` tall, bricks `length` long running round the walls (by x + z), every other
        course offset by half a brick; each brick takes one of `roles` at random. Reads as stonework without mortar
        lines, which would be lost at this voxel size."""
        course = self.Y // height
        along = self.X + self.Z + (course % 2) * (length // 2)
        brick = along // length
        r = noise.hash3(brick, course, np.zeros_like(brick), self.seed + 401 + seed)
        for i, role in enumerate(roles):
            lo, hi = i / len(roles), (i + 1) / len(roles)
            self.paint(mask & (r >= lo) & (r < hi), role)

    def planks(self, mask: np.ndarray, roles: tuple[str, ...], width: int = 2, axis: str = "x", seed: int = 0):
        """Boards `width` voxels wide stacked across `axis` (x: boards are vertical strips side by side along x;
        y: horizontal boards stacked up the wall). Each board gets one of `roles` at random."""
        coord = {"x": self.X + self.Z, "y": self.Y, "z": self.Z + self.X}[axis]
        board = coord // width
        r = noise.hash3(board, np.zeros_like(board), np.zeros_like(board), self.seed + 503 + seed)
        for i, role in enumerate(roles):
            lo, hi = i / len(roles), (i + 1) / len(roles)
            self.paint(mask & (r >= lo) & (r < hi), role)

    # ---- stats -------------------------------------------------------------------------------------------------
    def bounds(self):
        idx = np.argwhere(self.solid)
        if len(idx) == 0:
            return None
        return idx.min(0), idx.max(0) + 1

    def count(self) -> int:
        return int(self.solid.sum())
