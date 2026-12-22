#!/usr/bin/env python3
"""Contact sheets of the icon set: contact12.py OUTDIR [BASE_COMMIT]
icons_before_after.png: every icon of BASE_COMMIT (default cd54049, before premium12) beside today's file.
icons_new12.png: the keys that did not exist then. Navy and paper, 96 and 32 px: look at the 32 px ones first."""
import io
import json
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DIR = "assets/ui7/icons"
out, base = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "cd54049"
FONT = "/usr/share/fonts/truetype/google-fonts/Poppins-Bold.ttf"
F = ImageFont.truetype(FONT, 12) if os.path.exists(FONT) else ImageFont.load_default()


def old(k):
    r = subprocess.run(["git", "-C", ROOT, "show", f"{base}:{DIR}/{k}.png"], capture_output=True)
    return Image.open(io.BytesIO(r.stdout)).convert("RGBA")


def new(k):
    return Image.open(f"{ROOT}/{DIR}/{k}.png").convert("RGBA")


def sheet(keys, path, cols, sides, title):
    cw, ch = 150 if len(sides) == 1 else 292, 258
    s = Image.new("RGB", (cols * cw, -(-len(keys) // cols) * ch + 34), (60, 64, 110))
    d = ImageDraw.Draw(s)
    d.text((8, 8), title, fill="white", font=F)
    for i, k in enumerate(keys):
        x0, y0 = (i % cols) * cw + 4, (i // cols) * ch + 34
        for j, side in enumerate(sides):
            im = side(k)
            for b, bg in enumerate(((27, 29, 66), (255, 246, 226))):
                x, y = x0 + j * 142, y0 + b * 112
                d.rectangle([x, y, x + 138, y + 110], fill=bg)
                for size, dx, dy in ((96, 3, 7), (32, 102, 40)):
                    a = im.resize((size, size), Image.LANCZOS)
                    s.paste(a, (x + dx, y + dy), a)
        d.text((x0 + 4, y0 + 226), k, fill="white", font=F)
    s.save(f"{out}/{path}")


m = json.loads(subprocess.run(["git", "-C", ROOT, "show", f"{base}:{DIR}/manifest.json"], capture_output=True).stdout)
before = sorted(m["icons"])
fresh = sorted(f[:-4] for f in os.listdir(f"{ROOT}/{DIR}") if f.endswith(".png") and f[:-4] not in m["icons"])
sheet(before, "icons_before_after.png", 8, (old, new), "Before | after, on navy and on paper, 96 px and 32 px")
sheet(fresh, "icons_new12.png", 9, (new,), "New keys, on navy and on paper, 96 px and 32 px")
