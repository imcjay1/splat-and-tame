"""Paintbox pass 8 target mockups (docs/ui_polish8.md section 5), drawn with PIL at 1280 x 720 design px.
Usage: python3 tools/ui8/mock8.py OUT_DIR --bg world.jpg --fonts FONT_DIR [rebirth map]
FONT_DIR holds LuckiestGuy.ttf (hero), Fredoka.ttf (Fredoka One stand-in, display) and Nunito.ttf / Nunito800.ttf
(Builder Sans ExtraBold / Bold stand-ins). Icons come from assets/ui7/icons. Rendered at 2x and downsampled."""
import argparse, os, pathlib
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parents[2]
ICONS = ROOT / "assets" / "ui7" / "icons"
S = 2  # supersample
W, H = 1280, 720

def hx(v, a=255):
    return ((v >> 16) & 255, (v >> 8) & 255, v & 255, a)

INK, INK_SOFT, INK_FAINT = 0x1B1D42, 0x4A4F7A, 0x5F648C
PAPER, WELL, PAPER_EDGE, CARD, CARD_EDGE = 0xFFF8EA, 0xF3E7CE, 0xD9C7A3, 0xFFFFFF, 0xE2D3B5
RAMP = {
    "green": (0x8BEF5A, 0x35B52A, 0x1E7A22, 0x17701B), "blue": (0x62C0FF, 0x1E7BEA, 0x1450A8, 0x1459C4),
    "pink": (0xFF8CC6, 0xEE2E8B, 0xA81660, 0xC2186F), "gold": (0xFFE76A, 0xFFA800, 0xB86E00, 0x8A5200),
    "orange": (0xFFB45C, 0xF06A00, 0xA84300, 0xA84300), "red": (0xFF8A8F, 0xE52B44, 0x9C1730, 0xC21F3A),
    "violet": (0xB79BFF, 0x7C4FEE, 0x4322A0, 0x5B2FCB), "teal": (0x5FE8D6, 0x0FA596, 0x0A6B63, 0x0B6B63),
    "grey": (0xC7CBDD, 0x8489A8, 0x555A7A, 0x555A7A), "paper": (0xFFFFFF, 0xF6EBD3, 0xD9C7A3, INK),
    "card": (0xFFFFFF, 0xFFFFFF, 0xE2D3B5, INK), "plate": (0x2A2D5E, 0x1B1D42, 0x0D0E24, INK),
    "meadow": (0x8EE06C, 0x5CC24A, 0x2F8F35, 0x1C6C24),
}

class Canvas:
    def __init__(self, fonts, bg):
        self.fonts = fonts
        self.img = Image.new("RGBA", (W * S, H * S), hx(0x000000))
        if bg:
            b = Image.open(bg).convert("RGBA")
            r = max(W * S / b.width, H * S / b.height)
            b = b.resize((int(b.width * r) + 1, int(b.height * r) + 1), Image.LANCZOS)
            b = b.crop((0, 0, W * S, H * S)).filter(ImageFilter.GaussianBlur(6 * S))
            self.img.alpha_composite(b)
        self.rect((0, 0, W, H), None, fill=hx(0x10122B, int(255 * 0.45)), radius=0)

    def font(self, face, size):
        name = {"hero": "LuckiestGuy.ttf", "display": "Fredoka.ttf", "bodyBold": "Nunito.ttf", "body": "Nunito800.ttf"}[face]
        return ImageFont.truetype(os.path.join(self.fonts, name), int(size * S))

    def layer(self):
        return Image.new("RGBA", self.img.size, (0, 0, 0, 0))

    def rect(self, box, outline, fill=None, radius=16, width=3):
        lay = self.layer()
        d = ImageDraw.Draw(lay)
        x0, y0, x1, y1 = [v * S for v in box]
        d.rounded_rectangle((x0, y0, x1, y1), radius=radius * S, fill=fill,
                            outline=hx(outline) if outline is not None else None, width=int(width * S) if outline is not None else 0)
        self.img.alpha_composite(lay)

    def grad(self, box, top, bottom, radius, alpha=255):
        x0, y0, x1, y1 = [int(v * S) for v in box]
        w, h = max(1, x1 - x0), max(1, y1 - y0)
        g = Image.new("RGBA", (1, h))
        t, b = hx(top), hx(bottom)
        for y in range(h):
            k = y / max(1, h - 1)
            g.putpixel((0, y), tuple(int(t[i] + (b[i] - t[i]) * k) for i in range(3)) + (alpha,))
        g = g.resize((w, h))
        m = Image.new("L", (w, h), 0)
        ImageDraw.Draw(m).rounded_rectangle((0, 0, w - 1, h - 1), radius=radius * S, fill=255)
        lay = self.layer()
        lay.paste(g, (x0, y0), m)
        self.img.alpha_composite(lay)

    def block(self, box, ramp, radius=14, outline=3, edge=6, bevel=True, shadow=False, edge_col=None):
        """Brand book 4.1: edge holder, gradient face, white bevel, one ink outline around the whole."""
        top, bottom, e, _ = RAMP[ramp] if isinstance(ramp, str) else ramp
        x0, y0, x1, y1 = box
        if shadow:
            self.rect((x0, y0 + 6, x1, y1 + 6), None, fill=hx(INK, int(255 * 0.28)), radius=radius)
        self.rect(box, None, fill=hx(edge_col if edge_col is not None else e), radius=radius)
        self.grad((x0, y0, x1, y1 - edge), top, bottom, radius)
        if bevel:
            fh = (y1 - edge - y0)
            self.grad((x0 + 3, y0 + 3, x1 - 3, y0 + 3 + fh * 0.42), 0xFFFFFF, top, max(2, radius - 3), alpha=int(255 * 0.45))
        self.rect(box, INK, radius=radius, width=outline)

    def text(self, xy, s, face, size, colour=INK, stroke=0, anchor="la", stroke_col=INK):
        d = ImageDraw.Draw(self.img)
        d.text((xy[0] * S, xy[1] * S), s, font=self.font(face, size), fill=hx(colour), anchor=anchor,
               stroke_width=int(stroke * S), stroke_fill=hx(stroke_col))

    def tw(self, s, face, size):
        return self.font(face, size).getlength(s) / S

    def icon(self, key, size, cx, cy, mute=False, alpha=255):
        im = Image.open(ICONS / f"{key}.png").convert("RGBA").resize((int(size * S), int(size * S)), Image.LANCZOS)
        if mute:
            px = im.load()
            for y in range(im.height):
                for x in range(im.width):
                    r, g, b, a = px[x, y]
                    l = int(0.3 * r + 0.59 * g + 0.11 * b)
                    px[x, y] = (int(l * 0.5 + 128 * 0.5 * 0.9), int(l * 0.5 + 132 * 0.45), int(l * 0.5 + 160 * 0.5), int(a * 0.85))
        if alpha < 255:
            a = im.split()[3].point(lambda v: v * alpha // 255)
            im.putalpha(a)
        self.img.alpha_composite(im, (int((cx - size / 2) * S), int((cy - size / 2) * S)))

    def bar(self, box, ramp, frac, label=None, track=WELL):
        """Brand book 4.6 plus the pass 8 cap: pill, 3 px ink outline, well track, ramp fill with stripes."""
        x0, y0, x1, y1 = box
        r = (y1 - y0) / 2
        self.rect(box, None, fill=hx(track), radius=r)
        fw = max((x1 - x0) * frac, 2 * r) if frac > 0 else 0
        if fw:
            top, bottom, _, _ = RAMP[ramp]
            self.grad((x0, y0, x0 + fw, y1), top, bottom, r)
            lay = self.layer()
            d = ImageDraw.Draw(lay)
            for sx in range(int(x0), int(x0 + fw + (y1 - y0)), 14):
                d.polygon([((sx) * S, y1 * S), ((sx + 6) * S, y1 * S), ((sx + 6 + (y1 - y0)) * S, y0 * S), ((sx + (y1 - y0)) * S, y0 * S)], fill=(255, 255, 255, 60))
            m = Image.new("L", lay.size, 0)
            ImageDraw.Draw(m).rounded_rectangle((x0 * S, y0 * S, (x0 + fw) * S, y1 * S), radius=r * S, fill=255)
            clipped = Image.new("RGBA", lay.size, (0, 0, 0, 0))
            clipped.paste(lay, (0, 0), m)
            self.img.alpha_composite(clipped)
        self.rect(box, INK, radius=r, width=3)
        if label:
            self.text(((x0 + x1) / 2, (y0 + y1) / 2 + 1), label, "bodyBold", 14, INK, anchor="mm")

    def chip(self, x, y, s, ramp="paper", colour=INK, icon=None, size=14, h=28, stroke=0, anchor="l"):
        w = self.tw(s, "bodyBold", size) + 20 + (22 if icon else 0)
        if anchor == "r":
            x -= w
        elif anchor == "c":
            x -= w / 2
        self.block((x, y, x + w, y + h), ramp, radius=8, outline=2, edge=3, bevel=False)
        tx = x + 10
        if icon:
            self.icon(icon, 20, x + 20, y + (h - 3) / 2)
            tx += 22
        self.text((tx, y + (h - 3) / 2 + 1), s, "bodyBold", size, colour, stroke=stroke, anchor="lm")
        return w

    def panel(self, box, feature, title, icon_key):
        """Brand book 4.2: paper body, 5 px outline, 8 px edge, feature slab 68 px with voxel teeth."""
        x0, y0, x1, y1 = box
        self.rect((x0, y0 + 6, x1, y1 + 6), None, fill=hx(INK, int(255 * 0.30)), radius=24)
        self.rect(box, None, fill=hx(PAPER_EDGE), radius=24)
        self.rect((x0, y0, x1, y1 - 8), None, fill=hx(PAPER), radius=24)
        top, bottom, e, _ = RAMP[feature]
        hh = 68
        self.grad((x0, y0, x1, y0 + hh + 24), top, bottom, 24)
        self.rect((x0, y0 + hh, x1, y0 + hh + 26), None, fill=hx(PAPER), radius=0)
        self.grad((x0 + 4, y0 + 4, x1 - 4, y0 + 4 + hh * 0.38), 0xFFFFFF, top, 20, alpha=int(255 * 0.40))
        lay = self.layer()
        d = ImageDraw.Draw(lay)
        for tx in range(int(x0) + 12, int(x1) - 12, 24):
            d.rectangle((tx * S, (y0 + hh - 8) * S, (tx + 12) * S, (y0 + hh) * S), fill=hx(e, 140))
        self.img.alpha_composite(lay)
        self.rect((x0, y0 + hh, x1, y0 + hh + 4), None, fill=hx(INK), radius=0)
        self.rect(box, INK, radius=24, width=5)
        self.icon(icon_key, 60, x0 + 46, y0 + 30)
        self.text((x0 + 84, y0 + 36), title, "display", 36, 0xFFFFFF, stroke=4, anchor="lm")
        # close: red, 56, inside the header on the right
        self.block((x1 - 70, y0 + 8, x1 - 14, y0 + 62), "red", radius=14, outline=3, edge=5)
        self.icon("close", 30, x1 - 42, y0 + 32)
        return y0 + hh + 4

    def save(self, path):
        self.img.resize((W, H), Image.LANCZOS).convert("RGB").save(path)


# ---------------------------------------------------------------------------------------------------------- rebirth
def rebirth(c: Canvas):
    px0, py0, px1, py1 = 192, 92, 1088, 628  # 896 x 536 (70 x 74 percent of 1280 x 720)
    body = c.panel((px0, py0, px1, py1), "teal", "Rebirth", "rebirth")
    # header context plate: the coins this panel spends, docked (the floating HUD coin plate hides)
    c.block((px1 - 250, py0 + 12, px1 - 82, py0 + 58), "plate", radius=14, outline=3, edge=4, bevel=False)
    c.icon("coin", 34, px1 - 222, py0 + 33)
    c.text((px1 - 166, py0 + 34), "3.1M", "hero", 26, 0xFFD84D, anchor="mm")

    pad, gap = 20, 16
    bx0, by0 = px0 + pad, body + 16
    bx1, by1 = px1 - pad, py1 - 8 - pad
    # ---- left: the deal (hero card) -------------------------------------------------------------------------------
    lx1 = bx0 + 372
    c.block((bx0, by0, lx1, by1), "card", radius=16, outline=3, edge=5, bevel=False)
    # burst tile
    tx0, ty0, tx1, ty1 = bx0 + 14, by0 + 14, lx1 - 14, by0 + 196
    c.grad((tx0, ty0, tx1, ty1), 0x5FE8D6, 0x0FA596, 12)
    burst = Image.open(ROOT / "assets/ui7/tiles/burst.png").convert("RGBA").resize((int(420 * S), int(420 * S)))
    a = burst.split()[3].point(lambda v: v * 0.55)
    burst.putalpha(a)
    lay = c.layer()
    lay.alpha_composite(burst, (int(((tx0 + tx1) / 2 - 210) * S), int(((ty0 + ty1) / 2 - 210) * S)))
    m = Image.new("L", lay.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((tx0 * S, ty0 * S, tx1 * S, ty1 * S), radius=12 * S, fill=255)
    cl = Image.new("RGBA", lay.size, (0, 0, 0, 0)); cl.paste(lay, (0, 0), m); c.img.alpha_composite(cl)
    c.rect((tx0, ty0, tx1, ty1), INK, radius=12, width=3)
    c.text(((tx0 + tx1) / 2, ty0 + 24), "INCOME MULTIPLIER", "bodyBold", 14, 0xFFFFFF, stroke=2, anchor="mm")
    # x1 -> x2
    c.block((tx0 + 26, ty0 + 70, tx0 + 112, ty0 + 140), "paper", radius=14, outline=3, edge=5)
    c.text((tx0 + 69, ty0 + 104), "x1", "hero", 40, INK_SOFT, anchor="mm")
    c.icon("arrow_right", 46, tx0 + 140, ty0 + 104)
    c.text((tx0 + 250, ty0 + 108), "x2", "hero", 96, 0xFFD84D, stroke=6, anchor="mm")
    c.text(((tx0 + tx1) / 2, ty1 - 18), "Every coin you earn, doubled", "bodyBold", 16, 0xFFFFFF, stroke=2, anchor="mm")
    # cost
    cy = ty1 + 22
    c.text((bx0 + 16, cy), "Cost", "bodyBold", 16, INK_SOFT, anchor="lm")
    c.text((lx1 - 16, cy + 1), "10B", "hero", 24, INK, anchor="rm")
    c.icon("coin", 26, lx1 - 16 - c.tw("10B", "hero", 24) - 18, cy)
    # what the player gets, in numbers: now -> after
    rows = [("Income", "896/s", "1,792/s"), ("Perk", "Income Lv 0", "Lv 1, +25%")]
    for j, (k, a_, b_) in enumerate(rows):
        ry = cy + 34 + j * 34
        c.rect((bx0 + 14, ry - 14, lx1 - 14, ry + 14), None, fill=hx(WELL), radius=10)
        c.text((bx0 + 26, ry + 1), k, "bodyBold", 15, INK_SOFT, anchor="lm")
        c.text((lx1 - 26, ry + 1), b_, "bodyBold", 16, 0x17701B, anchor="rm")
        bw = c.tw(b_, "bodyBold", 16)
        c.icon("arrow_right", 18, lx1 - 26 - bw - 16, ry)
        c.text((lx1 - 26 - bw - 30, ry + 1), a_, "bodyBold", 15, INK_FAINT, anchor="rm")
    # the progress button: one element is both the bar and the action (it turns green "Hold to rebirth" at 100%)
    bb0, bb1 = by1 - 5 - 30 - 60, by1 - 5 - 30
    c.block((bx0 + 14, bb0, lx1 - 14, bb1), "grey", radius=14, outline=3, edge=6)
    fill_w = (lx1 - 14 - bx0 - 14) * 0.31
    c.grad((bx0 + 14 + 3, bb0 + 3, bx0 + 14 + fill_w, bb1 - 6 - 1), 0x5FE8D6, 0x0FA596, 11)
    c.rect((bx0 + 14, bb0, lx1 - 14, bb1), INK, radius=14, width=3)
    c.icon("lock", 28, bx0 + 44, (bb0 + bb1 - 6) / 2)
    c.text(((bx0 + lx1) / 2 + 12, (bb0 + bb1 - 6) / 2 + 1), "3.1M / 10B coins", "display", 22, 0xFFFFFF, stroke=3, anchor="mm")
    c.text(((bx0 + lx1) / 2, bb1 + 14), "Fills as you earn. Hold to rebirth when full.", "body", 14, INK_FAINT, anchor="mm")
    # ---- right: pick a perk + keep / resets --------------------------------------------------------------------------
    rx0 = lx1 + gap
    c.text((rx0, by0 + 12), "Pick a perk", "display", 26, INK, anchor="lm")
    c.text((bx1, by0 + 13), "Added on every rebirth", "bodyBold", 14, INK_FAINT, anchor="rm")
    perks = [("Income", "stat_coins", "+25% income", "0 / 20", 0xFFF1C4), ("Luck", "stat_luck", "+10% luck", "0 / 10", 0xDDF7D0),
             ("Paint", "stat_paint", "+10% paint", "0 / 10", 0xFFE0EF), ("Pen slots", "pen", "+1 pen slot", "0 / 10", 0xF3E2CC)]
    cw = (bx1 - rx0 - 12) / 2
    ch = 104
    for i, (name, ic, eff, lv, wash) in enumerate(perks):
        x = rx0 + (i % 2) * (cw + 12)
        y = by0 + 34 + (i // 2) * (ch + 12)
        on = i == 0
        if on:
            c.rect((x - 6, y - 6, x + cw + 6, y + ch + 6), 0x2F9BFF, fill=hx(0xFFFFFF), radius=20, width=4)
        c.block((x, y, x + cw, y + ch), "card", radius=16, outline=3, edge=5, bevel=False)
        c.rect((x + 12, y + 12, x + 88, y + ch - 17), INK, fill=hx(wash), radius=12, width=2)
        c.icon(ic, 60, x + 50, y + (ch - 5) / 2)
        c.text((x + 102, y + 28), name, "display", 22, INK, anchor="lm")
        c.text((x + 102, y + 56), eff, "bodyBold", 16, 0x17701B, anchor="lm")
        # level pips: 10 or 20 segments, the earned share filled
        c.text((x + 102, y + 80), "Level " + lv, "bodyBold", 13, INK_FAINT, anchor="lm")
        if on:
            c.block((x + cw - 22, y - 14, x + cw + 10, y + 18), "blue", radius=16, outline=3, edge=3, bevel=False)
            c.icon("check", 22, x + cw - 6, y + 1)
    # keep / resets
    ky0 = by0 + 34 + 2 * (ch + 12) + 6
    ky1 = by1
    kw = (bx1 - rx0 - 12) * 0.62
    c.rect((rx0, ky0, rx0 + kw, ky1), INK, fill=hx(WELL), radius=16, width=3)
    c.rect((rx0 + kw + 12, ky0, bx1, ky1), INK, fill=hx(WELL), radius=16, width=3)
    c.icon("check", 22, rx0 + 22, ky0 + 22)
    c.text((rx0 + 38, ky0 + 22), "You keep", "display", 18, 0x17701B, anchor="lm")
    c.icon("close", 20, rx0 + kw + 34, ky0 + 22)
    c.text((rx0 + kw + 50, ky0 + 22), "Resets", "display", 18, 0xC21F3A, anchor="lm")
    keep = [("pets", "Pets"), ("index", "Index"), ("island_meadow", "Stages"), ("pen", "Pen Space")]
    lose = [("coin", "Coins"), ("upgrade", "Upgrades")]
    def tiles(items, x0, x1, ramp):
        n = len(items)
        tw_ = 58
        step = (x1 - x0 - 24 - tw_) / max(1, n - 1) if n > 1 else 0
        for j, (ic, lab) in enumerate(items):
            tx = x0 + 12 + j * step
            c.block((tx, ky0 + 40, tx + tw_, ky0 + 40 + 58), ramp, radius=12, outline=2, edge=4, bevel=False)
            c.icon(ic, 40, tx + tw_ / 2, ky0 + 40 + 27)
            c.text((tx + tw_ / 2, ky0 + 40 + 72), lab, "bodyBold", 14, INK, anchor="mm")
    tiles(keep, rx0, rx0 + kw, "card")
    tiles(lose, rx0 + kw + 12, bx1, "card")
    # the HUD stays hidden behind a panel; nothing else on screen


# -------------------------------------------------------------------------------------------------------------- map
NAMES = ["Burrow Green", "Clover Steps", "Mushroom Hollow", "Pebble Brook", "Windmill Rise", "Sunflower Rows", "Beehive Orchard",
         "Bramble Maze", "Lily Pond", "Old Oak Glade", "Fern Dell", "Hay Bale Farm", "Blossom Hills", "Waterfall Ledge",
         "Cloudberry Bluffs", "Kite Hill", "Mossy Ruins", "Lantern Grove", "Puff Tree Roots", "Puff Tree Crown"]

def map_(c: Canvas):
    px0, py0, px1, py1 = 192, 92, 1088, 628
    body = c.panel((px0, py0, px1, py1), "green", "Map", "map")
    # Home is a quiet header action (the island you always own), not a half-width slab
    c.block((px1 - 196, py0 + 12, px1 - 82, py0 + 58), "paper", radius=14, outline=3, edge=4)
    c.icon("island_hub", 30, px1 - 174, py0 + 32)
    c.text((px1 - 154, py0 + 33), "Home", "display", 20, INK, anchor="lm")
    pad = 20
    bx0, bx1, by1 = px0 + pad, px1 - pad, py1 - 8 - pad
    # island tabs: active raised in the island colour, locked islands grey with their gate
    ty = body + 14
    tabs = [("island_meadow", "Puffmeadow", "meadow", False), ("island_candy", "Sugar Shelf", "grey", True),
            ("island_crystal", "Glassreach", "grey", True), ("island_storm", "Thunderhead", "grey", True)]
    x = bx0
    for ic, lab, ramp, locked in tabs:
        w = c.tw(lab, "display", 18) + 64
        if not locked:
            c.block((x, ty, x + w, ty + 48), ramp, radius=14, outline=3, edge=5)
            c.icon(ic, 34, x + 24, ty + 21)
            c.text((x + 44, ty + 22), lab, "display", 18, 0xFFFFFF, stroke=3, anchor="lm")
        else:
            c.block((x, ty + 5, x + w, ty + 48), "paper", radius=14, outline=3, edge=0, bevel=False, edge_col=WELL)
            c.rect((x, ty + 5, x + w, ty + 48), INK, fill=hx(WELL), radius=14, width=3)
            c.icon(ic, 30, x + 24, ty + 26, mute=True)
            c.icon("lock", 18, x + 34, ty + 34)
            c.text((x + 44, ty + 27), lab, "display", 18, INK_FAINT, anchor="lm")
        x += w + 8
    c.chip(bx1, ty + 10, "12 / 20 stages", "paper", INK, icon="gate", size=14, h=30, anchor="r")
    # board
    gy0 = ty + 64
    dx1 = bx1 - 268
    c.rect((bx0, gy0, dx1, by1), INK, fill=hx(WELL), radius=16, width=3)
    # dot grid + island wash
    lay = c.layer(); d = ImageDraw.Draw(lay)
    for yy in range(int(gy0) + 12, int(by1) - 6, 16):
        for xx in range(int(bx0) + 12, int(dx1) - 6, 16):
            d.ellipse(((xx - 1.5) * S, (yy - 1.5) * S, (xx + 1.5) * S, (yy + 1.5) * S), fill=hx(PAPER_EDGE))
    c.img.alpha_composite(lay)
    c.grad((bx0 + 3, gy0 + 3, dx1 - 3, by1 - 3), 0xE3F5D6, WELL, 13, alpha=150)
    c.icon("island_meadow", 170, dx1 - 96, by1 - 86, alpha=40)
    # snake path, 4 rows of 5, connectors right-angled, 8 px wide with an ink outline
    cols, rows = 5, 4
    gx0, gx1 = bx0 + 56, dx1 - 56
    gyA, gyB = gy0 + 52, by1 - 44
    stepx = (gx1 - gx0) / (cols - 1)
    stepy = (gyB - gyA) / (rows - 1)
    pos = []
    for i in range(20):
        r, k = divmod(i, cols)
        col = k if r % 2 == 0 else cols - 1 - k
        pos.append((gx0 + col * stepx, gyA + r * stepy))
    reached, here, nxt, sel = 12, 6, 13, 12
    def seg(a, b, done):
        (x0, y0), (x1, y1) = a, b
        colr = RAMP["meadow"][1] if done else 0xC9BFA6
        if abs(y0 - y1) < 1:
            box = (min(x0, x1), y0 - 4, max(x0, x1), y0 + 4)
        else:
            box = (x0 - 4, min(y0, y1), x0 + 4, max(y0, y1))
        c.rect((box[0] - 3, box[1] - 3, box[2] + 3, box[3] + 3), None, fill=hx(INK), radius=6)
        c.rect(box, None, fill=hx(colr), radius=4)
    for i in range(19):
        seg(pos[i], pos[i + 1], i + 2 <= reached)
    for i, (x, y) in enumerate(pos):
        n = i + 1
        s = 52
        if n == 20:
            s = 64
        if n == here:
            s = 60
        b = (x - s / 2, y - s / 2, x + s / 2, y + s / 2 + 5)
        if n == sel:
            c.rect((b[0] - 7, b[1] - 7, b[2] + 7, b[3] + 7), 0x2F9BFF, fill=hx(0xFFFFFF), radius=20, width=4)
        if n <= reached:
            ramp = "gold" if n == here else "meadow"
            c.block(b, ramp, radius=14, outline=3, edge=5)
            col = INK if n == here else 0xFFFFFF
            c.text((x, y + 1), str(n), "hero", 26 if n != here else 30, col, stroke=0 if n == here else 3, anchor="mm")
        elif n == nxt:
            c.block(b, "card", radius=14, outline=3, edge=5)
            c.icon("gate", 34, x, y - 1)
        else:
            c.block(b, "grey", radius=14, outline=3, edge=5)
            if n == 20:
                c.icon("crown", 40, x, y - 2, mute=True)
            else:
                c.text((x, y + 1), str(n), "hero", 24, 0xE4E6F0, anchor="mm")
            c.icon("lock", 20, b[2] - 4, b[1] + 4)
        if n in (5, 10, 15):  # pod altars (outposts) get an egg badge
            c.icon("egg_meadow_1", 24, b[2] - 2, b[1] + 2, mute=n > reached)
    # you-are-here pin over node 6
    x, y = pos[here - 1]
    c.block((x - 66, y - 46, x - 14, y - 20), "plate", radius=10, outline=2, edge=3, bevel=False)
    c.text((x - 40, y - 34), "YOU", "bodyBold", 14, 0xFFFFFF, anchor="mm")
    # ---- detail card (never scrolls) -----------------------------------------------------------------------------
    cx0 = dx1 + 16
    c.block((cx0, gy0, bx1, by1), "card", radius=16, outline=3, edge=5, bevel=False)
    ax0, ay0, ax1, ay1 = cx0 + 12, gy0 + 12, bx1 - 12, gy0 + 120
    c.grad((ax0, ay0, ax1, ay1), 0x8EE06C, 0x5CC24A, 12)
    c.rect((ax0, ay0, ax1, ay1), INK, radius=12, width=3)
    c.icon("island_meadow", 104, (ax0 + ax1) / 2 + 20, (ay0 + ay1) / 2 + 2)
    c.block((ax0 + 10, ay0 + 10, ax0 + 56, ay0 + 56), "gold", radius=12, outline=3, edge=4)
    c.text((ax0 + 33, ay0 + 32), "12", "hero", 24, INK, anchor="mm")
    c.text((cx0 + 16, ay1 + 26), "Hay Bale Farm", "display", 24, INK, anchor="lm")
    c.text((cx0 + 16, ay1 + 52), "Puffmeadow, stage 12 of 20", "bodyBold", 14, INK_SOFT, anchor="lm")
    yy = ay1 + 74
    c.chip(cx0 + 16, yy, "Gate open", "green", 0xFFFFFF, icon="check", size=14, h=28, stroke=2)
    c.chip(cx0 + 150, yy, "Visited", "card", INK_SOFT, size=14, h=28)
    # next gate strip
    ny = yy + 44
    c.text((cx0 + 16, ny), "Next gate: Blossom Hills", "bodyBold", 14, INK, anchor="lm")
    c.bar((cx0 + 16, ny + 14, bx1 - 16, ny + 34), "gold", 0.62, "1.2M / 1.9M")
    # actions
    c.block((cx0 + 14, by1 - 5 - 14 - 58, bx1 - 14, by1 - 5 - 14), "green", radius=14, outline=3, edge=6)
    c.text(((cx0 + bx1) / 2, by1 - 5 - 14 - 32), "Travel here", "display", 24, 0xFFFFFF, stroke=3, anchor="mm")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out"); ap.add_argument("--bg", required=True); ap.add_argument("--fonts", required=True)
    ap.add_argument("screens", nargs="*")
    a = ap.parse_args()
    for name in (a.screens or ["rebirth", "map"]):
        c = Canvas(a.fonts, a.bg)
        {"rebirth": rebirth, "map": map_}[name](c)
        path = os.path.join(a.out, f"ui8_mock_{name}.png")
        c.save(path)
        print(path)

if __name__ == "__main__":
    main()
