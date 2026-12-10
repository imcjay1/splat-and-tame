"""ORIGINAL Mythic and Secret creature specs (built from code, no pack data). exec after turntable.py, addons.py, original.py."""

def _lerp_hex(h, to="#FFFFFF", k=0.3):
    a = _h2c(h); b = _h2c(to); c = a + (b - a) * k
    return "#%02X%02X%02X" % tuple(int(round(x * 255)) for x in c)

# ======================================================================= TEMPEST WHALE (Secret)
def whale():
    c = Creature("TempestWhale", v=0.1, scale=1.5, rarity="Secret")
    SL, SD, BEL, PALE, NAVY = "#3C4A5C", "#2B3645", "#8FA3B8", "#BCCEE0", "#28213C"
    c.bone("Root", None, (0, 0, 0)); c.bone("Body", "Root", (0, 0, 14)); c.bone("Tail1", "Body", (0, 16, 14)); c.bone("Fluke", "Tail1", (0, 26, 28))
    c.bone("FinL", "Body", (9, -5, 10)); c.bone("FinR", "Body", (-10, -5, 10)); c.bone("Cloud", "Root", (0, 34, 5))
    for n, b in (("Body", "Body"), ("Tail1", "Tail1"), ("Fluke", "Fluke"), ("FinL", "FinL"), ("FinR", "FinR"), ("Cloud", "Cloud")): c.part(n, b)
    c.part("Veins", "Body", glow=True)
    def bc(x, y, z):
        if z <= 7 or (z == 8 and (x + y) % 2 == 0): return BEL
        return SD if z >= 19 else "#4A5C72" if z >= 9 else SL
    c.ell("Body", (0, -13, 14), (11, 15, 11), bc)
    c.ell("Body", (0, 3, 13.5), (9.5, 15, 9.5), bc)
    for k in range(6):                                           # dorsal fin
        for y in range(2 + k, 8): c.box("Body", -1, 0, y, y, 21 + k, 21 + k, SD)
    for i in range(12):                                          # tail stalk rising to the fluke
        t = i / 11.0; cz = 13 + t * 15; rad = 6.5 - t * 4.5
        c.ell("Tail1", (0, 15 + i, cz), (rad, 1.3, rad * 0.9), (lambda x, y, z, cz=cz, rad=rad: BEL if z < cz - rad * 0.55 else SL))
    for x in range(-13, 13):                                     # raised crescent fluke, tips swept up in a V
        ax = abs(x + .5); y0 = int(25 + ax * 0.4); dep = max(2, int(6 - ax * 0.35)); zb = 28 + int(ax * 0.4)
        for y in range(y0, y0 + dep):
            c.put("Fluke", (x, y, zb), BEL if ax < 9 else "#B4C6DA"); c.put("Fluke", (x, y, zb + 1), SL if ax < 9 else BEL)
    for i in range(10):                                          # pectoral fins
        y0 = -7 + i // 2; dep = 6 - i // 2; z = 10 - i // 3
        for y in range(y0, y0 + dep):
            for zz in (z, z + 1):
                c.put("FinL", (9 + i, y, zz), SL if zz == z + 1 else "#6F8299"); c.put("FinR", (-1 - (9 + i), y, zz), SL if zz == z + 1 else "#6F8299")
    for (cx, cy, cz, r) in ((-2, 31, 5, 4), (3, 36, 7, 3.5), (-3, 40, 5, 3), (0, 27, 2, 3.5), (-5, 8, 0, 3), (6, 18, 0, 3)):   # cloud wake
        c.ell("Cloud", (cx, cy, cz), (r * 1.4, r * 1.2, r * 0.7), (lambda x, y, z, cz=cz: "#E8EEF5" if z >= cz else "#B7C4D4"))
    for side in (1, -1):                                         # eyes: rounded pale socket, navy eye, white glint
        for y in range(-27, -21):
            for z in range(12, 18):
                if y in (-27, -22) and z in (12, 17): continue
                c.patch(0, side, (y,), (z,), PALE)
        for y in range(-26, -22):
            for z in range(13, 17):
                if y in (-26, -23) and z in (13, 16): continue
                c.patch(0, side, (y,), (z,), NAVY)
        c.patch(0, side, (-25, -24), (16,), "#FFFFFF")
    for x in range(-10, 10):                                     # mouth line and smile
        c.patch(1, -1, (x,), (11,), "#1B2330")
        if abs(x + .5) >= 8: c.patch(1, -1, (x,), (12,), "#1B2330")
    bolts = [([(-13, 22), (-9, 18), (-11, 15), (-6, 11)], "#3FE0D0"), ([(-3, 21), (1, 17), (-1, 14), (4, 10)], "#FFE14D"), ([(7, 22), (10, 18), (8, 15), (13, 12)], "#3FE0D0")]
    for side in (1, -1):
        for pth, colr in bolts:
            for p0, p1 in zip(pth[:-1], pth[1:]):
                for (y, z) in c.line2(p0, p1):
                    for (yy, zz) in ((y, z), (y + 1, z)):
                        cell = c.outer(0, side, yy, zz, ("Body",))
                        if cell: c.put("Veins", (cell[0] + side, cell[1], cell[2]), colr)
    # signature paint dab: Neon, bigger than common (Secret)
    for (y, z) in [(a, b) for a in range(2, 6) for b in range(10, 13)] + [(3, 9), (3, 8), (5, 9)]:
        cell = c.outer(0, 1, y, z, ("Body",))
        if cell: c.put("Veins", (cell[0] + 1, cell[1], cell[2]), "#FFE14D")
    c.add_attach("AuraCore", "Body", (0, 0, 14), type="ParticleEmitter", colour=["3FE0D0", "FFE14D"], rate=14, lifetime=[0.6, 1.2], size=[0.8, 0], speed=[2, 5], spreadAngle=180, lightEmission=1.0, note="Electric motes drifting off the body; rate triples on the tier flash.")
    c.add_attach("EyeFlashL", "Body", (10, -19, 15), type="PointLight", colour="3FE0D0", brightness=3, range=12, note="Flashes when lightning runs from the veins to the eye on the tier flash (0.1 s on, 0.3 s fade).")
    c.add_attach("EyeFlashR", "Body", (-10, -19, 15), type="PointLight", colour="3FE0D0", brightness=3, range=12, note="Same as EyeFlashL.")
    c.add_attach("VeinFlickerL", "Body", (11, 0, 18), type="PointLight", colour="FFE14D", brightness=1.5, range=10, note="Flickers randomly every 0.05 to 0.25 s. Also flicker the Veins parts Neon transparency 0 to 0.5 in sync.")
    c.add_attach("VeinFlickerR", "Body", (-11, 0, 18), type="PointLight", colour="3FE0D0", brightness=1.5, range=10, note="Opposite phase to VeinFlickerL.")
    for nm, bn, px in (("TrailL", "FinL", 18), ("TrailR", "FinR", -19)):
        c.add_attach(nm + "0", bn, (px, -3, 11), type="Trail", colour=["E8EEF5", "B7C4D4"], lifetime=1.2, lightEmission=0.3, widthScale=[1, 0], note="Attachment0 of the fin trail.")
        c.add_attach(nm + "1", bn, (px, -3, 9), type="Trail", note="Attachment1 of the fin trail (pairs with %s0)." % nm)
    c.add_attach("WakeEmitter", "Cloud", (0, 34, 5), type="ParticleEmitter", colour=["E8EEF5", "B7C4D4"], rate=20, lifetime=[2.5, 3.5], size=[3, 8], transparency=[0.3, 1], speed=1, lightEmission=0, texture="cloud puff", note="Cloud wake behind and under the whale.")
    c.add_attach("FlukeSpray", "Fluke", (0, 28, 29), type="ParticleEmitter", colour=["FFFFFF"], rate=10, lifetime=[0.8, 1.4], size=[0.5, 0], speed=[3, 6], spreadAngle=60, lightEmission=0.4, note="Mist off the raised fluke; burst of 30 on Reveal.")
    c.add_attach("WeatherAnchor", "Root", (0, 0, 15), type="Weather", note="While the whale is tamed or in view: a lightning front rolls over the island. Tint sky to 3C4A5C at 60 percent for 12 s, thunder loop, a white Neon bolt flash every 2 to 4 s at random sky positions (use the Veins colours), rain emitter above the island at low rate.")
    c.meta["reveal"] = "Reveal clip (2.8 s): slow barrel roll showing the lit belly, then nose down so the fluke rises and holds. Beat: screen darkens, a shadow crosses the camera, the whale breaches through the cloud floor, lightning runs through the body to the eye on the tier flash."
    c.meta["clips"] = ["Idle", "Fly", "Celebrate", "Reveal"]
    c.meta["finish"] = "Stormglass"
    return c

def whale_anims(c):
    P = 4.0
    def idle(t):
        return {"Body": {"loc": (0, 0, sine(t, P, 0, 0.8)), "rot": (sine(t, P, 0.5, 2), 0, 0)}, "Tail1": {"rot": (0, 0, sine(t, P, -0.8, 7))},
                "Fluke": {"rot": (sine(t, P, -1.6, 12), 0, 0)}, "FinL": {"rot": (0, sine(t, P, 1, 10), 0)}, "FinR": {"rot": (0, -sine(t, P, 1, 10), 0)}, "Cloud": {"loc": (0, 0, sine(t, P, 2, 0.6))}}
    def fly(t):
        Q = 1.6
        return {"Body": {"loc": (0, 0, sine(t, Q, 0, 1.2)), "rot": (sine(t, Q, 0.5, 4), 0, 0)}, "Tail1": {"rot": (0, 0, sine(t, Q, -0.8, 12))},
                "Fluke": {"rot": (sine(t, Q, -1.6, 22), 0, 0)}, "FinL": {"rot": (0, sine(t, Q, 1, 20), 0)}, "FinR": {"rot": (0, -sine(t, Q, 1, 20), 0)}, "Cloud": {"loc": (0, 0, sine(t, Q, 2, 0.8))}}
    def cel(t):
        L = 1.3; k = math.sin(math.pi * t / L)
        return {"Body": {"loc": (0, 0, 3 * k), "rot": (-25 * k, 0, 0)}, "Tail1": {"rot": (0, 0, sine(t, L / 2, 0, 14))}, "Fluke": {"rot": (sine(t, L / 2, -1, 25), 0, 0)},
                "FinL": {"rot": (0, sine(t, L / 2, 0, 25), 0)}, "FinR": {"rot": (0, -sine(t, L / 2, 0, 25), 0)}}
    def rev(t):
        r = ease(t / 1.7); roll = 360 * r; pitch = 35 * ease((t - 1.7) / 0.6)
        return {"Body": {"loc": (0, 0, 2 * math.sin(math.pi * min(t / 1.7, 1))), "rot": (pitch, roll, 0)}, "Tail1": {"rot": (0, 0, sine(t, 2.8, 0, 6))},
                "Fluke": {"rot": (-20 * ease((t - 2.0) / 0.5), 0, 0)}, "FinL": {"rot": (0, 12 * math.sin(math.pi * r), 0)}, "FinR": {"rot": (0, -12 * math.sin(math.pi * r), 0)}}
    c.action("Idle", 4.0, idle); c.action("Fly", 1.6, fly); c.action("Celebrate", 1.3, cel); c.action("Reveal", 2.8, rev)

# ======================================================================= RIBBON KITE (Mythic)
def kite():
    CZ = 30
    c = Creature("RibbonKite", v=0.1, scale=2.0, rarity="Mythic")
    P1, P2, P3, P4, FOLD, NAVY = "#F6EBD6", "#E8D9BE", "#E3D2B3", "#D2BE9B", "#C9B591", "#28213C"
    c.bone("Root", None, (0, 0, 0)); c.bone("Body", "Root", (0, 0, CZ)); c.bone("Head", "Body", (0, -3, CZ + 2))
    c.bone("WingL", "Body", (12, 0, CZ)); c.bone("WingR", "Body", (-13, 0, CZ)); c.bone("Halo", "Body", (0, 0, CZ + 16))
    rib = [("Coral", "#FF6B5E", -4, -9), ("Sun", "#FFC93C", -2, -4), ("Teal", "#2EC4B6", 0, 2), ("Pink", "#FF4FA3", 2, 7)]
    for k, (nm, col, x0, xf) in enumerate(rib):
        xm = x0 + (xf - x0) * 0.55
        c.bone("Rib%sA" % nm, "Body", (x0 + 1, 0, 16.5)); c.bone("Rib%sB" % nm, "Rib%sA" % nm, (xm + 1, 0, 8))
    mo = [("MoonA", "#FF6B5E", 0), ("MoonB", "#2EC4B6", 120), ("MoonC", "#FFC93C", 240)]
    R0 = 21.0
    for nm, col, deg in mo:
        a = math.radians(deg); c.bone("Bone" + nm, "Root", (R0 * math.cos(a), R0 * math.sin(a), CZ + 3 * math.sin(a)))
    c.part("Head", "Head"); c.part("Body", "Body"); c.part("WingL", "WingL"); c.part("WingR", "WingR"); c.part("Halo", "Halo", glow=True)
    c.part("Knot", "Body"); c.part("PaintDab", "Body", glow=True)
    for nm, col, x0, xf in rib: c.part("Rib%sA" % nm, "Rib%sA" % nm); c.part("Rib%sB" % nm, "Rib%sB" % nm)
    for nm, col, deg in mo: c.part(nm, "Bone" + nm, glow=True)
    c.ell("Head", (0, -3, CZ - 1), (6.5, 3.5, 5.8), P1)
    def dcol(x, y, z):
        ax = abs(x + .5)
        if ax < 1: return FOLD
        return "#FFF3DC" if (x >= 0 and z >= CZ) else "#FFD3C2" if (x < 0 and z >= CZ) else "#C9EEE8" if x >= 0 else "#FFD6EA"
    for z in range(CZ - 14, CZ + 14):
        for x in range(-12, 12):
            ax = abs(x + .5); dz = abs(z + .5 - CZ); q = ax / 12.0 + dz / 14.0
            if q <= 1.0:
                ys = (-1, 1) if ax < 5 else (0, 0)
                for y in range(ys[0], ys[1] + 1): c.put("Body", (x, y, z), "#FF6B5E" if q > 0.88 else dcol(x, y, z))
    c.box("Knot", -4, 3, 0, 0, 16, 17, "#FFC93C")
    for k, (nm, col, x0, xf) in enumerate(rib):
        for z in range(15, -1, -1):
            f = (15 - z) / 15.0; xc = x0 + (xf - x0) * f + 0.8 * math.sin(z * 0.5 + k)
            cc = _lerp_hex(col, "#FFFFFF", 0.3) if z % 3 == 0 else col
            for dx in (0, 1, 2): c.put("Rib%s%s" % (nm, "A" if z >= 8 else "B"), (int(round(xc)) + dx, 0, z), cc)
    for x in range(12, 22):                                       # paper wings
        i = x - 12; h = int(8 * (1 - i / 10.0)) + 1
        for z in range(CZ - h // 2, CZ + h + 1):
            cc = "#FF6B5E" if z == CZ + h else P1 if (z + i) % 2 else P2
            c.put("WingL", (x, 0, z), cc); c.put("WingR", (-1 - x, 0, z), cc)
    for x in range(-7, 7):                                       # halo ring
        for y in range(-7, 7):
            d = math.hypot(x + .5, y + .5)
            if 4.2 <= d <= 6.2: c.put("Halo", (x, y, CZ + 16), "#FFE9A8"); c.put("Halo", (x, y, CZ + 17), "#FFF4CF")
    for nm, col, deg in mo:
        a = math.radians(deg); px, py, pz = R0 * math.cos(a), R0 * math.sin(a), CZ + 3 * math.sin(a)
        c.box(nm, int(round(px)) - 1, int(round(px)), int(round(py)) - 1, int(round(py)), int(round(pz)) - 1, int(round(pz)), col)
    for side in (1, -1):                                         # face
        for (x, z, col) in ([(2, CZ + 0, NAVY), (3, CZ + 0, NAVY), (4, CZ + 0, NAVY), (2, CZ + 1, NAVY), (3, CZ + 1, NAVY), (4, CZ + 1, NAVY), (2, CZ + 2, NAVY), (3, CZ + 2, NAVY), (4, CZ + 2, "#FFFFFF")] if side > 0
                            else [(-3, CZ + 0, NAVY), (-4, CZ + 0, NAVY), (-5, CZ + 0, NAVY), (-3, CZ + 1, NAVY), (-4, CZ + 1, NAVY), (-5, CZ + 1, NAVY), (-3, CZ + 2, NAVY), (-4, CZ + 2, NAVY), (-5, CZ + 2, "#FFFFFF")]):
            cell = c.outer(1, -1, x, z, ("Head",))
            if cell: c.paint(cell, col)
    for (x, z) in ((4, CZ - 3), (5, CZ - 3), (4, CZ - 2), (5, CZ - 2), (-5, CZ - 3), (-6, CZ - 3), (-5, CZ - 2), (-6, CZ - 2)): c.patch(1, -1, (x,), (z,), "#FF9E8F", ("Head",))
    c.patch(1, -1, (-1, 0), (CZ - 3,), "#FF6B5E", ("Head",))
    c.patch(2, 1, (-1, 0), (-5, -4), "#FFC93C", ("Head",))     # sun mark
    for (x, z) in [(a, b) for a in range(0, 4) for b in range(CZ - 11, CZ - 8)] + [(0, CZ - 12), (0, CZ - 13), (2, CZ - 12)]:   # Neon 4x3 paint dab with drips
        cell = c.outer(1, -1, x, z, ("Body",))
        if cell: c.put("PaintDab", (cell[0], cell[1] - 1, cell[2]), "#FF4FA3")
    c.add_attach("AuraCore", "Body", (0, -3, CZ), type="ParticleEmitter", colour=["FF4FA3", "FFC93C", "2EC4B6", "FF6B5E"], rate=12, lifetime=[1.0, 1.8], size=[0.6, 0], speed=[1, 3], spreadAngle=180, lightEmission=1.0, note="Paint flecks drifting off the whole body. Full aura: also Highlight on the character, FillTransparency 1, OutlineColor FFE9A8.")
    c.add_attach("HaloRing", "Halo", (0, 0, CZ + 17), type="PointLight", colour="FFE9A8", brightness=2.2, range=18, note="Halo is the light source; pulse brightness 1.6 to 2.6 over 3 s. The Halo part turns 360 degrees per 6 s in Idle.")
    for nm, col, x0, xf in rib:
        c.add_attach("Ribbon%sTop" % nm, "Rib%sA" % nm, (x0 + 1, 0, 16.5), type="Beam", colour=col[1:], note="Beam Attachment0 for the %s ribbon (pairs with Ribbon%sTip). Beam Texture a soft paint streak, TextureSpeed 0.6 to flow downward, LightEmission 0.6, Width0 1.2, Width1 0.2, CurveSize 0.8." % (nm, nm))
        c.add_attach("Ribbon%sTip" % nm, "Rib%sB" % nm, (x0 + (xf - x0) + 1, 0, 0), type="Beam", note="Beam Attachment1 for the %s ribbon." % nm)
    for nm, col, deg in mo:
        a = math.radians(deg); px, py, pz = R0 * math.cos(a), R0 * math.sin(a), CZ + 3 * math.sin(a)
        c.add_attach(nm + "Trail0", "Bone" + nm, (px, py, pz + 1), type="Trail", colour=col[1:], lifetime=0.9, lightEmission=1.0, widthScale=[1, 0], note="Trail Attachment0 for the paint moon.")
        c.add_attach(nm + "Trail1", "Bone" + nm, (px, py, pz - 1), type="Trail", note="Trail Attachment1 (pairs with %sTrail0)." % nm)
    c.add_attach("WingSparkL", "WingL", (21, 0, CZ + 2), type="ParticleEmitter", colour=["FFC93C", "FF6B5E"], rate=8, lifetime=[0.6, 1.0], size=[0.4, 0], speed=[1, 2], lightEmission=1.0, note="Paper-glint flecks, rate x3 while the wings flap.")
    c.add_attach("WingSparkR", "WingR", (-22, 0, CZ + 2), type="ParticleEmitter", colour=["FFC93C", "2EC4B6"], rate=8, lifetime=[0.6, 1.0], size=[0.4, 0], speed=[1, 2], lightEmission=1.0, note="Same as WingSparkL.")
    c.add_attach("FlightTrail0", "Body", (0, 3, CZ + 2), type="Trail", colour=["FF4FA3", "FFC93C"], lifetime=1.6, lightEmission=0.8, widthScale=[1, 0], note="Ribbon trail in flight, enable only while the Fly clip plays.")
    c.add_attach("FlightTrail1", "Body", (0, 3, CZ - 8), type="Trail", note="Pairs with FlightTrail0.")
    c.meta["reveal"] = "Reveal clip (2.6 s): vertical loop-the-loop that ends hovering, ribbons spiralling. Beat: the paint hit lands as a flat white sheet, folds open in four crisp steps, then colour floods down the ribbons (use the 9:16 vertical frame)."
    c.meta["clips"] = ["Idle", "Fly", "Celebrate", "Reveal"]
    c.meta["rib_names"] = [r[0] for r in rib]; c.meta["R0"] = R0; c.meta["moons"] = [m[0] for m in mo]
    return c

def kite_anims(c):
    rib = [("Coral", 0), ("Sun", 1), ("Teal", 2), ("Pink", 3)]; R0 = 19.0
    mdeg = {"MoonA": 0, "MoonB": 120, "MoonC": 240}
    def moons(t, P):
        d = {}
        for nm, deg in mdeg.items():
            a = math.radians(deg); ang = a + 2 * math.pi * t / P
            d["Bone" + nm] = {"loc": (R0 * (math.cos(ang) - math.cos(a)), R0 * (math.sin(ang) - math.sin(a)), 3 * (math.sin(ang) - math.sin(a)))}
        return d
    def ribs(t, P, ax, ay, ox=0.0, ph=0.8, bx=1.5, by=1.4):
        d = {}
        for nm, k in rib:
            d["Rib%sA" % nm] = {"rot": (ox + sine(t, P, k * ph, ax), sine(t, P, k * ph + 1.2, ay), 0)}
            d["Rib%sB" % nm] = {"rot": (ox + sine(t, P, k * ph + 0.9, ax * bx), sine(t, P, k * ph + 2.1, ay * by), 0)}
        return d
    def idle(t):
        d = {"Body": {"loc": (0, 0, sine(t, 3, 0, 1.0)), "rot": (sine(t, 3, 1, 2), sine(t, 6, 0, 3), 0)}, "Head": {"rot": (sine(t, 3, 0.8, 3), 0, 0)},
             "WingL": {"rot": (0, 0, sine(t, 1.5, 0, 12))}, "WingR": {"rot": (0, 0, -sine(t, 1.5, 0, 12))}, "Halo": {"rot": (0, 0, 360 * t / 6.0)}}
        d.update(ribs(t, 3, 9, 8)); d.update(moons(t, 6.0)); return d
    def fly(t):
        d = {"Body": {"loc": (0, 0, sine(t, 1.6, 1, 0.8)), "rot": (12 + sine(t, 1.6, 0, 3), 0, 0)}, "Head": {"rot": (sine(t, 1.6, 0.8, 4), 0, 0)},
             "WingL": {"rot": (0, 0, sine(t, 0.8, 0, 28))}, "WingR": {"rot": (0, 0, -sine(t, 0.8, 0, 28))}, "Halo": {"rot": (0, 0, 360 * t / 1.6)}}
        d.update(ribs(t, 0.8, 10, 10, ox=25)); d.update(moons(t, 1.6)); return d
    def cel(t):
        L = 1.2; k = math.sin(math.pi * t / L)
        d = {"Body": {"loc": (0, 0, 4 * k), "rot": (0, 0, 360 * ease(t / L))}, "WingL": {"rot": (0, 0, sine(t, 0.3, 0, 35))}, "WingR": {"rot": (0, 0, -sine(t, 0.3, 0, 35))}, "Halo": {"rot": (0, 0, 720 * t / L)}}
        for nm, kk in rib:
            s = 1 if kk % 2 == 0 else -1
            d["Rib%sA" % nm] = {"rot": (0, s * 25 * k, 0)}; d["Rib%sB" % nm] = {"rot": (0, s * 35 * k, 0)}
        d.update(moons(t, 1.2)); return d
    def rev(t):
        r = ease(t / 1.7); th = 360 * r; tr = math.radians(th); u = max(0.0, min(1.0, (t - 1.7) / 0.9)); lp = math.sin(math.pi * min(t / 1.7, 1))
        d = {"Body": {"loc": (0, -10 * math.sin(tr), 10 * (1 - math.cos(tr))), "rot": (-th, 0, 0)}, "Head": {"rot": (0, 0, 0)},
             "WingL": {"rot": (0, 0, -35 * lp + 30 * math.sin(math.pi * u))}, "WingR": {"rot": (0, 0, 35 * lp - 30 * math.sin(math.pi * u))},
             "Halo": {"rot": (0, 0, 360 * t / 2.6), "scale": 1 + 0.35 * math.sin(math.pi * u)}}
        for nm, kk in rib:
            dec = 1 - u
            d["Rib%sA" % nm] = {"rot": (30 * lp, 45 * math.sin(2 * math.pi * 1.5 * u + kk * 0.8) * dec, 0)}
            d["Rib%sB" % nm] = {"rot": (40 * lp, 63 * math.sin(2 * math.pi * 1.5 * u + kk * 0.8 + 0.7) * dec, 0)}
        d.update(moons(t, 1.3)); return d
    c.action("Idle", 6.0, idle); c.action("Fly", 1.6, fly); c.action("Celebrate", 1.2, cel); c.action("Reveal", 2.6, rev)

def run(which, quick=True):
    c = {"whale": whale, "kite": kite}[which]()
    tris = c.build_mesh()
    {"whale": whale_anims, "kite": kite_anims}[which](c)
    c.stage(512 if quick else 1024, 16 if quick else 48)
    print(c.cid, "tris", tris, "rects", c.rect_count, "atlas", c.atlas_size, "parts", len(c.parts), "bones", len(c.bones))
    if not quick:
        c.render(); c.json(); c.export()
    return c
