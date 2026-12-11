"""Atlas-only value fixes made from the UPLOADED v1 atlas (Mac only; outputs are git-ignored).

Why not rebuild from the config: for Emberbrush and Voltstripe the v1 atlases in ours/<Id>/ (the uploaded ones) differ
from what today's configs produce in about a quarter of their texels, so a config rebuild would change more than the
body value. This remaps only the body-colour family of the approved atlas, texel by texel, keeping the per-voxel jitter.

    python3 atlas_value_remap.py <assets dir> Emberbrush|Voltstripe

Writes ours/<Id>/v2/<Id>_Base.png and prints the measured body medians before and after.
"""
import sys, os
import numpy as np
from PIL import Image

def rgb_to_hsv(a):
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mx, mn = a.max(-1), a.min(-1); d = mx - mn
    h = np.zeros_like(mx)
    m = d > 1e-6
    rc = np.where(m, (mx - r) / np.where(m, d, 1), 0); gc = np.where(m, (mx - g) / np.where(m, d, 1), 0); bc = np.where(m, (mx - b) / np.where(m, d, 1), 0)
    h = np.where(r == mx, bc - gc, np.where(g == mx, 2.0 + rc - bc, 4.0 + gc - rc))
    h = np.where(m, (h / 6.0) % 1.0, 0.0)
    s = np.where(mx > 1e-6, d / np.maximum(mx, 1e-6), 0.0)
    return np.stack([h, s, mx], -1)

def hsv_to_rgb(hsv):
    h, s, v = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    i = np.floor(h * 6.0).astype(int) % 6; f = h * 6.0 - np.floor(h * 6.0)
    p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
    out = np.zeros(hsv.shape)
    for k, (x, y, z) in enumerate([(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)]):
        m = i == k
        out[..., 0][m], out[..., 1][m], out[..., 2][m] = x[m], y[m], z[m]
    return out

def emberbrush(rgb, hsv):
    # red-orange body family (base E8512E, shade A92E16); a soft weight by saturation leaves the cream belly, peach
    # accents and the dark patches alone. Per-channel gain takes the base exactly to C4401E.
    h, s, v = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    fam = ((h < 0.095) | (h > 0.97)) & (v > 0.3)
    w = np.clip((s - 0.35) / 0.25, 0, 1) * fam
    k = np.array([0xC4, 0x40, 0x1E]) / np.array([0xE8, 0x51, 0x2E])
    return rgb * (1 - w[..., None]) + rgb * k * w[..., None], w > 0.5

def voltstripe(rgb, hsv):
    # slate body family (base 56708C, shade 33475E, light 9AB4CC, ears 3C4A5C). Navy eyes (hue about 0.7), yellow
    # stripes and the teal mane fall outside the hue window. Value is lifted toward white (base 0.55 -> 0.80) and
    # saturation cut to 0.6, which takes the base to about 9DB3CC.
    h, s, v = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    fam = (h > 0.53) & (h < 0.66) & (s > 0.18) & (s < 0.62) & (v > 0.17)
    out = hsv.copy()
    out[..., 2] = np.where(fam, 1 - (1 - v) * 0.443, v)
    out[..., 1] = np.where(fam, s * 0.6, s)
    return hsv_to_rgb(out), fam

def main():
    root, cid = sys.argv[1], sys.argv[2]
    src = os.path.join(root, "creatures/ours", cid, cid + "_Base.png")
    im = np.asarray(Image.open(src).convert("RGBA")).astype(float) / 255.0
    rgb, a = im[..., :3], im[..., 3:]
    hsv = rgb_to_hsv(rgb)
    new, fam = {"Emberbrush": emberbrush, "Voltstripe": voltstripe}[cid](rgb, hsv)
    op = a[..., 0] > 0.5
    sel = fam & op
    print(cid, "texels changed", int(sel.sum()), "of", int(op.sum()))
    print("  body median before", (np.median(rgb[sel], 0) * 255).round().astype(int).tolist(), "after", (np.median(np.clip(new[sel], 0, 1), 0) * 255).round().astype(int).tolist())
    out = np.concatenate([np.clip(new, 0, 1), a], -1)
    dst_dir = os.path.join(root, "creatures/ours", cid, "v2"); os.makedirs(dst_dir, exist_ok=True)
    Image.fromarray((out * 255).round().astype(np.uint8), "RGBA").save(os.path.join(dst_dir, cid + "_Base.png"))

if __name__ == "__main__":
    main()
