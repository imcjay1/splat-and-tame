"""S_Leg_<Island>: a leg of an island's name sign, from the top of a portal's pillar up to the sign (14 studs)."""
from _sign import finish

P = {"Meadow": "meadow_a", "Candy": "candy_a", "Crystal": "crystal_a", "Storm": "storm_a"}
META = {"name": "S_Leg", "size": (6, 28, 6), "budget": 420, "tags": ["sign", "exempt-span", "floating"], "collision": "none",
        "variants": {k: {"meta": {"palettes": [p]}} for k, p in P.items()}}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Meadow":
        g.box(1, 0, 1, 5, 28, 5, "bark"); g.box(1, 0, 1, 2, 28, 2, "bark.light")
        for y in range(2, 26, 8):  # a creeper going round it
            for k, (a, b, c, d) in enumerate(((0, 0, 3, 1), (3, 0, 6, 1), (5, 1, 6, 5), (0, 5, 6, 6))):
                g.box(a, y + k, b, c, y + k + 2, d, "leaf.light" if k % 2 else "jelly_lime")
    elif v == "Candy":
        for y in range(28):
            g.box(1, y, 1, 5, y + 1, 5, "jelly" if (y // 3) % 2 else "snow")
        g.box(0, 0, 0, 6, 2, 6, "accent2")
    elif v == "Crystal":
        for y in range(28):
            o = 0 if y < 8 or y > 22 else 1
            g.box(o, y, o, 6 - o, y + 1, 6 - o, "glass" if (y // 5) % 2 else "cloth")
            g.box(o, y, o, o + 2, y + 1, o + 1, "snow")
    else:
        g.box(1, 0, 1, 5, 28, 5, "metal"); g.box(1, 0, 1, 2, 28, 2, "metal.light")
        for y in (0, 9, 18, 26):
            g.box(0, y, 0, 6, y + 2, 6, "roof"); g.box(2, y, 0, 4, y + 1, 1, "accent")
    finish(g)
