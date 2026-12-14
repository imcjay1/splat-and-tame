"""Slice a transparent icon sheet (n x n, or COLSxROWS such as 4x3) into 512 px PNGs.
Usage: slice_icons.py sheet.png n|COLSxROWS outdir name1 name2 ..."""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

def slice_sheet(path, n, outdir, names, size=512, pad=0.06, rows=None):
    ny = rows or n
    im = Image.open(path).convert("RGBA")
    a = np.array(im)
    H, W = a.shape[:2]
    mask = a[..., 3] > 24
    lab, cnt = ndimage.label(mask)
    boxes = {}
    objs = ndimage.find_objects(lab)
    for i, sl in enumerate(objs, 1):
        area = int((lab[sl] == i).sum())
        if area < 40:
            continue
        cy = (sl[0].start + sl[0].stop) / 2
        cx = (sl[1].start + sl[1].stop) / 2
        cell = (min(int(cy / H * ny), ny - 1), min(int(cx / W * n), n - 1))
        b = boxes.get(cell)
        y0, y1, x0, x1 = sl[0].start, sl[0].stop, sl[1].start, sl[1].stop
        boxes[cell] = (y0, y1, x0, x1) if b is None else (min(b[0], y0), max(b[1], y1), min(b[2], x0), max(b[3], x1))
    out = []
    for idx, name in enumerate(names):
        if name == "-":
            continue
        cell = (idx // n, idx % n)
        if cell not in boxes:
            print("MISSING", name, cell); continue
        y0, y1, x0, x1 = boxes[cell]
        crop = im.crop((x0, y0, x1, y1))
        # clean faint alpha fringe
        ca = np.array(crop); ca[ca[..., 3] < 10] = 0; crop = Image.fromarray(ca)
        side = int(max(crop.size) * (1 + 2 * pad))
        canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        canvas.paste(crop, ((side - crop.size[0]) // 2, (side - crop.size[1]) // 2))
        canvas = canvas.resize((size, size), Image.LANCZOS)
        canvas.save(f"{outdir}/{name}.png", optimize=True)
        out.append((name, x1 - x0, y1 - y0))
    return out

if __name__ == "__main__":
    grid = sys.argv[2].split("x")
    cols, rows = int(grid[0]), (int(grid[1]) if len(grid) > 1 else None)
    for r in slice_sheet(sys.argv[1], cols, sys.argv[3], sys.argv[4:], rows=rows):
        print(r)
