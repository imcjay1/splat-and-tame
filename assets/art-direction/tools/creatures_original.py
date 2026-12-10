"""ORIGINAL Mythic and Secret creature specs (built from code, no pack data). exec after turntable.py, addons.py, original.py."""

def _lerp_hex(h, to="#FFFFFF", k=0.3):
    a = _h2c(h); b = _h2c(to); c = a + (b - a) * k
    return "#%02X%02X%02X" % tuple(int(round(x * 255)) for x in c)

# ======================================================================= TEMPEST WHALE (Secret)
def whale():
    c = Creature("TempestWhale", v=0.1, scale=1.5, rarity="Secret")
    SL, SD, BEL, PALE, NAVY = "#3C4A5C", "#2B3645", "#B9CCDD", "#A9BDD3", "#28213C"
    c.bone("Root", None, (0, 0, 0)); c.bone("Body", "Root", (0, 0, 14)); c.bone("Tail1", "Body", (0, 16, 14)); c.bone("Fluke", "Tail1", (0, 27, 30))
    c.bone("FinL", "Body", (9, -5, 10)); c.bone("FinR", "Body", (-10, -5, 10)); c.bone("Cloud", "Root", (0, 44, 29))
    for n, b in (("Body", "Body"), ("Tail1", "Tail1"), ("Fluke", "Fluke"), ("FinL", "FinL"), ("FinR", "FinR"), ("Cloud", "Cloud"), ("Crown", "Body")): c.part(n, b)
    c.part("Glass", "Body", glass=True); c.part("Veins", "Body", glow=True)
    def bc(x, y, z):
        if z <= 7 or (z == 8 and (x + y) % 2 == 0): return BEL
        return SD if z >= 19 else SL
    c.ell("Body", (0, -13, 14), (11, 15, 11), bc)
    c.ell("Body", (0, 3, 13.5), (9.5, 15, 9.5), bc)
    c.move("Body", "Glass", lambda x, y, z: 9 <= z <= 18 and abs(x + .5) >= 4.5 and y > -27, lambda x, y, z: "#8DB4D4" if z >= 14 else "#6F9AC0")
    for k in range(8):                                           # dorsal fin
        for y in range(1 + k, 9): c.box("Body", -1, 0, y, y, 21 + k, 21 + k, SD)
    def topz(y):
        a = 14 + 11 * math.sqrt(max(0, 1 - ((y + 13) / 15.0) ** 2)) if abs(y + 13) < 15 else 0
        b = 13.5 + 9.5 * math.sqrt(max(0, 1 - ((y - 3) / 15.0) ** 2)) if abs(y - 3) < 15 else 0
        return max(a, b)
    for (y, r) in ((-16, 2.6), (-11, 3.2), (-6, 2.8), (-1, 3.4)):    # crown of cloud puffs along the spine
        c.ell("Crown", (0, y, topz(y) + 1.0), (r * 1.2, r * 1.2, r * 0.85), (lambda x, yy, z, zc=topz(y) + 1.0: "#F4F8FC" if z >= zc else "#CBD8E6"))
    for i in range(12):                                          # tail stalk rising to the fluke
        t = i / 11.0; cz = 13 + t * 15; rad = 6.5 - t * 4.5
        c.ell("Tail1", (0, 15 + i, cz), (rad, 1.3, rad * 0.9), (lambda x, y, z, cz=cz, rad=rad: BEL if z < cz - rad * 0.55 else SL))
    for x in range(-18, 18):                                     # big raised crescent fluke, tips swept up in a V
        ax = abs(x + .5); y0 = int(26 + ax * 0.45); dep = max(3, int(8 - ax * 0.35)); zb = 29 + int(ax * 0.55)
        for y in range(y0, y0 + dep):
            c.put("Fluke", (x, y, zb), BEL if ax < 12 else "#DCE8F3"); c.put("Fluke", (x, y, zb + 1), "#5B7089" if ax < 12 else BEL); c.put("Fluke", (x, y, zb + 2), SL if ax < 12 else "#8FA6BF")
    for i in range(14):                                          # bigger pectoral fins
        y0 = -8 + i // 2; dep = 8 - i // 2; z = 10 - i // 3
        for y in range(y0, y0 + dep):
            for zz in (z, z + 1, z + 2):
                col = SL if zz == z + 2 else "#7F95AD"
                c.put("FinL", (9 + i, y, zz), col); c.put("FinR", (-1 - (9 + i), y, zz), col)
    for (cx, cy, cz, r) in ((0, 37, 31, 5.5), (4, 44, 30, 6), (-4, 50, 28, 5.5), (14, 32, 36, 3.5), (-14, 32, 36, 3.5)):   # big cloud wake
        c.ell("Cloud", (cx, cy, cz), (r * 1.3, r * 1.2, r * 0.8), (lambda x, y, z, cz=cz: "#F4F8FC" if z >= cz else "#C3D0E0"))
    for y in (-22, -19, -16, -13, -10):                          # throat grooves
        c.patch(2, -1, range(-5, 5), (y,), "#8CA3BA", ("Body",))
    for side in (1, -1):                                         # friendly eye: pale patch, clear navy 3x3, one glint
        for y in range(-27, -22):
            for z in range(13, 18):
                if y in (-27, -23) and z in (13, 17): continue
                c.patch(0, side, (y,), (z,), PALE)
        c.patch(0, side, (-26, -25, -24), (14, 15, 16), NAVY)
        c.patch(0, side, (-26,), (16,), "#FFFFFF")
    for (x, z) in ((-3, 9), (-2, 9), (-1, 9), (0, 9), (1, 9), (2, 9), (-5, 10), (-4, 10), (3, 10), (4, 10), (-6, 11), (5, 11)):   # gentle closed smile
        c.patch(1, -1, (x,), (z,), "#1B2330")
    bolts = [(-17, "#3FE0D0"), (-8, "#FFE14D"), (1, "#3FE0D0")]
    for side in (1, -1):
        for y0, colr in bolts:
            if side == 1 and y0 == 1: continue
            pth = [(y0, 18), (y0 + 3, 15), (y0 + 1, 13), (y0 + 4, 10)]
            for p0, p1 in zip(pth[:-1], pth[1:]):
                for (y, z) in c.line2(p0, p1):
                    for (yy, zz) in ((y, z), (y + 1, z), (y, z + 1), (y + 1, z + 1)):
                        cell = c.outer(0, side, yy, zz, ("Glass",))
                        if cell: c.put("Veins", (cell[0] + side, cell[1], cell[2]), colr)
    for (y, z) in [(a, b) for a in range(2, 7) for b in range(10, 14)] + [(3, 9), (3, 8), (5, 9)]:      # big Neon paint dab, +X flank
        cell = c.outer(0, 1, y, z, ("Glass", "Body"))
        if cell: c.put("Veins", (cell[0] + 1, cell[1], cell[2]), "#FFE14D")
    c.add_attach("AuraCore", "Body", (0, 0, 14), type="ParticleEmitter", colour=["3FE0D0", "FFE14D"], rate=14, lifetime=[0.6, 1.2], size=[0.8, 0], speed=[2, 5], spreadAngle=180, lightEmission=1.0, note="Electric motes drifting off the body; rate triples on the tier flash.")
    c.add_attach("EyeFlashL", "Body", (10, -25, 15), type="PointLight", colour="3FE0D0", brightness=3, range=12, note="Flashes when lightning runs from the veins to the eye on the tier flash (0.1 s on, 0.3 s fade).")
    c.add_attach("EyeFlashR", "Body", (-10, -25, 15), type="PointLight", colour="3FE0D0", brightness=3, range=12, note="Same as EyeFlashL.")
    c.add_attach("VeinFlickerL", "Body", (11, -6, 14), type="PointLight", colour="FFE14D", brightness=1.5, range=10, note="Flickers randomly every 0.05 to 0.25 s. Also flicker the Veins parts Neon transparency 0 to 0.5 in sync.")
    c.add_attach("VeinFlickerR", "Body", (-11, -6, 14), type="PointLight", colour="3FE0D0", brightness=1.5, range=10, note="Opposite phase to VeinFlickerL.")
    c.add_attach("GlassGlow", "Body", (0, -4, 14), type="PointLight", colour="8DB4D4", brightness=1.2, range=14, note="Soft inner light so the Glass flank parts (Transparency 0.35, Material Glass) look lit from inside.")
    for nm, bn, px in (("TrailL", "FinL", 22), ("TrailR", "FinR", -23)):
        c.add_attach(nm + "0", bn, (px, -3, 12), type="Trail", colour=["E8EEF5", "B7C4D4"], lifetime=1.2, lightEmission=0.3, widthScale=[1, 0], note="Attachment0 of the fin trail.")
        c.add_attach(nm + "1", bn, (px, -3, 9), type="Trail", note="Attachment1 of the fin trail (pairs with %s0)." % nm)
    c.add_attach("WakeEmitter", "Cloud", (0, 50, 20), type="ParticleEmitter", colour=["E8EEF5", "B7C4D4"], rate=20, lifetime=[2.5, 3.5], size=[3, 8], transparency=[0.3, 1], speed=1, lightEmission=0, texture="cloud puff", note="Extra drifting cloud behind the modelled cloud wake.")
    c.add_attach("FlukeSpray", "Fluke", (0, 30, 33), type="ParticleEmitter", colour=["FFFFFF"], rate=10, lifetime=[0.8, 1.4], size=[0.5, 0], speed=[3, 6], spreadAngle=60, lightEmission=0.4, note="Mist off the raised fluke; burst of 30 on Reveal.")
    c.add_attach("WeatherAnchor", "Root", (0, 0, 15), type="Weather", note="While the whale is tamed or in view: a lightning front rolls over the island. Tint sky to 3C4A5C at 60 percent for 12 s, thunder loop, a white Neon bolt flash every 2 to 4 s at random sky positions (use the Veins colours), rain emitter above the island at low rate.")
    c.meta["reveal"] = "Reveal clip (2.8 s): slow barrel roll showing the lit belly, then nose down so the fluke rises and holds. Beat: screen darkens, a shadow crosses the camera, the whale breaches through the cloud floor, lightning runs through the body to the eye on the tier flash."
    c.meta["clips"] = ["Idle", "Fly", "Celebrate", "Reveal"]
    c.meta["finish"] = "Stormglass"
    c.meta["glassParts"] = ["Glass"]; c.meta["glassNote"] = "Glass part: Material Glass, Transparency 0.35, ColorTint as baked. Veins (Neon) sit just outside it."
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
    c = Creature("RibbonKite", v=0.1, scale=2.0, rarity="Mythic")
    CZ = 30; NAVY = "#28213C"
    QUAD = {"TR": ("#FFF3DC", "#F1DDB8"), "TL": ("#FFD3C2", "#F7B9A5"), "BR": ("#C9EEE8", "#9FDCCF"), "BL": ("#FFD6EA", "#F5ABCB")}
    c.bone("Root", None, (0, 0, 0)); c.bone("Body", "Root", (0, 0, CZ)); c.bone("Head", "Body", (0, -3, CZ))
    c.bone("WingL", "Body", (10, 0, CZ)); c.bone("WingR", "Body", (-11, 0, CZ)); c.bone("Halo", "Body", (0, 0, CZ + 18))
    rib = [("Coral", "#FF6B5E", -5, -11, "#FF9A8E"), ("Gold", "#FFC93C", -2, -4, "#FFE27A"), ("Mint", "#6FE0B8", 1, 3, "#B6FFE3"), ("Pink", "#FF4FA3", 4, 10, "#FF9BD0")]
    for nm, col, x0, xf, tc in rib:
        xm = x0 + (xf - x0) * 0.53
        c.bone("Rib%sA" % nm, "Body", (x0, 0, 14)); c.bone("Rib%sB" % nm, "Rib%sA" % nm, (xm, 0, 7))
    drops = [("DropA", "#FF6B5E", 300, 16, CZ + 14), ("DropB", "#6FE0B8", 170, 16, CZ - 10), ("DropC", "#FFC93C", 60, 16, CZ + 5)]
    for nm, col, deg, R, pz in drops:
        a = math.radians(deg); c.bone("Bone" + nm, "Root", (R * math.cos(a), R * math.sin(a), pz))
    c.part("Head", "Head"); c.part("Body", "Body"); c.part("WingL", "WingL"); c.part("WingR", "WingR"); c.part("Halo", "Halo", glow=True)
    c.part("Knot", "Body"); c.part("PaintDab", "Body", glow=True)
    for nm, col, x0, xf, tc in rib:
        c.part("Rib%sA" % nm, "Rib%sA" % nm); c.part("Rib%sB" % nm, "Rib%sB" % nm); c.part("Tip%s" % nm, "Rib%sB" % nm, glow=True)
    for nm, col, deg, R, pz in drops: c.part(nm, "Bone" + nm, glow=True)
    # chunky stepped diamond body, 1 to 6 voxels deep, bevelled by depth steps; two shades per fold ring
    for z in range(CZ - 14, CZ + 14):
        for x in range(-12, 12):
            ax = abs(x + .5); dz = abs(z + .5 - CZ); q = ax / 12.0 + dz / 14.0
            if q > 1.0: continue
            t = max(1, int(round(6 * (1 - q) ** 0.8))); fr = -((t + 1) // 2)
            quad = ("T" if z >= CZ else "B") + ("R" if x >= 0 else "L")
            ring = int(q * 6) % 2
            for y in range(fr, fr + t):
                col = "#FF6B5E" if q > 0.9 else QUAD[quad][ring]
                if y == fr + t - 1 and t > 1: col = _lerp_hex(col, "#000000", 0.12)     # back faces a touch darker
                c.put("Body", (x, y, z), col)
    # face disc set into the front: swap the front layer to Head and add one raised layer
    for z in range(CZ - 8, CZ + 6):
        for x in range(-8, 8):
            if ((x + .5) / 6.5) ** 2 + ((z + .5 - (CZ - 1)) / 5.5) ** 2 <= 1.0:
                ys = [cc[1] for cc in c.parts["Body"]["vox"] if cc[0] == x and cc[2] == z]
                if not ys: continue
                y0 = min(ys); cell = (x, y0, z)
                del c.parts["Body"]["vox"][cell]; c.parts["Head"]["vox"][cell] = "#FFF6E6"; c.owner[cell] = "Head"
                c.put("Head", (x, y0 - 1, z), "#FFF9EE")
    c.box("Knot", -6, 5, -1, 0, 14, 15, "#FFC93C")
    for k, (nm, col, x0, xf, tc) in enumerate(rib):                 # four thick S-curve ribbons, neon tips
        for z in range(13, -1, -1):
            f = (13 - z) / 13.0; xc = x0 + (xf - x0) * f + 2.2 * math.sin(f * 2 * math.pi + k * 0.5)
            cc = _lerp_hex(col, "#FFFFFF", 0.25) if z % 4 == 0 else col
            part = "Tip%s" % nm if z <= 2 else "Rib%s%s" % (nm, "A" if z >= 7 else "B")
            for dx in (-1, 0, 1):
                for y in (-1, 0): c.put(part, (int(round(xc)) + dx, y, z), tc if z <= 2 else cc)
    for side in (1, -1):                                            # origami wings, attached at the kite's side tips, two shades per fold
        pn = "WingL" if side > 0 else "WingR"
        for x in range(8, 22):
            i = x - 8; top = CZ + int(10 - i * 0.55); bot = CZ - 3 + int(i * 0.25)
            for z in range(bot, top + 1):
                col = "#FF6B5E" if (z == top or x >= 21) else ("#FFF1D6" if ((i // 2) + (z - CZ) // 3) % 2 else "#F3D7AE")
                for y in ((-1, 0, 1) if i < 7 else (0,)):
                    c.put(pn, (x if side > 0 else -1 - x, y, z), col)
    for x in range(-11, 11):                                        # halo: thick voxel ring, bevelled profile
        for y in range(-11, 11):
            d = math.hypot(x + .5, y + .5)
            if 7 <= d <= 9: c.put("Halo", (x, y, CZ + 17), "#FFE0A0")
            if 6.5 <= d <= 9.5: c.put("Halo", (x, y, CZ + 18), "#FFE9A8")
            if 7 <= d <= 9: c.put("Halo", (x, y, CZ + 19), "#FFF4CF")
    for nm, col, deg, R, pz in drops:                               # orbiting paint droplets, Neon, different heights
        a = math.radians(deg); px, py = int(round(R * math.cos(a))), int(round(R * math.sin(a)))
        c.box(nm, px - 1, px, py - 1, py, pz - 1, pz, col); c.put(nm, (px, py, pz + 1), _lerp_hex(col, "#FFFFFF", 0.4))
    for side in (1, -1):                                            # face: clear navy 3x3 eyes with glint, coral cheeks and smile
        xs = (2, 3, 4) if side > 0 else (-5, -4, -3)
        for x in xs:
            for z in (CZ, CZ + 1, CZ + 2):
                cell = c.outer(1, -1, x, z, ("Head",))
                if cell: c.paint(cell, "#FFFFFF" if (z == CZ + 2 and x == (4 if side > 0 else -5)) else NAVY)
    for (x, z) in ((4, CZ - 3), (5, CZ - 3), (4, CZ - 2), (5, CZ - 2), (-5, CZ - 3), (-6, CZ - 3), (-5, CZ - 2), (-6, CZ - 2)): c.patch(1, -1, (x,), (z,), "#FF9E8F", ("Head",))
    c.patch(1, -1, (-1, 0), (CZ - 3,), "#FF6B5E", ("Head",)); c.patch(1, -1, (-2, 1), (CZ - 2,), "#FF6B5E", ("Head",))
    for (x, z) in [(a, b) for a in range(0, 4) for b in range(CZ - 11, CZ - 8)] + [(0, CZ - 12), (0, CZ - 13), (-1, CZ - 12)]:   # Neon 4x3 paint dab with drips
        cell = c.outer(1, -1, x, z, ("Body", "Head"))
        if cell: c.put("PaintDab", (cell[0], cell[1] - 1, cell[2]), "#FF4FA3")
    c.add_attach("AuraCore", "Body", (0, -3, CZ), type="ParticleEmitter", colour=["FF4FA3", "FFC93C", "6FE0B8", "FF6B5E"], rate=12, lifetime=[1.0, 1.8], size=[0.6, 0], speed=[1, 3], spreadAngle=180, lightEmission=1.0, note="Paint flecks drifting off the whole body. Full aura: also Highlight on the character, FillTransparency 1, OutlineColor FFE9A8.")
    c.add_attach("HaloRing", "Halo", (0, 0, CZ + 18), type="PointLight", colour="FFE9A8", brightness=2.2, range=18, note="Halo is the light source; pulse brightness 1.6 to 2.6 over 3 s. The Halo part (Neon) turns 360 degrees per 6 s in Idle.")
    for nm, col, x0, xf, tc in rib:
        c.add_attach("Ribbon%sTop" % nm, "Rib%sA" % nm, (x0, 0, 14), type="Beam", colour=col[1:], note="Beam Attachment0 for the %s ribbon (pairs with Ribbon%sTip). Soft paint streak texture, TextureSpeed 0.6 downward, LightEmission 0.6, Width0 1.4, Width1 0.3, CurveSize 0.8." % (nm, nm))
        c.add_attach("Ribbon%sTip" % nm, "Rib%sB" % nm, (xf, 0, 0), type="Beam", colour=tc[1:], note="Beam Attachment1 for the %s ribbon; the Tip%s part is Neon, add a small Sparkles emitter here (rate 4, lifetime 0.8)." % (nm, nm))
    for nm, col, deg, R, pz in drops:
        a = math.radians(deg); px, py = R * math.cos(a), R * math.sin(a)
        c.add_attach(nm + "Trail0", "Bone" + nm, (px, py, pz + 1), type="Trail", colour=col[1:], lifetime=0.9, lightEmission=1.0, widthScale=[1, 0], note="Trail Attachment0 for the orbiting paint droplet.")
        c.add_attach(nm + "Trail1", "Bone" + nm, (px, py, pz - 1), type="Trail", note="Trail Attachment1 (pairs with %sTrail0)." % nm)
    c.add_attach("WingSparkL", "WingL", (21, 0, CZ + 4), type="ParticleEmitter", colour=["FFC93C", "FF6B5E"], rate=8, lifetime=[0.6, 1.0], size=[0.4, 0], speed=[1, 2], lightEmission=1.0, note="Paper-glint flecks, rate x3 while the wings flap.")
    c.add_attach("WingSparkR", "WingR", (-22, 0, CZ + 4), type="ParticleEmitter", colour=["FFC93C", "6FE0B8"], rate=8, lifetime=[0.6, 1.0], size=[0.4, 0], speed=[1, 2], lightEmission=1.0, note="Same as WingSparkL.")
    c.add_attach("FlightTrail0", "Body", (0, 4, CZ + 2), type="Trail", colour=["FF4FA3", "FFC93C"], lifetime=1.6, lightEmission=0.8, widthScale=[1, 0], note="Ribbon trail in flight, enable only while the Fly clip plays.")
    c.add_attach("FlightTrail1", "Body", (0, 4, CZ - 8), type="Trail", note="Pairs with FlightTrail0.")
    c.meta["reveal"] = "Reveal clip (2.6 s): vertical loop-the-loop that ends hovering, ribbons spiralling. Beat: the paint hit lands as a flat white sheet, folds open in four crisp steps, then colour floods down the ribbons (use the 9:16 vertical frame)."
    c.meta["clips"] = ["Idle", "Fly", "Celebrate", "Reveal"]
    c.meta["rib_names"] = [r[0] for r in rib]; c.meta["drops"] = [d[0] for d in drops]
    return c

def kite_anims(c):
    rib = [("Coral", 0), ("Gold", 1), ("Mint", 2), ("Pink", 3)]
    dr = {"DropA": (300, 16), "DropB": (170, 16), "DropC": (60, 16)}
    def moons(t, P):
        d = {}
        for nm, (deg, R) in dr.items():
            a = math.radians(deg); ang = a + 2 * math.pi * t / P
            d["Bone" + nm] = {"loc": (R * (math.cos(ang) - math.cos(a)), R * (math.sin(ang) - math.sin(a)), 1.5 * math.sin(2 * math.pi * t / P + a))}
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

HERO = {"whale": dict(pose={"Root": {"rot": (34, 14, -38)}}, zoom=1.05, shift=0.05), "kite": dict(pose=None, zoom=0.92)}

def run(which, quick=True):
    c = {"whale": whale, "kite": kite}[which]()
    tris = c.build_mesh()
    {"whale": whale_anims, "kite": kite_anims}[which](c)
    c.stage(512 if quick else 1024, 16 if quick else 48, **HERO[which])
    print(c.cid, "tris", tris, "rects", c.rect_count, "atlas", c.atlas_size, "parts", len(c.parts), "bones", len(c.bones))
    if not quick:
        c.render(); c.clear_pose(); c.json(); c.export()
    return c
