"""Storm observatory hero: a round banded tower with a balcony ring, lancet windows, a domed roof slit open to a long telescope
barrel and a lightning rod with a glowing tip (one Neon part). About 32 x 44 x 32 studs. Variants A cloud-grey dome, B metal
dome, C yellow trim. Front is -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

# exempt-span: hero set-piece, S-tier detail needed at eye level
META = {
    "name": "St_Observatory", "category": "building", "tags": ["exempt-span", "building", "storm", "solid", "landmark"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (64, 96, 64), "budget": 6000,
    "variants": {"A": {"dome": "cloud_grey", "trim": "trim"}, "B": {"dome": "metal", "trim": "metal.light"}, "C": {"dome": "cloud", "trim": "accent"}},
}


def build(g, ctx):
    p = ctx.params
    cx = cz = 32
    g.chamfer_box(2, 0, 2, 62, 4, 62, "rock", corner=14)
    for y in range(4, 54):
        r = int(round(22 - 5 * (y - 4) / 50))
        g.chamfer_box(cx - r, y, cz - r, cx + r, y + 1, cz + r, "stone", corner=max(3, r // 2))
    g.paint(g.is_("stone") & (g.Y % 8 == 0), "rock.light")
    g.paint(g.is_("stone") & (g.Y % 8 == 4), "stone.light")
    g.chamfer_box(cx - 22, 30, cz - 22, cx + 22, 32, cz + 22, p["trim"], corner=10)            # balcony ring
    g.box(cx - 21, 32, cz - 21, cx + 21, 33, cz + 21, None)
    g.chamfer_box(cx - 19, 32, cz - 19, cx + 19, 36, cz + 19, "stone", corner=8)
    for (x, y) in ((cx - 3, 12), (cx - 3, 40)):
        g.box(x, y, cz - 22, x + 6, y + 8, cz - 20, "window"); g.box(x + 1, y + 8, cz - 22, x + 5, y + 10, cz - 20, "window")
    g.box(cx - 5, 4, cz - 23, cx + 5, 14, cz - 19, None); g.box(cx - 3, 14, cz - 23, cx + 3, 16, cz - 19, None)
    for y in range(54, 76):                                                 # dome
        u = (y - 54) / 22.0
        r = int(round(18 * np.sqrt(max(0.0, 1 - u * u))))
        if r < 2:
            break
        g.chamfer_box(cx - r, y, cz - r, cx + r, y + 1, cz + r, p["dome"] if (y // 3) % 2 else p["dome"] + ".light" if p["dome"] != "metal" else "metal.light", corner=max(2, r // 2))
    g.box(cx - 5, 58, cz - 22, cx + 5, 76, cz, None)                        # slit
    g.box(cx - 4, 58, cz - 14, cx + 4, 59, cz - 4, "metal.shade")
    for i in range(22):                                                     # telescope barrel
        g.box(cx - 3, 60 + i // 2, cz - 10 - i, cx + 3, 66 + i // 2, cz - 9 - i, "metal" if i % 6 else "metal.light") if cz - 10 - i >= 0 else None
    g.box(cx - 4, 59, cz - 8, cx + 4, 68, cz - 2, "metal.shade")
    pole(g, cx + 10, cz + 8, 72, 94, w=2, role="metal"); g.box(cx + 10, 94, cz + 8, cx + 12, 98, cz + 10, "glow")
    g.chamfer_box(cx - 6, 4, cz - 28, cx + 6, 6, cz - 20, "stone.light", corner=1)
    slate_skin(g, drip=1)
