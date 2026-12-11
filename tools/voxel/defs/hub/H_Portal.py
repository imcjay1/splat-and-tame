"""H_Portal_Meadow / H_Portal_Candy: hub island portal arches, 24 x 6 x 29 studs. A wide stepped arch with a 10 stud
passage, a translucent portal pane (Glass part, the loader scripts its Transparency: dim until the island's stage 1 is
unlocked, then lit) and glow studs round the opening plus a crown gem (separate Neon part, tiny voxels only). A blank
nameplate on the spandrel (flush with the front -Z face) is for a SurfaceGui island name.
Meadow = mossy masonry pillars, ivy, topiary puffs and a flowered turf crown. Candy = striped candy-cane pillars and
arch, icing cap with drips and gumdrops. Walk through along Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_Portal",
    "category": "gate",
    "tags": ["portal", "hub", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (48, 58, 12),
    "budget": 3000,
    "variants": {"Meadow": {}, "Candy": {}, "Crystal": {}, "Storm": {}},
    "sockets": {
        "passage": {"widthStuds": 10, "heightStuds": 17, "axis": "Z"},
        "nameplateFront": {"face": "Front", "sizeStuds": [12, 3], "centreStuds": [0, 25, -3],
                           "note": "flush with the front bounding face; SurfaceGui Face = Front"},
        "portalPane": "H_Portal_<Island>_Water is the Glass pane; set Transparency 0.9 locked, 0.35 lit",
        "glowParts": "H_Portal_<Island>_Glow: tiny studs and gem; dim or recolour when locked",
    },
}

PL, PR, SPRING, RISE = 14, 34, 34, 12


def build(g, ctx):
    W, Hh, D = g.shape
    cx = W // 2
    var = ctx.params["variant"]
    candy = False
    if var != "Meadow":
        import _portals
        getattr(_portals, var.lower())(g, W, D)
        _finish(g, W, Hh, D, cx)
        return
    corner = 4 if candy else 2
    # plinth, shaft, capital (left), mirrored
    g.chamfer_box(0, 0, 0, PL, 4, D, "stone", corner=2)
    g.chamfer_box(1, 4, 1, PL - 0, 32, D - 1, "stone", corner=corner)
    g.chamfer_box(0, 32, 0, PL, 34, D, "stone", corner=1)
    g.box(PL, 0, 0, W - PL, 2, D, "stone")                              # floor slab through the passage
    g.mirror_x()
    # spandrel block and the stepped arch cut
    g.chamfer_box(0, SPRING, 0, W, 54, D, "stone", corner=3)
    prof = stepped_arch_profile((PR - PL) // 2, RISE)
    for i, hw in enumerate(prof):
        g.box(cx - hw, SPRING + i, 0, cx + hw, SPRING + i + 1, D, None)
    g.chamfer_box(6, 54, 1, W - 6, 56, D - 1, "stone", corner=2)
    stone = g.is_("stone")
    # ---- paint ----
    if not candy:
        ashlar(g, stone, course=3, lens=(5, 7, 6, 4), roles=("stone", "stone", "stone", "stone.light", "stone.light", "stone.shade"),
               seed=11, joint_chance=0.4)
        for xa, xb in ((1, 4), (PL - 3, PL), (W - PL, W - PL + 3), (W - 4, W - 1)):
            g.paint(stone & (g.X >= xa) & (g.X < xb) & ((g.Y // 3) % 2 == 0) & (g.Y > 4) & (g.Y < 32), "stone.light")
        g.paint(stone & (g.Y < 4), "stone.shade")
    else:
        # candy cane: diagonal stripes round the pillars and along the arch
        diag = ((g.X + g.Y * 1 + g.Z * 0) // 3) % 2
        g.paint(stone & (diag == 0), "trim")
        g.paint(stone & (diag == 1), "accent")
        g.paint(stone & (g.Y < 4), "roof.shade")
        g.paint(stone & (g.Y >= 32) & (g.Y < 34), "trim")
    # voussoir ring
    dxa = np.abs(g.X + 0.5 - cx)
    dya = np.maximum(g.Y + 0.5 - SPRING, 0.01)
    hw0 = (PR - PL) / 2.0
    ell = np.sqrt((dxa / hw0) ** 2 + (dya / RISE) ** 2)
    ang = np.degrees(np.arctan2(dya / RISE, dxa / hw0 + 1e-6))
    ring = stone & (g.Y >= SPRING - 2) & (ell > 0.99) & (ell < 1.0 + 4.0 / hw0)
    w = (ang // 10).astype(int)
    if candy:
        g.paint(ring & (w % 2 == 0), "roof.light")
        g.paint(ring & (w % 2 == 1), "trim")
    else:
        g.paint(ring & (w % 2 == 0), "stone.light")
        g.paint(ring & (w % 2 == 1), "stone.shade")
    # nameplate on the spandrel: blank cream panel with a dark frame, flush with the front face
    g.paint(region(g, 11, 47, 0, 37, 54, 1), "bark")
    g.paint(region(g, 12, 48, 0, 36, 53, 1), "trim")
    g.paint(region(g, 11, 47, 0, 37, 54, 1) & ((g.X == 11) | (g.X == 36)), "gold")
    # pane (Glass part): one voxel thick membrane filling the passage and arch, set mid-depth
    for y in range(2, SPRING):
        g.box(PL, y, 5, PR, y + 1, 6, "water")
    for i, hw in enumerate(prof):
        g.box(cx - hw, SPRING + i, 5, cx + hw, SPRING + i + 1, 6, "water")
    # glow studs along the inner edge of the opening (front and back faces), plus a crown gem
    for yy in range(8, SPRING - 1, 6):
        for xx in (PL - 1, PR):
            g.set(xx, yy, 0, "glow")
            g.set(xx, yy, D - 1, "glow")
    for i in range(0, RISE, 3):
        hw = prof[i]
        for s in (-1, 1):
            xx = cx + s * hw - (1 if s > 0 else 0) + (0 if s > 0 else 0)
            g.set(cx + s * hw - (0 if s < 0 else 1) + (-1 if s < 0 else 0), SPRING + i + 1, 0, "glow") if False else None
    g.box(cx - 1, SPRING + RISE + 1, 0, cx + 1, SPRING + RISE + 3, 1, "glow")
    g.box(cx - 1, SPRING + RISE + 1, D - 1, cx + 1, SPRING + RISE + 3, D, "glow")
    # ---- crowns ----
    if not candy:
        moss(g, g.is_any("stone", "stone.light", "stone.shade") & (g.Y < 14), role="grass", chance=0.2, seed=3)
        g.grass_cap("grass", depth=1, drip=2, drip_chance=0.5, light_chance=0.2, under=("stone", "stone.light", "stone.shade"))
        keep = g.Y >= 54
        g.paint(g.is_any("grass", "grass.light", "grass.shade") & ~keep & (g.Y < 53), "stone")
        # topiary puffs and flowers on the crown
        for px in (10, W - 10):
            g.ellipsoid(px, 61 - 4, D / 2, 5.5, 5.0, 4.5, "leaf", wobble=0.12, seed=21 + px)
        g.ellipsoid(cx, 59, D / 2, 4.0, 3.2, 3.8, "leaf", wobble=0.12, seed=29)
        lf = g.is_any("leaf") & (g.Y >= 54)
        g.paint(lf & (H(g, g.X, g.Y, g.Z, 31) > 0.82), "leaf.light")
        g.paint(lf & (H(g, g.X, g.Y, g.Z, 32) < 0.2), "leaf.shade")
        g.paint(lf & (H(g, g.X, g.Y, g.Z, 33) > 0.94), "flower_a")
        g.paint(lf & (H(g, g.X, g.Y, g.Z, 34) < 0.04), "flower_b")
        for z in (0, D - 1):                                               # ivy
            for x in range(3, W - 3, 3):
                if H(g, np.array([x]), np.array([z]), 0, 72)[0] < 0.35:
                    ln = 4 + int(H(g, np.array([x]), np.array([z]), 1, 73)[0] * 9)
                    top = 46 if abs(x - cx) < 11 else 52
                    for y in range(top, top - ln, -1):
                        if 0 <= y < Hh and g.data[x, y, z]:
                            g.set(x, y, z, "leaf" if (y + x) % 3 else "leaf.shade")
    else:
        g.grass_cap("grass", depth=2, drip=4, drip_chance=0.7, light_chance=0.15, under=("stone", "trim", "accent", "roof.light", "roof.shade"))
        g.paint(g.is_any("grass", "grass.light", "grass.shade") & (g.Y < 53) & (g.Y > 40), "accent")
        # gumdrops: stepped domes in the sweets colours
        for (px, role) in ((10, "flower_a"), (W - 10, "flower_b"), (cx, "leaf")):
            g.ellipsoid(px, 57.0, D / 2, 4.2, 3.4, 4.2, role)
            g.paint(g.is_(role) & (g.Y >= 56) & (H(g, g.X, g.Y, g.Z, 35) < 0.25), role + ".light")
        g.set(cx, 61, D // 2, "roof")                                       # cherry
        g.box(cx - 1, 60, D // 2 - 1, cx + 2, 62, D // 2 + 2, "roof")


def _finish(g, W, Hh, D, cx):
    """Glass pane and glow studs shared by the non-meadow shells."""
    prof = stepped_arch_profile((PR - PL) // 2, RISE)
    for y in range(2, SPRING):
        g.box(PL, y, 5, PR, y + 1, 6, "water")
    for i, hw in enumerate(prof):
        g.box(cx - hw, SPRING + i, 5, cx + hw, SPRING + i + 1, 6, "water")
    for yy in range(8, SPRING - 1, 6):
        for xx in (PL - 1, PR):
            g.set(xx, yy, 0, "glow")
            g.set(xx, yy, D - 1, "glow")
    g.box(cx - 1, SPRING + RISE + 1, 0, cx + 1, SPRING + RISE + 2, 1, "glow")
