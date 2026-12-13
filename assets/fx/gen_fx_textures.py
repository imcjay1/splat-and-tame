"""Procedural textures for the pass-4 FX layer (src/Client/Fx). Run: python3 assets/fx/gen_fx_textures.py
White on transparent: the runtime tints them (ParticleEmitter.Color, Beam.Color). Deterministic (fixed seed)."""
import math, os, random
import cairo

OUT = os.path.dirname(os.path.abspath(__file__))
random.seed(4)


def surface(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    return s, cairo.Context(s)


def confetti():
    # a small rounded paper strip with a faint fold line, so spinning pieces flicker
    s, c = surface(64, 64)
    x, y, w, h, r = 14, 22, 36, 20, 4
    c.new_sub_path()
    c.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    c.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    c.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    c.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    c.close_path()
    c.set_source_rgba(1, 1, 1, 1)
    c.fill()
    c.set_source_rgba(0.82, 0.82, 0.82, 1)
    c.rectangle(31, y, 2, h)
    c.fill()
    s.write_to_png(os.path.join(OUT, "fx_confetti.png"))


def sky_beam():
    # a soft column: bright core, feathered edges, fading out toward the top, faint vertical streaks
    w, h = 128, 512
    s, c = surface(w, h)
    g = cairo.LinearGradient(0, 0, w, 0)
    g.add_color_stop_rgba(0.0, 1, 1, 1, 0)
    g.add_color_stop_rgba(0.3, 1, 1, 1, 0.35)
    g.add_color_stop_rgba(0.5, 1, 1, 1, 1)
    g.add_color_stop_rgba(0.7, 1, 1, 1, 0.35)
    g.add_color_stop_rgba(1.0, 1, 1, 1, 0)
    c.set_source(g)
    c.rectangle(0, 0, w, h)
    c.fill()
    for _ in range(10):
        x = random.uniform(30, 98)
        c.set_source_rgba(1, 1, 1, random.uniform(0.15, 0.35))
        c.rectangle(x, 0, random.uniform(1, 3), h)
        c.fill()
    # vertical fade: Beam texture v runs along the beam; the top (v=0 at Attachment0 = base) stays bright
    mask = cairo.LinearGradient(0, 0, 0, h)
    mask.add_color_stop_rgba(0, 0, 0, 0, 1)
    mask.add_color_stop_rgba(0.75, 0, 0, 0, 0.6)
    mask.add_color_stop_rgba(1, 0, 0, 0, 0)
    out, oc = surface(w, h)
    oc.set_source_surface(s, 0, 0)
    oc.mask(mask)
    out.write_to_png(os.path.join(OUT, "fx_sky_beam.png"))


def rain_sheet():
    # many thin slanted streaks of varied length, for big VelocityParallel rain-sheet particles
    w, h = 256, 256
    s, c = surface(w, h)
    for _ in range(70):
        x = random.uniform(0, w)
        y = random.uniform(-40, h)
        ln = random.uniform(30, 90)
        a = random.uniform(0.25, 0.7)
        g = cairo.LinearGradient(x, y, x, y + ln)
        g.add_color_stop_rgba(0, 1, 1, 1, 0)
        g.add_color_stop_rgba(0.6, 1, 1, 1, a)
        g.add_color_stop_rgba(1, 1, 1, 1, 0)
        c.set_source(g)
        c.set_line_width(random.uniform(1.0, 2.2))
        c.move_to(x, y)
        c.line_to(x + ln * 0.08, y + ln)
        c.stroke()
    # soften the sheet's edges so the quad never shows
    mask = cairo.RadialGradient(w / 2, h / 2, 40, w / 2, h / 2, w / 2)
    mask.add_color_stop_rgba(0, 0, 0, 0, 1)
    mask.add_color_stop_rgba(1, 0, 0, 0, 0)
    out, oc = surface(w, h)
    oc.set_source_surface(s, 0, 0)
    oc.mask(mask)
    out.write_to_png(os.path.join(OUT, "fx_rain_sheet.png"))


def wind_streak():
    # a long tapered wisp: thin at both ends, brightest just ahead of centre
    w, h = 256, 64
    s, c = surface(w, h)
    for i, (dy, a, lw) in enumerate([(0, 0.9, 3.0), (-6, 0.35, 1.5), (7, 0.3, 1.2)]):
        g = cairo.LinearGradient(0, 0, w, 0)
        g.add_color_stop_rgba(0, 1, 1, 1, 0)
        g.add_color_stop_rgba(0.6, 1, 1, 1, a)
        g.add_color_stop_rgba(1, 1, 1, 1, 0)
        c.set_source(g)
        c.set_line_width(lw)
        c.move_to(10 + i * 12, h / 2 + dy)
        c.curve_to(90, h / 2 + dy - 4, 170, h / 2 + dy + 4, w - 10 - i * 8, h / 2 + dy)
        c.stroke()
    s.write_to_png(os.path.join(OUT, "fx_wind_streak.png"))


def shine_band():
    # a soft diagonal light band for the Gold shine sweep
    w, h = 256, 256
    s, c = surface(w, h)
    c.translate(w / 2, h / 2)
    c.rotate(math.radians(-25))
    g = cairo.LinearGradient(-60, 0, 60, 0)
    g.add_color_stop_rgba(0, 1, 1, 1, 0)
    g.add_color_stop_rgba(0.42, 1, 1, 1, 0.5)
    g.add_color_stop_rgba(0.5, 1, 1, 1, 1)
    g.add_color_stop_rgba(0.58, 1, 1, 1, 0.5)
    g.add_color_stop_rgba(1, 1, 1, 1, 0)
    c.set_source(g)
    c.rectangle(-60, -200, 120, 400)
    c.fill()
    c.identity_matrix()
    mask = cairo.RadialGradient(w / 2, h / 2, 50, w / 2, h / 2, w / 2)
    mask.add_color_stop_rgba(0, 0, 0, 0, 1)
    mask.add_color_stop_rgba(1, 0, 0, 0, 0)
    out, oc = surface(w, h)
    oc.set_source_surface(s, 0, 0)
    oc.mask(mask)
    out.write_to_png(os.path.join(OUT, "fx_shine_band.png"))


if __name__ == "__main__":
    confetti()
    sky_beam()
    rain_sheet()
    wind_streak()
    shine_band()
    print("wrote", sorted(f for f in os.listdir(OUT) if f.endswith(".png")))
