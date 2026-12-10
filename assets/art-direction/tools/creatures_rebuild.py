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
_tealA = bolt_path([(-15, 25), (-11, 21), (-14, 18), (-9, 14), (-12, 11)])
_yelB = bolt_path([(-6, 26), (-2, 22), (-5, 18), (0, 14), (-3, 11)])
_tealC = bolt_path([(2, 25), (5, 21), (2, 17), (5, 13)])
_crestC, _crestS = puffs([(0, -25, 31, 2.4), (0, -20, 34.5, 2.9), (1, -15, 36, 3.0), (-1, -11, 36.5, 2.6), (0, 10, 32.5, 2.4), (0, 15, 31.5, 2.0)])
_wakeC, _wakeS = puffs([(0, 41, 31, 3.6), (4, 48, 30, 4.0), (-4, 54, 28, 3.8), (1, 60, 25, 3.2), (13, 38, 39, 2.2), (-13, 38, 39, 2.2)])
CREATURES["TempestWhale"] = dict(src="Orca", world="Deep Blue", biome="Kelp Forest", game_scale=6.0, rarity="Secret", island="Storm", contrast=0.9, sky="blue", glint_groups=("Head",),
    dark_groups=("Body", "Head", "Jaw", "Tail1", "Tail2", "Dorsal"),
    default=["#4A5C72", "#2B3645", "#C9D8E8"],
    parts={"FinL": ["#8FB0CF", "#4A5C72", "#E8F2FA"], "FinR": ["#8FB0CF", "#4A5C72", "#E8F2FA"], "Tail3": ["#8FB0CF", "#4A5C72", "#E8F2FA"],
           "Dorsal": ["#3C4A5C", "#2B3645", "#6E86A0"]},
    accent=["#3FE0D0", "#8DB4D4", "#FFFFFF"],
    addons=[
        dict(name="GlassFlankR", kind="free", parent="Body", centres=[(15.6, -8, 18), (15.6, -8, 18), (15.6, -8, 18)], size=[(1.3, 20, 11), (1.5, 14, 18), (1.7, 22, 8)], colour="#8DB4D4", material="Glass", note="Stormglass flank: Material Glass, Transparency 0.35."),
        dict(name="GlassFlankL", kind="free", parent="Body", centres=[(-15.6, -8, 18), (-15.6, -8, 18), (-15.6, -8, 18)], size=[(1.3, 20, 11), (1.5, 14, 18), (1.7, 22, 8)], colour="#8DB4D4", material="Glass", note="Stormglass flank: Material Glass, Transparency 0.35."),
        dict(name="EyePatch", kind="free", parent="Head", centres=[(15.4, -24.5, 19), (-15.4, -24.5, 19)], size=(1.2, 7.5, 7.5), colour="#A9BDD3", material="SmoothPlastic", note="Pale eye patch."),
        dict(name="EyeNavy", kind="free", parent="Head", centres=[(15.9, -24.5, 19), (-15.9, -24.5, 19)], size=(1.2, 4.2, 4.2), colour="#28213C", material="SmoothPlastic", note="Navy eye."),
        dict(name="EyeGlint", kind="free", parent="Head", centres=[(16.3, -25.6, 20.4), (-16.3, -25.6, 20.4)], size=(1.2, 1.6, 1.6), colour="#FFFFFF", material="SmoothPlastic", note="White glint."),
        dict(name="VeinsTeal", kind="free", parent="Body", centres=[(16.9, y, z) for (y, z) in _tealA + _tealC] + [(-16.9, y, z) for (y, z) in _tealA + _tealC], size=(1.2, 2.8, 2.8), colour="#3FE0D0", material="Neon", note="Lightning veins; flicker brightness 0.6 to 1.2 at random 0.05 to 0.25 s."),
        dict(name="VeinsYellow", kind="free", parent="Body", centres=[(16.9, y, z) for (y, z) in _yelB] + [(-16.9, y, z) for (y, z) in _yelB], size=(1.2, 3.0, 3.0), colour="#FFE14D", material="Neon", note="Lightning veins, opposite flicker phase to VeinsTeal."),
        dict(name="CloudCrest", kind="free", parent="Body", centres=_crestC, size=_crestS, colour=WHITE, material="SmoothPlastic", note="Cloud crest along the spine; bobs 0.3 studs on a 3 s sine."),
        dict(name="CloudWake", kind="free", parent="Tail3", centres=_wakeC, size=_wakeS, colour=WHITE, material="SmoothPlastic", note="Modelled cloud wake behind the fluke."),
        dict(name="FlukeTips", kind="free", parent="Tail3", centres=[(21.5, 29, 35), (24.5, 29, 38), (27.5, 30, 41), (-21.5, 29, 35), (-24.5, 29, 38), (-27.5, 30, 41)], size=[(4, 9, 2.5)] * 6, colour="#DCE8F3", material="SmoothPlastic", note="Bigger V fluke: tips swept up."),
        dict(name="FinExtL", kind="free", parent="FinL", centres=[(27, -6, 6), (30, -5, 3)], size=[(5, 12, 3), (4, 9, 3)], colour="#5B7089", material="SmoothPlastic"),
        dict(name="FinExtR", kind="free", parent="FinR", centres=[(-27, -6, 6), (-30, -5, 3)], size=[(5, 12, 3), (4, 9, 3)], colour="#5B7089", material="SmoothPlastic"),
    ],
    dab=dict(group="Tail1", target=(1.25, 1.0, 1.6), axis=(1, 0, 0), colour="#FFE14D", neon=True),
    hero=dict(rot=(-24, 8, -62), zoom=0.78, shift=0.07),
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
    for i, x in enumerate((11, 14, 17, 20, 23, 26, 29)):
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
_tailC = [(0, 30, 49), (0.5, 31, 52), (1, 32.5, 55), (1.5, 34, 58), (2, 36, 60.5), (2.5, 38, 62.5)]
_stars = [(-22, -6, 24), (24, 2, 27), (-16, 10, 30), (18, -10, 29), (-27, 4, 18), (28, -3, 20), (-8, -14, 34), (9, 6, 36), (0, 22, 40), (-12, 24, 34), (14, 22, 31)]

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
        dict(name="StarFlecks", kind="free", parent="Body", centres=_stars, size=(1.4, 1.4, 1.4), colour="#FFF6C8", material="Neon", note="Star-fleck motes drifting around the body; twinkle 1 to 0.3 brightness on staggered 1.5 s sines."),
    ],
    dab=dict(group="Body", target=(0.0, -0.3, 4.5), axis=(0, 0, 1), colour="#52F2A0", neon=True),
    hero=dict(rot=(-8, 48, -20), zoom=0.7, shift=0.0),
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
