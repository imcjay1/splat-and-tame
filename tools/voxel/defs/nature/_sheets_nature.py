"""Contact sheet (families, all variants side by side at one scale per cell, with a 2 x 5 stud player block) and the
grove composition test. Output: assets/kit/previews/contact_nature_v2*.png and grove_nature_v2*.png."""
from __future__ import annotations

import os

from PIL import Image, ImageDraw, ImageFont

import _scene_nature as sc
from voxkit import kit

OUT = os.path.join(kit.KIT, "previews")

FAMILIES = [  # (def, label)
    ("N_Tree_Puff_S", "Tree Puff S"), ("N_Tree_Puff_M", "Tree Puff M"), ("N_Tree_Puff_L", "Tree Puff L"),
    ("N_Tree_Blossom_M", "Tree Blossom M"), ("N_Tree_Blossom_L", "Tree Blossom L"), ("N_Tree_Fruit_M", "Tree Fruit M"),
    ("N_Tree_Oak_XL", "Tree Oak XL (T)"),
    ("N_Bush_S", "Bush S"), ("N_Bush_M", "Bush M"), ("N_Bush_L", "Bush L"),
    ("N_Hedge_Wall_8", "Hedge Wall 8"),
    ("N_Flower_Daisy", "Flower Daisy"), ("N_Flower_Tulip", "Flower Tulip"), ("N_Flower_Bell", "Flower Bell"),
    ("N_Flower_Spike", "Flower Spike"), ("N_Flowers_Patch", "Flowers Patch"), ("N_Flower_Cluster", "Flower Cluster"),
    ("N_Sunflower", "Sunflower"), ("N_GrassTuft", "Grass Tuft"), ("N_Fern", "Fern"),
    ("N_Reeds", "Reeds"), ("N_LilyPad", "Lily Pad"), ("N_Vine_Hang", "Vine Hang"),
    ("N_Mushroom_S", "Mushroom S"), ("N_Mushroom_L", "Mushroom L"), ("N_Mushroom_XL", "Mushroom XL (T)"),
    ("N_Rock_S", "Rock S"), ("N_Rock_M", "Rock M"), ("N_Rock_L", "Rock L"), ("N_Boulder_XL", "Boulder XL (T)"),
    ("N_Log", "Log"), ("N_Stump", "Stump"), ("N_HayBale", "Hay Bale"),
    ("N_TallGrass", "Tall Grass"),
    ("N_Tree_Willow", "Tree Willow"), ("N_Tree_Pine_S", "Tree Pine S"), ("N_Tree_Pine_M", "Tree Pine M"),
    ("N_Tree_Pine_L", "Tree Pine L"), ("N_Tree_Birch", "Tree Birch"), ("N_Tree_Dead", "Tree Dead"),
    ("N_Tree_PalmPuff", "Tree Palm Puff"), ("N_Wall_VineFlower", "Wall Vine Flower"),
    ("N_Clover_Patch", "Clover Patch"), ("N_Toadstool_Ring", "Toadstool Ring"), ("N_Leaves_Scatter", "Leaves Scatter"),
    ("N_Bramble_Berry", "Bramble Berry"), ("N_Hedge_Corner", "Hedge Corner"), ("N_Hedge_End", "Hedge End"),
    ("N_Rock_Arch", "Rock Arch"), ("N_Pebbles", "Pebbles"), ("N_Cattail_Cluster", "Cattail Cluster"),
    ("N_LilyPad_Cluster", "Lily Pad Cluster"),
    ("N_Sunflower_Giant", "Sunflower Giant (T)"), ("N_Root_Arch", "Root Arch (T)"), ("N_Root_Wall", "Root Wall (T)"),
    ("N_Root_Tunnel", "Root Tunnel (T)"),
]


def variants_of(d):
    return [a for a, _ in kit.expand(d)]


def family_cell(d, pal, size=(720, 520)):
    names = variants_of(d)
    items, x, maxh = [], 0.0, 0.0
    fp = []
    for n in names:
        res, atl, p = sc.load(n, pal)
        w = float(res.bounds_max[0] - res.bounds_min[0])
        dd = float(res.bounds_max[2] - res.bounds_min[2])
        items.append((n, pal, (x + w / 2, 0, 0), 0))
        x += w + max(1.2, w * 0.18)
        maxh = max(maxh, float(res.bounds_max[1]))
    fig = (x + 1.5, 0.0)
    # fit: compute scene extent by a dry call is costly; render with auto fit
    return sc.render_scene(items, size=size, figure=fig, pal=pal)


def label(img, text):
    d = ImageDraw.Draw(img)
    f = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 17)
    d.rectangle((0, 0, img.width, 28), fill=(24, 22, 48))
    d.text((8, 4), text, fill=(240, 236, 255), font=f)
    return img


def sheet(pal, out, only=None, cols=3):
    cells = []
    for d, lab in FAMILIES:
        if only and d not in only:
            continue
        names = variants_of(d)
        tr = []
        for n in names:
            res, _, _ = sc.load(n, pal)
            tr.append(res.tris)
        meta = kit.load_def(d).META
        W, H, D = meta["size"]({"h": 10, "variant": "A"}, 32) if callable(meta["size"]) else meta["size"]
        v = meta.get("voxel", 0.5)
        im = family_cell(d, pal)
        txt = f"{lab}  {len(names)} variants  {'/'.join(map(str, tr))} tris  {W * v:g}x{D * v:g} studs"
        cells.append(label(im, txt))
        print("cell", d, flush=True)
    cw, ch = cells[0].size
    rows = (len(cells) + cols - 1) // cols
    head = 56
    out_im = Image.new("RGB", (cw * cols, ch * rows + head), (24, 22, 48))
    dr = ImageDraw.Draw(out_im)
    tf = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 24)
    dr.text((14, 14), f"Splat and Tame nature kit v3 ({pal}): A / B / C variants left to right, grey block = 2 x 5 stud player", fill=(255, 255, 255), font=tf)
    for i, c in enumerate(cells):
        out_im.paste(c, ((i % cols) * cw, head + (i // cols) * ch))
    out_im.save(out, optimize=True)
    print("wrote", out)


def grove(pal, out):
    A = lambda n: n
    items = [
        ("N_Tree_Oak_XL_A", pal, (-34, 0, 30), 0),
        ("N_Tree_Puff_L_B", pal, (20, 0, 34), 90),
        ("N_Tree_Puff_L_C", pal, (-6, 0, 24), 180),
        ("N_Tree_Blossom_L_A", pal, (44, 0, 20), 0),
        ("N_Tree_Puff_M_A", pal, (-22, 0, 10), 90),
        ("N_Tree_Fruit_M_A", pal, (30, 0, 6), 270),
        ("N_Tree_Blossom_M_B", pal, (-44, 0, 8), 0),
        ("N_Tree_Puff_M_C", pal, (6, 0, 12), 0),
        ("N_Tree_Puff_S_A", pal, (-12, 0, -6), 0),
        ("N_Tree_Puff_S_C", pal, (36, 0, -14), 90),
        ("N_Bush_L_B", pal, (-30, 0, -10), 0),
        ("N_Bush_M_C", pal, (14, 0, -4), 0),
        ("N_Bush_M_A", pal, (-4, 0, 2), 90),
        ("N_Bush_S_B", pal, (24, 0, -10), 0),
        ("N_Hedge_Wall_8_A", pal, (-46, 0, -16), 90),
        ("N_Hedge_Wall_8_B", pal, (46, 0, -6), 90),
        ("N_Boulder_XL_A", pal, (-54, 0, 26), 0),
        ("N_Rock_L_B", pal, (52, 0, 34), 0),
        ("N_Rock_M_A", pal, (22, 0, -22), 0),
        ("N_Rock_S_C", pal, (-18, 0, -22), 0),
        ("N_Rock_S_B", pal, (-8, 0, -26), 90),
        ("N_Log_A", pal, (-26, 0, -22), 0),
        ("N_Stump_C", pal, (6, 0, -26), 0),
        ("N_Mushroom_L_A", pal, (-34, 0, -26), 0),
        ("N_Mushroom_S_B", pal, (-30, 0, -28), 0),
        ("N_Mushroom_S_A", pal, (-38, 0, -23), 90),
        ("N_Mushroom_XL_A", pal, (50, 0, 12), 0),
        ("N_Sunflower_A", pal, (12, 0, -20), 0),
        ("N_Sunflower_C", pal, (15, 0, -18), 90),
        ("N_Sunflower_B", pal, (18, 0, -21), 0),
        ("N_Flowers_Patch_A", pal, (-2, 0, -14), 0),
        ("N_Flowers_Patch_C", pal, (10, 0, -12), 90),
        ("N_Flower_Cluster_A", pal, (-14, 0, -14), 0),
        ("N_Flower_Cluster_B", pal, (34, 0, -24), 0),
        ("N_Flower_Spike_B", pal, (-22, 0, -6), 0),
        ("N_Flower_Tulip_B", pal, (-24, 0, -3), 0),
        ("N_Flower_Daisy_A", pal, (-20, 0, -2), 0),
        ("N_Flower_Bell_B", pal, (26, 0, -3), 0),
        ("N_GrassTuft_A", pal, (-8, 0, -10), 0),
        ("N_GrassTuft_B", pal, (4, 0, -8), 90),
        ("N_GrassTuft_C", pal, (30, 0, -18), 0),
        ("N_GrassTuft_B", pal, (-40, 0, -8), 0),
        ("N_GrassTuft_A", pal, (40, 0, -26), 90),
        ("N_Fern_A", pal, (-28, 0, 0), 0),
        ("N_HayBale_A", pal, (40, 0, 28), 0),
        ("N_Reeds_A", pal, (-12, 0, -34), 0),
        ("N_Reeds_B", pal, (-17, 0, -34), 90),
        ("N_Reeds_C", pal, (-6, 0, -35), 0),
        ("N_LilyPad_B", pal, (-10, 0.05, -41), 0),
        ("N_LilyPad_C", pal, (0, 0.05, -40), 0),
        ("N_LilyPad_A", pal, (-18, 0.05, -41), 0),
    ]
    shadows = [(-34, 30, 20, 17), (20, 34, 9, 8), (-6, 24, 9, 8), (44, 20, 9, 8), (-22, 10, 7, 6), (30, 6, 6, 6),
               (-44, 8, 7, 6), (6, 12, 7, 6), (-12, -6, 4, 4), (36, -14, 4, 4)]
    ground = (-62, -48, 62, 44, [("path", -62, -8.5, 62, -0.5, 0.25), ("water", -24, -46, 6, -32, 0.1)])
    img = sc.render_scene(items, size=(1800, 1180), ground=ground, shadows=shadows, figure=(2, -4.5), pal=pal, az=28, el=30)
    d = ImageDraw.Draw(img)
    f = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 22)
    d.text((14, 10), f"Nature kit grove test ({pal}): 124 x 92 stud clearing, grey block = 2 x 5 stud player", fill=(30, 40, 70), font=f)
    img.save(out, optimize=True)
    print("wrote", out)


def grove2(pal, out):
    """The new v2 pieces in a woodland and wetland composition."""
    items = [
        ("N_Tree_Pine_L_A", pal, (-40, 0, 28), 0), ("N_Tree_Pine_L_B", pal, (-20, 0, 34), 90), ("N_Tree_Pine_M_A", pal, (-30, 0, 14), 0),
        ("N_Tree_Pine_M_C", pal, (-12, 0, 18), 0), ("N_Tree_Pine_S_B", pal, (-22, 0, 4), 0), ("N_Tree_Pine_S_A", pal, (-42, 0, 8), 0),
        ("N_Tree_Birch_A", pal, (4, 0, 28), 0), ("N_Tree_Birch_B", pal, (14, 0, 22), 90), ("N_Tree_Birch_C", pal, (22, 0, 32), 0),
        ("N_Tree_Willow_A", pal, (36, 0, 14), 0), ("N_Tree_Willow_C", pal, (-2, 0, 4), 90),
        ("N_Tree_PalmPuff_B", pal, (50, 0, 30), 0), ("N_Tree_PalmPuff_A", pal, (56, 0, 12), 90),
        ("N_Tree_Dead_A", pal, (-56, 0, 24), 0), ("N_Tree_Dead_C", pal, (-52, 0, 6), 90),
        ("N_Rock_Arch_A", pal, (24, 0, -8), 0), ("N_Rock_Arch_C", pal, (-34, 0, -14), 0),
        ("N_Bramble_Berry_A", pal, (6, 0, -12), 0), ("N_Bramble_Berry_C", pal, (-6, 0, -14), 90),
        ("N_Hedge_Corner_B", pal, (44, 0, -12), 0), ("N_Hedge_End_C", pal, (56, 0, -12), 0), ("N_Wall_VineFlower_A", pal, (50, 0, -22), 0),
        ("N_Log_B", pal, (-22, 0, -20), 0), ("N_HayBale_B", pal, (38, 0, -28), 0), ("N_HayBale_C", pal, (30, 0, -30), 90),
        ("N_Toadstool_Ring_B", pal, (-14, 0, -30), 0), ("N_Clover_Patch_A", pal, (0, 0, -26), 0), ("N_Leaves_Scatter_A", pal, (12, 0, -24), 0),
        ("N_Pebbles_A", pal, (-28, 0, -28), 0), ("N_Pebbles_C", pal, (-8, 0, -34), 90),
        ("N_Cattail_Cluster_A", pal, (-46, 0, -34), 0), ("N_Cattail_Cluster_C", pal, (-52, 0, -30), 90), ("N_LilyPad_Cluster_A", pal, (-40, 0.05, -40), 0),
        ("N_LilyPad_Cluster_B", pal, (-48, 0.05, -42), 0), ("N_TallGrass_A", pal, (10, 0, -2), 0), ("N_TallGrass_B", pal, (-16, 0, -4), 90),
        ("N_Fern_A", pal, (-34, 0, -2), 0), ("N_Fern_C", pal, (2, 0, -6), 90),
    ]
    shadows = [(-40, 28, 15, 13), (-20, 34, 15, 13), (4, 28, 5, 5), (14, 22, 5, 5), (36, 14, 10, 9), (50, 30, 6, 6)]
    ground = (-64, -48, 64, 44, [("water", -58, -46, -34, -30, 0.1)])
    img = sc.render_scene(items, size=(1800, 1180), ground=ground, shadows=shadows, figure=(2, -4.5), pal=pal, az=28, el=30)
    d = ImageDraw.Draw(img)
    f = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 22)
    d.rectangle((0, 0, img.width, 34), fill=(24, 22, 48))
    d.text((10, 6), f"Nature v2 new pieces ({pal}): pines, birches, willows, palms, dead trees, arches, brambles, wetland", fill=(255, 255, 255), font=f)
    img.save(out, optimize=True)
    print("wrote", out)


def make(names=None):
    for pal in ("meadow", "meadow_d", "candy"):
        suffix = "" if pal == "meadow" else f"_{pal.replace('meadow_', 'meadow_')}"
        sheet(pal, os.path.join(OUT, f"contact_nature_v2{suffix}.png"), only=names or None)
        grove(pal, os.path.join(OUT, f"grove_nature_v2{suffix}.png"))
        grove2(pal, os.path.join(OUT, f"grove2_nature_v2{suffix}.png"))


V3 = ["N_Sunflower_Giant", "N_Root_Arch", "N_Root_Wall", "N_Root_Tunnel", "N_Tree_Pine_M", "N_Tree_Pine_L", "N_Tree_Oak_XL"]


def make_v3():
    for pal in ("meadow_a", "meadow_e", "meadow_d"):
        sheet(pal, os.path.join(OUT, f"contact_nature_v3_{pal}.png"), only=V3, cols=2)
