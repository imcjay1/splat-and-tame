"""Contact sheets and the vignette for the candy kit. Run through _build_candy.py --sheets (after a build).

  assets/kit/previews/contact_candy_v2.png           one tile per piece (first variant), same style as contact_v1
  assets/kit/previews/contact_candy_v2_variants.png  every variant of every piece
  assets/kit/previews/vignette_candy_v2.png          a Sugar Shelf stage corner composed from the kit
"""
import json
import os
import sys

import numpy as np
from PIL import Image

from voxkit import kit, mesher, palette as palmod, render

HERE = os.path.dirname(os.path.abspath(__file__))


def entries():
    ed = os.path.join(kit.KIT, "entries")
    out = []
    for fn in sorted(os.listdir(ed)):
        e = json.load(open(os.path.join(ed, fn)))
        if "/defs/candy/" in e["def"]:
            out.append(e)
    return out


def sheets():
    es = entries()
    # one hero per def: the first variant, except pieces with sizes where we show the largest of the first look
    HERO = {"Lollipop": "C_Lollipop_L_A", "CandyCane": "C_CandyCane_XL_A", "CottonCandyTree": "C_CottonCandyTree_L_A",
            "GumdropBush": "C_GumdropBush_L_A", "JellyCube": "C_JellyCube_L_A", "ChocolateRock": "C_ChocolateRock_L_A",
            "MacaronStool": "C_MacaronStool_Table_A", "CupcakeHouse": "C_CupcakeHouse_House_A", "LicoriceFence": "C_LicoriceFence_Run_A",
            "RockCandy": "C_RockCandy_Base_A"}
    byname = {e["name"]: e for e in es}
    seen, hero = set(), []
    for e in es:
        d = os.path.basename(e["def"])[:-3]
        if d in seen:
            continue
        seen.add(d)
        hero.append(byname[HERO[d]] if d in HERO else e)
    def tile(e):
        f = e["files"]["preview:candy_a"]
        return (f"{e['name']}  {e['tris']} tris  {e['footprintStuds'][0]:g}x{e['footprintStuds'][2]:g}x{e['footprintStuds'][1]:g} studs",
                Image.open(os.path.join(kit.REPO, f)))
    out = os.path.join(kit.KIT, "previews")
    s = render.contact_sheet([tile(e) for e in hero], cols=6, cell=300,
                             title=f"Splat and Tame: Sugar Shelf themed kit v2  ({len(hero)} pieces shown, {len(es)} meshes; scale block = 2x5 stud player)")
    s.save(os.path.join(out, "contact_candy_v2.png"), optimize=True)
    s2 = render.contact_sheet([tile(e) for e in es], cols=10, cell=256,
                              title=f"Sugar Shelf kit v2: all {len(es)} meshes, every variant")
    s2.save(os.path.join(out, "contact_candy_v2_variants.png"), optimize=True)
    print("sheets written:", len(hero), "pieces", len(es), "meshes")


def palette_sheet():
    """12 hero pieces across the five area palettes (A to E) plus the b sub-variants of A and C."""
    names = ["C_Lollipop_L_A", "C_CandyCane_XL_A", "C_CottonCandyTree_L_B", "C_GumdropBush_L_A", "C_ChocolateRock_L_A",
             "C_CupcakeHouse_House_A", "C_JellyCube_L_A", "C_DonutArch_A", "C_TaffyMachine_A", "C_SphinxStatue_A",
             "C_ToffeeFall_A", "C_RockCandy_Base_A"]
    pals = ["a", "b", "c", "d", "e"]
    cell = 240
    im = Image.new("RGB", (cell * 6, cell * 2 * len(pals)), "white")
    P = os.path.join(kit.KIT, "previews")
    for j, p in enumerate(pals):
        for k, n in enumerate(names):
            t = Image.open(os.path.join(P, f"{n}__candy_{p}.png")).convert("RGB")
            t.thumbnail((cell, cell))
            im.paste(t, ((k % 6) * cell, (j * 2 + k // 6) * cell))
    im.save(os.path.join(P, "contact_candy_v2_palettes.png"), optimize=True)


def main():
    sheets()
    palette_sheet()
    try:
        import _vignette
        _vignette.main()
    except ImportError:
        pass
