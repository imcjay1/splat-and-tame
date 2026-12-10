"""Mythic and Secret creatures REBUILT from pack bodies (decision 10 Dec 2026): pack mesh for volume and rig, plus our own add-on geometry,
palette, glass and glow. Output is pack-derived, so git-ignored (creatures/ours, renders_local). exec after creatures_meadow_candy.py."""

def puff(cx, cy, cz, r, col_up=None):
    """A chunky voxel cloud puff = 3 overlapping cubes. Returns (centres, sizes)."""
    return ([(cx, cy, cz), (cx, cy, cz + 0.5 * r), (cx + 0.3 * r, cy - 0.2 * r, cz + 0.9 * r)],
            [(2.0 * r, 1.7 * r, 1.3 * r), (1.4 * r, 2.0 * r, 1.1 * r), (1.2 * r, 1.2 * r, 1.4 * r)])

def puffs(lst):
    C, S = [], []
    for (cx, cy, cz, r) in lst:
        c_, s_ = puff(cx, cy, cz, r); C += c_; S += s_
    return C, S

def bolt_path(pts, step=1.7):
    out = []
    for p0, p1 in zip(pts[:-1], pts[1:]):
        n = max(1, int(round(math.hypot(p1[0] - p0[0], p1[1] - p0[1]) / step)))
        for i in range(n): out.append((p0[0] + (p1[0] - p0[0]) * i / n, p0[1] + (p1[1] - p0[1]) * i / n))
    out.append(pts[-1]); return out

WHITE, SHADE = "#F4F8FC", "#C3D0E0"
_tealA = bolt_path([(-17, 26), (-11, 21), (-15, 17), (-8, 12)], 1.5)
_yelB = bolt_path([(-2, 26), (4, 21), (0, 17), (7, 12)], 1.5)
_tealC = []
_crestC = [(0, -22 + 4.2 * i, 33.5 + 2.2 * math.sin(i * 0.9)) for i in range(9)]
_crestS = [(6.0, 5.2, 4.6)] * 9
_wakeC, _wakeS = puffs([(0, 42, 31, 4.2), (3, 51, 29, 4.4), (-2, 60, 26, 3.8)])
CREATURES["TempestWhale"] = dict(src="Orca", world="Deep Blue", biome="Kelp Forest", game_scale=6.0, rarity="Secret", island="Storm", contrast=0.9, sky="blue", glint_groups=("Head",),
    dark_groups=("Body", "Head", "Jaw", "Tail1", "Tail2", "Dorsal"),
    default=["#4A5C72", "#2B3645", "#C9D8E8"],
    parts={"FinL": ["#8FB0CF", "#4A5C72", "#E8F2FA"], "FinR": ["#8FB0CF", "#4A5C72", "#E8F2FA"], "Tail3": ["#8FB0CF", "#4A5C72", "#E8F2FA"],
           "Dorsal": ["#3C4A5C", "#2B3645", "#6E86A0"]},
    accent=["#3FE0D0", "#8DB4D4", "#FFFFFF"],
    addons=[
        dict(name="GlassFlankR", kind="free", parent="Body", centres=[(15.6, -8, 18), (15.6, -8, 18), (15.6, -8, 18)], size=[(1.3, 20, 11), (1.5, 14, 18), (1.7, 22, 8)], colour="#8DB4D4", material="Glass", note="Stormglass flank: Material Glass, Transparency 0.35."),
        dict(name="GlassFlankL", kind="free", parent="Body", centres=[(-15.6, -8, 18), (-15.6, -8, 18), (-15.6, -8, 18)], size=[(1.3, 20, 11), (1.5, 14, 18), (1.7, 22, 8)], colour="#8DB4D4", material="Glass", note="Stormglass flank: Material Glass, Transparency 0.35."),
        dict(name="EyePatch", kind="free", parent="Head", centres=[(15.4, -24.5, 19), (-15.4, -24.5, 19)], size=(1.2, 8.0, 8.0), colour="#A9BDD3", material="SmoothPlastic", note="Pale eye patch."),
        dict(name="EyeNavy", kind="free", parent="Head", centres=[(15.9, -24.5, 19), (-15.9, -24.5, 19)], size=(1.4, 5.0, 5.0), colour="#28213C", material="SmoothPlastic", note="Navy eye."),
        dict(name="EyeGlint", kind="free", parent="Head", centres=[(16.4, -25.8, 20.8), (-16.4, -25.8, 20.8)], size=(1.6, 2.0, 2.0), colour="#FFFFFF", material="SmoothPlastic", note="White glint."),
        dict(name="VeinsTeal", kind="free", parent="Body", centres=[(16.9, y, z) for (y, z) in _tealA + _tealC] + [(-16.9, y, z) for (y, z) in _tealA + _tealC], size=(1.3, 3.8, 3.8), colour="#3FE0D0", material="Neon", note="Lightning veins; flicker brightness 0.6 to 1.2 at random 0.05 to 0.25 s."),
        dict(name="VeinsYellow", kind="free", parent="Body", centres=[(16.9, y, z) for (y, z) in _yelB] + [(-16.9, y, z) for (y, z) in _yelB], size=(1.3, 3.8, 3.8), colour="#FFE14D", material="Neon", note="Lightning veins, opposite flicker phase to VeinsTeal."),
        dict(name="CloudCrest", kind="free", parent="Body", centres=_crestC, size=_crestS, colour=WHITE, material="SmoothPlastic", note="Cloud crest along the spine; bobs 0.3 studs on a 3 s sine."),
        dict(name="CloudWake", kind="free", parent="Tail3", centres=_wakeC, size=_wakeS, colour=WHITE, material="SmoothPlastic", note="Modelled cloud wake behind the fluke."),
        dict(name="FlukeTips", kind="free", parent="Tail3", centres=[(21.5, 29, 35), (24.5, 29, 38), (27.5, 30, 41), (-21.5, 29, 35), (-24.5, 29, 38), (-27.5, 30, 41)], size=[(4, 9, 2.5)] * 6, colour="#DCE8F3", material="SmoothPlastic", note="Bigger V fluke: tips swept up."),
        dict(name="FinExtL", kind="free", parent="FinL", centres=[(27, -6, 6), (30, -5, 3)], size=[(5, 12, 3), (4, 9, 3)], colour="#5B7089", material="SmoothPlastic"),
        dict(name="FinExtR", kind="free", parent="FinR", centres=[(-27, -6, 6), (-30, -5, 3)], size=[(5, 12, 3), (4, 9, 3)], colour="#5B7089", material="SmoothPlastic"),
    ],
    dab=dict(group="Tail1", target=(1.25, 1.0, 1.6), axis=(1, 0, 0), colour="#FFE14D", neon=True),
    hero=dict(rot=(0, 0, -10), zoom=0.72, shift=0.0),
    attach=[
        dict(name="AuraCore", bone="Body", pos=(0, -5, 18), spec=dict(type="ParticleEmitter", colour=["3FE0D0", "FFE14D"], rate=14, lifetime=[0.6, 1.2], size=[0.8, 0], speed=[2, 5], spreadAngle=180, lightEmission=1.0, note="Electric motes off the body; rate triples on the tier flash.")),
        dict(name="EyeFlashL", bone="Head", pos=(15, -24, 20), spec=dict(type="PointLight", colour="3FE0D0", brightness=3, range=12, note="Flash when lightning runs veins to eye (0.1 s on, 0.3 s fade).")),
        dict(name="EyeFlashR", bone="Head", pos=(-15, -24, 20), spec=dict(type="PointLight", colour="3FE0D0", brightness=3, range=12)),
        dict(name="VeinFlickerL", bone="Body", pos=(17, -8, 18), spec=dict(type="PointLight", colour="FFE14D", brightness=1.5, range=10, note="Flicker randomly 0.05 to 0.25 s, in sync with VeinsTeal/VeinsYellow Neon.")),
        dict(name="VeinFlickerR", bone="Body", pos=(-17, -8, 18), spec=dict(type="PointLight", colour="3FE0D0", brightness=1.5, range=10)),
        dict(name="TrailL0", bone="FinL", pos=(30, -6, 5), spec=dict(type="Trail", colour=["E8EEF5", "B7C4D4"], lifetime=1.2, lightEmission=0.3, widthScale=[1, 0])),
        dict(name="TrailL1", bone="FinL", pos=(30, -6, 2), spec=dict(type="Trail", note="Pairs with TrailL0.")),
        dict(name="TrailR0", bone="FinR", pos=(-30, -6, 5), spec=dict(type="Trail", colour=["E8EEF5", "B7C4D4"], lifetime=1.2, lightEmission=0.3, widthScale=[1, 0])),
        dict(name="TrailR1", bone="FinR", pos=(-30, -6, 2), spec=dict(type="Trail", note="Pairs with TrailR0.")),
        dict(name="WakeEmitter", bone="Tail3", pos=(0, 52, 28), spec=dict(type="ParticleEmitter", colour=["E8EEF5", "B7C4D4"], rate=20, lifetime=[2.5, 3.5], size=[3, 8], transparency=[0.3, 1], speed=1, lightEmission=0, texture="cloud puff", note="Extra drifting cloud behind the modelled wake.")),
        dict(name="FlukeSpray", bone="Tail3", pos=(0, 30, 38), spec=dict(type="ParticleEmitter", colour=["FFFFFF"], rate=10, lifetime=[0.8, 1.4], size=[0.5, 0], speed=[3, 6], spreadAngle=60, lightEmission=0.4, note="Burst of 30 on Reveal.")),
        dict(name="WeatherAnchor", bone="Body", pos=(0, 0, 20), spec=dict(type="Weather", note="While tamed or in view: lightning front over the island. Sky tint 3C4A5C at 60 percent for 12 s, thunder loop, white Neon bolt flash every 2 to 4 s at random sky positions, low-rate rain emitter above the island.")),
    ],
    extra_json=dict(finish="Stormglass", reveal="Reveal clip (use the pack Spawn rig): slow barrel roll, then nose up and breach; lightning runs veins to eye on the tier flash.",
                    glassParts=["GlassFlankL", "GlassFlankR"]))

# ======================================================================= AURORA RAY (Secret) from pack MantaRay
def _curtain(side):
    """Stepped Neon aurora curtain trailing off one wing: columns along the span, four colour bands stepping down and back."""
    cols = {"G": [], "T": [], "V": [], "P": []}; sz = {"G": [], "T": [], "V": [], "P": []}
    for i, x in enumerate((12, 16, 20, 24, 28)):
        ye = 8 + (x - 8) * 0.22
        for k, key in enumerate("GTVP"):
            cols[key].append((side * x, ye + 4.6 * (k + 1) + 1.0 * math.sin(i * 1.1), 13.5 - 1.6 * k + 1.8 * math.sin(i * 1.3 + k * 0.8)))
            sz[key].append((4.0, 4.8, 3.0))
    return cols, sz

_cL, _sL = _curtain(1); _cR, _sR = _curtain(-1)
_AU = {"G": "#52F2A0", "T": "#3FE0D0", "V": "#9B6BFF", "P": "#FF6BD6"}
_aurora_addons = []
for _k, _nm in zip("GTVP", ("Green", "Teal", "Violet", "Pink")):
    _aurora_addons.append(dict(name="Aurora%sL" % _nm, kind="free", parent="WingL", centres=_cL[_k], size=_sL[_k], colour=_AU[_k], material="Neon", note="Aurora curtain band; ripple: each column bobs 0.4 studs on a 2.4 s sine staggered along the span; slow hue-brightness pulse."))
    _aurora_addons.append(dict(name="Aurora%sR" % _nm, kind="free", parent="WingR", centres=_cR[_k], size=_sR[_k], colour=_AU[_k], material="Neon", note="Aurora curtain band; mirror of the left wing, phase offset 1.2 s."))
_tailC = [(0, 30, 49), (0.5, 31.5, 51.5), (1, 33, 54), (1.5, 35, 56), (2, 37, 58), (2.5, 39, 60)]
_stars = [(-22, -6, 24), (24, 2, 27), (-16, 10, 30), (18, -10, 29), (-8, -14, 34), (9, 6, 36)]

CREATURES["AuroraRay"] = dict(src="MantaRay", world="Deep Blue", biome="Coral Reef", game_scale=2.2, rarity="Secret", island="Storm", contrast=0.9, sky="blue", glint_groups=("Body",),
    dark_groups=("Body", "WingL", "WingR", "Tail1", "Tail2"), white_ok=True,
    default=["#2B2D6E", "#1B1C4F", "#D8F5EC"],
    parts={"WingL": ["#2B2D6E", "#181A48", "#9AA6FF"], "WingR": ["#2B2D6E", "#181A48", "#9AA6FF"], "Tail1": ["#2B2D6E", "#181A48", "#9AA6FF"], "Tail2": ["#2B2D6E", "#181A48", "#52F2A0"]},
    accent=["#28213C", "#1B1740", "#3A3260"],
    addons=_aurora_addons + [
        dict(name="TailGlowA", kind="free", parent="Tail2", centres=_tailC[:2], size=[(3.4, 3.4, 3.6), (3.2, 3.2, 3.4)], colour="#52F2A0", material="Neon", note="Long glowing tail, green section."),
        dict(name="TailGlowB", kind="free", parent="Tail2", centres=_tailC[2:4], size=[(3.0, 3.0, 3.2), (2.7, 2.7, 3.0)], colour="#9B6BFF", material="Neon", note="Long glowing tail, violet section."),
        dict(name="TailGlowC", kind="free", parent="Tail2", centres=_tailC[4:], size=[(2.4, 2.4, 2.8), (2.0, 2.0, 2.6)], colour="#FF6BD6", material="Neon", note="Long glowing tail, pink tip; sparkle emitter at the tip."),
        dict(name="WingExtL", kind="free", parent="WingL", centres=[(33.5, 6, 14), (37, 8.5, 15.5), (40, 11, 17)], size=[(5, 12, 3), (4.5, 10, 2.6), (3.5, 8, 2.2)], colour="#3A3D9A", material="SmoothPlastic", note="Longer swept wing tip."),
        dict(name="WingExtR", kind="free", parent="WingR", centres=[(-33.5, 6, 14), (-37, 8.5, 15.5), (-40, 11, 17)], size=[(5, 12, 3), (4.5, 10, 2.6), (3.5, 8, 2.2)], colour="#3A3D9A", material="SmoothPlastic", note="Longer swept wing tip."),
        dict(name="StarFlecks", kind="free", parent="Body", centres=_stars, size=(2.2, 2.2, 2.2), colour="#FFF6C8", material="Neon", note="Star-fleck motes drifting around the body; twinkle 1 to 0.3 brightness on staggered 1.5 s sines."),
    ],
    dab=dict(group="Body", target=(0.0, -0.3, 4.5), axis=(0, 0, 1), colour="#52F2A0", neon=True),
    hero=dict(rot=(0, 0, -28), zoom=1.05, shift=0.0),
    attach=[
        dict(name="AuraCore", bone="Body", pos=(0, 0, 14), spec=dict(type="ParticleEmitter", colour=["52F2A0", "9B6BFF", "FF6BD6"], rate=14, lifetime=[1.0, 1.8], size=[0.8, 0], speed=[1, 3], spreadAngle=180, lightEmission=1.0, note="Aurora motes drifting off the whole body.")),
        dict(name="AuroraBeamL0", bone="WingL", pos=(12, 9, 15), spec=dict(type="Beam", colour=["52F2A0", "3FE0D0", "9B6BFF", "FF6BD6"], note="Beam Attachment0 of the left aurora sheet (inner trailing edge); Width 4 to 1, LightEmission 0.8, CurveSize 1.5, TextureSpeed 0.4, Transparency 0.4 to 0.8.")),
        dict(name="AuroraBeamL1", bone="WingL", pos=(30, 13, 4), spec=dict(type="Beam", note="Beam Attachment1 of the left aurora sheet (wing tip, low).")),
        dict(name="AuroraBeamR0", bone="WingR", pos=(-12, 9, 15), spec=dict(type="Beam", colour=["52F2A0", "3FE0D0", "9B6BFF", "FF6BD6"], note="Mirror of AuroraBeamL0.")),
        dict(name="AuroraBeamR1", bone="WingR", pos=(-30, 13, 4), spec=dict(type="Beam", note="Mirror of AuroraBeamL1.")),
        dict(name="WingTrailL0", bone="WingL", pos=(30, 8, 14), spec=dict(type="Trail", colour=["52F2A0", "9B6BFF"], lifetime=1.4, lightEmission=0.9, widthScale=[1, 0])),
        dict(name="WingTrailL1", bone="WingL", pos=(30, 8, 10), spec=dict(type="Trail", note="Pairs with WingTrailL0.")),
        dict(name="WingTrailR0", bone="WingR", pos=(-30, 8, 14), spec=dict(type="Trail", colour=["52F2A0", "9B6BFF"], lifetime=1.4, lightEmission=0.9, widthScale=[1, 0])),
        dict(name="WingTrailR1", bone="WingR", pos=(-30, 8, 10), spec=dict(type="Trail", note="Pairs with WingTrailR0.")),
        dict(name="TailSparkle", bone="Tail2", pos=(2.5, 38, 62.5), spec=dict(type="ParticleEmitter", colour=["FF6BD6", "52F2A0", "FFFFFF"], rate=16, lifetime=[0.8, 1.4], size=[0.5, 0], speed=[2, 4], spreadAngle=180, lightEmission=1.0, note="Tail-tip sparkles; burst of 40 on Reveal.")),
        dict(name="AuroraGlow", bone="Body", pos=(0, 0, 16), spec=dict(type="PointLight", colour="9B6BFF", brightness=1.6, range=18, note="Slow colour cycle green, violet, pink over 6 s.")),
        dict(name="WeatherAnchor", bone="Body", pos=(0, 0, 14), spec=dict(type="Weather", note="While tamed or in view: tint the sky green-violet (Atmosphere Color 52F2A0 to 9B6BFF, Haze 1.2) for 10 s, drifting aurora ribbons in the sky (Neon Beams, slow), star twinkles.")),
    ],
    extra_json=dict(finish="Aurora", reveal="Reveal clip: a banking pass over the camera, wings spread, aurora curtains rippling, then it hovers and the tail tip bursts.",))

# ======================================================================= RIBBON KITE (Mythic) from pack Pteranodon
def ring(cx, cy, cz, r, n, size):
    return [(cx + r * math.cos(2 * math.pi * i / n), cy + r * math.sin(2 * math.pi * i / n), cz) for i in range(n)], [size] * n

_hc, _hs = ring(0, -10, 44, 11, 24, (3.8, 3.8, 3.2))
_RB = [("Coral", "#FF6B5E", -7), ("Gold", "#FFC93C", -2.5), ("Mint", "#6FE0B8", 2.5), ("Pink", "#FF4FA3", 7)]
_ribs = []
for _i, (_n, _c, _x) in enumerate(_RB):
    _cc = [(_x + 3.0 * math.sin(k * 0.8 + _i * 0.7), 14 + 0.6 * k, 8 - 3.6 * k) for k in range(5)]
    _ribs.append(dict(name="Ribbon" + _n, kind="free", parent="Body", centres=_cc, size=[(4.2, 1.8, 4.2)] * 5, colour=_c, material="SmoothPlastic", note="Thick ribbon tail (3 voxels wide), gentle S-curve; swings 12 degrees on a 1.4 s sine, staggered."))
    _ribs.append(dict(name="RibbonTip" + _n, kind="free", parent="Body", centres=[(_x + 3.0 * math.sin(5 * 0.8 + _i * 0.7), 17, -11)], size=(4.6, 2.0, 4.6), colour=_c, material="Neon", note="Neon ribbon tip; sparkle emitter here."))


def _wing_defs():
    out = []
    for side, bone in ((1, "WingL"), (-1, "WingR")):
        for tone, cols in (("A", "#FFF3DC"), ("B", "#EBCFA0"), ("Rim", "#FF6B5E")):
            C, S = [], []
            for k in range(-5, 6):
                dz = 2.8 * k; w = 26 * (1 - abs(dz) / 15.0); edge = abs(k) == 5
                if w < 3: continue
                t = "Rim" if edge else ("A" if k % 2 == 0 else "B")
                if t != tone: continue
                C.append((side * (6 + w / 2), 3, 25 + dz)); S.append((w, 3.0, 2.8))
            if C: out.append(dict(name="Wing%s%s" % (tone, "L" if side > 0 else "R"), kind="free", parent=bone, centres=C, size=S, colour=cols, material="SmoothPlastic", note="Folded origami diamond wing, two-shade folds, coral rim."))
        out.append(dict(name="WingTip" + ("L" if side > 0 else "R"), kind="free", parent=bone, centres=[(side * 33.5, 3, 25)], size=(3.4, 3.4, 3.4), colour="#FFC93C", material="Neon", note="Neon wing tip, sparkle emitter."))
    return out

CREATURES["RibbonKite"] = dict(src="Pteranodon", world="Dino Valley", biome="Amber Cliffs", game_scale=2.0, rarity="Mythic", island="Sunset", contrast=0.3, sky="blue", glint_groups=(),
    remove=("Head", "Jaw", "Crest", "CrestGlow", "Eyes", "LegL", "LegR", "WingL", "WingR", "WingTipL", "WingTipR"), white_ok=True,
    default=["#FFF1D6", "#E8CFA6", "#FFFFFF"],
    parts={"WingTipL": ["#FF6B5E", "#D94C42", "#FF9A8E"], "WingTipR": ["#FF6B5E", "#D94C42", "#FF9A8E"], "Body": ["#FFE27A", "#FFC93C", "#FFF3C0"]},
    accent=["#FF6B5E", "#D94C42", "#FF9A8E"],
    pattern=dict(groups=["WingL", "WingR"], fn=stripes(1, 6, 3), ramp=["#F3D7AE", "#D9B988", "#FFF1D6"]),
    addons=[
        dict(name="HeadBlock", kind="free", parent="Body", centres=[(0, -11, 21), (0, -13.5, 21)], size=[(11, 9, 10), (8, 3, 8)], colour="#FFF6E6", material="SmoothPlastic", note="Cute kite face block."),
        dict(name="CoralRim", kind="free", parent="Body", centres=[(0, -11, 26.4), (0, -11, 15.6)], size=[(11.4, 9.4, 1.3), (11.4, 9.4, 1.3)], colour="#FF6B5E", material="SmoothPlastic"),
        *_wing_defs(),
        dict(name="EyeNavyL", kind="free", parent="Body", centres=[(2.6, -15.2, 22.5)], size=(3.4, 1.0, 3.4), colour="#28213C", material="SmoothPlastic"),
        dict(name="EyeNavyR", kind="free", parent="Body", centres=[(-2.6, -15.2, 22.5)], size=(3.4, 1.0, 3.4), colour="#28213C", material="SmoothPlastic"),
        dict(name="EyeGlints", kind="free", parent="Body", centres=[(3.3, -15.8, 23.6), (-1.9, -15.8, 23.6)], size=(1.2, 0.8, 1.2), colour="#FFFFFF", material="SmoothPlastic"),
        dict(name="Cheeks", kind="free", parent="Body", centres=[(4.2, -15.2, 19.4), (-4.2, -15.2, 19.4), (0, -15.2, 18.6)], size=[(2.2, 1.0, 1.6), (2.2, 1.0, 1.6), (2.4, 1.0, 1.0)], colour="#FF8F82", material="SmoothPlastic"),
        dict(name="HaloRing", kind="free", parent="Body", centres=_hc, size=_hs, colour="#FFE9A8", material="Neon", note="Neon halo ring; turns 360 degrees per 6 s; PointLight inside."),
        dict(name="DropA", kind="free", parent="Body", centres=[(-17, -2, 46)], size=(3.6, 3.6, 3.6), colour="#FF6B5E", material="Neon", note="Orbiting paint droplet."),
        dict(name="DropB", kind="free", parent="Body", centres=[(15, 6, 34)], size=(3.6, 3.6, 3.6), colour="#6FE0B8", material="Neon", note="Orbiting paint droplet."),
        dict(name="DropC", kind="free", parent="Body", centres=[(8, -22, 52)], size=(3.6, 3.6, 3.6), colour="#FFC93C", material="Neon", note="Orbiting paint droplet."),
    ] + _ribs,
    dab=dict(group="Body", target=(0.0, -0.45, 1.5), axis=(0, -1, 0), colour="#FF4FA3", neon=True),
    hero=dict(rot=(0, 0, -6), zoom=1.0, shift=0.0),
    attach=[
        dict(name="AuraCore", bone="Body", pos=(0, 0, 20), spec=dict(type="ParticleEmitter", colour=["FF4FA3", "FFC93C", "6FE0B8", "FF6B5E"], rate=12, lifetime=[1.0, 1.8], size=[0.6, 0], speed=[1, 3], spreadAngle=180, lightEmission=1.0, note="Paint flecks off the whole body; add Highlight, OutlineColor FFE9A8.")),
        dict(name="HaloRing", bone="Body", pos=(0, -10, 44), spec=dict(type="PointLight", colour="FFE9A8", brightness=2.2, range=18, note="Halo is the light source; pulse 1.6 to 2.6 over 3 s.")),
        dict(name="TrailL0", bone="WingL", pos=(36, 0, 24), spec=dict(type="Trail", colour=["FF4FA3", "FFC93C"], lifetime=1.4, lightEmission=0.8, widthScale=[1, 0])),
        dict(name="TrailL1", bone="WingL", pos=(36, 0, 20), spec=dict(type="Trail", note="Pairs with TrailL0.")),
        dict(name="TrailR0", bone="WingR", pos=(-36, 0, 24), spec=dict(type="Trail", colour=["FF4FA3", "FFC93C"], lifetime=1.4, lightEmission=0.8, widthScale=[1, 0])),
        dict(name="TrailR1", bone="WingR", pos=(-36, 0, 20), spec=dict(type="Trail", note="Pairs with TrailR0.")),
        dict(name="RibbonSparkle", bone="Body", pos=(0, 17, -11), spec=dict(type="ParticleEmitter", colour=["FF6B5E", "FFC93C", "6FE0B8", "FF4FA3"], rate=8, lifetime=[0.8, 1.2], size=[0.4, 0], speed=[1, 2], lightEmission=1.0, note="At the Neon ribbon tips.")),
        dict(name="WeatherAnchor", bone="Body", pos=(0, 0, 20), spec=dict(type="Weather", note="Mythic: warm sunset tint and drifting paint-petal particles for 8 s while in view.")),
    ],
    extra_json=dict(finish="Wet Paint", reveal="Reveal clip: loop-the-loop that ends hovering, ribbons spiralling.", note="Pteranodon head, jaw, crest and legs removed; kite face, halo and ribbons added."))

# ======================================================================= HALO RAM (Mythic) from pack Camel
_fl = [(0, -4, 31, 5.5), (0, 3, 31, 5.5), (-6, -2, 24, 4.2), (6, -2, 24, 4.2), (-6, 5, 22, 3.6), (6, 5, 22, 3.6), (0, 10, 28, 3.8), (0, -9, 29, 3.8), (-5, -9, 17, 3.2), (5, -9, 17, 3.2)]
_flC, _flS = puffs(_fl)
def _horn(side):
    pts = [(9, -17, 36), (12, -16, 39), (13.5, -15, 36.5), (12, -14, 33), (9.5, -14, 31.5)]
    return [(side * x, y, z) for (x, y, z) in pts], [(4.4 - 0.5 * i,) * 3 for i in range(5)]
_hLc, _hLs = _horn(1); _hRc, _hRs = _horn(-1)
_rc, _rs = ring(0, -19, 52, 8, 18, (4.2, 4.2, 3.0))

CREATURES["HaloRam"] = dict(src="Camel", world="Wild Lands", biome="Sunbaked Dunes", game_scale=2.4, rarity="Mythic", island="Sunset", contrast=0.8, sky="blue", glint_groups=("Head",),
    remove=("Neck", "SaddleRug", "Tail"), white_ok=True,
    default=["#F4F1EC", "#D9DEE8", "#FFFFFF"],
    parts={"Head": ["#F3D3BC", "#D9AE95", "#FFE8D8"], **{k: ["#4A4F6B", "#2F3350", "#6E7396"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")}},
    accent=["#E8A0B0", "#C97C8E", "#FFC8D4"],
    addons=[
        dict(name="Fleece", kind="free", parent="Body", centres=_flC, size=_flS, colour="#F4F1EC", material="SmoothPlastic", note="Cloud-wool fleece puffs (3-voxel); breathe scale 1 to 1.04 on a 3 s sine."),
        dict(name="FleeceShade", kind="free", parent="Body", centres=[(0, 0, 14), (0, -8, 14), (0, 8, 14)], size=[(15, 9, 3), (13, 7, 3), (12, 6, 3)], colour="#B8C2D6", material="SmoothPlastic"),
        dict(name="HornL", kind="free", parent="Head", centres=_hLc, size=_hLs, colour="#D9A441", material="SmoothPlastic", note="Big curled horn."),
        dict(name="HornR", kind="free", parent="Head", centres=_hRc, size=_hRs, colour="#D9A441", material="SmoothPlastic", note="Big curled horn."),
        dict(name="HornTipL", kind="free", parent="Head", centres=[(9.5, -14, 31.5)], size=(3.6, 3.6, 3.6), colour="#A87A2C", material="SmoothPlastic"),
        dict(name="HornTipR", kind="free", parent="Head", centres=[(-9.5, -14, 31.5)], size=(3.6, 3.6, 3.6), colour="#A87A2C", material="SmoothPlastic"),
        dict(name="HaloRing", kind="free", parent="Head", centres=_rc, size=_rs, colour="#FF4FA3", material="Neon", note="Neon paint halo ring; turns 360 degrees per 8 s; PointLight inside."),
        dict(name="HaloCore", kind="free", parent="Head", centres=[(0, -19, 52)], size=(6, 6, 2.4), colour="#FFD1E8", material="Neon"),
        dict(name="HaloDrips", kind="free", parent="Head", centres=[(-8, -19, 48), (4, -26.5, 47.5), (7, -13, 48.5)], size=[(2.4, 2.4, 6), (2.4, 2.4, 7), (2.4, 2.4, 5)], colour="#3FE0D0", material="Neon", note="Wet Paint drips; slide down 2 studs and fade every 3 s."),
    ],
    dab=dict(group="Body", target=(1.0, 0.0, 1.45), axis=(1, 0, 0), colour="#3FE0D0", neon=True),
    hero=dict(rot=(0, 0, -6), zoom=1.2, shift=0.0),
    attach=[
        dict(name="AuraCore", bone="Body", pos=(0, 0, 20), spec=dict(type="ParticleEmitter", colour=["FFD1E8", "3FE0D0", "FFFFFF"], rate=12, lifetime=[1.0, 1.8], size=[0.6, 0], speed=[1, 3], spreadAngle=180, lightEmission=1.0, note="Soft paint motes off the fleece.")),
        dict(name="HaloRing", bone="Head", pos=(0, -19, 52), spec=dict(type="PointLight", colour="FF4FA3", brightness=2.4, range=20, note="Halo is the light; pulse 1.6 to 2.8 over 3 s; shockwave ring on Reveal stamp.")),
        dict(name="HoofTrailL", bone="LegFL", pos=(4, -7, 1), spec=dict(type="ParticleEmitter", colour=["FF4FA3", "3FE0D0"], rate=10, lifetime=[0.6, 1.0], size=[0.6, 0], speed=[1, 2], spreadAngle=60, lightEmission=1.0, note="Paint splash on each hoof fall; also on LegFR, LegBL, LegBR.")),
        dict(name="FleeceCloud", bone="Body", pos=(0, 0, 14), spec=dict(type="ParticleEmitter", colour=["FFFFFF", "D9DEE8"], rate=6, lifetime=[1.5, 2.5], size=[1.5, 3], transparency=[0.4, 1], speed=0.5, lightEmission=0, texture="cloud puff")),
        dict(name="WeatherAnchor", bone="Body", pos=(0, 0, 20), spec=dict(type="Weather", note="Mythic: soft pink dawn tint and falling paint-petals for 8 s while in view.")),
    ],
    extra_json=dict(finish="Wet Paint", reveal="Reveal clip: rear up and stamp, halo shockwave.", note="Camel neck, rug and tail removed; fleece, horns, halo added."))
