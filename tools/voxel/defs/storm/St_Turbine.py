"""Wind turbine set-piece: a stocky banded tower with metal bands and rivets on a slate plinth, a nacelle, a gold hub and
three thick tapered blades. About 32 x 50 x 18 studs. Variants A yellow tips, B teal tips. Front is -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

# exempt-span: hero set-piece, S-tier detail needed at eye level
META = {
    "name": "St_Turbine", "category": "building", "tags": ["exempt-span", "building", "landmark", "solid", "storm"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (72, 104, 40), "budget": 6000,
    "variants": {"A": {"tip": "accent", "hub": "gold"}, "B": {"tip": "leaf_alt", "hub": "glow"}},
}


def blade2(g, cx, cy, z, ang, length, tip):
    """Thick tapered blade: 12 voxels wide at the root down to 5 at the tip, 4 deep, light leading edge, banded tip."""
    c, s = np.cos(ang), np.sin(ang)
    for t in range(5, length):
        u = t / length
        w_ = max(5, int(round(12 - 7 * u)))
        x, y = int(round(cx + c * t)), int(round(cy + s * t))
        r = tip if t > length - 8 else ("snow" if (t // 4) % 2 else "trim")
        g.chamfer_box(x - w_ // 2, y - w_ // 2, z, x - w_ // 2 + w_, y - w_ // 2 + w_, z + 4, r, corner=1)


def build(g, ctx):
    p = ctx.params
    cx, cz = 36, 22
    plinth(g, cx, cz, 13, 12, 4, "rock", seed=1, th=2)
    g.chamfer_box(cx - 11, 4, cz - 11, cx + 11, 8, cz + 11, "stone", corner=4)
    g.chamfer_box(cx - 12, 8, cz - 12, cx + 12, 9, cz + 12, "metal", corner=4)
    for y in range(9, 58):
        t = (y - 9) / 49
        hw = int(round(10 - 3 * t))
        r = "snow" if (y // 10) % 2 == 0 else "trim"
        if y >= 49:
            r = p["tip"] if p["tip"] == "accent" else "leaf"
        g.chamfer_box(cx - hw, y, cz - hw, cx + hw, y + 1, cz + hw, r, corner=max(2, hw // 2))
        if y % 10 == 9 and y < 49:
            g.chamfer_box(cx - hw - 1, y, cz - hw - 1, cx + hw + 1, y + 1, cz + hw + 1, "metal", corner=max(2, hw // 2))
            for rx in range(-hw + 1, hw, 3):
                g.set(cx + rx, y, cz - hw - 2, "metal.light")
    g.box(cx - 3, 9, cz - 10, cx + 3, 21, cz - 9, "roof.shade"); g.box(cx - 4, 21, cz - 11, cx + 4, 22, cz - 9, "metal")
    g.box(cx - 3, 8, cz - 11, cx + 3, 9, cz - 10, "metal"); g.box(cx + 1, 14, cz - 11, cx + 2, 16, cz - 10, "gold")
    g.box(cx - 2, 30, cz - 9, cx + 2, 36, cz - 8, "window"); g.box(cx - 3, 29, cz - 9, cx + 3, 30, cz - 8, "metal"); g.box(cx - 3, 36, cz - 9, cx + 3, 37, cz - 8, "metal")
    g.chamfer_box(cx - 6, 58, cz - 7, cx + 6, 68, cz + 11, "trim", corner=3)
    g.chamfer_box(cx - 5, 68, cz - 6, cx + 5, 69, cz + 10, "snow", corner=2)
    g.box(cx - 6, 62, cz - 7, cx + 6, 63, cz + 11, "metal")
    g.chamfer_box(cx - 6, 58, cz - 14, cx + 6, 68, cz - 7, p["hub"] if p["hub"] != "glow" else "gold", corner=3)
    g.chamfer_box(cx - 4, 60, cz - 16, cx + 4, 66, cz - 14, "metal", corner=2)
    g.box(cx - 1, 62, cz - 17, cx + 1, 64, cz - 16, "glow" if p["hub"] == "glow" else "gold")
    hubx, huby = cx, 63
    for k in range(3):
        blade2(g, hubx, huby, cz - 13, 1.5708 + k * 2.0944, 34, p["tip"])
    g.paint(g.solid & (g.Y < 4) & g.is_("rock"), "rock.shade")
    g.grass_cap("grass", depth=1, drip=1, under=("rock",))
