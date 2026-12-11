"""Perspective preview renderer for landmarks: what a player sees from a given spot, not a fitted 3/4 thumbnail.

Same triangles, UVs and atlases that go to Roblox; a pinhole camera at a real distance (Roblox's default 70 degree
vertical field of view), near-plane clipping, perspective-correct texturing, the kit renderer's sun and ambient, and
a simple distance haze so the far view shows roughly what Atmosphere does to a silhouette. A stand-in for Roblox's
lighting, not a match: judge final colour in Studio.
"""
from __future__ import annotations

import math

import numpy as np
from PIL import Image, ImageDraw, ImageFont

SUN = np.array([0.45, 0.80, -0.40])
SUN = SUN / np.linalg.norm(SUN)
SUN_COLOUR = np.array([1.0, 0.96, 0.90])
FIGURE = (0.93, 0.33, 0.33)  # the 2 x 5 x 1 player block, red so it reads against green and pastel


def box_tris(lo, hi):
    x0, y0, z0 = lo
    x1, y1, z1 = hi
    v = np.array([[x0, y0, z0], [x1, y0, z0], [x1, y1, z0], [x0, y1, z0],
                  [x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], float)
    faces = [(0, 3, 2, 1, (0, 0, -1)), (4, 5, 6, 7, (0, 0, 1)), (0, 4, 7, 3, (-1, 0, 0)),
             (1, 2, 6, 5, (1, 0, 0)), (3, 7, 6, 2, (0, 1, 0)), (0, 1, 5, 4, (0, -1, 0))]
    tris, nrm = [], []
    for a, b, c, d, n in faces:
        tris += [[v[a], v[b], v[c]], [v[a], v[c], v[d]]]
        nrm += [n, n]
    return np.array(tris), np.array(nrm, float)


class Scene:
    def __init__(self):
        self.T, self.N, self.UV, self.FL, self.TX, self.UL, self.ATL = [], [], [], [], [], [], []

    def add_mesh(self, res, palette, atlas, offset=(0, 0, 0)):
        off = np.asarray(offset, float)
        for p in res.parts:
            t = p.indices.reshape(-1, 3)
            self.T.append(p.positions[t].astype(np.float64) + off)
            self.N.append(p.normals[t[:, 0]].astype(np.float64))
            n = len(t)
            if p.textured:
                self.UV.append(p.uvs[t].astype(np.float64))
                self.FL.append(np.zeros((n, 3)))
                self.TX.append(np.full(n, len(self.ATL)))
                self.ATL.append(atlas.astype(np.float64) / 255.0)
            else:
                self.UV.append(np.zeros((n, 3, 2)))
                self.FL.append(np.tile(np.array(palette.rgb(p.role)), (n, 1)))
                self.TX.append(np.full(n, -1))
            self.UL.append(np.full(n, p.material == "Neon"))

    def add_flat(self, tris, normals, colour):
        n = len(tris)
        self.T.append(np.asarray(tris, float))
        self.N.append(np.asarray(normals, float))
        self.UV.append(np.zeros((n, 3, 2)))
        self.FL.append(np.tile(np.array(colour, float), (n, 1)))
        self.TX.append(np.full(n, -1))
        self.UL.append(np.zeros(n, bool))

    def add_box(self, lo, hi, colour):
        t, n = box_tris(lo, hi)
        self.add_flat(t, n, colour)

    def add_ground(self, x0, z0, x1, z1, y, colour, step=32.0):
        """A flat ground rectangle, split into tiles so the near-plane clip stays cheap."""
        tris = []
        xs = np.arange(x0, x1, step)
        zs = np.arange(z0, z1, step)
        for x in xs:
            for z in zs:
                a, b = (x, y, z), (min(x + step, x1), y, z)
                c, d = (min(x + step, x1), y, min(z + step, z1)), (x, y, min(z + step, z1))
                tris += [[a, d, c], [a, c, b]]
        self.add_flat(np.array(tris), np.tile([0, 1, 0], (len(tris), 1)), colour)


def render(scene: Scene, eye, target, size=(640, 480), fov=70.0, ssaa=2, sky=((0x7F, 0xC4, 0xFF), (0xD8, 0xF0, 0xFF)),
           haze=None, haze_dist=1800.0, label=None, near=0.5):
    """haze: RGB 0..255 colour objects fade toward with distance (1 - exp(-d / haze_dist))."""
    if sky is None:
        sky = ((0x7F, 0xC4, 0xFF), (0xD8, 0xF0, 0xFF))
    W, H = size[0] * ssaa, size[1] * ssaa
    eye = np.asarray(eye, float)
    fwd = np.asarray(target, float) - eye
    fwd /= np.linalg.norm(fwd)
    right = np.cross(fwd, [0, 1, 0])
    right /= np.linalg.norm(right)
    up = np.cross(right, fwd)
    f = (H / 2) / math.tan(math.radians(fov) / 2)

    T = np.concatenate(scene.T)
    N = np.concatenate(scene.N)
    UV = np.concatenate(scene.UV)
    FL = np.concatenate(scene.FL)
    TX = np.concatenate(scene.TX)
    UL = np.concatenate(scene.UL)
    lam = np.clip(N @ SUN, 0, 1)
    light = (0.62 + 0.42 * lam)[:, None] * SUN_COLOUR[None, :]
    light[UL] = 1.0

    rel = T - eye
    cx, cy, cz = rel @ right, rel @ up, rel @ fwd  # camera space, z forward
    # back-face cull in world space
    centre = T.mean(1)
    vis = ((centre - eye) * N).sum(1) < 0
    front = cz > near
    keep = vis & front.any(1)
    tris = []  # (index, cam verts (3,3), uv (3,2))
    allin = keep & front.all(1)
    partial = np.nonzero(keep & ~front.all(1))[0]

    sky_top, sky_bot = np.array(sky[0]) / 255.0, np.array(sky[1]) / 255.0
    yy = np.linspace(0, 1, H)[:, None]
    img = (sky_top * (1 - yy) + sky_bot * yy)[:, None, :].repeat(W, 1).reshape(H, W, 3).copy()
    zbuf = np.full((H, W), np.inf)
    hz = None if haze is None else np.array(haze) / 255.0

    def draw(i, P, uv):
        z = P[:, 2]
        px = W / 2 + f * P[:, 0] / z
        py = H / 2 - f * P[:, 1] / z
        x0, x1 = int(max(0, math.floor(px.min()))), int(min(W - 1, math.ceil(px.max())))
        y0, y1 = int(max(0, math.floor(py.min()))), int(min(H - 1, math.ceil(py.max())))
        if x1 < x0 or y1 < y0:
            return
        d = (px[1] - px[0]) * (py[2] - py[0]) - (px[2] - px[0]) * (py[1] - py[0])
        if abs(d) < 1e-12:
            return
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        w1 = ((gx - px[0]) * (py[2] - py[0]) - (px[2] - px[0]) * (gy - py[0])) / d
        w2 = ((px[1] - px[0]) * (gy - py[0]) - (gx - px[0]) * (py[1] - py[0])) / d
        w0 = 1 - w1 - w2
        inside = (w0 >= -1e-6) & (w1 >= -1e-6) & (w2 >= -1e-6)
        if not inside.any():
            return
        iz = w0 / z[0] + w1 / z[1] + w2 / z[2]
        zz = 1.0 / np.maximum(iz, 1e-9)
        sub = zbuf[y0:y1 + 1, x0:x1 + 1]
        m = inside & (zz < sub - 1e-6)
        if not m.any():
            return
        sub[m] = zz[m]
        if TX[i] >= 0:
            atl = scene.ATL[TX[i]]
            AH, AW = atl.shape[:2]
            u = (w0 * uv[0, 0] / z[0] + w1 * uv[1, 0] / z[1] + w2 * uv[2, 0] / z[2]) * zz
            v = (w0 * uv[0, 1] / z[0] + w1 * uv[1, 1] / z[1] + w2 * uv[2, 1] / z[2]) * zz
            tx = np.clip((u[m] * AW).astype(int), 0, AW - 1)
            ty = np.clip((v[m] * AH).astype(int), 0, AH - 1)
            c = atl[ty, tx]
        else:
            c = np.tile(FL[i], (int(m.sum()), 1))
        c = np.clip(c * light[i], 0, 1)
        if hz is not None:
            a = (1 - np.exp(-zz[m] / haze_dist))[:, None]
            c = c * (1 - a) + hz * a
        img[y0:y1 + 1, x0:x1 + 1][m] = c

    cam = np.stack([cx, cy, cz], -1)  # (n, 3, 3)
    for i in np.nonzero(allin)[0]:
        draw(i, cam[i], UV[i])
    for i in partial:
        # clip the triangle against z = near (Sutherland-Hodgman), then fan
        P, U = cam[i], UV[i]
        poly = []
        for a in range(3):
            b = (a + 1) % 3
            pa, pb, ua, ub = P[a], P[b], U[a], U[b]
            ina, inb = pa[2] > near, pb[2] > near
            if ina:
                poly.append((pa, ua))
            if ina != inb:
                t = (near - pa[2]) / (pb[2] - pa[2])
                poly.append((pa + (pb - pa) * t, ua + (ub - ua) * t))
        for j in range(1, len(poly) - 1):
            draw(i, np.array([poly[0][0], poly[j][0], poly[j + 1][0]]), np.array([poly[0][1], poly[j][1], poly[j + 1][1]]))

    out = Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB")
    if ssaa > 1:
        out = out.resize(size, Image.LANCZOS)
    if label:
        dr = ImageDraw.Draw(out)
        font = _font(max(12, size[0] // 48))
        dr.rectangle((0, 0, size[0], font.size + 10), fill=(20, 22, 44))
        dr.text((8, 4), label, fill=(235, 235, 255), font=font)
    return out


def _font(sz, bold=False):
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf" % ("-Bold" if bold else ""), sz)
    except OSError:
        return ImageFont.load_default()
