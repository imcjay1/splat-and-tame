"""Shared colour maths for the palette tools: sRGB <-> CIELAB, HLS ramps (spec 2.7 rules), hue/lightness shifts."""
from __future__ import annotations

import colorsys
import math

DARKEST = "#1E1F2E"   # spec 2.3 ramps: same limits as the creatures
LIGHTEST = "#FBF6EC"


def h2rgb(h: str):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def rgb2h(c) -> str:
    return "#%02X%02X%02X" % tuple(max(0, min(255, round(v * 255))) for v in c)


def _lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def lab(h: str):
    r, g, b = [_lin(x) for x in h2rgb(h)]
    X = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
    Y = 0.2126 * r + 0.7152 * g + 0.0722 * b
    Z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
    f = lambda t: t ** (1 / 3) if t > 0.008856 else 7.787 * t + 16 / 116
    return 116 * f(Y) - 16, 500 * (f(X) - f(Y)), 200 * (f(Y) - f(Z))


def L(h: str) -> float:
    return lab(h)[0]


def chroma(h: str) -> float:
    _, a, b = lab(h)
    return math.hypot(a, b)


def ab_dist(h1: str, h2: str) -> float:
    _, a1, b1 = lab(h1)
    _, a2, b2 = lab(h2)
    return math.hypot(a1 - a2, b1 - b2)


def hls(h: str):
    return colorsys.rgb_to_hls(*h2rgb(h))   # (h, l, s), each 0..1


def hue_deg(h: str) -> float:
    return hls(h)[0] * 360.0


def hsl_sat(h: str) -> float:
    return hls(h)[2]


def hue_gap(a: float, b: float) -> float:
    d = abs(a - b) % 360
    return min(d, 360 - d)


def shade(h: str, warm: bool = True) -> str:
    """Spec: 20 percent darker (HLS lightness x 0.80), slightly warmer (hue nudged 6 percent toward orange).
    warm=False keeps the hue (used on Glassreach and Thunderhead, where a warm nudge turns slate and ice purple or brown)."""
    hh, l, s = hls(h)
    dh = (((0.08 - hh + 0.5) % 1.0) - 0.5) if warm else 0.0
    return rgb2h(colorsys.hls_to_rgb((hh + dh * 0.06) % 1.0, l * 0.80, min(1.0, s * (1.05 if warm else 1.0))))


def light(h: str) -> str:
    """Spec: 25 percent lighter (HLS lightness x 1.25), capped at the lightest allowed colour."""
    hh, l, s = hls(h)
    l = l * 1.25
    out = rgb2h(colorsys.hls_to_rgb(hh, min(l, 1.0), s * 0.95))
    return clamp_light(out)


def dark(h: str) -> str:
    return rgb2h(tuple(v * 0.62 for v in h2rgb(h)))


def shift(h: str, dhue: float = 0.0, dl: float = 0.0, sat: float = 1.0) -> str:
    """Hue in degrees, lightness as an absolute HLS amount (0.04 = 4 percent), saturation as a factor."""
    hh, l, s = hls(h)
    return rgb2h(colorsys.hls_to_rgb((hh + dhue / 360.0) % 1.0, max(0, min(1, l + dl)), max(0, min(1, s * sat))))


def mix(a: str, b: str, t: float) -> str:
    ca, cb = h2rgb(a), h2rgb(b)
    return rgb2h(tuple(x + (y - x) * t for x, y in zip(ca, cb)))


MAX_L = 96.8   # a hair under L* of the lightest allowed colour, so rounding never crosses it


def clamp_light(h: str, max_l: float = MAX_L) -> str:
    """Darken a colour (HLS lightness) until its CIELAB L* is at most max_l."""
    hh, l, s = hls(h)
    out = h
    while L(out) > max_l and l > 0:
        l -= 0.002
        out = rgb2h(colorsys.hls_to_rgb(hh, l, s))
    return out


def lch(Lv: float, C: float, H: float) -> str:
    """CIELAB LCH (hue in degrees) to hex, D65. Chroma is reduced until the colour fits sRGB."""
    def conv(c):
        a, b = c * math.cos(math.radians(H)), c * math.sin(math.radians(H))
        fy = (Lv + 16) / 116
        fx, fz = fy + a / 500, fy - b / 200
        inv = lambda t: t ** 3 if t ** 3 > 0.008856 else (t - 16 / 116) / 7.787
        X, Y, Z = inv(fx) * 0.95047, inv(fy), inv(fz) * 1.08883
        r = 3.2406 * X - 1.5372 * Y - 0.4986 * Z
        g = -0.9689 * X + 1.8758 * Y + 0.0415 * Z
        bb = 0.0557 * X - 0.2040 * Y + 1.0570 * Z
        return [r, g, bb]
    c = C
    while c > 0:
        lin = conv(c)
        if all(-0.0005 <= v <= 1.0005 for v in lin):
            break
        c -= 0.5
    lin = conv(max(c, 0))
    gam = lambda v: 12.92 * v if v <= 0.0031308 else 1.055 * max(v, 0) ** (1 / 2.4) - 0.055
    return rgb2h([gam(min(1, max(0, v))) for v in lin])


def lch_of(h: str):
    l, a, b = lab(h)
    return l, math.hypot(a, b), math.degrees(math.atan2(b, a)) % 360
