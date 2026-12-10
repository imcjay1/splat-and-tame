"""python3 icons_post.py : raw transparent renders -> Icon_<Id>.png (6 px ink outline), Icon_<Id>_Locked.png, contact sheet at 64 px."""
import os, sys
from PIL import Image, ImageFilter, ImageChops
A = os.environ.get("ASSETS", "/Users/cam77/Documents/Roblox/SplatAndTame/assets")
RAW = A + "/creatures/icons_local/_raw"; OUT = A + "/creatures/icons_local"
IDS = ["Emberbrush","Frostnip","Glacier","Glimmerhorn","Gumdrop","Mudlet","Nimbusneck","PuffBun","Shardhorn","Sherbet","Stormmane","Sugarflick","Taffycat","Thunderpaw","Tundrabell","Voltstripe","HaloRam","TempestWhale","AuroraRay"]
INK = (0x1B, 0x1B, 0x2F)
RIM = {"Stormmane": (0x3F, 0xE0, 0xD0), "Thunderpaw": (0xFF, 0xB0, 0x2E), "Voltstripe": (0xFF, 0xE1, 0x4D), "Glacier": (0xC9, 0xB6, 0xFF), "Frostnip": (0xFF, 0xFF, 0xFF)}
TIGHT = {"TempestWhale": 10, "AuroraRay": 10}
def dilate(a, r):
    k = 2 * r + 1
    return a.filter(ImageFilter.MaxFilter(k if k % 2 else k + 1))
sheet = Image.new("RGBA", (8 * 64, 5 * 64), (205, 225, 245, 255)); 
for n, cid in enumerate(IDS):
    im = Image.open("%s/%s.png" % (RAW, cid)).convert("RGBA")
    a = im.split()[3].point(lambda v: 255 if v > 24 else 0)
    bb = a.getbbox(); im = im.crop(bb); a = a.crop(bb)
    mg = TIGHT.get(cid, 30); M = 512 - 2 * mg; s = min(M / im.width, M / im.height)
    im = im.resize((max(1, round(im.width * s)), max(1, round(im.height * s))), Image.LANCZOS); a = a.resize(im.size, Image.LANCZOS).point(lambda v: 255 if v > 100 else 0)
    # solid-alpha the colour layer so no halo
    full = Image.new("RGBA", (512, 512), (0, 0, 0, 0)); ox, oy = (512 - im.width) // 2, (512 - im.height) // 2
    cre = Image.new("RGBA", im.size, (0, 0, 0, 0)); cre.paste(im, (0, 0), a)
    sil = Image.new("L", (512, 512), 0); sil.paste(a, (ox, oy))
    outl = dilate(sil, 6)
    ink = Image.new("RGBA", (512, 512), INK + (255,)); ink.putalpha(outl)
    ink.alpha_composite(Image.new("RGBA", (512, 512), (0, 0, 0, 0)))
    layer = Image.new("RGBA", (512, 512), (0, 0, 0, 0)); layer.paste(cre, (ox, oy), cre)
    if cid in RIM:
        er = sil.filter(ImageFilter.MinFilter(15)); edge = ImageChops.subtract(sil, er).filter(ImageFilter.GaussianBlur(1.5))
        col = Image.new("RGBA", (512, 512), RIM[cid] + (255,)); col.putalpha(edge.point(lambda v: min(255, int(v * 1.1))))
        layer.alpha_composite(col)
    ink.alpha_composite(layer)
    ink.save("%s/Icon_%s.png" % (OUT, cid))
    lk = Image.new("RGBA", (512, 512), (0, 0, 0, 255)); lk.putalpha(outl); lk.save("%s/Icon_%s_Locked.png" % (OUT, cid))
    r, c = divmod(n, 8)
    bg = Image.new("RGBA", (64, 64), (205, 225, 245, 255)); bg.alpha_composite(ink.resize((64, 64), Image.LANCZOS)); sheet.paste(bg, (c * 64, r * 64))
# locked row below
sheet2 = Image.new("RGBA", (8 * 64, 5 * 64), (205, 225, 245, 255))
for n, cid in enumerate(IDS):
    r, c = divmod(n, 8); lk = Image.open("%s/Icon_%s_Locked.png" % (OUT, cid)).resize((64, 64), Image.LANCZOS)
    bg = Image.new("RGBA", (64, 64), (205, 225, 245, 255)); bg.alpha_composite(lk); sheet2.paste(bg, (c * 64, r * 64))
full = Image.new("RGBA", (8 * 64, 10 * 64 + 8), (255, 255, 255, 255)); full.paste(sheet, (0, 0)); full.paste(sheet2, (0, 5 * 64 + 8))
full.convert("RGB").save(OUT + "/contact_sheet_64.png")
print("done", len(IDS))
