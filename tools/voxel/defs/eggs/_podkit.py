"""Podium forms: E_Podium_<Island>_A standard, _B grand, _C summit, and the hub's two paint tins.

Every podium wears a puddle of wet paint in the `window` role: its own MeshPart, tinted in the colour of the pod that
stands on it, so one podium per rank and island still belongs to one pod. Seat heights are EggSpec.SEAT."""
from _eggkit import *


def pmeta(variants, **kw):
    m = {"tier": "F", "size": lambda p, tile: (p["w"], p.get("top", 24), p["w"]), "category": "eggs", "palettes": ["pods"],
         "tags": ["podium", "exempt-span"], "collision": "none", "budget": 1600, "texture": "shared", "variants": variants}
    m.update(kw)
    return m


class Pod:
    def __init__(self, g, w):
        self.g, self.c = g, w / 2
        self.x, self.z = g.X + .5 - self.c, g.Z + .5 - self.c
        self.r = np.sqrt(self.x ** 2 + self.z ** 2)
        self.a = np.arctan2(self.x, -self.z)
        ax, az = np.abs(self.x), np.abs(self.z)
        self.o = np.maximum(np.maximum(ax, az), (ax + az) * 0.7071)  # octagon distance

    def chunk(self):
        """Everything so far in 2-voxel blocks: a big podium wants bigger bricks than the egg on it (and a quarter of
        the triangles). Fine detail goes on after."""
        d = self.g.data[::2, ::2, ::2]
        for ax in range(3):
            d = np.repeat(d, 2, ax)
        self.g.data[:] = d[:self.g.W, :self.g.H, :self.g.D]

    def disc(self, r, y0, y1, role, octo=False):
        g = self.g
        m = ((self.o if octo else self.r) <= r + 0.12) & (g.Y >= y0) & (g.Y < y1)
        g.fill(m, role)
        return m

    def sector(self, n, ph=0.0):
        return np.floor((self.a / (2 * math.pi) + ph) * n).astype(int) % n

    def at(self, ang, r):
        a = math.radians(ang)
        return self.c + math.sin(a) * r, self.c - math.cos(a) * r

    def post(self, ang, r, y0, y1, role, w=1):
        x, z = self.at(ang, r)
        self.g.box(round(x) - w, y0, round(z) - w, round(x) + w, y1, round(z) + w, role)
        return round(x), round(z)

    def drip(self, rtop, top, n, seed, role, lo=1, hi=4, octo=False, light=None):
        """Icing, turf or paint running over an edge of radius rtop whose top face is at `top`."""
        g = self.g
        L = np.take(np.random.default_rng(seed).integers(lo, hi + 1, n), self.sector(n))
        f = (self.a / (2 * math.pi) * n) % 1.0
        L = L - np.where((f < .2) | (f > .8), 1, 0)
        d = self.o if octo else self.r
        m = (d <= rtop + 0.9) & (d > rtop - 1.2) & (g.Y < top) & (g.Y >= top - 1 - L)
        g.fill(m, role)
        if light:
            g.paint(m & (g.Y == top - 1), light)

    def paint(self, r, top, seed=2, runs=((-20, 4), (14, 6), (150, 3), (250, 5)), rim=None):
        """The puddle under the egg: a splat with lobes, and a few runs over the front edge."""
        g = self.g
        k = np.random.default_rng(seed).uniform(0, 6.28, 2)
        rr = r + 1.3 * np.cos(self.a * 7 + k[0]) + 0.6 * np.cos(self.a * 11 + k[1])
        m = (self.r <= rr) & (g.Y == top - 1)
        g.fill(m & g.solid, "window")
        for ang, ln in runs:
            for i in range(int(r) - 1, 40):
                x, z = self.at(ang, i)
                xi, zi = int(round(x)) - 1, int(round(z)) - 1
                if not (0 <= xi and xi + 2 <= g.W and 0 <= zi and zi + 2 <= g.D):
                    break
                if g.data[xi:xi + 2, top - 1, zi:zi + 2].any():
                    sub = np.zeros(g.shape, bool)
                    sub[xi:xi + 2, top - 1, zi:zi + 2] = True
                    g.paint(sub, "window")
                else:
                    g.box(xi, max(0, top - ln), zi, xi + 2, top, zi + 2, "window")
                    break
