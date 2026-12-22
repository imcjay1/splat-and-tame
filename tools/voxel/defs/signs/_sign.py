"""Shared helpers of the signs group: the voxel alphabet, words with an ink edge and a die-cut colour edge, posts.

Everything here is drawn as the READER sees it: u runs left to right as you read, y up, z = 0 the front row. A piece's
front is -Z (kit rule), so the reader's right is -X: call finish(g) once at the end, it turns the drawing round."""
from __future__ import annotations

import numpy as np

# 9 rows tall, strokes 2 voxels thick, corners cut: chunky enough to read at 100 studs. Counters are never one voxel.
GLYPHS = {
    "A": [".####.", "######", "##..##", "##..##", "######", "######", "##..##", "##..##", "##..##"],
    "C": [".#####", "######", "##....", "##....", "##....", "##....", "##....", "######", ".#####"],
    "D": ["#####.", "######", "##..##", "##..##", "##..##", "##..##", "##..##", "######", "#####."],
    "E": ["######", "######", "##....", "#####.", "#####.", "##....", "##....", "######", "######"],
    "F": ["######", "######", "##....", "#####.", "#####.", "##....", "##....", "##....", "##...."],
    "G": [".#####", "######", "##....", "##....", "##.###", "##.###", "##..##", "######", ".#####"],
    "H": ["##..##", "##..##", "##..##", "######", "######", "##..##", "##..##", "##..##", "##..##"],
    "I": ["##", "##", "##", "##", "##", "##", "##", "##", "##"],
    "K": ["##..##", "##..##", "##.##.", "####..", "####..", "#####.", "##.##.", "##..##", "##..##"],
    "L": ["##....", "##....", "##....", "##....", "##....", "##....", "##....", "######", "######"],
    "M": ["##....##", "###..###", "########", "########", "##.##.##", "##.##.##", "##....##", "##....##", "##....##"],
    "N": ["##...##", "###..##", "####.##", "#######", "##.####", "##..###", "##...##", "##...##", "##...##"],
    "O": [".####.", "######", "##..##", "##..##", "##..##", "##..##", "##..##", "######", ".####."],
    "P": ["#####.", "######", "##..##", "##..##", "######", "#####.", "##....", "##....", "##...."],
    "R": ["#####.", "######", "##..##", "##..##", "#####.", "#####.", "##.##.", "##..##", "##..##"],
    "S": [".#####", "######", "##....", "#####.", ".#####", "....##", "....##", "######", "#####."],
    "T": ["######", "######", "..##..", "..##..", "..##..", "..##..", "..##..", "..##..", "..##.."],
    "U": ["##..##", "##..##", "##..##", "##..##", "##..##", "##..##", "##..##", "######", ".####."],
    "W": ["##....##", "##....##", "##....##", "##.##.##", "##.##.##", "########", "########", "###..###", "##....##"],
    "X": ["##..##", "##..##", "######", ".####.", "..##..", ".####.", "######", "##..##", "##..##"],
    "Y": ["##..##", "##..##", "##..##", "######", ".####.", "..##..", "..##..", "..##..", "..##.."],
    " ": ["..."] * 9,
}
H = 9  # rows


def width(text: str, gap: int = 1) -> int:
    return sum(len(GLYPHS[c][0]) for c in text) + gap * (len(text) - 1)


def mask(text: str, gap: int = 1, k: int = 1) -> np.ndarray:
    """(u, y) bool mask of a word, y up. k repeats every cell k times (bigger letters)."""
    m = np.zeros((width(text, gap), H), bool)
    u = 0
    for c in text:
        rows = GLYPHS[c]
        for r, row in enumerate(rows):
            for i, ch in enumerate(row):
                if ch == "#":
                    m[u + i, H - 1 - r] = True
        u += len(rows[0]) + gap
    return np.repeat(np.repeat(m, k, 0), k, 1) if k > 1 else m


def grow(m: np.ndarray, n: int = 1, round_: bool = True) -> np.ndarray:
    """Mask on the same canvas, n cells fatter; round_ keeps the corners cut."""
    for i in range(n):
        o = m.copy()
        o[1:] |= m[:-1]; o[:-1] |= m[1:]
        o[:, 1:] |= m[:, :-1]; o[:, :-1] |= m[:, 1:]
        if not round_ or i % 2 == 1:
            o[1:, 1:] |= m[:-1, :-1]; o[:-1, :-1] |= m[1:, 1:]
            o[1:, :-1] |= m[:-1, 1:]; o[:-1, 1:] |= m[1:, :-1]
        m = o
    return m


def fill_holes(m: np.ndarray) -> np.ndarray:
    """Counters and the slits between letters filled: the die-cut edge is one solid shape."""
    out = np.zeros_like(m)
    st = [(0, 0)]
    pad = np.zeros((m.shape[0] + 2, m.shape[1] + 2), bool)
    pad[1:-1, 1:-1] = m
    seen = pad.copy()
    seen[0, 0] = True
    while st:
        x, y = st.pop()
        for a, b in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= a < pad.shape[0] and 0 <= b < pad.shape[1] and not seen[a, b]:
                seen[a, b] = True
                st.append((a, b))
    out = ~seen[1:-1, 1:-1] | m
    return out


def slab(g, m: np.ndarray, z0: int, z1: int, role: str, only_empty: bool = True):
    """Extrude a (u, y) mask over the grid's whole width and height from z0 to z1."""
    for z in range(max(0, z0), min(g.D, z1)):
        cur = g.data[:, :, z]
        t = m & (cur == 0) if only_empty else m
        cur[t] = g.role(role)


def canvas(g) -> np.ndarray:
    return np.zeros((g.W, g.H), bool)


def put(c: np.ndarray, m: np.ndarray, u: int, y: int) -> np.ndarray:
    u0, y0 = max(0, u), max(0, y)
    u1, y1 = min(c.shape[0], u + m.shape[0]), min(c.shape[1], y + m.shape[1])
    c[u0:u1, y0:y1] |= m[u0 - u:u1 - u, y0 - y:y1 - y]
    return c


def lettering(g, words, z: int = 0, fill="trim", lit="snow", low="cloth", ink="ink", edge="accent", edge_lit=None, depth=(2, 2, 2), rim=2,
              edge2=None):
    """words: [(text, u, y)] or [(text, u, y, k)]. Front to back: the letters (lit top rows, shaded bottom rows), an ink
    block one voxel fatter, a die-cut block `rim` fatter again in the place's colour. Returns the three masks."""
    c = canvas(g)
    top, bot = canvas(g), canvas(g)
    for w in words:
        t, u, y = w[:3]
        k = w[3] if len(w) > 3 else 1
        m = mask(t, k=k)
        put(c, m, u, y)
        hi, lo = m.copy(), m.copy()
        hi[:, :(H - 2) * k] = False
        lo[:, 2 * k:] = False
        put(top, hi, u, y)
        put(bot, lo, u, y)
    a, b, d = depth
    inkm = grow(c, 1, round_=False)
    slab(g, c & top, z, z + a, lit)
    slab(g, c & bot, z, z + a, low)
    slab(g, c, z, z + a, fill)
    slab(g, inkm, z + 1, z + a + b, ink)
    em = canvas(g)
    if edge:
        em = fill_holes(grow(inkm, rim))
        slab(g, em, z + a + b - 1, z + a + b + d - 1, edge)
        if edge_lit:
            up = em & ~np.roll(em, -1, 1)
            for zz in range(z + a + b - 1, z + a + b + d - 1):
                cur = g.data[:, :, zz]
                cur[up & (cur == g.role(edge))] = g.role(edge_lit)
        if edge2:
            slab(g, fill_holes(grow(em, 1)), z + a + b, z + a + b + d - 1, edge2)
    return c, inkm, em


def finish(g):
    """Reader's left-to-right becomes the kit's +X to -X."""
    g.data[:] = g.data[::-1, :, :].copy()


def ink_edge(g, m2: np.ndarray, z0: int, z1: int):
    """Ink outline round a (u, y) silhouette, behind it."""
    slab(g, grow(m2, 1, round_=False), z0, z1, "ink")


def disc(g, u, y, r, z0, z1, role, only_empty=False):
    uu, yy = np.meshgrid(np.arange(g.W) + 0.5, np.arange(g.H) + 0.5, indexing="ij")
    m = (uu - u) ** 2 + (yy - y) ** 2 <= r * r
    slab(g, m, z0, z1, role, only_empty)
    return m


def art(g, rows, u, y, z0, z1, key: dict, k: int = 1):
    """Pixel art: rows top to bottom, one letter a cell, key maps letters to roles ('.' and ' ' empty)."""
    n = len(rows)
    for r, row in enumerate(rows):
        for i, ch in enumerate(row):
            role = key.get(ch)
            if role:
                g.box(u + i * k, y + (n - 1 - r) * k, z0, u + (i + 1) * k, y + (n - r) * k, z1, role)
