"""Walkability model of a stage or the hub, from the colliders BuildStages actually builds (validate_layout.py checks
entry-clear, reach and gate-steps use it).

Colliders are what the player meets in Studio, nothing else:
  * the layout's `collision` list (boxes, wedges, cylinders as their bounding box);
  * the manifest boxes of every piece that takes them (normalised `boxes`), when the kit is solid or walkable;
    KitLoader.isWalkable also counts kits tagged "stairs" (the T_Ramp_Stairs_H* gate ramps carry no "walkable" tag);
  * pieces not built yet: their `est` box when placed solid;
  * fall barriers (obstacles, never a floor).

The heightfield is a 1-stud grid of columns. In each column the colliders become merged vertical intervals; a surface
is the top of an interval with at least HEAD studs of air above it (a standing player). Walking moves between
4-neighbour columns: up by at most `step` studs (a jump; the column you leave needs head room for it), down by any
amount, and never through something at body height. Bounce pads launch along their `launch` velocity under Roblox
gravity and land on the first surface their path crosses on the way down (a few studs of air control either side).
The grid is 1 stud; a player needs a 2 x 2 stud body free from knee height (2 studs, so steps do not count) to the
head on every node it walks through (`wide`), so gaps a character cannot squeeze through stay closed.
"""
from __future__ import annotations

import math
from collections import deque

import numpy as np

GRAVITY = 196.2  # Workspace.Gravity default
HEAD = 5.0  # standing player height in studs
ROOT = 3.0  # HumanoidRootPart centre above the feet
STEP = 6.0  # largest rise a jump clears (default JumpPower 50 reaches about 7.2)
WALK_STEP = 2.0  # rise a player walks up without jumping (gate passages need stairs above this)


def rot(yaw: float) -> np.ndarray:
    a = math.radians(yaw)
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


class Col:
    """One collider: an axis-aligned box (lo, hi), or a wedge whose top rises from lo.y to hi.y along `up` (a unit
    xz vector). solid_floor False: an obstacle that is never stood on (fall barriers)."""
    __slots__ = ("lo", "hi", "up", "floor", "kind", "note", "group")

    def __init__(self, lo, hi, kind="box", up=None, floor=True, note="", group="ground"):
        self.lo, self.hi = np.asarray(lo, float), np.asarray(hi, float)
        self.kind, self.up, self.floor, self.note = kind, up, floor, note
        self.group = group  # "ground" (walkable or wall), "prop" (WorldProp, solid props) or "barrier"

    def top_at(self, x: np.ndarray, z: np.ndarray) -> np.ndarray:
        if self.kind != "wedge":
            return np.full(np.shape(x), self.hi[1])
        ux, uz = self.up
        # fraction along the rising direction, 0 at the low edge
        span = abs(ux) * (self.hi[0] - self.lo[0]) + abs(uz) * (self.hi[2] - self.lo[2])
        cx, cz = (self.lo[0] + self.hi[0]) / 2, (self.lo[2] + self.hi[2]) / 2
        t = ((x - cx) * ux + (z - cz) * uz) / span + 0.5
        return self.lo[1] + np.clip(t, 0, 1) * (self.hi[1] - self.lo[1])


STAIRS_WALKABLE = True  # KitLoader.isWalkable counts "stairs" (False reproduces the builds before 12 Dec)


def _kit_takes_boxes(meta: dict | None) -> bool:
    if not meta:
        return True
    tags = meta.get("tags") or []
    return bool(meta.get("solid") or "walkable" in tags or (STAIRS_WALKABLE and "stairs" in tags))


def piece_boxes(pc: dict, meta: dict | None, origin=(0.0, 0.0, 0.0)) -> list[tuple[np.ndarray, np.ndarray]]:
    """World (or area-local plus origin) AABBs of the collision boxes BuildStages gives a placed piece."""
    if not pc.get("boxes", pc.get("solid", True)) or not _kit_takes_boxes(meta):
        return []
    R = rot(pc.get("yaw", 0))
    p = np.array(pc["p"], float) + np.array(origin, float)
    if meta:
        src = meta.get("collision") or []
    else:
        w, h, d = pc.get("est", [4, 4, 4])
        src = [{"c": [0, h / 2, 0], "s": [w, h, d]}]
    out = []
    for b in src:
        c = R @ np.array(b["c"], float) + p
        s = np.abs(R) @ np.array(b["s"], float)
        out.append((c - s / 2, c + s / 2))
    return out


def layout_col(c: dict, origin=(0.0, 0.0, 0.0)) -> Col:
    R = rot(c.get("yaw", 0))
    cc = np.array(c["c"], float) + np.array(origin, float)
    s = np.abs(R) @ np.array(c["s"], float)
    group = "prop" if c.get("group") == "WorldProp" else "ground"
    if c.get("shape") == "wedge":
        up = R @ np.array([0, 0, 1.0])
        return Col(cc - s / 2, cc + s / 2, "wedge", (round(up[0]), round(up[2])), note=c.get("note", ""), group=group)
    return Col(cc - s / 2, cc + s / 2, note=c.get("note", ""), group=group)


def colliders(L: dict, index: dict, origin=(0.0, 0.0, 0.0), barriers: bool = True) -> list[Col]:
    """Every collider of a normalised stage (or hub) layout, offset by origin."""
    out = [layout_col(c, origin) for c in L.get("collision") or []]
    for pc in L.get("pieces") or []:
        meta = index.get(pc["kit"])
        tags = (meta or {}).get("tags") or []
        group = "ground" if ("walkable" in tags or "stairs" in tags or pc.get("class") == "ground") else "prop"
        for lo, hi in piece_boxes(pc, meta, origin):
            out.append(Col(lo, hi, note=pc["kit"], group=group))
    if barriers:
        o = np.array(origin, float)
        for b in (L.get("functional") or {}).get("fallBarriers") or []:
            c, s = np.array(b["c"], float) + o, np.array(b["s"], float)
            out.append(Col(c - s / 2, c + s / 2, floor=False, note="fallBarrier", group="barrier"))
    return out


def corridor_hits(cols: list[Col], p, axis, half_w: float = 3.0, back: float = 8.0, front: float = 8.0,
                  y0: float = 0.5, y1: float = HEAD + 2, groups=("barrier", "prop"), skip=()) -> list[Col]:
    """Colliders of the given groups that cut the corridor at an entry: half_w either side of the axis line through
    p, from `back` behind to `front` ahead of p along axis (axis None: a square of half_w), between p.y + y0 and
    p.y + y1. skip: notes (KitIds) to ignore, such as the entry's own arch."""
    p = np.asarray(p, float)
    if axis is None:
        lo = np.array([p[0] - half_w, p[1] + y0, p[2] - half_w])
        hi = np.array([p[0] + half_w, p[1] + y1, p[2] + half_w])
    else:
        ax, az = axis
        a = np.array([p[0] - ax * back, p[2] - az * back])
        b = np.array([p[0] + ax * front, p[2] + az * front])
        w = np.array([abs(az) * half_w, abs(ax) * half_w])
        lo2, hi2 = np.minimum(a, b) - w, np.maximum(a, b) + w
        lo = np.array([lo2[0], p[1] + y0, lo2[1]])
        hi = np.array([hi2[0], p[1] + y1, hi2[1]])
    return [c for c in cols if c.group in groups and c.note not in skip
            and np.all(c.lo < hi - 0.01) and np.all(c.hi > lo + 0.01)]


def window(cols: list[Col], lo2, hi2) -> list[Col]:
    """Colliders whose xz extent meets the rectangle [lo2, hi2] (x, z)."""
    return [c for c in cols if c.lo[0] < hi2[0] and c.hi[0] > lo2[0] and c.lo[2] < hi2[1] and c.hi[2] > lo2[1]]


def min_step(field: "Field", start, done, limit=None, steps=(1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 16.0)):
    """Smallest rise per move (from steps) with which a walk from start reaches a node where done(node) holds; None
    if not even the largest does."""
    for s in steps:
        if any(done(n) for n in field.flood([start], step=s, limit=limit)):
            return s
    return None


class Field:
    """Columns over [x0, x1) x [z0, z1) at 1 stud; surf[i][j] = sorted surface heights, ivs[i][j] = merged
    intervals (bottom, top, floor)."""

    def __init__(self, cols: list[Col], x0: float, z0: float, x1: float, z1: float, wide: bool = True):
        self.x0, self.z0, self.wide = x0, z0, wide
        self.nx, self.nz = int(round(x1 - x0)), int(round(z1 - z0))
        raw = [[[] for _ in range(self.nz)] for _ in range(self.nx)]
        for c in cols:
            i0 = max(0, int(math.ceil(c.lo[0] - x0 - 0.5 - 1e-6)))
            i1 = min(self.nx - 1, int(math.floor(c.hi[0] - x0 - 0.5 + 1e-6)))
            j0 = max(0, int(math.ceil(c.lo[2] - z0 - 0.5 - 1e-6)))
            j1 = min(self.nz - 1, int(math.floor(c.hi[2] - z0 - 0.5 + 1e-6)))
            if i0 > i1 or j0 > j1:
                continue
            xs = x0 + 0.5 + np.arange(i0, i1 + 1)
            zs = z0 + 0.5 + np.arange(j0, j1 + 1)
            X, Z = np.meshgrid(xs, zs, indexing="ij")
            tops = c.top_at(X, Z)
            for a in range(i1 - i0 + 1):
                for b in range(j1 - j0 + 1):
                    raw[i0 + a][j0 + b].append((float(c.lo[1]), float(tops[a, b]), c.floor))
        self.ivs = [[self._merge(raw[i][j]) for j in range(self.nz)] for i in range(self.nx)]
        self.surf = [[[t for k, (b, t, fl) in enumerate(col) if fl and (k + 1 == len(col) or col[k + 1][0] - t >= HEAD)]
                      for col in row] for row in self.ivs]

    @staticmethod
    def _merge(iv):
        if not iv:
            return []
        iv = sorted(iv)
        out = [list(iv[0])]
        for b, t, fl in iv[1:]:
            cur = out[-1]
            if b <= cur[1] + 0.01:
                if t > cur[1] + 0.01:
                    cur[1], cur[2] = t, fl
                elif abs(t - cur[1]) <= 0.01:
                    cur[2] = cur[2] or fl
            else:
                out.append([b, t, fl])
        return [tuple(x) for x in out]

    def ij(self, x: float, z: float) -> tuple[int, int] | None:
        i, j = int(math.floor(x - self.x0)), int(math.floor(z - self.z0))
        return (i, j) if 0 <= i < self.nx and 0 <= j < self.nz else None

    def xz(self, i: int, j: int) -> tuple[float, float]:
        return self.x0 + i + 0.5, self.z0 + j + 0.5

    def free(self, i: int, j: int, y0: float, y1: float) -> bool:
        """No collider in column (i, j) between heights y0 and y1."""
        return all(t <= y0 + 0.01 or b >= y1 - 0.01 for b, t, _ in self.ivs[i][j])

    def body_free(self, i: int, j: int, h: float) -> bool:
        """Room for a 2 x 2 stud body standing at height h on column (i, j) (and its +x, +z neighbours) from knee
        height (WALK_STEP, so stair steps do not count) to the head."""
        for a in (i, i + 1):
            for b in (j, j + 1):
                if a >= self.nx or b >= self.nz:
                    return False
                if not self.free(a, b, h + WALK_STEP, h + HEAD):
                    return False
        return True

    def surface_near(self, x: float, z: float, y: float, up: float = 3.0, down: float = 12.0, r: int = 2):
        """(i, j, height) of the surface closest to y (from y - down to y + up) within r columns of (x, z)."""
        best = None
        c = self.ij(x, z)
        if not c:
            return None
        for i in range(max(0, c[0] - r), min(self.nx, c[0] + r + 1)):
            for j in range(max(0, c[1] - r), min(self.nz, c[1] + r + 1)):
                for s in self.surf[i][j]:
                    if y - down <= s <= y + up:
                        d = abs(s - y) + 0.1 * (abs(i - c[0]) + abs(j - c[1]))
                        if best is None or d < best[0]:
                            best = (d, i, j, s)
        return best and best[1:]

    def flood(self, starts, step: float = STEP, pads=(), limit=None) -> set:
        """Reached (i, j, height) nodes from starts [(i, j, h)]. pads: [(p, launch)] bounce pads in field coords (p
        the pad's walkable top centre). limit: optional predicate (i, j) -> bool that keeps the walk inside an area."""
        seen = set()
        q = deque()
        for s in starts:
            if s and s not in seen:
                seen.add(s)
                q.append(s)
        pad_at = {}
        for p, v in pads:
            c = self.ij(p[0], p[2])
            if c:
                for di in range(-3, 4):
                    for dj in range(-3, 4):
                        pad_at.setdefault((c[0] + di, c[1] + dj), []).append((p, v))
        launched = set()
        while q:
            i, j, h = q.popleft()
            nxt = []
            for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                a, b = i + di, j + dj
                if not (0 <= a < self.nx and 0 <= b < self.nz) or (limit and not limit(a, b)):
                    continue
                for s in self.surf[a][b]:
                    if s > h + step + 0.01:
                        continue
                    if s > h + 0.01:  # jump up: head room in the column you leave, body room in the new one
                        if self.free(i, j, h, s + HEAD) and self.free(a, b, s, s + HEAD):
                            nxt.append((a, b, s))
                    elif self.free(a, b, s, h + HEAD):  # level or drop: nothing between the landing and head height
                        nxt.append((a, b, s))
            for p, v in pad_at.get((i, j), []):
                key = (round(p[0], 2), round(p[2], 2))
                if key in launched or abs(h - p[1]) > 1.5:
                    continue
                launched.add(key)
                nxt += self.trajectory(p, v)
            for n in nxt:
                if n not in seen and (not self.wide or self.body_free(*n)):
                    seen.add(n)
                    q.append(n)
        return seen

    def trajectory(self, p, v, air: float = 3.0, dt: float = 1 / 120) -> list:
        """Landing nodes of a launch from p (feet) with velocity v: the first surfaces crossed on the way down within
        `air` studs of the ballistic path."""
        x, y, z = float(p[0]), float(p[1]), float(p[2])
        vx, vy, vz = float(v[0]), float(v[1]), float(v[2])
        out = []
        for _ in range(int(6 / dt)):
            ny, nvy = y + vy * dt - 0.5 * GRAVITY * dt * dt, vy - GRAVITY * dt
            x, z = x + vx * dt, z + vz * dt
            if nvy < 0:
                c = self.ij(x, z)
                if c:
                    r = int(math.ceil(air))
                    for i in range(max(0, c[0] - r), min(self.nx, c[0] + r + 1)):
                        for j in range(max(0, c[1] - r), min(self.nz, c[1] + r + 1)):
                            cx, cz = self.xz(i, j)
                            if (cx - x) ** 2 + (cz - z) ** 2 > air * air:
                                continue
                            for s in self.surf[i][j]:
                                if ny - 0.01 <= s <= y + 0.01:
                                    out.append((i, j, s))
                    if out:
                        return out
            y, vy = ny, nvy
            if y < -400:
                break
        return out


def dist_to_box(pt, lo, hi) -> float:
    d = np.maximum(np.maximum(np.asarray(lo) - pt, 0), np.asarray(pt) - np.asarray(hi))
    return float(np.linalg.norm(d))


def nearest(field: Field, reached: set, fn, limit: float) -> float:
    """Smallest fn(root position) over reached nodes (root = surface + ROOT); stops early under limit."""
    best = 1e9
    for i, j, h in reached:
        x, z = field.xz(i, j)
        d = fn(np.array([x, h + ROOT, z]))
        if d < best:
            best = d
            if best <= limit:
                break
    return best
