"""Macaron stool and table: two frilly shells round a cream filling. Stool 8 studs wide x 5 tall; Table 12 wide x 7
tall on a filling stem. Variants A pink and cream, B mint and lemon, C lilac and pink. Anchor = base centre."""
from _helpers_candy import *

LOOK = {"A": (PINK, CREAM), "B": (MINT, LEMON), "C": (LILAC, PINK)}

META = {
    "name": "C_MacaronStool",
    "category": "prop",
    "tags": ["candy", "decor", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": lambda p, tile: ((16, 12, 16) if p["kind"] == "Stool" else (24, 15, 24)),
    "variants": {"Stool_A": {"kind": "Stool", "look": "A"}, "Stool_B": {"kind": "Stool", "look": "B"},
                 "Stool_C": {"kind": "Stool", "look": "C"}, "Table_A": {"kind": "Table", "look": "A"},
                 "Table_B": {"kind": "Table", "look": "B"}},
}


def frill(g, role, y):
    """The 'foot' of a macaron shell: a ring of the lighter tone with notched ruffles (every other cell)."""
    ring = g.is_(role) & (g.Y == y)
    ang = np.arctan2(g.Z - g.D / 2 + 0.5, g.X - g.W / 2 + 0.5)
    notch = (np.floor(ang * 12 / np.pi).astype(int) % 2 == 0)
    g.paint(ring & notch, lt(role))


def build(g, ctx):
    W, H, D = g.shape
    shell, filling = LOOK[ctx.params["look"]]
    c = W // 2
    r = W / 2 - 0.5
    if ctx.params["kind"] == "Stool":
        g.cylinder(c, c, r - 1, 0, 1, shell)
        g.cylinder(c, c, r, 1, 4, shell)
        g.cylinder(c, c, r - 1.5, 4, 8, filling)             # filling squeezed out
        g.cylinder(c, c, r, 8, 11, shell)
        g.cylinder(c, c, r - 1.5, 11, 12, shell)
        frill(g, shell, 1)
        frill(g, shell, 8)
    else:
        g.cylinder(c, c, r - 2, 0, 1, shell)
        g.cylinder(c, c, r - 1, 1, 3, shell)
        g.cylinder(c, c, 5, 3, 10, filling)                  # stem
        g.cylinder(c, c, r, 10, 14, shell)
        g.cylinder(c, c, r - 1.5, 14, 15, shell)
        frill(g, shell, 10)
    g.paint(g.exposed_top() & g.is_(shell), lt(shell))
    g.paint(g.is_(shell) & (g.Y == 0), sh(shell))
