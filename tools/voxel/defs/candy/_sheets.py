"""Contact sheets and the vignette for the candy kit. Run through _build_candy.py --sheets (after a build).

  assets/kit/previews/contact_candy_v1.png           one tile per piece (first variant), same style as contact_v1
  assets/kit/previews/contact_candy_v1_variants.png  every variant of every piece
  assets/kit/previews/vignette_candy_v1.png          a Sugar Shelf stage corner composed from the kit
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
                             title=f"Splat and Tame: Sugar Shelf themed kit v1  ({len(hero)} pieces shown, {len(es)} meshes; scale block = 2x5 stud player)")
    s.save(os.path.join(out, "contact_candy_v1.png"), optimize=True)
    s2 = render.contact_sheet([tile(e) for e in es], cols=10, cell=256,
                              title=f"Sugar Shelf kit v1: all {len(es)} meshes, every variant")
    s2.save(os.path.join(out, "contact_candy_v1_variants.png"), optimize=True)
    print("sheets written:", len(hero), "pieces", len(es), "meshes")


def main():
    sheets()
    try:
        import _vignette
        _vignette.main()
    except ImportError:
        pass
