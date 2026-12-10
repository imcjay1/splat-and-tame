"""UI and VFX image assets for Splat and Tame (ORIGINAL procedural art; no pack content). Spec: docs/ui_vfx_spec.md section 7.3.
python3 ui_art.py [batch]   batch = white | glyphs | colour | all (default all)
Every shape is drawn at 4x and box-filtered down, so edges are anti-aliased. White assets are written with RGB = pure white on
EVERY pixel and only alpha varying, so they never show grey fringes when tinted or filtered. Black assets do the same with black."""
import math, os, random, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
UI, VFX = os.path.join(ROOT, "ui"), os.path.join(ROOT, "vfx")
SS = 4
INK = (0x1B, 0x1B, 0x2F)

# ------------------------------------------------------------------ helpers
def grid(w, h, cx=None, cy=None):
    """Pixel-centre coordinates relative to (cx, cy) (default: image centre)."""
    cx = w / 2 if cx is None else cx; cy = h / 2 if cy is None else cy
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    return x + 0.5 - cx, y + 0.5 - cy

def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1); return t * t * (3 - 2 * t)

def mask_ss(w, h, fn):
    """Draw a mask at SS x size with fn(draw, s) (s = scale), return float alpha 0..1 at (w, h)."""
    im = Image.new("L", (w * SS, h * SS), 0); fn(ImageDraw.Draw(im), SS)
    return np.asarray(im.resize((w, h), Image.BOX), dtype=np.float32) / 255.0

def solid(alpha, rgb=(255, 255, 255)):
    """RGBA from alpha with a constant colour on every pixel (no fringes)."""
    a = np.clip(alpha, 0, 1); h, w = a.shape
    out = np.empty((h, w, 4), np.uint8); out[..., 0], out[..., 1], out[..., 2] = rgb; out[..., 3] = np.round(a * 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")

def shaded(alpha, grey):
    """White with per-pixel grey level (1 = white). Used where the spec asks for a darker rim or lower shading."""
    a = np.clip(alpha, 0, 1); g = np.clip(grey, 0, 1); h, w = a.shape
    out = np.empty((h, w, 4), np.uint8); v = np.round(g * 255).astype(np.uint8)
    out[..., 0] = v; out[..., 1] = v; out[..., 2] = v; out[..., 3] = np.round(a * 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")

def blur(a, r):
    im = Image.fromarray(np.round(np.clip(a, 0, 1) * 255).astype(np.uint8), "L").filter(ImageFilter.GaussianBlur(r))
    return np.asarray(im, dtype=np.float32) / 255.0

def save(img, folder, name, size):
    assert img.size == size, (name, img.size, size)
    os.makedirs(folder, exist_ok=True); p = os.path.join(folder, name); img.save(p, optimize=True); WROTE.append(os.path.relpath(p, ROOT)); return img

def poly(d, pts, s, fill=255):
    d.polygon([(x * s, y * s) for x, y in pts], fill=fill)

def ell(d, cx, cy, rx, ry, s, fill=255):
    d.ellipse([(cx - rx) * s, (cy - ry) * s, (cx + rx) * s, (cy + ry) * s], fill=fill)

def thick_line(d, pts, w, s, fill=255):
    d.line([(x * s, y * s) for x, y in pts], fill=fill, width=int(round(w * s)), joint="curve")
    for x, y in (pts[0], pts[-1]): ell(d, x, y, w / 2, w / 2, s, fill)

def star_pts(cx, cy, n, ro, ri, rot=-math.pi / 2):
    return [(cx + (ro if i % 2 == 0 else ri) * math.cos(rot + i * math.pi / n), cy + (ro if i % 2 == 0 else ri) * math.sin(rot + i * math.pi / n)) for i in range(2 * n)]

def splat_pts(cx, cy, r, seed, lobes=9, spike=0.32, wob=0.08, n=180):
    rnd = random.Random(seed); ph = [rnd.uniform(0, 6.28) for _ in range(4)]; amp = [rnd.uniform(0.6, 1.0) for _ in range(lobes)]
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n; k = int((a / (2 * math.pi)) * lobes) % lobes
        sp = max(0.0, math.cos(a * lobes / 2 + ph[0])) ** 6 * amp[k]
        rr = r * (0.80 + spike * sp + wob * math.sin(a * 3 + ph[1]) + 0.5 * wob * math.sin(a * 7 + ph[2]))
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return pts

def droplets(d, cx, cy, r, seed, n, s, rmin=1.15, rmax=1.6, smin=0.05, smax=0.12):
    rnd = random.Random(seed + 99)
    for i in range(n):
        a = rnd.uniform(0, 6.28); dd = r * rnd.uniform(rmin, rmax); sz = r * rnd.uniform(smin, smax)
        x, y = cx + dd * math.cos(a), cy + dd * math.sin(a); ell(d, x, y, sz, sz, s)
        if rnd.random() < 0.5:                                                     # a tail joining the drop towards the blob
            x2, y2 = cx + (dd - sz * 2.2) * math.cos(a), cy + (dd - sz * 2.2) * math.sin(a); thick_line(d, [(x, y), (x2, y2)], sz * 0.9, s)

WROTE = []

def edge_fade(a, px=6):
    """Force alpha to 0 at the image border (soft over px) so nothing bleeds when the image is tiled, sliced or filtered."""
    h, w = a.shape; y, x = np.mgrid[0:h, 0:w]
    e = np.minimum(np.minimum(x + 0.5, w - x - 0.5), np.minimum(y + 0.5, h - y - 0.5))
    return a * smooth(0.5, px, e)

# ------------------------------------------------------------------ batch 1: white and black shapes
def shadow_soft_9s():
    a = mask_ss(128, 128, lambda d, s: d.rounded_rectangle([16 * s, 16 * s, 112 * s, 112 * s], radius=24 * s, fill=255))
    a = blur(a, 8) * 0.6 / max(blur(a, 8).max(), 1e-6)
    x, y = grid(128, 128); edge = np.minimum(np.minimum(x + 64, 64 - x), np.minimum(y + 64, 64 - y)); a *= smooth(0, 6, edge)
    return save(solid(a, (0, 0, 0)), UI, "shadow_soft_9s.png", (128, 128))

def glow_soft():
    x, y = grid(256, 256); r = np.hypot(x, y); sig = 128 / 3.0
    g = np.exp(-r * r / (2 * sig * sig)); g128 = math.exp(-128 * 128 / (2 * sig * sig)); a = np.clip((g - g128) / (1 - g128), 0, 1)
    return save(solid(a), UI, "glow_soft.png", (256, 256))

def ring(size, R, thick, soft, alpha=1.0):
    x, y = grid(size, size); r = np.hypot(x, y); d = np.abs(r - R) - thick / 2
    return np.exp(-np.clip(d, 0, None) ** 2 / (2 * soft * soft)) * alpha

def glow_ring():
    return save(solid(ring(256, 100, 12, 6)), UI, "glow_ring.png", (256, 256))

def rays_12():
    x, y = grid(512, 512); r = np.hypot(x, y); th = np.degrees(np.arctan2(y, x)) % 360
    rel = (th + 7.5) % 30 - 7.5                                                    # distance in degrees from the nearest ray axis
    idx = np.floor(((th + 7.5) % 360) / 30).astype(int)
    half = 7.5 * np.clip(r / 256, 0.15, 1)                                         # rays widen to 15 deg at the rim
    ang = 1 - smooth(half - 2.0, half + 1.0, np.abs(rel))
    inten = np.where(idx % 2 == 0, 1.0, 0.6)                                       # alternating strength
    a = ang * inten * (1 - smooth(140, 256, r)) * smooth(40, 52, r)
    return save(solid(a), UI, "rays_12.png", (512, 512))

def vignette():
    x, y = grid(512, 512); d = np.hypot(x / 256, y / 256)
    return save(solid(0.9 * smooth(0.55, math.sqrt(2), d), (0, 0, 0)), UI, "vignette.png", (512, 512))

def frame_base(extra=None):
    def f(d, s):
        d.rounded_rectangle([2 * s, 2 * s, 126 * s, 126 * s], radius=22 * s, fill=205)
        d.rectangle([22 * s, 9 * s, 106 * s, 12 * s], fill=255)                          # 3 px lighter bevel along the top inner edge
        d.rounded_rectangle([12 * s, 12 * s, 116 * s, 116 * s], radius=13 * s, fill=0)
        if extra: extra(d, s)
    return mask_ss(128, 128, f)

def rarity_frame_9s():
    return save(solid(frame_base()), UI, "rarity_frame_9s.png", (128, 128))

def rarity_frame_mythic():
    def wings(d, s):
        for sx in (1, -1):                                                         # three-feather wing on each top corner, sweeping up and out
            ox, oy = 64 + sx * 36, 21                                              # inside the 32 px corner tile so 9-slicing keeps them whole
            for k, (L, ang) in enumerate(((23, 42), (19, 22), (14, 4))):
                a = math.radians(ang); ux, uy = sx * math.cos(a), -math.sin(a); px, py = -uy, ux
                w = 4.5 - 0.8 * k
                pts = [(ox + ux * L * t + px * w * math.sin(math.pi * t) ** 0.7, oy + uy * L * t + py * w * math.sin(math.pi * t) ** 0.7) for t in np.linspace(0, 1, 16)]
                pts += [(ox + ux * L * t - px * w * math.sin(math.pi * t) ** 0.7, oy + uy * L * t - py * w * math.sin(math.pi * t) ** 0.7) for t in np.linspace(1, 0, 16)]
                poly(d, pts, s, 255)
    return save(solid(frame_base(wings)), UI, "rarity_frame_mythic.png", (128, 128))

def rarity_frame_secret():
    def stars(d, s):
        d.rounded_rectangle([18 * s, 18 * s, 110 * s, 110 * s], radius=9 * s, outline=230, width=2 * s)   # thin inner second line
        for cx, cy in ((10, 10), (118, 10), (10, 118), (118, 118)):
            d.polygon([(x * s, y * s) for x, y in star_pts(cx, cy, 4, 11, 3.2)], fill=255)
    return save(solid(frame_base(stars)), UI, "rarity_frame_secret.png", (128, 128))

def cell_bg_radial():
    x, y = grid(128, 128, 64, 54); r = np.hypot(x / 64, (y / 64) * 1.05)
    return save(solid(edge_fade(0.9 * (1 - smooth(0.0, 1.0, r)) ** 1.2, 10)), UI, "cell_bg_radial.png", (128, 128))

def confetti_atlas():
    def shape(d, k, cx, cy, s):
        v, rot = k % 8, (k // 8) * 0.6 + 0.35
        R = lambda pts: [(cx + (px * math.cos(rot) - py * math.sin(rot)), cy + (px * math.sin(rot) + py * math.cos(rot))) for px, py in pts]
        if v == 0: poly(d, R([(-14, -7), (14, -7), (14, 7), (-14, 7)]), s)
        elif v == 1:
            pts = [(-18 + t * 3, 10 * math.sin(t * 0.55)) for t in range(13)]; thick_line(d, R(pts), 7, s)
        elif v == 2: ell(d, cx, cy, 11, 11, s)
        elif v == 3: poly(d, R([(0, -15), (14, 11), (-14, 11)]), s)
        elif v == 4: poly(d, R(star_pts(0, 0, 5, 16, 7)), s)
        elif v == 5:
            pts = [(-20 + t * 2.5, 6 * math.sin(t * 0.9)) for t in range(17)]; thick_line(d, R(pts), 5, s)
        elif v == 6: poly(d, R([(0, -16), (10, 0), (0, 16), (-10, 0)]), s)
        else:
            im2 = [(14 * math.cos(a), 14 * math.sin(a)) for a in np.linspace(-math.pi / 2, math.pi / 2, 24)] + [(6 * math.cos(a), 12 * math.sin(a)) for a in np.linspace(math.pi / 2, -math.pi / 2, 24)]
            poly(d, R(im2), s)
    def f(d, s):
        for k in range(16): shape(d, k, (k % 4) * 64 + 32, (k // 4) * 64 + 32, s)
    return save(solid(mask_ss(256, 256, f)), UI, "confetti_atlas.png", (256, 256))

def splat_alpha(size, seed, inner=0.85, r_frac=0.30, drops=10):
    def f(d, s):
        c = size / 2; r = size * r_frac
        poly(d, splat_pts(c, c, r, seed), s); droplets(d, c, c, r, seed, drops, s, rmax=1.45)   # everything stays inside the cell
    m = mask_ss(size, size, f)
    core = blur((m > 0.5).astype(np.float32), size / 64)                          # inner shading: 85 percent inside, full at the rim band
    return m * np.where(core > 0.98, inner, inner + (1 - inner) * smooth(0.98, 0.6, core))

def splat_ui_atlas():
    a = np.zeros((512, 512), np.float32)
    for k in range(4):
        cx, cy = (k % 2) * 256, (k // 2) * 256; a[cy:cy + 256, cx:cx + 256] = splat_alpha(256, 40 + k)
    return save(solid(a), UI, "splat_ui_atlas.png", (512, 512))

def stripes_tile():
    x, y = grid(64 * SS, 64 * SS, 0, 0); p = 32 * SS; w = 12 * math.sqrt(2) * SS       # (x + y) period 32 px tiles in 64; 12 px wide across the stripe
    m = ((x + y) % p) < w
    a = np.asarray(Image.fromarray((m * 255).astype(np.uint8)).resize((64, 64), Image.BOX), dtype=np.float32) / 255
    return save(solid(a * 0.5), UI, "stripes_tile.png", (64, 64))

def bolt_path(w, h, seed, segs=7, jag=0.22):
    rnd = random.Random(seed); xs = [w * 0.55]
    for i in range(1, segs + 1): xs.append(w * (0.5 + rnd.uniform(-jag, jag) * (1 if i % 2 else -1)))
    return [(x, h * (0.04 + 0.92 * i / segs)) for i, x in enumerate(xs)]

def bolt_pts(w, h, seed, segs=7, width=0.16, jag=0.22):
    rnd = random.Random(seed); xs = [w * 0.55]; pts = []
    ys = [h * (0.04 + 0.92 * i / segs) for i in range(segs + 1)]
    for i in range(1, segs + 1): xs.append(w * (0.5 + rnd.uniform(-jag, jag) * (1 if i % 2 else -1)))
    L, Rr = [], []
    for i, (x, y) in enumerate(zip(xs, ys)):
        t = 1 - i / segs; hw = w * width * (0.25 + 0.75 * t)
        L.append((x - hw, y)); Rr.append((x + hw, y + h * 0.03))
    return L + Rr[::-1]

def lightning_bolt_ui():
    core = mask_ss(256, 512, lambda d, s: poly(d, bolt_pts(256, 512, 7, width=0.11), s))
    halo = blur(core, 14) * 0.55
    return save(solid(edge_fade(np.maximum(core, halo), 8)), UI, "lightning_bolt_ui.png", (256, 512))

def badge_ribbon():
    def f(d, s):
        poly(d, [(26, 8), (230, 8), (230, 64), (26, 64)], s, 255)                      # main band
        for sx, x0, x1 in ((1, 0, 30), (-1, 256, 226)):                               # V-notched tails, a little lower, darker (folded behind)
            poly(d, [(x0, 18), (x1 + sx * 0, 18), (x1, 76), (x0, 76), (x0 + sx * 14, 47)], s, 190)
            poly(d, [(x1, 64), (x1 + sx * 0, 76), (x1 - sx * 0, 76), (x1 + sx * (-4 if sx > 0 else 4), 64)], s, 150)
        poly(d, [(26, 64), (30, 76), (30, 64)], s, 140); poly(d, [(230, 64), (226, 76), (226, 64)], s, 140)   # fold shading
    a = mask_ss(256, 80, f); return save(solid(a), UI, "badge_ribbon.png", (256, 80))

def banner_ribbon_9s():
    def f(d, s):
        poly(d, [(56, 70), (118, 70), (118, 124), (56, 124), (30, 124), (50, 97), (30, 70)], s, 185)       # left end hanging below
        poly(d, [(456, 70), (394, 70), (394, 124), (456, 124), (482, 124), (462, 97), (482, 70)], s, 185)  # right end
        poly(d, [(80, 96), (118, 96), (118, 124), (80, 124)], s, 185)
        poly(d, [(80, 8), (432, 8), (432, 96), (80, 96)], s, 255)                                         # main band (stretches 120..392)
        poly(d, [(80, 96), (104, 124), (104, 96)], s, 130); poly(d, [(432, 96), (408, 124), (408, 96)], s, 130)   # fold shading
    return save(solid(mask_ss(512, 128, f)), UI, "banner_ribbon_9s.png", (512, 128))

def sparkle(size, ro, ri, glow=0.45):
    core = mask_ss(size, size, lambda d, s: poly(d, star_pts(size / 2, size / 2, 4, ro, ri), s))
    x, y = grid(size, size); r = np.hypot(x, y); halo = np.exp(-(r / (size * 0.16)) ** 2) * glow
    return np.maximum(core, halo * (1 - smooth(size * 0.38, size * 0.5, r)))

def sparkle_4pt():
    return save(solid(sparkle(128, 60, 7)), UI, "sparkle_4pt.png", (128, 128))

def panel_header_pattern():
    rnd = random.Random(5)
    def f(d, s):
        for k in range(9):                                                         # drips from the top edge (wrapped so the tile repeats in x)
            x = rnd.uniform(0, 256); L = rnd.uniform(12, 40); w = rnd.uniform(6, 12)
            for off in (-256, 0, 256):
                poly(d, [(x + off - w / 2, -2), (x + off + w / 2, -2), (x + off + w / 2, L), (x + off - w / 2, L)], s); ell(d, x + off, L, w / 2 + 1, w / 2 + 1, s)
        for k in range(16):
            x, y, r = rnd.uniform(0, 256), rnd.uniform(18, 58), rnd.uniform(1.5, 4)
            for off in (-256, 0, 256): ell(d, x + off, y, r, r, s)
        d.rectangle([0, 0, 256 * s, 3 * s], fill=255)
    return save(solid(mask_ss(256, 64, f)), UI, "panel_header_pattern.png", (256, 64))

# VFX
def vfx_paint_droplet():
    def f(d, s):
        poly(d, [(32 + 13 * math.cos(a), 38 + 15 * math.sin(a)) for a in np.linspace(0, math.pi, 30)] + [(32, 8)], s)
    m = mask_ss(64, 64, f)
    x, y = grid(64, 64, 27, 34); hl = np.exp(-(x * x + y * y) / 20)
    return save(solid(m * (0.88 + 0.12 * hl)), VFX, "vfx_paint_droplet.png", (64, 64))

def splat_decal(i):
    seed = 70 + i
    def f(d, s):
        poly(d, splat_pts(256, 256, 150, seed, lobes=8 + i, spike=0.30, wob=0.09), s)
        droplets(d, 256, 256, 150, seed, 6 + i * 2, s, rmin=1.12, rmax=1.45, smin=0.05, smax=0.12)
    m = mask_ss(512, 512, f)
    rim = 1 - blur((m > 0.5).astype(np.float32), 3)                                # 1 at the edge, 0 inside
    grey = 1 - 0.04 * smooth(0.2, 0.6, rim + (1 - m))
    return save(shaded(m, grey), VFX, "vfx_splat_decal_%d.png" % i, (512, 512))

def vfx_splat_burst():
    """16-frame flipbook in 256 px cells; every frame stays inside its cell (max radius about 118 px)."""
    out = np.zeros((1024, 1024), np.float32)
    for k in range(16):
        t = k / 15.0
        def f(d, s, t=t):
            c = 128
            if t < 0.2:                                                            # dot growing
                r = 8 + 37 * (t / 0.2); ell(d, c, c, r, r, s)
            elif t < 0.55:                                                         # crown splash: blob with growing spikes and first drops
                u = (t - 0.2) / 0.35; r = 45 + 20 * u
                poly(d, splat_pts(c, c, r, 5, lobes=10, spike=0.30 + 0.30 * u, wob=0.05), s)
                droplets(d, c, c, r, 5, int(4 + 8 * u), s, rmin=1.15, rmax=1.25 + 0.35 * u, smin=0.06, smax=0.12)
            else:                                                                  # scattered droplets drifting out, core shrinking
                u = (t - 0.55) / 0.45; r = 65 * (1 - u) + 8
                if r > 12: poly(d, splat_pts(c, c, r * 0.75, 5, lobes=10, spike=0.3, wob=0.05), s)
                droplets(d, c, c, 65, 5, 12, s, rmin=1.25 + 0.2 * u, rmax=1.6 + 0.15 * u, smin=0.06 * (1 - 0.5 * u), smax=0.12 * (1 - 0.5 * u))
        cell = mask_ss(256, 256, f)
        fade = 1.0 if k < 12 else 1 - (k - 11) / 5.0                               # fade over the last 4 frames
        out[(k // 4) * 256:(k // 4) * 256 + 256, (k % 4) * 256:(k % 4) * 256 + 256] = cell * fade
    return save(solid(out), VFX, "vfx_splat_burst.png", (1024, 1024))

def vfx_muzzle_star():
    core = mask_ss(128, 128, lambda d, s: poly(d, star_pts(64, 64, 6, 58, 20), s))
    x, y = grid(128, 128); r = np.hypot(x, y); soft = np.exp(-(r / 22) ** 2)
    return save(solid(np.maximum(core * (0.75 + 0.25 * soft), soft)), VFX, "vfx_muzzle_star.png", (128, 128))

def vfx_paint_streak():
    rnd = random.Random(3); top = [(x, 14 + rnd.uniform(-5, 5) + 8 * (x / 256)) for x in range(0, 257, 8)]
    bot = [(x, 50 + rnd.uniform(-5, 5) - 8 * (x / 256)) for x in range(256, -1, -8)]
    m = mask_ss(256, 64, lambda d, s: poly(d, top + bot, s))
    x, _ = grid(256, 64, 0, 0)
    return save(solid(m * (1 - x / 256)), VFX, "vfx_paint_streak.png", (256, 64))

def vfx_smoke_puff():
    def f(d, s):
        for (cx, cy, r) in ((64, 70, 38), (40, 70, 26), (88, 70, 26), (52, 48, 26), (78, 46, 28), (64, 88, 26), (30, 84, 16), (98, 84, 16)): ell(d, cx, cy, r, r, s)
    m = mask_ss(128, 128, f); _, y = grid(128, 128, 0, 0)
    return save(shaded(m, 1 - 0.15 * smooth(60, 110, y)), VFX, "vfx_smoke_puff.png", (128, 128))

def outlined(size, draw_fn, px):
    """White fill with an ink outline of px pixels (round). Returns RGBA with ink RGB on every non-white pixel (no fringe)."""
    from scipy import ndimage
    fill = mask_ss(size[0], size[1], draw_fn)
    big = Image.new("L", (size[0] * SS, size[1] * SS), 0); draw_fn(ImageDraw.Draw(big), SS)
    b = np.asarray(big) > 127; dist = ndimage.distance_transform_edt(~b)
    o = (dist <= px * SS).astype(np.float32)
    ol = np.asarray(Image.fromarray((o * 255).astype(np.uint8)).resize(size, Image.BOX), dtype=np.float32) / 255
    rgb = np.empty((size[1], size[0], 3), np.float32)
    for i in range(3): rgb[..., i] = INK[i] / 255 * (1 - fill) + 1.0 * fill
    out = np.dstack([np.round(rgb * 255), np.round(np.maximum(ol, fill) * 255)]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")

def vfx_sweat_drop():
    img = outlined((64, 64), lambda d, s: poly(d, [(32 + 13 * math.cos(a), 38 + 15 * math.sin(a)) for a in np.linspace(0, math.pi, 30)] + [(32, 10)], s), 3)
    return save(img, VFX, "vfx_sweat_drop.png", (64, 64))

def vfx_ring():
    return save(solid(ring(256, 110, 7, 2.2)), VFX, "vfx_ring.png", (256, 256))

def vfx_speed_lines():
    m = mask_ss(128, 64, lambda d, s: [thick_line(d, [(x0, y), (x1, y)], 6, s) for (x0, x1, y) in ((6, 122, 16), (26, 110, 32), (14, 96, 48))])
    x, _ = grid(128, 64, 0, 0)
    return save(solid(m * (1 - smooth(20, 124, x))), VFX, "vfx_speed_lines.png", (128, 64))

def vfx_bubble_swirl():
    def f(d, s):
        pts = [(128 + (24 + 92 * t) * math.cos(t * 4 * math.pi), 128 + (24 + 92 * t) * math.sin(t * 4 * math.pi)) for t in np.linspace(0, 1, 200)]
        for i in range(len(pts) - 1):
            w = 4 + 14 * (i / len(pts)); d.line([(pts[i][0] * s, pts[i][1] * s), (pts[i + 1][0] * s, pts[i + 1][1] * s)], fill=255, width=int(w * s))
            ell(d, pts[i][0], pts[i][1], w / 2, w / 2, s)
    return save(solid(mask_ss(256, 256, f) * 0.6), VFX, "vfx_bubble_swirl.png", (256, 256))

def vfx_aurora_ribbon():
    """Vertical curtain folds whose x positions sway with height; integer x frequencies so the strip tiles horizontally."""
    x, y = grid(512, 128, 0, 0); u = x / 512 * 2 * math.pi; v = y / 128
    sway = 0.9 * np.sin(v * 2.2 + u * 2) + 0.4 * np.sin(v * 5.1 + u * 3)
    folds = (0.5 + 0.5 * np.sin(u * 9 + sway)) ** 3 + 0.6 * (0.5 + 0.5 * np.sin(u * 4 - 0.7 * sway + 1.1)) ** 4
    env = (0.55 + 0.45 * np.sin(u * 2 + 0.5)) * smooth(0.0, 0.25, v) * (1 - smooth(0.55, 1.0, v)) * (0.6 + 0.4 * smooth(0.6, 0.2, v))
    return save(solid(np.clip(folds * env * 1.25, 0, 1)), VFX, "vfx_aurora_ribbon.png", (512, 128))

def amb_petal():
    outline = [(32 + 15 * math.sin(math.pi * t) ** 0.8 * (1 if k == 0 else -1), 6 + 52 * t) for k in (0, 1) for t in (np.linspace(0, 1, 30) if k == 0 else np.linspace(1, 0, 30))]
    m = mask_ss(64, 64, lambda d, s: poly(d, outline, s))
    x, y = grid(64, 64); crease = np.exp(-(x / 2.2) ** 2) * smooth(10, 30, y + 32) * (1 - smooth(50, 58, y + 32))
    return save(solid(m * (1 - 0.25 * crease)), VFX, "amb_petal.png", (64, 64))

def amb_sprinkle():
    m = mask_ss(64, 32, lambda d, s: d.rounded_rectangle([4 * s, 8 * s, 60 * s, 24 * s], radius=8 * s, fill=255))
    hl = mask_ss(64, 32, lambda d, s: d.rounded_rectangle([12 * s, 11 * s, 50 * s, 14 * s], radius=1.5 * s, fill=255))
    return save(solid(m * (0.82 + 0.18 * hl)), VFX, "amb_sprinkle.png", (64, 32))

def amb_snowflake():
    def f(d, s):
        for k in range(6):
            a = k * math.pi / 3; ca, sa = math.cos(a), math.sin(a)
            R = lambda px, py: (32 + px * ca - py * sa, 32 + px * sa + py * ca)
            poly(d, [R(0, -3), R(27, -3), R(27, 3), R(0, 3)], s)                    # chunky arm
            for (px, L) in ((13, 7), (20, 5)):                                     # side branches
                poly(d, [R(px, -2), R(px + L, -2 - L), R(px + L + 3, -L), R(px + 3, 2)], s); poly(d, [R(px, 2), R(px + L, 2 + L), R(px + L + 3, L), R(px + 3, -2)], s)
        poly(d, star_pts(32, 32, 6, 8, 6), s)
    return save(solid(mask_ss(64, 64, f)), VFX, "amb_snowflake.png", (64, 64))

def amb_rain_streak():
    x, y = grid(16, 128, 8, 0); a = np.exp(-(x / 2.2) ** 2) * 0.8 * np.sin(np.clip(y / 128, 0, 1) * math.pi) ** 1.2
    return save(solid(edge_fade(a, 2)), VFX, "amb_rain_streak.png", (16, 128))

def amb_lightning_bolt():
    def f(d, s):
        poly(d, bolt_pts(256, 1024, 11, segs=10, width=0.06, jag=0.18), s)
        rnd = random.Random(4)
        for (y0, sx) in ((300, 1), (560, -1), (760, 1)):                         # branches
            path = bolt_path(256, 1024, 11, segs=10, jag=0.18)
            x0 = float(np.interp(y0, [p[1] for p in path], [p[0] for p in path])); pts = [(x0, y0)]
            for k in range(4): pts.append((pts[-1][0] + sx * rnd.uniform(14, 24), pts[-1][1] + rnd.uniform(30, 46)))
            thick_line(d, pts, 6, s)
    core = mask_ss(256, 1024, f); halo = blur(core, 16) * 0.6
    return save(solid(edge_fade(np.maximum(core, halo), 10)), VFX, "amb_lightning_bolt.png", (256, 1024))


# ------------------------------------------------------------------ batch 2: icon atlas (white glyphs, 6 px ink outline)
def _arc_pts(cx, cy, r, a0, a1, n=40):
    return [(cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a))) for a in np.linspace(a0, a1, n)]

def _arrow(d, s, ang):
    c, sn = math.cos(math.radians(ang)), math.sin(math.radians(ang))
    R = lambda pts: [(64 + x * c - y * sn, 64 + x * sn + y * c) for x, y in pts]
    poly(d, R([(-40, -11), (6, -11), (6, -30), (42, 0), (6, 30), (6, 11), (-40, 11)]), s)

def g_index(d, s):
    poly(d, [(18, 34), (60, 40), (60, 100), (18, 92)], s); poly(d, [(110, 34), (68, 40), (68, 100), (110, 92)], s)
    for y in (54, 66, 78): d.line([(26 * s, y * s), (52 * s, (y + 4) * s)], fill=0, width=4 * s); d.line([(76 * s, (y + 4) * s), (102 * s, y * s)], fill=0, width=4 * s)
def g_daily(d, s):
    d.rectangle([26 * s, 56 * s, 102 * s, 106 * s], fill=255); d.rectangle([20 * s, 42 * s, 108 * s, 58 * s], fill=255)
    for (x0, y0, x1, y1) in ((64, 28, 40, 18), (64, 28, 88, 18)): ell(d, (x0 + x1) / 2, (y0 + y1) / 2 + 6, 15, 10, s)
    d.line([(64 * s, 42 * s), (64 * s, 106 * s)], fill=0, width=6 * s); d.line([(20 * s, 58 * s), (108 * s, 58 * s)], fill=0, width=4 * s)
def g_shop(d, s):
    poly(d, [(26, 46), (102, 46), (108, 106), (20, 106)], s)
    d.arc([42 * s, 20 * s, 86 * s, 70 * s], 180, 360, fill=255, width=9 * s)
    for x in (44, 84): ell(d, x, 58, 4, 4, s, 0)
def g_settings(d, s):
    for k in range(8):
        a = k * math.pi / 4; c, sn = math.cos(a), math.sin(a)
        poly(d, [(64 + c * 30 - sn * 9, 64 + sn * 30 + c * 9), (64 + c * 46 - sn * 7, 64 + sn * 46 + c * 7), (64 + c * 46 + sn * 7, 64 + sn * 46 - c * 7), (64 + c * 30 + sn * 9, 64 + sn * 30 - c * 9)], s)
    ell(d, 64, 64, 36, 36, s); ell(d, 64, 64, 13, 13, s, 0)
def g_rebirth(d, s):
    for a0, a1, tip in ((200, 340, 340), (20, 160, 160)):
        d.arc([22 * s, 22 * s, 106 * s, 106 * s], a0, a1, fill=255, width=13 * s)
        t = math.radians(tip); x, y = 64 + 42 * math.cos(t), 64 + 42 * math.sin(t); tx, ty = -math.sin(t), math.cos(t)
        nx, ny = math.cos(t), math.sin(t)
        poly(d, [(x + nx * 15, y + ny * 15), (x - nx * 15, y - ny * 15), (x + tx * 18, y + ty * 18)], s)
def g_pen(d, s):
    for x in (30, 64, 98): poly(d, [(x - 9, 104), (x - 9, 36), (x, 24), (x + 9, 36), (x + 9, 104)], s)
    for y in (52, 80): d.rectangle([18 * s, (y - 6) * s, 110 * s, (y + 6) * s], fill=255)
def g_flock(d, s):
    ell(d, 64, 76, 24, 15, s); ell(d, 88, 66, 10, 10, s); poly(d, [(96, 64), (110, 68), (96, 72)], s)
    poly(d, [(52, 72), (26, 26), (64, 66)], s); poly(d, [(62, 70), (64, 22), (80, 68)], s); poly(d, [(42, 80), (18, 86), (44, 90)], s)
def g_paint(d, s):
    poly(d, [(64 + 30 * math.cos(a), 74 + 30 * math.sin(a)) for a in np.linspace(-0.25, math.pi + 0.25, 40)] + [(64, 16)], s)
def g_blaster(d, s):
    d.rounded_rectangle([20 * s, 46 * s, 88 * s, 72 * s], radius=6 * s, fill=255); d.rectangle([86 * s, 52 * s, 112 * s, 66 * s], fill=255)
    poly(d, [(34, 70), (52, 70), (46, 104), (28, 104)], s); ell(d, 56, 38, 15, 13, s); d.rectangle([102 * s, 48 * s, 112 * s, 70 * s], fill=255)
def g_lock(d, s):
    d.arc([36 * s, 18 * s, 92 * s, 78 * s], 180, 360, fill=255, width=11 * s); d.rectangle([36 * s, 46 * s, 47 * s, 60 * s], fill=255); d.rectangle([81 * s, 46 * s, 92 * s, 60 * s], fill=255)
    d.rounded_rectangle([24 * s, 56 * s, 104 * s, 108 * s], radius=10 * s, fill=255); ell(d, 64, 76, 7, 7, s, 0); d.rectangle([61 * s, 78 * s, 67 * s, 94 * s], fill=0)
def g_check(d, s): thick_line(d, [(24, 66), (52, 92), (104, 34)], 18, s)
def g_close(d, s): thick_line(d, [(30, 30), (98, 98)], 18, s); thick_line(d, [(98, 30), (30, 98)], 18, s)
def g_star(d, s): poly(d, star_pts(64, 68, 5, 48, 21), s)
def g_sparkle(d, s): poly(d, star_pts(64, 64, 4, 48, 12), s)
def g_arrow_up(d, s): _arrow(d, s, -90)
def g_arrow_right(d, s): _arrow(d, s, 0)
def g_arrow_down(d, s): _arrow(d, s, 90)
def g_clock(d, s):
    ell(d, 64, 64, 46, 46, s); d.line([(64 * s, 64 * s), (64 * s, 34 * s)], fill=0, width=7 * s); d.line([(64 * s, 64 * s), (86 * s, 74 * s)], fill=0, width=7 * s); ell(d, 64, 64, 6, 6, s, 0)
def g_luck(d, s):
    """Four-leaf clover: four heart-shaped leaves (tips at the centre, lobes outward), thin ink gaps between them, and a short curved stem
    leaving through the lower-right gap."""
    cx, cy = 60, 58; k = 1.3
    heart = [(16 * math.sin(t) ** 3, 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) for t in np.linspace(0, 2 * math.pi, 90)]
    stem = [(cx + 34 * t + 6 * t * t, cy + 30 * t + 20 * t * t) for t in np.linspace(0, 1, 12)]
    thick_line(d, stem, 9, s)
    for ang in (0, 90, 180, 270):
        a = math.radians(ang); ux, uy = math.cos(a), math.sin(a); px, py = -uy, ux
        poly(d, [(cx + ux * ((hy + 17) * k + 2) + px * hx * k, cy + uy * ((hy + 17) * k + 2) + py * hx * k) for hx, hy in heart], s)   # tip at the centre
    for ang in (45, 135, 225, 315):                                                # ink gaps between the leaves
        a = math.radians(ang); d.line([(cx * s, cy * s), ((cx + 60 * math.cos(a)) * s, (cy + 60 * math.sin(a)) * s)], fill=0, width=4 * s)
    thick_line(d, stem[4:], 9, s); ell(d, cx, cy, 5, 5, s)
def g_pod(d, s):
    poly(d, [(64 + 34 * math.sin(t), 70 - (52 if math.cos(t) > 0 else 40) * math.cos(t)) for t in np.linspace(0, 2 * math.pi, 80)], s)
    d.line([(36 * s, 72 * s), (48 * s, 62 * s), (58 * s, 74 * s), (70 * s, 62 * s), (82 * s, 74 * s), (92 * s, 64 * s)], fill=0, width=5 * s)
def g_island(d, s):
    """Floating island: flat grass top with a tree, stepped rocky underside."""
    d.rounded_rectangle([14 * s, 58 * s, 114 * s, 72 * s], radius=6 * s, fill=255)
    poly(d, [(20, 70), (108, 70), (100, 84), (84, 86), (78, 100), (66, 112), (56, 100), (42, 92), (30, 84)], s)
    d.rectangle([76 * s, 40 * s, 84 * s, 60 * s], fill=255); ell(d, 80, 34, 16, 14, s)
    d.line([(20 * s, 72 * s), (108 * s, 72 * s)], fill=0, width=4 * s)
def g_crown(d, s):
    poly(d, [(20, 96), (24, 40), (46, 66), (64, 30), (82, 66), (104, 40), (108, 96)], s)
    for (x, y) in ((24, 36), (64, 26), (104, 36)): ell(d, x, y, 7, 7, s)
    d.line([(26 * s, 84 * s), (102 * s, 84 * s)], fill=0, width=5 * s)
def g_lightning(d, s): poly(d, [(74, 14), (32, 72), (60, 72), (50, 114), (96, 52), (68, 52), (82, 14)], s)
def g_robux(d, s):
    """Original mark: a rounded hexagon ring with a small solid hexagon in the middle (not Roblox's icon)."""
    hexp = lambda r: [(64 + r * math.cos(math.radians(30 + 60 * k)), 64 + r * math.sin(math.radians(30 + 60 * k))) for k in range(6)]
    poly(d, hexp(48), s); poly(d, hexp(32), s, 0); poly(d, hexp(16), s)
def g_info(d, s):
    ell(d, 64, 64, 46, 46, s); ell(d, 64, 38, 7, 7, s, 0); d.rounded_rectangle([58 * s, 52 * s, 70 * s, 94 * s], radius=3 * s, fill=0)
def g_warning(d, s):
    poly(d, [(64, 16), (112, 104), (16, 104)], s); d.rounded_rectangle([58 * s, 44 * s, 70 * s, 80 * s], radius=3 * s, fill=0); ell(d, 64, 91, 6.5, 6.5, s, 0)
def g_minus(d, s): d.rounded_rectangle([22 * s, 55 * s, 106 * s, 73 * s], radius=5 * s, fill=255)
def g_plus(d, s): g_minus(d, s); d.rounded_rectangle([55 * s, 22 * s, 73 * s, 106 * s], radius=5 * s, fill=255)
def g_coin_outline(d, s):
    ell(d, 64, 64, 46, 46, s); ell(d, 64, 64, 33, 33, s, 0); ell(d, 64, 64, 27, 27, s)
def g_trophy(d, s):
    poly(d, [(36, 20), (92, 20), (88, 52)] + _arc_pts(64, 52, 24, 0, 180)[::1] + [(40, 52)], s)
    for sx in (-1, 1): d.arc([(64 + sx * 32 - 13) * s, 26 * s, (64 + sx * 32 + 13) * s, 54 * s], -90 if sx > 0 else 90, 90 if sx > 0 else 270, fill=255, width=7 * s)
    d.rectangle([58 * s, 74 * s, 70 * s, 92 * s], fill=255); d.rounded_rectangle([38 * s, 90 * s, 90 * s, 106 * s], radius=4 * s, fill=255)
def g_heart(d, s):
    ell(d, 46, 48, 24, 24, s); ell(d, 82, 48, 24, 24, s); poly(d, [(23, 54), (105, 54), (64, 104)], s)
def g_note(d, s):
    ell(d, 44, 92, 17, 13, s); ell(d, 88, 82, 17, 13, s); d.rectangle([55 * s, 28 * s, 63 * s, 92 * s], fill=255); d.rectangle([99 * s, 20 * s, 107 * s, 82 * s], fill=255)
    poly(d, [(55, 28), (107, 18), (107, 34), (55, 44)], s)

GLYPHS = [g_index, g_daily, g_shop, g_settings, g_rebirth, g_pen, g_flock, g_paint,
          g_blaster, g_lock, g_check, g_close, g_star, g_sparkle, g_arrow_up, g_arrow_right,
          g_arrow_down, g_clock, g_luck, g_pod, g_island, g_crown, g_lightning, g_robux,
          g_info, g_warning, g_minus, g_plus, g_coin_outline, g_trophy, g_heart, g_note]

def ink_outline(fill_big, px, out_size):
    """fill_big: 0..255 mask at SS x. Returns RGBA: white fill, ink outline of px (round), ink RGB under every edge (no light fringe)."""
    from scipy import ndimage
    b = fill_big > 127; o = ndimage.distance_transform_edt(~b) <= px * SS
    F = np.asarray(Image.fromarray(fill_big).resize(out_size, Image.BOX), dtype=np.float32) / 255
    O = np.asarray(Image.fromarray((o * 255).astype(np.uint8)).resize(out_size, Image.BOX), dtype=np.float32) / 255
    A = np.maximum(F, O); t = np.where(A > 0, F / np.maximum(A, 1e-6), 0)[..., None]
    rgb = np.array(INK, np.float32) * (1 - t) + 255 * t
    return Image.fromarray(np.dstack([np.round(rgb), np.round(A * 255)]).astype(np.uint8), "RGBA")

BAD = []
def glyphs():
    """1024 atlas, 8 x 8 cells of 128 px, row-major. Glyphs drawn in a 108 px box (10 px padding) including the 6 px outline."""
    big = Image.new("L", (1024 * SS, 1024 * SS), 0)
    for i, fn in enumerate(GLYPHS):
        cell = Image.new("L", (128 * SS, 128 * SS), 0); fn(ImageDraw.Draw(cell), SS)
        box = cell.getbbox(); g = cell.crop(box); lim = 94 * SS                    # fit inside 17..111 so fill + 6 px outline keeps 10 px padding
        k = min(1.0, lim / g.width, lim / g.height)
        if k < 1.0: g = g.resize((max(1, int(g.width * k)), max(1, int(g.height * k))), Image.LANCZOS)
        fitted = Image.new("L", cell.size, 0); fitted.paste(g, ((cell.width - g.width) // 2, (cell.height - g.height) // 2))
        big.paste(fitted, ((i % 8) * 128 * SS, (i // 8) * 128 * SS))
    img = ink_outline(np.asarray(big), 6, (1024, 1024))
    a = np.asarray(img)[..., 3]
    for i in range(len(GLYPHS)):                                                  # padding check: nothing within 10 px of a cell edge
        cx, cy = (i % 8) * 128, (i // 8) * 128; c = a[cy:cy + 128, cx:cx + 128].copy(); c[10:118, 10:118] = 0
        if c.max(): BAD.append(GLYPHS[i].__name__)
    assert not BAD, "glyphs break the 10 px padding: %s" % BAD
    return save(img, UI, "ui_icons_atlas.png", (1024, 1024))

# ------------------------------------------------------------------ batch 3: full-colour images
RAW_DIR = os.environ.get("UI_RAW", "/mnt/user-data/uploads/SplatAndTame/assets/art-direction/store_local/_ui_raw")

def _hex(h): h = h.lstrip("#"); return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))

def outline_rgba(img, px, out_size, glow=None):
    """img: RGBA at k x the output size. Adds a round ink outline of px OUTPUT pixels behind the art, optional soft glow (RGBA, same size)
    behind that, then box-downsamples premultiplied (no dark or light fringes)."""
    from scipy import ndimage
    k = img.width / out_size[0]; a = np.asarray(img)[..., 3] > 127
    o = ndimage.distance_transform_edt(~a) <= px * k
    ink = Image.new("RGBA", img.size, INK + (0,)); ink.putalpha(Image.fromarray((o * 255).astype(np.uint8)))
    base = glow.copy() if glow is not None else Image.new("RGBA", img.size, (0, 0, 0, 0))
    base.alpha_composite(ink); base.alpha_composite(img)
    return base.convert("RGBa").resize(out_size, Image.BOX).convert("RGBA")

def _coin_layer(size, cx, cy, r, seed=1):
    """Face-on coin drawn into an RGBA layer: lower edge, face, rim highlight, paint-splat emboss."""
    L = Image.new("RGBA", size, (0, 0, 0, 0)); d = ImageDraw.Draw(L)
    d.ellipse([cx - r, cy - r + r * 0.12, cx + r, cy + r + r * 0.12], fill=_hex("C28A10"))     # lower edge / thickness
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=_hex("FFC93C"))
    d.arc([cx - r * 0.9, cy - r * 0.9, cx + r * 0.9, cy + r * 0.9], 150, 300, fill=_hex("FFE79A"), width=int(r * 0.13))
    d.ellipse([cx - r * 0.72, cy - r * 0.72, cx + r * 0.72, cy + r * 0.72], outline=_hex("E8A820"), width=max(1, int(r * 0.05)))
    sp = splat_pts(cx, cy, r * 0.42, seed, lobes=7, spike=0.35, wob=0.06)
    d.polygon([(x + r * 0.03, y + r * 0.04) for x, y in sp], fill=_hex("C28A10"))             # emboss shadow
    d.polygon(sp, fill=_hex("FFD95A"))
    d.polygon([(cx + (x - cx) * 0.55 - r * 0.08, cy + (y - cy) * 0.55 - r * 0.08) for x, y in sp], fill=_hex("FFE79A"))
    return L

def coin():
    S = 128 * SS; L = _coin_layer((S, S), S / 2, S / 2 - 3 * SS, 52 * SS)
    return save(outline_rgba(L, 6, (128, 128)), UI, "coin.png", (128, 128))

def _stack_coin(d, cx, cy, rx, ry, th):
    d.ellipse([cx - rx, cy - ry + th, cx + rx, cy + ry + th], fill=_hex("C28A10")); d.rectangle([cx - rx, cy, cx + rx, cy + th], fill=_hex("C28A10"))
    for k in range(1, 4): x = cx - rx + 2 * rx * k / 4; d.line([(x, cy + ry * 0.6), (x, cy + th + ry * 0.6)], fill=_hex("A87508"), width=max(1, int(rx * 0.03)))
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=_hex("FFC93C")); d.ellipse([cx - rx * 0.72, cy - ry * 0.72, cx + rx * 0.72, cy + ry * 0.72], outline=_hex("E8A820"), width=max(1, int(rx * 0.04)))
    d.arc([cx - rx * 0.9, cy - ry * 0.9, cx + rx * 0.9, cy + ry * 0.9], 180, 300, fill=_hex("FFE79A"), width=max(1, int(ry * 0.14)))

def coin_stack():
    S = 256 * SS; L = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(L); u = SS
    for i in range(3): _stack_coin(d, 104 * u, (170 - i * 26) * u, 70 * u, 26 * u, 22 * u)
    L.alpha_composite(_coin_layer((S, S), 188 * u, 168 * u, 46 * u, 3))                        # loose coins in front
    L.alpha_composite(_coin_layer((S, S), 70 * u, 196 * u, 34 * u, 5))
    return save(outline_rgba(L, 6, (256, 256)), UI, "coin_stack.png", (256, 256))

def _raw(name):
    im = Image.open(os.path.join(RAW_DIR, name + ".png")).convert("RGBA")
    bb = im.getbbox(); pad = int(im.width * 0.06)                                 # re-centre and fit with padding for the outline
    c = im.crop(bb); k = min((im.width - 2 * pad) / c.width, (im.height - 2 * pad) / c.height)
    c = c.resize((int(c.width * k), int(c.height * k)), Image.LANCZOS)
    out = Image.new("RGBA", im.size, (0, 0, 0, 0)); out.paste(c, ((im.width - c.width) // 2, (im.height - c.height) // 2)); return out

def colour_raw(name, outline=6, glow=False):
    im = _raw(name); g = None
    if glow:                                                                       # warm light from the open chest
        w = im.width; x, y = grid(w, w, w * 0.5, w * 0.42); r = np.hypot(x, y / 1.2)
        a = edge_fade(np.exp(-(r / (w * 0.26)) ** 2) * 0.75, w * 0.08)
        g = Image.fromarray(np.dstack([np.full((w, w), 255), np.full((w, w), 236), np.full((w, w), 150), np.round(a * 255)]).astype(np.uint8), "RGBA")
    return save(outline_rgba(im, outline, (256, 256), g), UI, name + ".png", (256, 256))

def colour():
    coin(); coin_stack()
    colour_raw("chest_daily"); colour_raw("chest_daily_open", glow=True)
    for k in ("DoubleCoins", "AutoTag", "BiggerPen", "VIP", "LuckyLure", "LuckBoost30"): colour_raw("shop_" + k, outline=5)

WHITE = [shadow_soft_9s, glow_soft, glow_ring, rays_12, vignette, rarity_frame_9s, rarity_frame_mythic, rarity_frame_secret, cell_bg_radial,
         confetti_atlas, splat_ui_atlas, stripes_tile, lightning_bolt_ui, badge_ribbon, banner_ribbon_9s, sparkle_4pt, panel_header_pattern,
         vfx_paint_droplet, lambda: splat_decal(1), lambda: splat_decal(2), lambda: splat_decal(3), lambda: splat_decal(4), vfx_splat_burst,
         vfx_muzzle_star, vfx_paint_streak, vfx_smoke_puff, vfx_sweat_drop, vfx_ring, vfx_speed_lines, vfx_bubble_swirl, vfx_aurora_ribbon,
         amb_petal, amb_sprinkle, amb_snowflake, amb_rain_streak, amb_lightning_bolt]

if __name__ == "__main__":
    which = sys.argv[1] if len(sys.argv) > 1 else "all"
    if which in ("white", "all"):
        for fn in WHITE: fn()
    if which in ("glyphs", "all") and "glyphs" in globals(): globals()["glyphs"]()
    if which in ("colour", "all") and "colour" in globals(): globals()["colour"]()
    print(len(WROTE), "files"); print("\n".join(WROTE))
