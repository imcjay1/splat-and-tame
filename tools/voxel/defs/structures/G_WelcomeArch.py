"""G_WelcomeArch_A / B: small stage-entry arch, 16 x 4 x 19 studs. 10 stud passage. A = timber posts and a curved top beam,
B = stone posts and a stone ring. A blank banner plate (flush with the front -Z face) sits on the crown for a SurfaceGui
(stage name); bunting is painted on the ring. Lanterns on the post tops (Neon cores). Smaller than G_GateArch, no pane.
Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "G_WelcomeArch",
    "category": "gate",
    "tags": ["gate", "welcome", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 40, 8),
    "budget": 1500,
    "variants": {"A": {}, "B": {}},
    "sockets": {"bannerFront": {"face": "Front", "sizeStuds": [10, 2.5], "centreStuds": [0, 16.75, -1.5],
                                "note": "blank plate flush with the front bounding face; SurfaceGui Face = Front"},
                "passage": {"widthStuds": 10, "heightStuds": 14}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    B = ctx.params["variant"] == "B"
    cx = W // 2
    post = "stone" if B else "wood"
    PL, PR, SPR, RISE = 6, 26, 24, 6
    g.chamfer_box(0, 0, 0, PL, 3, D, "stone", corner=1)
    g.chamfer_box(1 if B else 1, 3, 1, PL - 0, SPR, D - 1, post, corner=1 if B else 0)
    g.chamfer_box(0, SPR, 0, PL, SPR + 1, D, post + (".light" if B else ".light"), corner=1)
    g.mirror_x()
    g.box(0, SPR + 1, 0, W, 31, D, post)
    prof = stepped_arch_profile((PR - PL) // 2, RISE)
    for i, hw in enumerate(prof):
        g.box(cx - hw, SPR + i, 0, cx + hw, SPR + i + 1, D, None)
    g.box(PL, SPR, 0, PR, SPR + 1, D, None) if False else None
    # clip the block to a rounded crown: remove above a shallow curve
    for x in range(W):
        h = 27 + int(round(4 * np.sqrt(max(0.0, 1 - ((x + 0.5 - cx) / 16.0) ** 2))))
        g.box(x, h, 0, x + 1, 31, D, None)
    # banner plate on the crown (front), posts of the banner
    g.box(8, 31, 0, 24, 37, 2, "bark")
    g.box(9, 32, 0, 23, 36, 1, "trim")
    for (x, y) in ((9, 32), (22, 32), (9, 35), (22, 35)):
        g.set(x, y, 0, "gold")
    g.box(8, 30, 0, 24, 31, 3, "bark.light")
    # paint
    p = g.is_(post) | g.is_(post + ".light") | g.is_(post + ".shade")
    if B:
        ashlar(g, g.is_("stone"), course=3, lens=(4, 6, 3), seed=14, joint_chance=0.4)
        for yy in (3, SPR):
            pass
    else:
        boards_y(g, g.is_("wood") & (g.Y < SPR) & (g.Y >= 3), width=2, seed=6, grain=0.05)
        crown = g.is_("wood") & (g.Y >= SPR)
        g.paint(crown & ((g.X // 3) % 2 == 0), "wood.light")
        g.paint(crown & ((g.X // 3) % 2 == 1), "wood")
    g.paint(g.is_("stone") & (g.Y < 3), "stone.shade")
    # bunting: triangles painted on the ring front, 3 voxel pennants
    colors = ["flower_a", "trim", "flower_b", "accent"]
    for i, x in enumerate(range(PL + 1, PR - 2, 3)):
        yb = 31 if False else None
    ringf = g.is_any("wood", "wood.light", "stone", "stone.light") & (g.Z == 0) & (g.Y > SPR) & (g.Y < 30)
    for i, x in enumerate(range(PL - 1, PR + 1, 3)):
        top = 27 + int(round(4 * np.sqrt(max(0.0, 1 - ((x + 1.0 - cx) / 16.0) ** 2)))) - 1
        for k, w in enumerate((3, 2, 1)):
            for xx in range(x, x + w):
                g.set(xx, top - k - 0, 0, colors[i % 4]) if 0 <= top - k else None
    lantern(g, 1, SPR + 1, 2, size=2) if False else None
    for xl in (2, W - 4):
        g.box(xl, SPR + 1, 3, xl + 2, SPR + 2, 5, "metal") if False else None
        lantern(g, xl, SPR + 1, 3, size=2)
    if not B:
        moss(g, g.is_any("wood", "stone") & (g.Y < 3), role="grass", chance=0.35, seed=3)
