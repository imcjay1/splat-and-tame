#!/usr/bin/env python3
"""Rebuild the premium12 icons from their sources: cut, outline, compose, store pictures, contact lists.

  python3 tools/ui7/make12.py SRC [key ...]
SRC: the Runway sheets named in icons12.json, SRC/renders/<key>.png (made here when missing), SRC/pods/<PodId>.png
(render_pods.py), SRC/renders/_dribbles.png and _rollodillo.png (render_animal.py). See docs/icons12.md.
"""
import json
import os
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import cut_icons as cut  # noqa: E402

R = json.load(open(f"{HERE}/icons12.json"))
OUT, STORE = f"{ROOT}/assets/ui7/icons", f"{ROOT}/assets/store"
SRC, ONLY = os.path.abspath(sys.argv[1]), set(sys.argv[2:])
made = []


def want(k):
    return k != "-" and (not ONLY or k in ONLY)


def fin(a, key, **base):
    o = {**base, **R["perKey"].get(key, {})}
    o["dark"] = o.pop("lift", 0.0)
    cut.finish(a, f"{OUT}/{key}.png", **o)
    made.append(key)


def icon(key):
    return Image.open(f"{OUT}/{key}.png").convert("RGBA")


def save(im, key):
    cut.palette_png(np.array(im)).save(f"{OUT}/{key}.png", optimize=True)
    made.append(key)


def layer(path, width, sat=1.0):
    a = cut.load(path)
    a[..., :3] = cut.grade(a[..., :3], sat, 1.0)
    im = Image.fromarray(a.astype(np.uint8), "RGBA")
    im = im.crop(im.getbbox())
    return im.resize((width, round(im.height * width / im.width)), Image.LANCZOS)


def sheets():
    for s in R["sheets"]:
        if not any(want(n) for n in s["names"]):
            continue
        c, r = (int(v) for v in s["grid"].split("x"))
        cells = cut.cut_sheet(cut.load(f"{SRC}/{s['file']}"), c, r, 0.004)
        for i, n in enumerate(s["names"]):
            if want(n):
                fin(cells[(i // c, i % c)], n, **s.get("opts", {}))


def renders():
    for k, args in R["renders"].items():
        if want(k):
            p = f"{SRC}/renders/{k}.png"
            if not os.path.exists(p):
                subprocess.run([sys.executable, f"{HERE}/render_kit_icon.py", p, *args.split(), "size=768"], check=True,
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            fin(cut.load(p), k, sat=1.0)
    for k, pod in R["pods"].items():
        p = f"{SRC}/pods/{pod}.png"
        if want(k) and os.path.exists(p):
            fin(cut.load(p), k, sat=1.0)


def animals():
    """The exclusive animals are always their real models. A missing render only means the model is not ready."""
    p = f"{SRC}/renders/_%s.png"
    for k, n in R["animals"].items():
        if want(k) and os.path.exists(p % n):
            fin(cut.load(p % n), k, sat=1.12)
    if want("store_startersplash") and os.path.exists(p % "dribbles"):
        # Dribbles climbs out of a paint tin; the front half of the tin lies over his feet
        cv = Image.new("RGBA", (1500, 1500))
        tin, front = Image.open(p % "_tin"[1:]).convert("RGBA"), Image.open(p % "tin_front").convert("RGBA")
        k = 900 / 800
        size = (round(tin.width * k), round(tin.height * k))
        tin, front = tin.resize(size, Image.LANCZOS), front.resize(size, Image.LANCZOS)
        ox, oy = 750 - size[0] // 2, 640
        fence, coin = layer(p % "fence", 1180), layer(f"{SRC}/renders/coin.png", 420)
        cv.alpha_composite(fence, (120, 1290 - fence.height))
        cv.alpha_composite(tin, (ox, oy))
        dog = layer(p % "dribbles", 1160, 1.12)
        cv.alpha_composite(dog, (750 - dog.width // 2 - 5, 72))
        # what hangs below the rim outside the tin (the ears) stays in front of it
        cv.alpha_composite(front, (ox, oy))
        cv.alpha_composite(coin, (1000, 1040))
        fin(np.array(cv).astype(np.float32), "store_startersplash")


    three = [p % n for n in ("astrotter", "swatchtail", "blendle")]
    if want("store_masterpieceset") and all(os.path.exists(q) for q in three):
        # all three animals climb out of the frame: this item has no chance in it, so the picture shows exactly what comes
        cv = Image.new("RGBA", (1500, 1500))
        pod = layer(f"{SRC}/pods/MasterpiecePod.png", 1120)
        cv.alpha_composite(pod, (150, 20))
        for q, w, x, y in ((three[0], 760, 440, 300), (three[1], 760, 30, 740), (three[2], 700, 780, 790)):
            im = layer(q, w, 1.12)
            edge = im.getchannel("A").filter(ImageFilter.MaxFilter(17))        # ink between the animals too
            cv.paste(Image.new("RGBA", im.size, (*cut.INK, 255)), (x, y), edge)
            cv.alpha_composite(im, (x, y))
        fin(np.array(cv).astype(np.float32), "store_masterpieceset")


def composed():
    if want("node_alphahunter"):
        # the Alpha itself in the sights: a second crown would only be taken for the crown
        ring = np.array(icon("node_splatcrit"))
        yy, xx = np.mgrid[0:512, 0:512] - 256
        ring[np.hypot(xx, yy) < 118] = 0                           # the paint drop goes, the ring and its ticks stay
        cv = Image.fromarray(ring, "RGBA")
        cv.alpha_composite(icon("alpha").resize((350, 350), Image.LANCZOS), (81, 78))
        save(cv, "node_alphahunter")
    for k, src in R["locked"].items():
        if want(k) and os.path.exists(f"{OUT}/{src}.png"):
            a = np.array(icon(src)).astype(np.float32)
            a[..., :3] = cut.grade(a[..., :3], 0.18, 0.92)
            save(Image.fromarray(a.astype(np.uint8), "RGBA"), k)
    for k, src in R["copies"].items():
        if want(k):
            Image.open(f"{OUT}/{src}.png").save(f"{OUT}/{k}.png", optimize=True)
            made.append(k)
    bow = None
    for k, src in R["gifts"].items():
        if want(k) and os.path.exists(f"{OUT}/{src}.png"):
            if bow is None:
                bow = icon("store_ribbon").resize((236, 236), Image.LANCZOS)
            cv = Image.new("RGBA", (512, 512))
            cv.alpha_composite(icon(src).resize((462, 462), Image.LANCZOS), (4, 4))
            cv.alpha_composite(bow, (276, 270))
            save(cv, k)


def tile_art(key, product, colour):
    """The picture Roblox shows on a pass or product: opaque, the subject inside the circle Roblox crops to."""
    base = np.array([int(colour[i:i + 2], 16) for i in (0, 2, 4)], np.float32)
    n = 1024
    y, x = np.mgrid[0:n, 0:n] - (n - 1) / 2
    r = np.hypot(x, y) / (n / 2)
    light = np.clip(base + (255 - base) * 0.62, 0, 255)
    t = np.clip(r / 1.15, 0, 1)[..., None] ** 1.3
    bg = light * (1 - t) + base * t
    ray = (np.floor((np.arctan2(y, x) / (2 * np.pi) + 0.02) * 24) % 2)[..., None]
    bg = bg + ray * 13 * np.clip(r, 0, 1)[..., None]
    bg = bg * (1 - 0.22 * np.clip(r - 0.75, 0, 1)[..., None])
    im = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    # our splat, big and pale, behind the subject
    sp = icon("stat_paint").resize((n, n), Image.LANCZOS).rotate(18, Image.BICUBIC).getchannel("A")
    im.alpha_composite(Image.composite(Image.new("RGBA", (n, n), (255, 255, 255, 86)), Image.new("RGBA", (n, n)), sp))
    a = np.array(icon(key))
    ys, xs = np.where(a[..., 3] > 60)
    cx, cy = (xs.min() + xs.max()) / 2, (ys.min() + ys.max()) / 2
    k = n * 0.455 / np.hypot(xs - cx, ys - cy).max()            # furthest corner of the subject just inside the circle
    k = min(k, n * 0.80 / max(np.ptp(xs), np.ptp(ys)))
    s = icon(key).resize((round(512 * k),) * 2, Image.LANCZOS)
    at = (round(n / 2 - cx * k), round(n / 2 - cy * k))
    sh = Image.new("RGBA", (n, n))
    sh.paste(Image.new("RGBA", s.size, (20, 18, 60, 120)), (at[0], at[1] + 22), s.getchannel("A"))
    im.alpha_composite(sh.filter(ImageFilter.GaussianBlur(12)))
    im.alpha_composite(s, (max(0, at[0]), max(0, at[1])), (max(0, -at[0]), max(0, -at[1])))
    im.convert("RGB").resize((512, 512), Image.LANCZOS).save(f"{STORE}/store12_{product}.png", optimize=True)


def main():
    sheets()
    renders()
    animals()
    composed()
    for product, (key, colour) in R["storeArt"].items():
        if want(key) and os.path.exists(f"{OUT}/{key}.png"):
            tile_art(key, product, colour)
    print(len(made), "icons:", " ".join(made))


main()
