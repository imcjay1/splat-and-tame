"""Rock candy wall: a chunky wall of layered sugar crystal with spires on its crest, the Rock Candy Caves' open-roofed
walls. 24 studs long, 6 deep, 18 tall at the peaks. Front (-Z) is the cave face; chain along X (ends are open so
pieces can overlap). Variants A pink and lilac, B mint and lemon. Anchor = base centre."""
from _helpers_candy import *
from RockCandy import crystal

LOOK = {"A": [PINK, LILAC, CREAM], "B": [MINT, LEMON, CREAM]}

META = {
    "name": "C_RockCandyWall",
    "category": "cliff",
    "tags": ["candy", "wall", "cliff", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (48, 38, 14),
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    roles = LOOK[ctx.params["variant"]]
    base = roles[0]
    # blocky crest: column heights from noise in 4-voxel steps, then the layered body
    hs = noise.value2d(W // 4 + 1, 1, 2.2, g.seed + 4)[:, 0]
    for i in range(W // 4):
        h = 14 + int(hs[i] * 10)
        g.chamfer_box(i * 4, 0, 1, i * 4 + 4, h, D - 1, base, corner=1, top=1)
    g.box(0, 0, 0, W, 12, D, base)
    g.strata([(5, sh(base)), (9, roles[1]), (11, CREAM), (16, base), (18, CREAM), (22, lt(base)), (99, roles[1])], wobble=1,
             under=(base, roles[1], CREAM), scale=6)
    # spires along the crest
    for k, (x, z, r, h, i) in enumerate(((6, 6, 3, 36, 0), (17, 7, 2, 28, 1), (29, 6, 4, 38, 0), (40, 7, 3, 30, 1),
                                         (23, 8, 2, 24, 2), (10, 8, 2, 25, 1))):
        crystal(g, x, z, r, h, roles[i % 3] if i != 0 else base, lean=0)
        # lift each spire onto the wall: fill column under it
    for role in set(roles):
        m = g.is_(role)
        g.paint(g.exposed_top() & m, lt(role))
        speckle_light(g, m, role, 0.08, seed=7)
    g.paint(g.is_(CREAM) & g.exposed_top(), lt(CREAM))
