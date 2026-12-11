#!/usr/bin/env python3
"""Contact sheet for the terrain and sky kit: composed test scenes (3x3 ground patch, cliff rings with corners, rim
island, paths, pond and stream, underside stack, massif, sky) plus a catalogue of every KitId (variant A).

  python3 tools/voxel/defs/terrain/_contact.py meadow              # assets/kit/previews/contact_terrain_v4.png
  python3 tools/voxel/defs/terrain/_contact.py storm --out assets/kit/previews/contact_terrain_v4_storm.png
"""
import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import _scene  # noqa: E402
from PIL import Image, ImageDraw, ImageFont  # noqa: E402
from voxkit import kit  # noqa: E402

REPO = kit.REPO
S = 16


def cell(cx, cz, y=0, s=S):
    return (s * cx + s / 2, y, s * cz + s / 2)


def ground(cx0, cx1, cz0, cz1, y, skip=()):
    out, k = [], 0
    for cx in range(cx0, cx1):
        for cz in range(cz0, cz1):
            if (cx, cz) in skip:
                continue
            out.append((f"T_Ground_Flat_{'ABCDEFGH'[(cx * 3 + cz * 5 + k * 3) % 8]}", cell(cx, cz, y), 0))
            k += 1
    return out


def p_ground():
    items = ground(0, 3, 0, 3, 0)
    for i in range(4):
        items.append((f"T_GapFill_8_{'AB'[i % 2]}", (52, 0, 8 + 16 * i - 8), 0))
    return items, dict(label="ground: 3x3 flat tiles A-H mixed (patches, flowers, hummocks), GapFill strip")


def p_cliff_ring(H=16):
    items = []
    top = H - 4
    for cx in range(2):
        for cz in range(2):
            items.append((f"T_Ground_Flat_{'ABCD'[cx * 2 + cz]}", (6 + 8 + 16 * cx + 8 - 8, top, 6 + 8 + 16 * cz), 0))
    items = [(a, (6 + 8 + 16 * (i // 2), top, 6 + 8 + 16 * (i % 2)), y) for i, (a, _, y) in enumerate(items)]
    L = 44
    v = lambda k: "AB"[k % 2]  # noqa: E731
    items.append((f"T_Cliff_CornerOut_H{H}_A", (3, 0, 3), 0))
    items.append((f"T_Cliff_CornerOut_H{H}_B", (L - 3, 0, 3), 270))
    items.append((f"T_Cliff_CornerOut_H{H}_A", (L - 3, 0, L - 3), 180))
    items.append((f"T_Cliff_CornerOut_H{H}_B", (3, 0, L - 3), 90))
    for i in range(2):
        items.append((f"T_Cliff_Straight_H{H}_{v(i)}", (14 + 16 * i, 0, 3), 0))
        items.append((f"T_Cliff_Straight_H{H}_{v(i + 1)}", (L - 3, 0, 14 + 16 * i), 270))
        items.append((f"T_Cliff_Straight_H{H}_{v(i)}", (30 - 16 * i, 0, L - 3), 180))
        items.append((f"T_Cliff_Straight_H{H}_{v(i + 1)}", (3, 0, 30 - 16 * i), 90))
    return items, dict(label=f"cliff ring H{H}: outer corners and straights join")


def p_cliff_notch(H=24):
    top = H - 4
    items = [("T_Ground_Flat_A", (14, top, 14), 0), ("T_Ground_Flat_B", (14, top, 30), 0), ("T_Ground_Flat_C", (30, top, 30), 0)]
    v = lambda k: "AB"[k % 2]  # noqa: E731
    P = f"T_Cliff_%s_H{H}_"
    items += [(P % "CornerOut" + "A", (3, 0, 3), 0), (P % "CornerOut" + "B", (25, 0, 3), 270),
              (P % "CornerIn" + "A", (30, 0, 14), 0),
              (P % "CornerOut" + "A", (41, 0, 19), 270), (P % "CornerOut" + "B", (41, 0, 41), 180),
              (P % "CornerOut" + "A", (3, 0, 41), 90), (P % "Straight" + "A", (14, 0, 3), 0),
              (P % "Straight" + "B", (41, 0, 30), 270), (P % "Straight" + "A", (3, 0, 14), 90),
              (P % "Straight" + "B", (3, 0, 30), 90), (P % "Straight" + "A", (14, 0, 41), 180),
              (P % "Straight" + "B", (30, 0, 41), 180)]
    return items, dict(label=f"cliff H{H}: ring with an inner corner (notch)", az=50)


def p_rim():
    top = 14
    E = "T_Ground_Edge_"
    items = [(E + "CornerOut_A", cell(0, 0), 0), (E + "Straight_D", cell(1, 0), 0), (E + "CornerOut_B", cell(2, 0), 270),
             (E + "Straight_B", cell(0, 1), 90), (E + "CornerIn_A", cell(2, 1), 0), (E + "CornerOut_A", cell(3, 1), 270),
             (E + "Straight_C", cell(0, 2), 90), (E + "Straight_A", cell(3, 2), 270),
             (E + "CornerOut_B", cell(0, 3), 90), (E + "Straight_F", cell(1, 3), 180), (E + "Straight_E", cell(2, 3), 180),
             (E + "CornerOut_A", cell(3, 3), 180)]
    for c in ((1, 1), (1, 2), (2, 2)):
        items.append((f"T_Ground_Flat_{'ABC'[c[0] + c[1] - 2]}", cell(*c, y=top - 4), 0))
    return items, dict(label="rim island: edge, outer and inner corners, flats", az=215)


def p_paths():
    items = ground(0, 4, 0, 3, 0)
    items = [(a if "Flat_D" not in a else a, p, y) for a, p, y in items]
    items = [("T_Ground_Flat_D", p, y) for a, p, y in items]  # relief-free ground under overlays
    P = 4.0
    pl = [("T_Path_End_A", (0, 1), 270), ("T_Path_Straight_B", (1, 1), 90), ("T_Path_Cross_A", (2, 1), 0),
          ("T_Path_Corner_A", (3, 1), 90), ("T_Path_Tee_B", (2, 0), 0), ("T_Path_Straight_A", (3, 0), 0),
          ("T_Path_End_B", (2, 2), 0)]
    items += [(n, cell(cx, cz, P), yaw) for n, (cx, cz), yaw in pl]
    return items, dict(label="paths: end, straight, cross, corner, tee (A cobbles, B flagstones)")


def p_water():
    items = ground(0, 7, 0, 3, 0, skip={(c, z) for c in range(3) for z in range(3)} | {(4, z) for z in range(3)})
    W = "T_Water_Pool_"
    pool = [(W + "Corner_A", (0, 0), 0), (W + "Edge_A", (1, 0), 0), (W + "Corner_B", (2, 0), 270),
            (W + "Edge_B", (0, 1), 90), (W + "Centre_A", (1, 1), 0), (W + "Edge_A", (2, 1), 270),
            (W + "Corner_A", (0, 2), 90), (W + "Edge_B", (1, 2), 180), (W + "Corner_B", (2, 2), 180)]
    items += [(n, cell(*c), yaw) for n, c, yaw in pool]
    st = [("T_Stream_Straight_A", (4, 0), 0), ("T_Stream_Straight_B", (4, 1), 0), ("T_Stream_Bend_A", (4, 2), 0),
          ("T_Stream_Straight_A", (5, 2), 90)]
    # bend N,E: joins up (N) and right (E)
    items += [(n, cell(*c), yaw) for n, c, yaw in st]
    return items, dict(label="water: pond ring (edge, corner, centre) and a stream bend", az=215)


def p_underside():
    items = [("T_Ground_Edge_Straight_A", cell(0, 0), 0), ("T_Ground_Edge_Straight_B", cell(1, 0), 0),
             ("T_Ground_Flat_A", cell(0, 1, y=10), 0), ("T_Ground_Flat_B", cell(1, 1, y=10), 0),
             ("T_Ground_Flat_C", cell(0, 2, y=10), 0), ("T_Ground_Flat_D", cell(1, 2, y=10), 0)]
    items = [(a, (p[0], p[1] + 0, p[2]), y) for a, p, y in items]
    items.append(("T_Underside_Chunk_32_H24_B", (16, -24, 8 + 8 + 16), 0))   # lip + 8 inset
    items.append(("T_Underside_Chunk_32_H48_C", (16, -24 - 48 + 24, 8 + 8 + 16 + 32), 0))
    items.append(("T_Underside_Tip_A", (16, -24 - 24 + 0 - 40, 8 + 8 + 16 + 32), 0))
    return items, dict(label="underside: rim chunk inset 8, deeper chunk, tip", az=215, el=15)


def p_massif():
    cls = [["A", "B", "A"], ["B", "C", "D"], ["A", "D", "B"]]
    items = []
    for cx in range(3):
        for cz in range(3):
            items.append((f"T_Massif_Block_32_{cls[cz][cx]}", (32 * cx + 16, 0, 32 * cz + 16), 0))
    return items, dict(label="massif: 3x3 blocks (C, D higher class in the middle)")


def p_misc():
    items = ground(0, 5, 0, 2, 0)
    items = [(a, p, y) for a, p, y in items]
    items += [("T_Ramp_Stairs_H5_A", (8, 4, 8 - 0), 0)]  # placeholder, replaced below
    items = ground(0, 6, 0, 2, 0)
    items = [("T_Ground_Flat_A", (8 + 16 * i, 0, 8), 0) for i in range(6)]
    items += [("T_Ramp_Stairs_H5_A", (8, 4, 32), 0), ("T_Ramp_Stairs_H10_B", (40, 4, 40 - 4), 0),
              ("T_Ramp_Stairs_H15_A", (72, 4, 46 - 4), 0)]
    items += [("T_Terrace_Edge_Straight_A", (8 + 16 * i, 0, 80), 0) for i in range(2)]
    items += [("T_Terrace_CornerOut_A", (35, 0, 83), 0), ("T_Terrace_CornerIn_B", (56, 0, 88), 0)]
    items += [("T_Rim_Parapet_16_A", (8, 4, 104), 0), ("T_Rim_Parapet_16_B", (24, 4, 104), 0), ("T_Rim_Parapet_16_C", (40, 4, 104), 0)]
    return items, dict(label="stairs H5 H10 H15, terrace pieces, parapets", az=25)


def p_sky():
    items = [("K_Cloud_L_B", (0, 0, 0), 0), ("K_Cloud_M_C", (46, 8, -6), 20), ("K_Cloud_S_E", (-34, -6, 14), 0),
             ("K_Cloud_L_E", (36, -14, 40), 0), ("K_SkyRock_M_B", (-10, 20, 24), 0), ("K_SkyRock_S_C", (14, 24, -26), 0),
             ("K_SkyRock_S_A", (60, 18, 22), 0), ("K_Cloud_M_F", (-48, 14, 56), 0)]
    return items, dict(label="sky: clouds S/M/L and sky rocks", az=20, el=20)


def stack(cx, cz, n, tone="A"):
    """n ground tiles stacked (a plain earth block n x 4 studs high) with the top one a lawn variant."""
    return [(f"T_Ground_Flat_{tone if i == n - 1 else 'D'}", cell(cx, cz, y=4 * i), 0) for i in range(n)]


def p_slopes():
    items = []
    # hill of 1:4 slopes (rise 4): centre plateau, four straights turned toward it, four hill corners
    for cx in range(3):
        for cz in range(3):
            if (cx, cz) == (1, 1):
                items += stack(1, 1, 2, "C")
    items += [("T_Slope_1in4_A", cell(1, 0), 0), ("T_Slope_1in4_B", cell(1, 2), 180),
              ("T_Slope_1in4_B", cell(0, 1), 90), ("T_Slope_1in4_A", cell(2, 1), 270),
              ("T_Slope_1in4_CornerOut_A", cell(0, 0), 0), ("T_Slope_1in4_CornerOut_B", cell(2, 0), 270),
              ("T_Slope_1in4_CornerOut_A", cell(2, 2), 180), ("T_Slope_1in4_CornerOut_B", cell(0, 2), 90)]
    # a valley corner of 1:2 slopes (rise 8): plateau of three blocks, two straights and the inner corner
    ox = 4
    for (cx, cz) in ((6, 1), (5, 2), (6, 2)):
        items += stack(cx, cz, 3, "E")
    items += [("T_Slope_1in2_CornerIn_A", cell(5, 1), 0), ("T_Slope_1in2_A", cell(4, 1), 0), ("T_Slope_1in2_B", cell(5, 0), 90)]
    items += [("T_Ground_Flat_B", cell(4, 0), 0), ("T_Ground_Flat_F", cell(6, 0), 0), ("T_Ground_Flat_G", cell(4, 2), 0)]
    return items, dict(label="slopes: 1:4 hill with corners, 1:2 valley corner", az=35, el=30)


def p_cave_arch():
    items = [("T_Ground_Flat_A", cell(i, 1, y=0), 0) for i in range(3)]
    items += [("T_Cliff_Straight_H16_A", cell(0, 0), 0), ("T_Cliff_CaveMouth_H16_A", cell(1, 0), 0),
              ("T_Cliff_Straight_H16_B", cell(2, 0), 0), ("T_Cliff_CaveMouth_H16_B", cell(3, 0), 0)]
    items += [("T_Arch_Bridge_Rock_A", (96, 0, 40), 0), ("T_Arch_Bridge_Rock_B", (96, 0, 72), 0)]
    items += [("T_Islet_Step_S_A", (20, 10, 70), 0), ("T_Islet_Step_S_C", (44, 16, 82), 0), ("T_Islet_Step_M_B", (24, 20, 100), 0),
              ("T_Islet_Step_M_D", (58, 26, 108), 0)]
    return items, dict(label="cave mouths in H16 cliff, rock arch bridge, stepping islets", az=32, el=24)


def wall_ring(prefix, kinds, H, ox, oy, oz, tile=None, inner=False):
    """32 x 32 stud ring of one straight per side and four outer corners (8 x 8), face outwards, with a 32 stud ground tile
    on top. kinds = (straight, outer) asset prefixes; ox, oz offset the ring."""
    st, out = kinds
    items = [(out + "A", (ox + 4, oy, oz + 4), 0), (out + "B", (ox + 28, oy, oz + 4), 270),
             (out + "A", (ox + 28, oy, oz + 28), 180), (out + "B", (ox + 4, oy, oz + 28), 90),
             (st + "A", (ox + 16, oy, oz + 4), 0), (st + "B", (ox + 16, oy, oz + 28), 180),
             (st + "B", (ox + 4, oy, oz + 16), 90), (st + "A", (ox + 28, oy, oz + 16), 270)]
    if inner:  # terrace banks are 8 deep, so only the 16 stud middle is level ground
        items += [(tile.replace("_32", ""), (ox + 16, oy + H - 4, oz + 16), 0)]
    else:
        items += [(tile or "T_Ground_Flat_32_A", (ox + 16, oy + H - 4, oz + 16), 0)]
    return items


def p_tall():
    items = wall_ring("", ("T_Cliff_Straight_H32_", "T_Cliff_CornerOut_H32_"), 32, 0, 0, 0)
    items += wall_ring("", ("T_Cliff_Straight_H48_", "T_Cliff_CornerOut_H48_"), 48, 44, 0, 0, tile="T_Ground_Flat_32_B")
    return items, dict(label="tall cliffs: H32 ring and H48 ring (single pieces, strata, ledges, moss)", az=38, el=26)


def p_terraces():
    items = wall_ring("", ("T_Terrace8_Edge_Straight_", "T_Terrace8_CornerOut_"), 8, 0, 0, 0, tile="T_Ground_Flat_32_C")
    items[4] = ("T_Waterfall_Lip_H8_A", (16, 0, 4), 0)
    items += wall_ring("", ("T_Terrace12_Edge_Straight_", "T_Terrace12_CornerOut_"), 12, 40, 0, 0, tile="T_Ground_Flat_32_E")
    items[13] = ("T_Waterfall_Lip_H12_B", (56, 0, 4), 0)
    return items, dict(label="terraces +8 and +12: irregular setbacks and grass lips, waterfall lip on each front", az=34, el=30)


def p_ground32():
    items = []
    for i in range(3):
        for j in range(3):
            items.append((f"T_Ground_Flat_32_{'ABCDEF'[(i * 2 + j * 3 + 1) % 6]}", (32 * i + 16, 0, 32 * j + 16), 0))
    return items, dict(label="ground 32: 3x3 patch of variants A-F", az=35, el=38)


def p_shell():
    items = []
    for i, v in enumerate("ABBA"):
        items.append((f"T_Massif_Mass_64_{v}", (32 + 64 * (i % 2), 0, 32 + 64 * (i // 2)), 0))
    for i, v in enumerate("ABCD"):
        items.append((f"T_Underside_Chunk_64_H96_{v}", (32 + 64 * (i % 2), -96, 32 + 64 * (i // 2)), 0))
    items.append(("T_Underside_Keel_A", (64, -196, 64), 0))
    return items, dict(label="island shell: four 64-stud masses over four underside chunks (H96) and the centre keel", az=30, el=12)


def p_mass96():
    items = [(f"T_Massif_Mass_96_{v}", (48 + 96 * (i % 2), 0, 48 + 96 * (i // 2)), 0) for i, v in enumerate("ABBA")]
    items += [("T_Underside_Chunk_96_H144_A", (48, -144, 48), 0), ("T_Underside_Chunk_96_H48_B", (144, -48, 48), 0)]
    return items, dict(label="mass 96 (A B B A) over underside chunks 96 at depth 144 and 48", az=32, el=14)


def p_bridge_pool():
    items = [("T_Ground_Flat_A", cell(i, 0), 0) for i in range(3)]
    items += [("T_Stream_Straight_A", cell(1, 1), 0), ("T_Stream_End_Pool_A", cell(1, 2), 0),
              ("T_Water_Pool_Edge_A", cell(0, 2), 0), ("T_Water_Pool_Edge_B", cell(2, 2), 0)]
    items += [("T_Water_Pool_Centre_A", cell(i, 3), 0) for i in range(3)]
    items += [("T_Islet_Step_M_A", (92, -1, 16), 0), ("T_Islet_Step_M_C", (140, -1, 16), 0),
              ("T_Bridge_Rope_32_A", (116, 0, 16), 0), ("T_Bridge_Rope_32_B", (116, 0, 48), 0),
              ("T_Islet_Step_M_B", (92, -1, 48), 0), ("T_Islet_Step_M_D", (140, -1, 48), 0)]
    return items, dict(label="stream end into a pool; rope bridges between stepping islets", az=32, el=28)


def p_caps():
    items = [("T_Ground_Flat_A", cell(i, 0), 0) for i in range(6)]
    items += [("T_Slope_1in2_C", cell(0, 1), 0), ("T_Slope_1in2_A", cell(1, 1), 0), ("T_Slope_1in2_D", cell(2, 1), 0),
              ("T_Slope_1in2_E", cell(4, 1), 0), ("T_Slope_1in4_C", cell(5, 1), 0)]
    for cx in (0, 1, 2, 4):
        items += stack(cx, 2, 3, "E")
    items += stack(5, 2, 2, "F")
    return items, dict(label="slope end caps: C (cap -X), A runs, D (cap +X), E (both)", az=24, el=26)


def p_wide_falls():
    items = [("T_Waterfall_Wide_H16_A", (8, 0, 4), 0), ("T_Waterfall_Wide_H32_A", (32, 0, 4), 0),
             ("T_Waterfall_Wide_H48_B", (56, 0, 4), 0), ("T_Waterfall_Lip_H8_A", (80, 0, 4), 0),
             ("T_Waterfall_Wide_Lip_A", (96, 0, 4), 0), ("T_Waterfall_8x32_A", (112, 0, 4), 0)]
    return items, dict(label="wide falls H16, H32, H48, the wide lip, the 8-stud lip and the old 8-stud fall for scale", az=22, el=20)


def p_long_cliff():
    items = []
    for z, H, dep, v in ((4, 48, 8, "C"), (24, 24, 6, "B")):
        items += [(f"T_Cliff_Straight_H{H}_A", (8, 0, z), 0), (f"T_Cliff_Straight_64_H{H}_{v}", (48, 0, z), 0),
                  (f"T_Cliff_Straight_H{H}_B", (88, 0, z), 0)]
    return items, dict(label="64-wide cliffs (H48 front, H24 behind) between 16-wide straights", az=28, el=24)


PANELS = [p_caps, p_wide_falls, p_long_cliff, p_tall, p_terraces, p_ground32, p_shell, p_mass96, p_bridge_pool, p_ground, p_cliff_ring, p_rim, p_underside, p_massif, p_slopes, p_cave_arch, p_water]


def catalogue(pal, cell_px=320, cols=8):
    ents = []
    ed = os.path.join(kit.KIT, "entries")
    fams = {}
    for fn in sorted(os.listdir(ed)):
        if not (fn.startswith("T_") or fn.startswith("K_")):
            continue
        e = json.load(open(os.path.join(ed, fn)))
        fam = e["name"].rsplit("_", 1)[0] if e.get("variant") else e["name"]
        fams.setdefault(fam, []).append(e)
    items = []
    for fam, es in fams.items():
        e = es[0]
        f = e["files"].get(f"preview:{pal}") or e["files"].get(f"preview:{e['palettes'][0]}")
        if not f or not os.path.exists(os.path.join(kit.REPO, f)):
            continue
        tr = [x["tris"] for x in es]
        sz = e["footprintStuds"]
        lab = f"{fam}  x{len(es)}  {min(tr)}-{max(tr)} tris  {sz[0]:g}x{sz[2]:g}x{sz[1]:g}"
        items.append((lab, Image.open(os.path.join(kit.REPO, f))))
    from voxkit import render
    return render.contact_sheet(items, cols=cols, cell=cell_px, title="")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("palette", nargs="?", default="meadow")
    ap.add_argument("--out", default=None)
    ap.add_argument("--size", type=int, default=900)
    ap.add_argument("--only", nargs="*", default=None)
    a = ap.parse_args()
    out = a.out or ("assets/kit/previews/contact_terrain_v4.png" if a.palette == "meadow" else f"assets/kit/previews/contact_terrain_v4_{a.palette}.png")
    panels = []
    for fn in PANELS:
        if a.only and fn.__name__ not in a.only:
            continue
        items, kw = fn()
        label = kw.pop("label")
        im = _scene.render_scene(items, a.palette, size=a.size, label=label, **kw)
        panels.append(im)
        print(fn.__name__, "done", flush=True)
    cols = 3
    rows = (len(panels) + cols - 1) // cols
    cat = catalogue(a.palette)
    W = max(cols * a.size, cat.width)
    sheet = Image.new("RGB", (W, 70 + rows * a.size + cat.height), (24, 22, 48))
    dr = ImageDraw.Draw(sheet)
    try:
        tf = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 34)
    except OSError:
        tf = ImageFont.load_default()
    dr.text((20, 16), f"Splat and Tame kit: terrain and sky v4 ({a.palette}). Test scenes, then every KitId (variant A; tris are the min-max over variants).", fill=(255, 255, 255), font=tf)
    for i, im in enumerate(panels):
        sheet.paste(im, ((i % cols) * a.size, 70 + (i // cols) * a.size))
    sheet.paste(cat, (0, 70 + rows * a.size))
    outp = os.path.join(REPO, out)
    sheet.save(outp, optimize=True)
    print("wrote", out, sheet.size)


if __name__ == "__main__":
    main()
