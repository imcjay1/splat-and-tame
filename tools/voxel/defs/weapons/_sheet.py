"""Contact sheet of the blaster line at true relative scale, each tank in its tier's paint colour.

    python3 tools/voxel/defs/weapons/_sheet.py [out.png]

Reads the tier colours from src/Shared/Config/Blasters.luau (paintColour = 0xRRGGBB, in tier order)."""
from __future__ import annotations

import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.dirname(os.path.dirname(HERE))
REPO = os.path.dirname(os.path.dirname(TOOLS))
sys.path.insert(0, TOOLS)

from PIL import Image, ImageDraw, ImageFont  # noqa: E402

from voxkit import kit, mesher, palette as palmod, render  # noqa: E402

ORDER = ["W_SplatPistol", "W_Sprinkler", "W_BubbleBlaster", "W_RainbowRepeater", "W_StormCannon", "W_PrismLauncher"]


def tier_info():
    src = open(os.path.join(REPO, "src", "Shared", "Config", "Blasters.luau")).read()
    out = {}
    for m in re.finditer(r'kitId\s*=\s*"(W_\w+)".*?name\s*=\s*"([^"]+)".*?paintColour\s*=\s*0x([0-9A-Fa-f]{6})', src, re.S):
        out[m.group(1)] = (m.group(2), "#" + m.group(3))
    return out


def piece_image(kid, colour, size, az=-62, el=20):
    g, meta, tier, vox = kit.build_grid(kid, kid, {})
    pal = palmod.load("hub")
    pal._roles = dict(pal._roles)
    pal._roles["glow"] = palmod.hex_to_rgb(colour)
    res, *_ = kit.mesh_piece(g, meta, kid, pal, vox, 99999)
    return render.render(res, pal, pal.atlas(), size=size, az=az, el=el, figure=False), g.shape


def main(out):
    info = tier_info()
    longest = 32
    cell = 420
    imgs = []
    for kid in ORDER:
        name, colour = info.get(kid, (kid, "#FF4F6D"))
        _, _, _ = kit.build_grid(kid, kid, {})[0].shape, 0, 0
        g, *_ = kit.build_grid(kid, kid, {})
        size = int(cell * (0.45 + 0.55 * g.shape[2] / longest))
        img, _ = piece_image(kid, colour, size)
        imgs.append((kid, name, colour, img))
    W = cell * 3
    H = cell * 2 + 60
    sheet = Image.new("RGB", (W, H), (236, 242, 255))
    dr = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 22)
        small = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 15)
    except OSError:
        font = small = ImageFont.load_default()
    dr.text((16, 14), "Splat and Tame: paint blasters, tiers 1 to 6 (true relative size, tank in tier paint colour)", fill=(40, 40, 80), font=font)
    for i, (kid, name, colour, img) in enumerate(imgs):
        cx, cy = (i % 3) * cell, 60 + (i // 3) * cell
        sheet.paste(img, (cx + (cell - img.width) // 2, cy + (cell - 40 - img.height) // 2 + 10))
        dr.text((cx + 14, cy + cell - 34), f"{i + 1}. {name}", fill=(30, 30, 60), font=font)
        dr.text((cx + 14, cy + cell - 54), f"{kid}  {colour}", fill=(90, 90, 120), font=small)
    sheet.save(out)
    print("wrote", out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(REPO, "assets", "kit", "previews", "contact_weapons.png"))
