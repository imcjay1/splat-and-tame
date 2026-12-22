#!/usr/bin/env python3
"""Cut a generated sheet, or finish single renders, into icon masters that all share one recipe:
512 px, transparent, the art plus outline fills 88 percent of the frame, one 10 px ink outline (#1B1D42), no fringe.

  cut_icons.py sheet SHEET.png 3x3 OUTDIR name1 name2 - name4 ...    (reading order, "-" skips a cell)
  cut_icons.py one   IN.png OUTDIR name                              (a render from render_kit_icon.py)
Options (anywhere): --sat 1.15  --val 1.0  --outline 10  --fill 0.88  --key 00FF00 (sheet on a flat colour, not alpha)
                    --lift 0.8 (open up near-black tones, for iron and night colours that sit on navy)
                    --drop 0.004 (throw away loose bits smaller than this share of the icon)
"""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

SIZE = 512
INK = (0x1B, 0x1D, 0x42)


def load(path, key=None):
    a = np.array(Image.open(path).convert("RGBA")).astype(np.float32)
    if key:
        k = np.array([int(key[i:i + 2], 16) for i in (0, 2, 4)], np.float32)
        d = np.abs(a[..., :3] - k).max(-1)
        a[..., 3] = np.clip((d - 40) / 90, 0, 1) * 255
    if not key:
        a = despeck(a)
    # firm edge: soft glows and shadows under half cover go, the rest keeps a one pixel ramp
    al = a[..., 3] / 255
    a[..., 3] = np.clip((al - 0.35) / 0.45, 0, 1) * 255
    # colour under the ramp comes from the nearest solid pixel, so no background colour survives in the edge
    solid = al > 0.93
    if solid.any():
        ix = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
        a[..., :3] = a[..., :3][ix[0], ix[1]]
    return a


def despeck(a):
    """Seams between two kit parts can render as small pure black dots: fill them from round about."""
    black = (a[..., :3].max(-1) < 14) & (a[..., 3] > 200)
    lab, n = ndimage.label(black)
    if not n:
        return a
    size = ndimage.sum(black, lab, range(1, n + 1))
    m = np.isin(lab, 1 + np.where(size < black.size * 0.0012)[0])
    m = ndimage.binary_dilation(m, iterations=2) & (a[..., 3] > 200) if m.any() else m
    if m.any():
        import cv2
        rgb = cv2.inpaint(np.clip(a[..., :3], 0, 255).astype(np.uint8), m.astype(np.uint8), 4, cv2.INPAINT_TELEA)
        a[..., :3][m] = rgb[m]
    return a


def lift(rgb, k):
    """Open up the darkest tones towards slate blue, so iron and night colours do not sink into the navy plates."""
    d = (1 - np.clip(rgb.max(-1, keepdims=True) / 150, 0, 1)) * k
    return rgb + d * np.array([70, 78, 120], np.float32)


def grade(rgb, sat, val):
    g = rgb @ np.array([0.299, 0.587, 0.114], np.float32)
    return np.clip((g[..., None] + (rgb - g[..., None]) * sat) * val, 0, 255)


def palette_png(a):
    """256 colours chosen by k-means over colour and alpha together: a quarter of the size, no visible change."""
    import cv2
    from scipy.spatial import cKDTree
    flat = a.reshape(-1, 4).astype(np.float32)
    vis = flat[flat[:, 3] > 0]
    pick = vis[np.random.default_rng(0).choice(len(vis), min(len(vis), 24000), replace=False)]
    cv2.setRNGSeed(1)
    _, _, pal = cv2.kmeans(pick, 255, None, (cv2.TERM_CRITERIA_MAX_ITER + cv2.TERM_CRITERIA_EPS, 14, 0.5), 1, cv2.KMEANS_PP_CENTERS)
    pal = np.concatenate([np.zeros((1, 4), np.float32), pal])
    pal[np.abs(pal[:, 3] - 255) < 3, 3] = 255
    ix = cKDTree(pal).query(flat)[1].astype(np.uint8)
    ix[flat[:, 3] == 0] = 0
    p8 = np.clip(pal + 0.5, 0, 255).astype(np.uint8)
    im = Image.fromarray(ix.reshape(a.shape[:2]), "P")
    im.putpalette(p8[:, :3].tobytes())
    im.info["transparency"] = bytes(p8[:, 3].tolist())
    return im


def finish(a, out, sat=1.15, val=1.0, outline=10, fill=0.88, dark=0.0):
    ys, xs = np.where(a[..., 3] > 127)
    a = a[max(0, ys.min() - 2):ys.max() + 3, max(0, xs.min() - 2):xs.max() + 3].copy()
    a[..., :3] = lift(grade(a[..., :3], sat, val), dark)
    h, w = a.shape[:2]
    # draw at twice the size so the outline is smooth
    S = SIZE * 2
    room = S * fill - 2 * outline * 2
    k = room / max(h, w)
    pre = a.copy()
    pre[..., :3] *= pre[..., 3:] / 255                      # premultiply before scaling: no dark or light seam
    im = np.stack([np.array(Image.fromarray(pre[..., c]).resize((max(1, round(w * k)), max(1, round(h * k))),
                                                                Image.LANCZOS)) for c in range(4)], -1)
    im = np.clip(im, 0, 255)
    H, W = im.shape[:2]
    # optical centre: the middle of the box, nudged a little towards the middle of the mass
    m = im[..., 3] / 255
    cy, cx = (m.sum(1) @ np.arange(H)) / m.sum(), (m.sum(0) @ np.arange(W)) / m.sum()
    slack = S * (1 - fill) / 2 * 0.6
    ox = int(round((S - W) / 2 + np.clip((W / 2 - cx) * 0.35, -slack, slack)))
    oy = int(round((S - H) / 2 + np.clip((H / 2 - cy) * 0.35, -slack, slack)))
    canvas = np.zeros((S, S, 4), np.float32)
    canvas[oy:oy + H, ox:ox + W] = im
    al = canvas[..., 3] / 255
    dist = ndimage.distance_transform_edt(al < 0.5)
    ring = np.clip(outline * 2 - dist + 0.5, 0, 1)
    # close pin holes between the art and its own outline
    ring = np.maximum(ring, al)
    rgb = canvas[..., :3] + np.array(INK, np.float32) * (1 - al)[..., None] * ring[..., None]   # premultiplied
    full = np.concatenate([rgb, ring[..., None] * 255], -1)
    small = np.stack([np.array(Image.fromarray(full[..., c]).resize((SIZE, SIZE), Image.BOX)) for c in range(4)], -1)
    A = small[..., 3:]
    small[..., :3] = np.where(A > 0, small[..., :3] * 255 / np.maximum(A, 1), 0)
    small[..., 3] = np.where(small[..., 3] < 6, 0, small[..., 3])
    small[small[..., 3] == 0] = 0
    res = Image.fromarray(np.clip(small + 0.5, 0, 255).astype(np.uint8), "RGBA")
    palette_png(np.array(res)).save(out, optimize=True)
    return (W, H)


def cut_sheet(a, cols, rows, drop):
    """Connected pieces belong to the cell their centre is in; tiny specks are thrown away."""
    H, W = a.shape[:2]
    lab, n = ndimage.label(ndimage.binary_dilation(a[..., 3] > 100, iterations=3))
    cells = {}
    for i, sl in enumerate(ndimage.find_objects(lab), 1):
        area = int((lab[sl] == i).sum())
        cy, cx = (sl[0].start + sl[0].stop) / 2, (sl[1].start + sl[1].stop) / 2
        cells.setdefault((min(int(cy / H * rows), rows - 1), min(int(cx / W * cols), cols - 1)), []).append((area, i, sl))
    out = {}
    for c, items in cells.items():
        big = max(x[0] for x in items)
        keep = [x[1] for x in items if x[0] >= big * drop]
        b = np.zeros_like(a)
        m = np.isin(lab, keep)
        b[m] = a[m]
        out[c] = b
    return out


def main():
    argv, opt = [], dict(sat=1.15, val=1.0, outline=10, fill=0.88, key=None, drop=0.004, lift=0.0)
    it = iter(sys.argv[1:])
    for s in it:
        if s.startswith("--"):
            v = next(it)
            opt[s[2:]] = v if s == "--key" else float(v)
        else:
            argv.append(s)
    kw = dict(sat=opt["sat"], val=opt["val"], outline=int(opt["outline"]), fill=opt["fill"], dark=opt["lift"])
    if argv[0] == "one":
        finish(load(argv[1], opt["key"]), f"{argv[2]}/{argv[3]}.png", **kw)
        return
    cols, rows = (int(v) for v in argv[2].split("x"))
    cells = cut_sheet(load(argv[1], opt["key"]), cols, rows, opt["drop"])
    for i, name in enumerate(argv[4:]):
        if name == "-":
            continue
        c = (i // cols, i % cols)
        if c not in cells:
            print("MISSING", name)
            continue
        print(name, finish(cells[c], f"{argv[3]}/{name}.png", **kw))


if __name__ == "__main__":
    main()
