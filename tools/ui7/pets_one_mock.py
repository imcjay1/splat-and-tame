"""Mock of the one-page Pets panel drawn from its layout model (PetsUi/PageLayout via pets_one_layout.luau): the real
screen (1280 x 720 PC, 844 x 390 phone) with the large Panels shell where Kit7.shell puts it, on a blurred world.
Usage: python3 tools/ui7/pets_one_mock.py LAYOUT.json OUT_DIR --fonts FONT_DIR --bg world.jpg --creatures DIR
FONT_DIR holds LuckiestGuy.ttf, Fredoka.ttf, Nunito.ttf and Nunito800.ttf. --creatures holds ST_Icon_<Id>.png
(creature icon renders; any PNGs do). Icons come from assets/ui7/icons. Rendered at 2x and downsampled."""
import argparse, json, os, pathlib, random
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parents[2]
ICONS = ROOT / "assets" / "ui7" / "icons"
S = 2
M_S = S

INK, INK_SOFT, INK_FAINT = 0x1B1D42, 0x4A4F7A, 0x5F648C
PAPER, WELL, PAPER_EDGE, CARD, CARD_EDGE = 0xFFF8EA, 0xF3E7CE, 0xD9C7A3, 0xFFFFFF, 0xE2D3B5
RAMP = {  # top, bottom, edge, onLight
    "green": (0x8BEF5A, 0x35B52A, 0x1E7A22, 0x17701B), "blue": (0x62C0FF, 0x1E7BEA, 0x1450A8, 0x1459C4),
    "pink": (0xFF8CC6, 0xEE2E8B, 0xA81660, 0xC2186F), "red": (0xFF8A8F, 0xE52B44, 0x9C1730, 0xC21F3A),
    "grey": (0xC7CBDD, 0x8489A8, 0x555A7A, 0x555A7A), "paper": (0xFFFFFF, 0xF6EBD3, 0xD9C7A3, INK),
    "card": (0xFFFFFF, 0xFFFFFF, 0xE2D3B5, INK), "gold": (0xFFE76A, 0xFFA800, 0xB86E00, 0x8A5200),
}
RARITY = {  # top, bottom, edge, frame
    "Common": (0xEEF1F5, 0xA9B1BE, 0x6E7686, 3), "Uncommon": (0x93F29F, 0x35B548, 0x1E7A2C, 3), "Rare": (0x86CCFF, 0x1C7BEA, 0x124FA6, 4),
    "Epic": (0xD9A3FF, 0x8B32E6, 0x541AA0, 4), "Legendary": (0xFFE36B, 0xFF9200, 0xB36000, 5), "Mythic": (0xFF9AD5, 0xE52A85, 0x9C1458, 5),
}


def hx(v, a=255):
    return ((v >> 16) & 255, (v >> 8) & 255, v & 255, a)


class C:
    def __init__(self, w, h, fonts, bg):
        self.w, self.h, self.fonts = w, h, fonts
        self.img = Image.new("RGBA", (w * S, h * S), hx(0x2B3A55))
        if bg:
            b = Image.open(bg).convert("RGBA")
            r = max(w * S / b.width, h * S / b.height)
            b = b.resize((int(b.width * r) + 1, int(b.height * r) + 1), Image.LANCZOS).crop((0, 0, w * S, h * S))
            self.img.alpha_composite(b.filter(ImageFilter.GaussianBlur(6 * S)))
        self.box((0, 0, w, h), None, fill=hx(0x10122B, 115), radius=0)
        self._icons = {}

    def font(self, face, size):
        name = {"hero": "LuckiestGuy.ttf", "display": "Fredoka.ttf", "bold": "Nunito.ttf", "body": "Nunito800.ttf"}[face]
        return ImageFont.truetype(os.path.join(self.fonts, name), int(size * S))

    def layer(self):
        return Image.new("RGBA", self.img.size, (0, 0, 0, 0))

    def box(self, b, outline, fill=None, radius=16, width=3, dash=False):
        lay = self.layer()
        d = ImageDraw.Draw(lay)
        x0, y0, x1, y1 = [v * S for v in b]
        d.rounded_rectangle((x0, y0, x1, y1), radius=radius * S, fill=fill,
                            outline=None if dash or outline is None else hx(outline), width=0 if outline is None else int(width * S))
        if dash and outline is not None:
            step = 10 * S
            for x in range(int(x0 + radius * S), int(x1 - radius * S), step):
                d.line((x, y0, x + step / 2, y0), fill=hx(outline), width=int(width * S))
                d.line((x, y1, x + step / 2, y1), fill=hx(outline), width=int(width * S))
            for y in range(int(y0 + radius * S), int(y1 - radius * S), step):
                d.line((x0, y, x0, y + step / 2), fill=hx(outline), width=int(width * S))
                d.line((x1, y, x1, y + step / 2), fill=hx(outline), width=int(width * S))
        self.img.alpha_composite(lay)

    def grad(self, b, top, bottom, radius):
        x0, y0, x1, y1 = [int(v * S) for v in b]
        w, h = max(1, x1 - x0), max(1, y1 - y0)
        g = Image.new("RGBA", (1, h))
        t, bt = hx(top), hx(bottom)
        for y in range(h):
            k = y / max(1, h - 1)
            g.putpixel((0, y), tuple(int(t[i] + (bt[i] - t[i]) * k) for i in range(4)))
        g = g.resize((w, h))
        m = Image.new("L", (w, h), 0)
        ImageDraw.Draw(m).rounded_rectangle((0, 0, w - 1, h - 1), radius=radius * S, fill=255)
        lay = self.layer()
        lay.paste(g, (x0, y0), m)
        self.img.alpha_composite(lay)

    def block(self, b, ramp=None, top=None, bottom=None, edge_c=None, edge=5, radius=16, outline=3, outline_c=INK):
        """A Paintbox block: b is the whole footprint (face plus edge)."""
        x0, y0, x1, y1 = b
        t, bt, e = (RAMP[ramp][0], RAMP[ramp][1], RAMP[ramp][2]) if ramp else (top, bottom, edge_c)
        self.box((x0, y0, x1, y1), None, fill=hx(e), radius=radius)
        self.grad((x0, y0, x1, y1 - edge), t, bt, radius)
        self.box((x0, y0, x1, y1), outline_c, radius=radius, width=outline)

    def text(self, xy, s, face, size, colour=INK, anchor="la", stroke=0, maxw=None):
        f = self.font(face, size)
        while maxw and size > 9 and f.getlength(s) > maxw * S:
            size -= 1
            f = self.font(face, size)
        lay = self.layer()
        d = ImageDraw.Draw(lay)
        d.text((xy[0] * S, xy[1] * S), s, font=f, fill=hx(colour), anchor=anchor,
               stroke_width=int(stroke * S), stroke_fill=hx(INK))
        self.img.alpha_composite(lay)

    def icon(self, key, b, alpha=255, path=None):
        p = path or (ICONS / (key + ".png"))
        if not os.path.exists(p):
            return
        im = Image.open(p).convert("RGBA")
        x0, y0, x1, y1 = [int(v * S) for v in b]
        size = min(x1 - x0, y1 - y0)
        bb = im.getbbox() or (0, 0, im.width, im.height)
        im = im.crop(bb)
        k = size / max(im.width, im.height)
        im = im.resize((max(1, int(im.width * k)), max(1, int(im.height * k))), Image.LANCZOS)
        if alpha < 255:
            a = im.getchannel("A").point(lambda v: v * alpha // 255)
            im.putalpha(a)
        lay = self.layer()
        lay.paste(im, (x0 + ((x1 - x0) - im.width) // 2, y0 + ((y1 - y0) - im.height) // 2), im)
        self.img.alpha_composite(lay)

    def save(self, path):
        self.img.resize((self.w, self.h), Image.LANCZOS).convert("RGB").save(path)


PETS = [  # name, rarity, level, star, look, equipped, action
    ("Stormmane", "Legendary", 18, 3, "Gold", True, None), ("Glimmerhorn", "Epic", 14, 2, "Shiny", True, "star"),
    ("Thunderpaw", "Rare", 12, 1, None, False, "level_up"), ("Shardhorn", "Rare", 9, 0, None, False, None),
    ("Taffycat", "Uncommon", 11, 2, None, False, "fuse"), ("Sugarflick", "Uncommon", 7, 1, None, False, None),
    ("Frostnip", "Uncommon", 6, 0, None, False, "level_up"), ("Gumdrop", "Common", 8, 1, "Shiny", False, None),
    ("PuffBun", "Common", 10, 2, None, False, None), ("Mudlet", "Common", 4, 0, None, False, None),
    ("Sherbet", "Common", 3, 0, None, False, None),
]


def rr(r, ox=0, oy=0):
    return (ox + r["x"], oy + r["y"], ox + r["x"] + r["w"], oy + r["y"] + r["h"])


def creature(cv, name, b, creatures):
    cv.icon(None, b, path=os.path.join(creatures, "ST_Icon_%s.png" % name))


def pet_tile(cv, pet, cell, tile, ox, oy, selected, creatures):
    name, rarity, level, star, look, equipped, action = pet
    t, bt, e, frame = RARITY[rarity]
    x0, y0 = ox + cell["x"], oy + cell["y"]
    b = (x0, y0, x0 + cell["w"], y0 + cell["h"])
    # the selection is the tile's own outline in blue
    cv.block(b, top=t, bottom=bt, edge_c=e, edge=5, outline=max(frame, 4) if selected else frame, outline_c=RAMP["blue"][1] if selected else INK)
    creature(cv, name, rr(tile["art"], x0, y0), creatures)
    L = tile["level"]
    cv.box(rr(L, x0, y0), INK, fill=hx(0xFFFFFF), radius=8, width=2)
    cv.text((x0 + L["x"] + L["w"] / 2, y0 + L["y"] + L["h"] / 2), "Lv %d" % level, "bold", 11, INK, "mm")
    if equipped:
        cv.icon("check", rr(tile["tick"], x0, y0))
    if look:
        cv.icon("golden" if look == "Gold" else "shiny", rr(tile["look"], x0, y0))
    st = tile["stars"]
    for i in range(5):
        sx = x0 + st["x"] + i * (tile["star"] + 1)
        cv.icon("star", (sx, y0 + st["y"], sx + tile["star"], y0 + st["y"] + tile["star"]), 255 if i < star else 70)
    n = tile["name"]
    cv.text((x0 + n["x"] + n["w"] / 2, y0 + n["y"] + n["h"] / 2), name, "display", 13, 0xFFFFFF, "mm", stroke=1.5, maxw=n["w"])
    if action:
        bd = tile["badge"]
        cv.box(rr(bd, x0, y0), INK, fill=hx(0xFFFFFF), radius=bd["w"] // 2, width=2)
        cv.icon(action, (x0 + bd["x"] + 3, y0 + bd["y"] + 3, x0 + bd["x"] + bd["w"] - 3, y0 + bd["y"] + bd["h"] - 3))


def button(cv, b, ramp, label, icon=None, size=18, edge=6, radius=14):
    cv.block(b, ramp=ramp, edge=edge, radius=radius)
    cx, cy = (b[0] + b[2]) / 2, (b[1] + b[3] - edge) / 2
    col = INK if ramp in ("paper", "card", "gold") else 0xFFFFFF
    stroke = 0 if col == INK else 2
    f = cv.font("display", size)
    tw = f.getlength(label) / S
    if icon:
        isz = size + 6
        x = cx - (tw + isz + 6) / 2
        cv.icon(icon, (x, cy - isz / 2, x + isz, cy + isz / 2))
        cv.text((x + isz + 6, cy), label, "display", size, col, "lm", stroke=stroke)
    else:
        cv.text((cx, cy), label, "display", size, col, "mm", stroke=stroke, maxw=b[2] - b[0] - 16)


def ladder(cv, ox, oy, steps, labels, links, step_title, result, btn, sw, sl, compact=False):
    """The fuse ladder: steps (Star open and chosen, Shiny open, Gold locked), the chosen step and its progress button."""
    for i, l in enumerate(links or []):
        cv.box(rr(l, ox, oy), None, fill=hx(RAMP["green"][1] if i == 0 else PAPER_EDGE), radius=3)
    states = [("star", "Stars 3/5", "open", True), ("shiny", "Shiny", "open", False), ("golden", "Gold", "locked", False)]
    for i, (ic, lab, st, chosen) in enumerate(states):
        b = rr(steps[i], ox, oy)
        if st == "locked":
            cv.block(b, ramp="grey", edge=5, radius=12)
        else:
            wash = 0xDDF5FF if ic == "shiny" else 0xFFF1C4
            cv.block(b, top=wash, bottom=wash, edge_c=CARD_EDGE, edge=5, radius=12, outline=4 if chosen else 3, outline_c=RAMP["blue"][1] if chosen else INK)
        pad = (b[2] - b[0]) * 0.14
        cv.icon(ic, (b[0] + pad, b[1] + pad, b[2] - pad, b[3] - 5 - pad), 255 if st != "locked" else 130)
        if st == "locked":
            m = (b[2] - b[0]) * 0.36
            cv.icon("lock", (b[2] - m - 2, b[1] + 2, b[2] - 2, b[1] + m + 2))
        if labels:
            lb = labels[i]
            cv.text((ox + lb["x"] + lb["w"] / 2, oy + lb["y"] + lb["h"] / 2), lab, "bold", 14, RAMP["blue"][3] if chosen else INK_SOFT, "mm", maxw=lb["w"])
    if step_title:
        cv.text((ox + step_title["x"], oy + step_title["y"] + step_title["h"] / 2), "Add star  Stars 3/5" if compact else "Add star", "display", 20, INK, "lm", maxw=step_title["w"])
        cv.text((ox + result["x"], oy + result["y"] + result["h"] / 2), "Star 4: power x1.3, +5 levels", "bold", 15, RAMP["green"][3], "lm", maxw=result["w"])
    b = rr(btn, ox, oy)
    cv.block(b, ramp="grey", edge=6, radius=14)
    cv.grad((b[0] + 2, b[1] + 2, b[0] + (b[2] - b[0]) * 0.58, b[3] - 8), RAMP["pink"][0], RAMP["pink"][1], 12)
    cv.box(b, INK, radius=14, width=3)
    lk = min(26, b[3] - b[1] - 20)
    cv.icon("lock", (b[0] + 10, (b[1] + b[3] - 6) / 2 - lk / 2, b[0] + 10 + lk, (b[1] + b[3] - 6) / 2 + lk / 2))
    # A3: plain ink on the light bar, no outline
    cv.text(((b[0] + 10 + lk + b[2]) / 2, (b[1] + b[3] - 6) / 2), "7 / 12" if compact else "7 / 12 copies", "display", 18, INK, "mm", maxw=b[2] - b[0] - lk - 24)
    if sw:
        bs = rr(sw, ox, oy)
        cv.box(bs, INK, fill=hx(WELL), radius=18, width=3)
        cv.box((bs[0] + 4, bs[1] + 4, bs[0] + 32, bs[3] - 4), INK, fill=hx(0xFFFFFF), radius=14, width=2)
        # up to two lines
        f = cv.font("bold", 14)
        words, lines, cur = "Use other Legendary copies, 3 for 1".split(), [], ""
        for wd in words:
            t2 = (cur + " " + wd).strip()
            if f.getlength(t2) / M_S > sl["w"] and cur:
                lines.append(cur)
                cur = wd
            else:
                cur = t2
        lines.append(cur)
        for li, ln in enumerate(lines[:2]):
            cv.text((ox + sl["x"], oy + sl["y"] + 10 + li * 20), ln, "bold", 14, INK_SOFT, "lm")


def detail_card(cv, page, ox, oy, w, creatures):
    d = page["detail"]
    compact = d.get("compact")
    cv.block((ox, oy, ox + w, oy + d["h"] + 5), ramp="card", edge=5, radius=16)
    a = d["art"]
    t, bt, e, frame = RARITY["Legendary"]
    cv.block(rr(a, ox, oy), top=t, bottom=bt, edge_c=e, edge=5, outline=frame, radius=12 if compact else 16)
    creature(cv, "Stormmane", (ox + a["x"] + 5, oy + a["y"] + 5, ox + a["x"] + a["w"] - 5, oy + a["y"] + a["h"] - 10), creatures)
    n, lv, ra, pw = d["name"], d["level"], d["rarity"], d["power"]
    cv.text((ox + n["x"], oy + n["y"] + n["h"] / 2), "Stormmane", "display", 18 if compact else 26, INK, "lm", maxw=n["w"])
    if compact:
        cv.text((ox + lv["x"] + lv["w"], oy + lv["y"] + lv["h"] / 2), "Lv 18", "bold", 14, INK_SOFT, "rm")
    else:
        cv.text((ox + lv["x"], oy + lv["y"] + lv["h"] / 2), "Level 18", "bold", 16, INK_SOFT, "lm")
    cv.block(rr(ra, ox, oy), top=RARITY["Legendary"][0], bottom=RARITY["Legendary"][1], edge_c=RARITY["Legendary"][2], edge=3, radius=10, outline=2)
    cv.text((ox + ra["x"] + ra["w"] / 2, oy + ra["y"] + (ra["h"] - 3) / 2), "Gold Legendary", "bold", 12, INK, "mm", maxw=ra["w"] - 10)
    ph = pw["h"]
    cv.icon("stat_petpower", (ox + pw["x"], oy + pw["y"], ox + pw["x"] + ph, oy + pw["y"] + ph))
    cv.text((ox + pw["x"] + ph + 6, oy + pw["y"] + ph / 2), "48.2K", "hero", 18 if compact else 22, INK, "lm")
    if d.get("xp"):
        x = d["xp"]
        cv.box(rr(x, ox, oy), INK, fill=hx(WELL), radius=12, width=2)
        cv.grad((ox + x["x"] + 2, oy + x["y"] + 2, ox + x["x"] + x["w"] * 0.62, oy + x["y"] + x["h"] - 2), RAMP["pink"][0], RAMP["pink"][1], 10)
        cv.text((ox + x["x"] + x["w"] / 2, oy + x["y"] + x["h"] / 2), "1.2K / 2K XP", "bold", 13, INK, "mm")
    eq, lu, re = d["equip"], d["levelUp"], d["release"]
    button(cv, (ox + eq["x"], oy + eq["y"], ox + eq["x"] + eq["w"], oy + eq["y"] + eq["h"] + 6), "paper", "Unequip", size=18 if compact else 22)
    button(cv, (ox + lu["x"], oy + lu["y"], ox + lu["x"] + lu["w"], oy + lu["y"] + lu["h"] + 6), "blue", "Lv up 4.6K" if compact else "Level up 4.6K", "level_up" if compact else "coin", 16 if compact else 18)
    button(cv, (ox + re["x"], oy + re["y"], ox + re["x"] + re["w"], oy + re["y"] + re["h"] + 6), "red", "Release", size=15)
    stats = d["stats"] if isinstance(d["stats"], list) else []
    for i, (ic, lab, val) in enumerate([("stat_paint", "Damage boost", "+18%"), ("stat_luck", "Trait: Damage", "+6%")][: len(stats)]):
        s = stats[i]
        cv.icon(ic, (ox + s["x"], oy + s["y"], ox + s["x"] + 24, oy + s["y"] + 24))
        cv.text((ox + s["x"] + 32, oy + s["y"] + 12), lab, "bold", 14, INK_SOFT, "lm")
        cv.text((ox + s["x"] + s["w"], oy + s["y"] + 12), val, "hero", 16, INK, "rm")
    if compact:
        lad, ex = d["ladder"], d["extra"]
        b = lad["button"]
        ladder(cv, ox, oy, lad["steps"], None, None, ex["stepTitle"], ex["result"], {"x": b["x"], "y": b["y"], "w": b["w"], "h": b["h"] + 6},
               ex["switch"], ex["switchLabel"], compact=True)


def upgrade_card(cv, u, ox, oy, w):
    cv.block((ox, oy, ox + w, oy + u["h"] + 5), ramp="card", edge=5, radius=16)
    ti = u["title"]
    cv.text((ox + ti["x"], oy + ti["y"] + ti["h"] / 2), "Upgrade", "display", 22, INK, "lm")
    ladder(cv, ox, oy, u["steps"], u["stepLabels"], u["links"], u["stepTitle"], u["result"], u["button"], u["switch"], u["switchLabel"])


def render(m, out, fonts, bg, creatures, name):
    page, s, bands = m["page"], m["shell"], m["bands"]
    W, H = m["screen"]["w"], m["screen"]["h"]
    cv = C(W, H, fonts, bg)
    px, py = s["x"], s["y"]
    # the panel shell: pink header slab, paper body
    cv.block((px, py, px + s["w"], py + s["h"] + 8), ramp="paper", edge=8, radius=24, outline=5)
    cv.grad((px + 3, py + 3, px + s["w"] - 3, py + s["header"]), RAMP["pink"][0], RAMP["pink"][1], 22)
    cv.box((px, py + s["header"], px + s["w"], py + s["header"] + 4), None, fill=hx(INK), radius=0)
    hs = s["header"]
    cv.icon("pets", (px + 12, py - 6, px + 12 + hs, py + hs - 6))
    cv.text((px + 22 + hs, py + hs / 2), "PETS", "hero", hs * 0.55, 0xFFFFFF, "lm", stroke=3)
    cb = (px + s["w"] - 8 - (hs - 10), py + 5, px + s["w"] - 8, py + hs - 5)
    button(cv, cb, "red", "")
    cv.icon("close", (cb[0] + 8, cb[1] + 6, cb[2] - 8, cb[3] - 12))
    ox, oy = px + bands["contentX"], py + bands["contentY"]
    phone = page["mode"] == "phone"
    # team strip
    st = page["strip"]
    cv.block(rr(st["rect"], ox, oy), ramp="paper", edge=5, radius=16)
    lb = st["label"]
    cv.text((ox + lb["x"], oy + lb["y"] + lb["h"] * 0.3), "Team", "display", 16 if phone else 20, INK, "lm", maxw=lb["w"])
    cv.text((ox + lb["x"], oy + lb["y"] + lb["h"] * 0.78), "2 of 3" if phone else "2 of 3 out", "bold", 13, RAMP["pink"][3], "lm", maxw=lb["w"])
    for i, sl in enumerate(st["slots"]):
        b = rr(sl, ox, oy)
        if i < 2:
            pet = PETS[i]
            t, bt, e, fr = RARITY[pet[1]]
            cv.block(b, top=t, bottom=bt, edge_c=e, edge=4, radius=10, outline=fr)
            creature(cv, pet[0], (b[0] + 4, b[1] + 3, b[2] - 4, b[3] - 7), creatures)
        elif i == 2:
            cv.box(b, INK_SOFT, fill=hx(WELL), radius=10, width=3, dash=True)
            cv.icon("plus", (b[0] + 8, b[1] + 8, b[2] - 8, b[3] - 8))
        else:
            cv.block(b, ramp="grey", edge=3, radius=10)
            cv.icon("lock", (b[0] + 6, b[1] + 5, b[2] - 6, b[3] - 8))
    bo = st["boost"]
    if bo["w"] > 0:
        cv.text((ox + bo["x"] + bo["w"], oy + bo["y"] + bo["h"] * 0.25), "Team boost", "bold", 13, INK_SOFT, "rm")
        cv.text((ox + bo["x"] + bo["w"], oy + bo["y"] + bo["h"] * 0.72), "+24% coins", "display", 20, RAMP["green"][3], "rm")

    def lst(v):  # an empty Lua table comes out of serde as {}
        return v if isinstance(v, list) else []
    for i, c in enumerate(lst(st["chips"])):
        button(cv, rr(c, ox, oy), "paper", "Power" if i == 0 else "All", size=14, edge=4, radius=12)
    if isinstance(page.get("filter"), dict):
        fb = rr(page["filter"], ox, oy)
        button(cv, fb, "paper", "", edge=4, radius=12)
        cv.icon("leaderboard", (fb[0] + 10, fb[1] + 8, fb[2] - 10, fb[3] - 12))
    for i, c in enumerate(lst(page["chips"])):
        button(cv, rr(c, ox, oy), "paper", "Sort: Power" if i == 0 else "Show: All", size=14, edge=4, radius=12)
    # grid well, clipped to the well
    g = page["grid"]
    wb = rr(g["well"], ox, oy)
    cv.box(wb, INK, fill=hx(WELL), radius=16, width=3)
    base = cv.img
    cv.img = Image.new("RGBA", base.size, (0, 0, 0, 0))
    for i, cell in enumerate(m["cells"]):
        if i > 0:  # "Get more pets" is the first tile
            pet_tile(cv, PETS[i - 1], cell, m["tile"], wb[0], wb[1], i == 1, creatures)
        else:
            x0, y0 = wb[0] + cell["x"], wb[1] + cell["y"]
            cv.block((x0, y0, x0 + cell["w"], y0 + cell["h"]), ramp="pink", edge=5, radius=16)
            t = m["tile"]
            cv.icon("egg", (x0 + t["art"]["x"], y0 + t["art"]["y"], x0 + t["art"]["x"] + t["art"]["w"], y0 + t["art"]["y"] + t["art"]["h"]))
            cv.text((x0 + cell["w"] / 2, y0 + t["look"]["y"] + 7), "11 / 40", "bold", 12, 0xFFFFFF, "mm", stroke=1.5)
            cv.text((x0 + cell["w"] / 2, y0 + t["name"]["y"] + 9), "Get more pets", "display", 13, 0xFFFFFF, "mm", stroke=1.5, maxw=cell["w"] - 12)
    mask = Image.new("L", cv.img.size, 0)
    ImageDraw.Draw(mask).rectangle((wb[0] * S, wb[1] * S + 3 * S, wb[2] * S, wb[3] * S - 3 * S), fill=255)
    grid_img = cv.img
    grid_img.putalpha(Image.composite(grid_img.getchannel("A"), Image.new("L", mask.size, 0), mask))
    base.alpha_composite(grid_img)
    cv.img = base
    # the detail column (clipped to its height: what the player sees without scrolling)
    dc = page["detailCol"]
    db = rr(dc, ox, oy)
    dw = dc["w"] if page["mode"] == "three" else dc["w"] - 8
    base = cv.img
    cv.img = Image.new("RGBA", base.size, (0, 0, 0, 0))
    detail_card(cv, page, db[0], db[1], dw, creatures)
    mask = Image.new("L", cv.img.size, 0)
    ImageDraw.Draw(mask).rectangle((db[0] * S - 8 * S, db[1] * S - 8 * S, db[2] * S + 8 * S, db[3] * S), fill=255)
    det = cv.img
    det.putalpha(Image.composite(det.getchannel("A"), Image.new("L", mask.size, 0), mask))
    base.alpha_composite(det)
    cv.img = base
    if page["detailContentH"] > dc["h"]:
        frac = dc["h"] / page["detailContentH"]
        cv.box((db[2] - 6, db[1] + 2, db[2] - 1, db[1] + 2 + (dc["h"] - 4) * frac), None, fill=hx(INK_FAINT, 180), radius=3)
    if page.get("upgradeCol"):
        uc = page["upgradeCol"]
        upgrade_card(cv, page["upgrade"], ox + uc["x"], oy + uc["y"], uc["w"])
    cv.save(os.path.join(out, "pets_one_mock_%s.png" % name))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("layout")
    ap.add_argument("out")
    ap.add_argument("--fonts", required=True)
    ap.add_argument("--bg")
    ap.add_argument("--creatures", required=True)
    a = ap.parse_args()
    data = json.load(open(a.layout))
    for k in ("pc", "phone"):
        render(data[k], a.out, a.fonts, a.bg, a.creatures, k)
        print("wrote", os.path.join(a.out, "pets_one_mock_%s.png" % k))
