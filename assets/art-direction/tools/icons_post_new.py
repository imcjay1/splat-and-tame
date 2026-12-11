"""Index icons for the new species and the v2 value fixes, the same look as icons_post.py (512 px, transparent,
6 px ink outline, optional accent rim, locked silhouette). Mac only: pack-derived, never committed.

    python3 icons_post_new.py            # reads creatures/icons_local/_raw/<name>.png

Writes creatures/icons_local/Icon_<name>.png and Icon_<name>_Locked.png, a 64 px contact sheet, and a copy at
creatures/ours/<Id>/<Id>_Icon.png (new species) or creatures/ours/<Id>/v2/<Id>_Icon.png (v2 value fixes).
"""
import os
from PIL import Image, ImageFilter, ImageChops

A = os.environ.get("ASSETS", "/Users/cam77/Documents/Roblox/SplatAndTame/assets")
RAW = A + "/creatures/icons_local/_raw"; OUT = A + "/creatures/icons_local"
NEW = ["Hopsprout", "Pebblit", "Burrowpup", "Mossloth", "Bloomtrunk", "Jellybob", "Mallowseal", "Swirlpus", "Sugarsphinx",
       "Glintpip", "Spiralshell", "Lanternfin", "Geodeback", "Zapwing", "Rumblecrab", "Gustfin", "Thunderback"]
V2 = ["EmberbrushV2", "VoltstripeV2", "NimbusneckV2", "ThunderpawV2"]
INK = (0x1B, 0x1B, 0x2F)
# accent rims as in icons_post.py (Thunderpaw and Voltstripe keep theirs in v2; Thunderback gets the storm yellow)
RIM = {"ThunderpawV2": (0xFF, 0xB0, 0x2E), "VoltstripeV2": (0xFF, 0xE1, 0x4D), "Thunderback": (0xFF, 0xE1, 0x4D)}
TIGHT = {}

def dilate(a, r):
    k = 2 * r + 1
    return a.filter(ImageFilter.MaxFilter(k if k % 2 else k + 1))

def make(name):
    im = Image.open("%s/%s.png" % (RAW, name)).convert("RGBA")
    a = im.split()[3].point(lambda v: 255 if v > 24 else 0)
    bb = a.getbbox(); im = im.crop(bb); a = a.crop(bb)
    mg = TIGHT.get(name, 30); M = 512 - 2 * mg; s = min(M / im.width, M / im.height)
    im = im.resize((max(1, round(im.width * s)), max(1, round(im.height * s))), Image.LANCZOS)
    a = a.resize(im.size, Image.LANCZOS).point(lambda v: 255 if v > 100 else 0)
    ox, oy = (512 - im.width) // 2, (512 - im.height) // 2
    cre = Image.new("RGBA", im.size, (0, 0, 0, 0)); cre.paste(im, (0, 0), a)
    sil = Image.new("L", (512, 512), 0); sil.paste(a, (ox, oy))
    outl = dilate(sil, 6)
    ink = Image.new("RGBA", (512, 512), INK + (255,)); ink.putalpha(outl)
    layer = Image.new("RGBA", (512, 512), (0, 0, 0, 0)); layer.paste(cre, (ox, oy), cre)
    if name in RIM:
        er = sil.filter(ImageFilter.MinFilter(15)); edge = ImageChops.subtract(sil, er).filter(ImageFilter.GaussianBlur(1.5))
        col = Image.new("RGBA", (512, 512), RIM[name] + (255,)); col.putalpha(edge.point(lambda v: min(255, int(v * 1.1))))
        layer.alpha_composite(col)
    ink.alpha_composite(layer)
    ink.save("%s/Icon_%s.png" % (OUT, name))
    lk = Image.new("RGBA", (512, 512), (0, 0, 0, 255)); lk.putalpha(outl); lk.save("%s/Icon_%s_Locked.png" % (OUT, name))
    if name.endswith("V2"):
        cid = name[:-2]; dst = "%s/creatures/ours/%s/v2/%s_Icon.png" % (A, cid, cid)
    else:
        dst = "%s/creatures/ours/%s/%s_Icon.png" % (A, name, name)
    ink.save(dst)
    return ink, lk, dst

ids = NEW + V2
cols = 7; rows = (len(ids) + cols - 1) // cols
sheet = Image.new("RGBA", (cols * 64, 2 * rows * 64 + 8), (255, 255, 255, 255))
for n, name in enumerate(ids):
    ink, lk, dst = make(name)
    r, c = divmod(n, cols)
    for k, im in enumerate((ink, lk)):
        bg = Image.new("RGBA", (64, 64), (205, 225, 245, 255)); bg.alpha_composite(im.resize((64, 64), Image.LANCZOS))
        sheet.paste(bg, (c * 64, (r + k * rows) * 64 + k * 8))
    print(dst)
sheet.convert("RGB").save(OUT + "/contact_sheet_new_64.png")
big = Image.new("RGBA", (cols * 160, rows * 160), (205, 225, 245, 255))
for n, name in enumerate(ids):
    r, c = divmod(n, cols)
    big.alpha_composite(Image.open("%s/Icon_%s.png" % (OUT, name)).resize((160, 160), Image.LANCZOS), (c * 160, r * 160))
big.convert("RGB").save(OUT + "/contact_sheet_new_160.png")
print("done", len(ids))
