"""IslandSpec: the 5 x 5 cell grid of one island, read from assets/world/layouts/<Island>/_stages.json plus the
island's composer parameters (massif levels, summit cells, underside, theme). Pure data, no kit access."""
from __future__ import annotations

import json
import os

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
LAYOUTS = os.path.join(REPO, "assets", "world", "layouts")
CELL, HALF, TILE = 128, 64, 16
EDGES = {"N": (0, -1), "S": (0, 1), "W": (-1, 0), "E": (1, 0)}


def bands(axis: str, rising: bool, levels) -> list[list[float]]:
    """8 x 8 level map ([i][j] = column, row of 16-stud tiles) in three bands across the cell. axis "x" or "z";
    rising True means the level goes up with i (or j)."""
    out = []
    for i in range(8):
        col = []
        for j in range(8):
            t = i if axis == "x" else j
            if not rising:
                t = 7 - t
            col.append(float(levels[0] if t <= 2 else levels[1] if t <= 4 else levels[2]))
        out.append(col)
    return out


class IslandSpec:
    """island: "Meadow" ... ; params:
      massif_levels: {(col, row): 8x8 level map (absolute, studs above the island origin)}
      summit_cells: [(col, row), ...] extra cells owned by the last stage (its first cell is _stages.json's cell)
      entry_edge: edge of stage 1 that faces the arrival (hub bridge or glider landing)
      underside_top: island y the stage bluffs run down to (see shell.py)
      theme: dict overriding compose.theme.DEFAULT_THEME
    """

    def __init__(self, island: str, params: dict | None = None):
        self.island = island
        self.dir = os.path.join(LAYOUTS, island)
        self.data = json.load(open(os.path.join(self.dir, "_stages.json")))
        p = params or {}
        self.params = p
        self.stage_ids = sorted(self.data["stages"], key=lambda s: self.data["stages"][s]["order"])
        self.massif_levels = {tuple(k): v for k, v in (p.get("massif_levels") or {}).items()}
        self.summit_cells = [tuple(c) for c in p.get("summit_cells", [])]
        self.entry_edge = p.get("entry_edge", "S")
        self.by_cell = {}
        for sid in self.stage_ids:
            self.by_cell[tuple(self.data["stages"][sid]["cell"])] = sid
        if self.summit_cells:
            for c in self.summit_cells:
                self.by_cell[c] = self.stage_ids[-1]

    def stage(self, sid: str) -> dict:
        return self.data["stages"][sid]

    def floor(self, sid: str) -> float:
        return float(self.stage(sid)["floorY"])

    def cell_floor(self, c) -> float | None:
        """Walk level at a cell's border (massif: the minimum of its level map)."""
        c = tuple(c)
        if c in self.massif_levels:
            return float(min(min(r) for r in self.massif_levels[c]))
        sid = self.by_cell.get(c)
        return self.floor(sid) if sid else None

    def cell_kind(self, c) -> str:
        c = tuple(c)
        if c in self.massif_levels:
            return "massif"
        if c in self.by_cell:
            return "stage"
        return "outer"

    def is_outer_edge(self, cell, e: str) -> bool:
        dx, dz = EDGES[e]
        return self.cell_kind((cell[0] + dx, cell[1] + dz)) == "outer"

    def neighbour_levels(self, cell, e: str) -> list[float | None]:
        """Absolute walk level of the 8 tiles across edge e of cell (None = sky)."""
        dx, dz = EDGES[e]
        c = (cell[0] + dx, cell[1] + dz)
        if c in self.massif_levels:
            L = self.massif_levels[c]
            out = []
            for k in range(8):
                i, j = ((7 if dx < 0 else 0), k) if dx else (k, (7 if dz < 0 else 0))
                out.append(float(L[i][j]))
            return out
        sid = self.by_cell.get(c)
        return [self.floor(sid) if sid else None] * 8

    def stage_origin(self, sid: str) -> tuple[float, float, float]:
        c = self.stage(sid)["cell"]
        return (c[0] * CELL + HALF, self.floor(sid), c[1] * CELL + HALF)

    def layout_path(self, sid: str) -> str:
        return os.path.join(self.dir, f"{sid}.json")
