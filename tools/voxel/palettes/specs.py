"""Design data for every palette. generate.py turns this into the JSON files the voxel pipeline loads.

Colours are albedo (texture) values. Roblox lighting at Brightness 2.3 to 3.0 lifts them, so the grounds are
authored mid-value on purpose: creatures are pale pastels, so the ground has to sit well away from them (see
docs/palettes.md, rule R1)."""

# Islands.luau palette colours (main, second, accent) for the cohesion rule, plus the style-sheet warm neutrals
ISLAND_COLOURS = {
    "hub": ["#7BC96F", "#F4E3B5", "#6B4B3A"],
    "meadow": ["#7BC96F", "#FFD166", "#FF9F6B"],
    "candy": ["#FF8FC7", "#8FF0D0", "#FFF1A8"],
    "crystal": ["#9AD8FF", "#C9B6FF", "#FFFFFF"],
    "storm": ["#3C4A5C", "#3FE0D0", "#FFE14D"],
}

# Island lighting presets (docs/world_spec.md 2.6): clock, brightness, outdoor ambient, colourshift top, atmosphere
# colour, atmosphere decay, density, saturation
PRESETS = {
    "meadow": dict(clock=15.3, ambient="#8C8FA8", shift="#FFE2B8", fog="#CFE6FF", decay="#9FC4FF", density=0.28, sat=0.12, tint="#FFF7EC"),
    "hub": dict(clock=15.3, ambient="#8C8FA8", shift="#FFE2B8", fog="#CFE6FF", decay="#9FC4FF", density=0.28, sat=0.12, tint="#FFF7EC"),
    "candy": dict(clock=17.2, ambient="#A48CA8", shift="#FFD0E4", fog="#FFD3E8", decay="#FF9CC8", density=0.32, sat=0.18, tint="#FFF0F6"),
    "crystal": dict(clock=10.5, ambient="#9AA8C8", shift="#E6F2FF", fog="#DDF0FF", decay="#A9C8FF", density=0.30, sat=0.05, tint="#F2F8FF"),
    "storm": dict(clock=18.6, ambient="#56627E", shift="#B8C8E6", fog="#8A9AB4", decay="#3C4A5C", density=0.42, sat=-0.05, tint="#E6F0FF"),
}

# ---- role defaults per island (any palette can override) ---------------------------------------------------------
COMMON = dict(metal="#7E8796", gold="#FFC93C", snow="#F4F8FF", window="#3A4A6B", ink="#2A2340", trim="#FFF1D6",
              ice="#BFE6FF", glass="#8FD8F2", cloud="#F4F8FF", cloud_grey="#B8C2D0", cloud_dark="#7A86A0", scorch="#4A3F3A")

# Sweets roles (candy kit request): chocolate, periwinkle sky, berry red, orange and three jelly tints. Same on every
# island so the validator's all-roles rule holds; the candy defs are the only ones that paint them.
COMMON.update(choc="#5C3624", sky="#8FA0F0", berry="#C8284F", orange="#FF9A3C",
              jelly="#FF6F9C", jelly_lime="#8BE06A", jelly_blue="#62AEF5")
COMMON_RAMPS = {"choc.light": "#8E5A3C", "sky.shade": "#7684CC", "sky.light": "#C4CFFF"}

ISLAND_DEFAULTS = {
    "meadow": dict(COMMON, wood="#B9824A", bark="#7A5233", roof="#E0764A", cloth="#FFD166", cloth2="#FF9F6B",
                   glow="#FFE9A0", water="#5FBDEB", stone="#C2B8A6", window="#3A4A6B"),
    "candy": dict(COMMON, wood="#F2C58A", bark="#7A4630", roof="#FF8FC7", cloth="#FFF1A8", cloth2="#8FF0D0",
                  glow="#8FF0D0", water="#7FD6F2", stone="#FFF1D6", window="#5A4A7A", trim="#FFF8E8"),
    # Glassreach: wood is frosted driftwood (warm grey), never violet; metal is blue steel; window is blue-lit
    "crystal": dict(COMMON, wood="#A8927C", bark="#62564F", roof="#9680E0", cloth="#C9B6FF", cloth2="#9AD8FF",
                    glow="#9AD8FF", water="#4FC3EE", stone="#CDDDF0", window="#5C86C8", trim="#F4F8FF",
                    metal="#8FA1B8", gold="#EBCB78", ice="#8CCBF5", glass="#6FCFEF", leaf_alt="#C4B2F0",
                    cloud="#F4F8FF", cloud_grey="#C0CCE0", cloud_dark="#8C9CC0", scorch="#4A4652"),
    # Thunderhead: cloud roles, cool slate ramps, yellow accent (always accent, so defs can rely on it), lit amber windows
    "storm": dict(COMMON, wood="#8A7464", bark="#57493F", roof="#4A5870", cloth="#FFE14D", cloth2="#3FE0D0",
                  glow="#3FE0D0", water="#2F6A82", stone="#9AA7B8", window="#F2C84B", trim="#D6DEE8",
                  metal="#8592A6", gold="#E2B840", snow="#EEF3FA", ice="#B4CDE6", glass="#78BCDE",
                  cloud="#E9EEF6", cloud_grey="#A8B3C4", cloud_dark="#66728A", scorch="#3E3C44"),}

# Explicit ramps that must not be derived (the derived shade of a lilac or a yellow turns hot purple or green-brown)
ISLAND_RAMPS = {
    "crystal": {"leaf_alt.shade": "#9F90D0", "leaf_alt.light": "#E6DEFA", "ice.shade": "#4F9AD8", "ice.light": "#D9F0FF",
                "accent.shade": "#9C86E0", "accent.light": "#E6DEFF", "stone.light": "#E6EEF8"},
    "storm": {"accent.shade": "#E0B826", "accent.light": "#FFF0A0", "accent2.shade": "#22B0A5", "accent2.light": "#9CF5EC",
              "cloth.shade": "#E0B826", "cloth.light": "#FFF0A0", "window.shade": "#B8902C", "window.light": "#FFE98A",
              "gold.shade": "#A98622", "gold.light": "#F2D77A"},
}
COOL_SHADES = {"crystal", "storm"}

# Exterior rock ramps (roles cliff, cliff.light, cliff.shade, cliff.dark; painted only by the T_Rock exterior kit, so
# the island's prop rock keeps its colours). Unset = a copy of the rock ramp. Per area: dict(cliff=dict(base=, light=,
# shade=, dark=)). Puffmeadow: cliff.light between stone and rock (the old rock.light band read near-white from the hub).
ISLAND_CLIFF = {}

# ---- areas -------------------------------------------------------------------------------------------------------
# Keys: name, grass, soil, rock, leaf, path, accent (Accent1, also flower_a), accent2 (also leaf_alt, flower_b), plus
# optional overrides for any role. lighting: clock/density/sat deltas (caps: 2.5 / 0.1 / 0.1), sky colours.
# b: (hue, lightness) of the sub-variant shift. Spec: at most 6 degrees and 0.04. Direction points at the next area.

L = lambda *a: ("lch",) + a   # (L*, chroma, hue) for grass and leaf, so the value band stays fixed while hue and chroma move

AREAS = {
 "hub": [dict(key="hub", name="Hub Plaza", grass=L(67, 56, 138), soil="#A86F45", rock="#B9B2A6", leaf=L(54, 54, 140), path="#E9DEC6",
              accent="#FF8FC7", accent2="#3DA5FF", stone="#D9D0BC", roof="#3DA5FF", cloth="#FF8FC7", cloth2="#FFD166",
              flower_a="#FF8FC7", flower_b="#FFF1D6",
              light=dict(clock=0.0, density=0.0, sat=0.0, sky_top="#5DB4FF", sky_horizon="#D3ECFF"))],
 # Puffmeadow: identity per area is carried by canopy, path, rock, roof, wood, flowers and sky. The lawn stays in the
 # L* 63-69 band (creature readability) and only moves in hue and chroma.
 "meadow": [
  dict(key="a", name="Spring Green", stages="1-4", grass=L(66, 56, 136), soil="#A06A44", rock="#C4A98C", stone="#D6C7AE",
       cliff=dict(light="#CBB59A"),  # paint3b: rim band under the stone cap, mid-value
       leaf=L(54, 54, 140), path="#EFE0B8", wood="#B9824A", bark="#7A5233", roof="#E0764A",
       accent="#FF9F6B", accent2="#FFD166", flower_a="#FF9F6B", flower_b="#FFF1D6", b=(-5, -0.02),
       light=dict(clock=0.0, density=0.0, sat=0.0, sky_top="#5DB4FF", sky_horizon="#D3ECFF")),
  dict(key="b", name="Sunflower", stages="5-8", grass=L(66.5, 60, 122), soil="#9C683C", rock="#A9AAA6", stone="#CFCFC8",
       cliff=dict(light="#B8B9B4"),  # paint3b: rim band under the stone cap, mid-value
       leaf=L(58, 58, 104), ramps={"leaf.light": "#E2CC4E"}, path="#EBB68A", wood="#C9A055", bark="#86582E", roof="#D9A441",
       accent="#FFD13A", accent2="#E58A2E", flower_a="#FFD13A", flower_b="#FFF0A0", b=(5, -0.01),
       light=dict(clock=0.4, density=-0.02, sat=0.03, sky_top="#62B2F5", sky_horizon="#FFE3B0")),
  dict(key="c", name="Old Oak", stages="9-12", grass=L(64.5, 40, 142), soil="#80573A", rock="#8FA27C", stone="#A9B59A",
       cliff=dict(light="#99AA88"),  # paint3b: rim band under the stone cap, mid-value
       leaf=L(47, 42, 100), ramps={"leaf.light": "#C8703A", "leaf.shade": "#5C5A22"}, path="#C4C2B8", wood="#8C6A45", bark="#5C3D26",
       roof="#A8472F", accent="#E8743A", accent2="#FFE9A0", flower_a="#D9552B", flower_b="#F0C070", b=(3, 0.02),
       light=dict(clock=-0.6, density=0.05, sat=-0.03, sky_top="#5A8FD0", sky_horizon="#BCCBDA")),
  dict(key="d", name="Blossom", stages="13-16", grass=L(66, 46, 154), soil="#A06A5A", rock="#C9A8A8", stone="#DCC4C4",
       cliff=dict(light="#D1B3B3"),  # paint3b: rim band under the stone cap, mid-value
       leaf=L(80, 34, 355), ramps={"leaf.light": "#FFE4EC", "leaf.shade": "#E0758F"}, path="#F2C6CC", wood="#C9A08A", bark="#7A5A4A",
       roof="#D9667A", accent="#FF9DB8", accent2="#FFF1A0", flower_a="#FF8FB4", flower_b="#FFF4F6", b=(-6, -0.02),
       light=dict(clock=0.7, density=0.02, sat=0.05, sky_top="#8CB6F0", sky_horizon="#FFD3E2")),
  dict(key="e", name="Golden Crown", stages="17-20", grass=L(67.2, 56, 112), soil="#A5703F", rock="#D6B97A", stone="#E6D2A0",
       cliff=dict(light="#DCC389"),  # paint3b: rim band under the stone cap, mid-value
       leaf=L(58, 62, 80), ramps={"leaf.light": "#F6C84A"}, path="#FFDC8C", wood="#D9A85E", bark="#7A5030", roof="#C98A2E",
       accent="#FFC93C", accent2="#FFF3B0", glow="#FFE18A", flower_a="#FFC93C", flower_b="#FFF3B0", leaf_alt="#FFF3B0", b=(-5, -0.02),
       light=dict(clock=1.5, density=0.03, sat=0.06, sky_top="#9AAEE0", sky_horizon="#FFD99A")),
 ],
 # Sugar Shelf: dark confectionery lawns (creatures are pastels); each area is its own sweet. Lawn hue steps are large on
 # purpose, see docs/palettes.md R8.
 "candy": [
  dict(key="a", name="Sprinkle Shore", stages="1-4", grass=L(56, 56, 2), soil="#E3B07A", rock="#E58AA6", stone="#FFF1D6",
       leaf=L(80, 34, 350), ramps={"leaf.light": "#FFD9E8", "leaf.shade": "#E88DB5"}, path="#FFF1D6", roof="#FF8FC7",
       accent="#8FF0D0", accent2="#9AD8FF", flower_a="#8FF0D0", flower_b="#FFF1A8", b=(-5, 0.02),
       light=dict(clock=0.0, density=0.0, sat=0.0, sky_top="#FFB5D8", sky_horizon="#FFE7F1")),
  dict(key="b", name="Mint Garden", stages="5-8", grass=L(57, 42, 168), soil="#EBC08C", rock="#FFD9B8", stone="#FFE9D2",
       cliff=dict(base="#B9824F", light="#CF9E6A", shade="#8E5B36", dark="#5C3A24"),  # paint3b: caramel sponge rim strata
       leaf=L(90, 26, 165), ramps={"leaf.shade": "#5FD1AE"}, path="#D8FFF0", roof="#6FD9B8", wood="#E8C59A",
       accent="#FF8FC7", accent2="#FFF1A8", flower_a="#FF8FC7", flower_b="#FFF1A8", leaf_alt="#FF8FC7", b=(5, -0.02),
       light=dict(clock=-0.3, density=-0.02, sat=0.02, sky_top="#9FE3D8", sky_horizon="#E4FFF4")),
  dict(key="c", name="Cocoa", water="#6B3B26", materials={"water": {"material": "Glass", "transparency": 0.1}}, stages="9-12", grass=L(52.5, 40, 14), soil="#D9A47A", rock="#B07A5A", stone="#D9B393",
       leaf=L(78, 34, 70), ramps={"leaf.light": "#FFF1D6", "leaf.shade": "#D9A76A"}, path="#FFE2B8", wood="#C98A5A", bark="#6E4433",
       roof="#8A5A44", accent="#8FF0D0", accent2="#FFF1A8", flower_a="#FF9FCB", flower_b="#FFF1A8", leaf_alt="#FF9FCB", b=(-5, -0.02),
       light=dict(clock=0.6, density=0.03, sat=0.0, sky_top="#E6A4C2", sky_horizon="#FFDFC4")),
  dict(key="d", name="Lemon Fizz", water="#FFF08A", stages="13-16", grass=L(56, 52, 128), soil="#F0C27E", rock="#FFE9A0", stone="#FFF0C8",
       cliff=dict(base="#BC8740", light="#D3A45E", shade="#8F612A", dark="#5C3E1B"),  # paint3b: honey caramel rim strata
       leaf=L(86, 52, 105), ramps={"leaf.shade": "#CFE070"}, path="#FFF2B0", roof="#FFD36E", wood="#EACB78",
       accent="#FF8FC7", accent2="#9AD8FF", flower_a="#FF8FC7", flower_b="#9AD8FF", leaf_alt="#FF8FC7", b=(-5, -0.02),
       light=dict(clock=0.8, density=0.0, sat=0.06, sky_top="#FFE08A", sky_horizon="#FFF6D2")),
  dict(key="e", name="Sugarloaf", stages="17-20", grass=L(55, 52, 314), soil="#D9A47A", rock="#FFF1D6", stone="#F6E8F0",
       cliff=dict(base="#9E5E58", light="#BD7F77", shade="#78443F", dark="#4C2A27"),  # paint3b: strawberry chocolate rim strata
       leaf=L(84, 28, 305), ramps={"leaf.light": "#F1E2FF", "leaf.shade": "#C49BE0"}, path="#FBE9F5", roof="#C9A0E8",
       accent="#FFF1A8", accent2="#FFFFFF", glow="#C4FFEC", flower_a="#FFF1A8", flower_b="#9AD8FF", leaf_alt="#FFF1A8", b=(-5, -0.02),
       light=dict(clock=-0.6, density=0.05, sat=0.08, sky_top="#D9A8F0", sky_horizon="#FFD3EC")),
 ],
 # Glassreach (draft): near-white lawns (creature readability needs L* 94+) tinted per area, identity from canopy and rock
 "crystal": [
  dict(key="a", roof="#7FA6D9", ice="#86C8F6", cloth2="#6FD3E6", name="Frostgate", stages="1-4", grass=L(96, 4, 250), soil="#8FB3D9", rock="#7F9FC8", leaf=L(70, 35, 215), path="#9DBCE8",
       ramps={"rock.shade": "#396092", "rock.dark": "#274163"},  # pass 3: rim value contrast (L* 40 / 27)
       accent="#C9B6FF", accent2="#FFFFFF",
       b=(-5, 0.0, 1.6),
       light=dict(clock=0.0, density=0.0, sat=0.0, sky_top="#8CCBFF", sky_horizon="#E4F4FF")),
  dict(key="b", roof="#4FB0C4", ice="#7FDCE0", cloth2="#4FD0C8", name="Glint Pools", stages="5-8", grass=L(95, 8, 222), soil="#7FB5D0", rock="#6FA3B8", leaf=L(66, 42, 198), path="#8FCBD8",
       ramps={"rock.shade": "#366477", "rock.dark": "#254450"},  # pass 3: rim value contrast (L* 40 / 27)
       accent="#9AD8FF", accent2="#C9B6FF",
       b=(5, 0.0, 1.6),
       light=dict(clock=0.3, density=0.0, sat=0.02, sky_top="#86C8FF", sky_horizon="#D6F2F8")),
  dict(key="c", roof="#B196EC", ice="#B4A8F4", cloth2="#9FB0F6", name="Lilac Ice", stages="9-12", grass=L(94.5, 9, 305), soil="#A89AD8", rock="#8E80C0", leaf=L(70, 38, 300), path="#B9ACE8",
       ramps={"rock.shade": "#634FAC", "rock.dark": "#433675"},  # pass 3: rim value contrast (L* 40 / 27)
       accent="#9AD8FF", accent2="#FFFFFF",
       b=(-5, 0.0, 1.6),
       light=dict(clock=0.6, density=0.02, sat=0.04, sky_top="#B7B8FF", sky_horizon="#EEE6FF")),
  dict(key="d", roof="#4F6FA8", ice="#7FB2F0", cloth2="#5FA8F0", name="Mirror Deep", stages="13-16", grass=L(94, 9, 245), soil="#6F9ED4", rock="#5D7FA6", leaf=L(52, 40, 252), path="#95B6E4",
       ramps={"rock.shade": "#436082", "rock.dark": "#2D4158"},  # pass 3: rim value contrast (L* 40 / 27)
       accent="#A98FF5", accent2="#9AD8FF",
       b=(5, 0.0, 1.6),
       light=dict(clock=-0.8, density=0.03, sat=0.0, sky_top="#74B4F0", sky_horizon="#D2E8FA")),
  dict(key="e", roof="#D898C8", ice="#D3B8F2", cloth2="#E6B0DC", name="Glass Crown", stages="17-20", grass=L(96.5, 5, 85), soil="#9CC4EA", rock="#8CA3C8", leaf=L(72, 38, 330), path="#C0B0E2",
       ramps={"rock.shade": "#405F90", "rock.dark": "#2B4062"},  # pass 3: rim value contrast (L* 40 / 27)
       accent="#9AD8FF", accent2="#FFFFFF", glow="#C9E8FF",
       b=(-5, 0.0, 1.6),
       light=dict(clock=1.0, density=0.0, sat=0.05, sky_top="#A9D4FF", sky_horizon="#FFF0F4")),
 ],
 # Thunderhead (draft): dark lawns (slate creatures), tinted per area
 "storm": [
  # Brightened 11 Dec 2026 (Cameron approved lighter storm creatures): grounds stay at L* 47.5 (the storm band top is set by
  # Stormmane at 63, which needs a 15 gap), slate rock lifted from L* 22-27 to 40 so walls read as slate, not black; dark water and foam.
  dict(key="a", roof="#4A5870", name="Squall", stages="1-4", grass=L(47.5, 22, 250), soil=L(38.5, 14, 262), rock=L(40, 12, 255), leaf=L(72, 36, 175), path=L(73, 10, 255),
       accent="#FFE14D", accent2="#3FE0D0",
       b=(-4, 0.0),
       light=dict(clock=0.0, density=0.0, sat=0.0, sky_top="#647292", sky_horizon="#A8B6CC")),
  dict(key="b", roof="#58583E", name="Rod Fields", stages="5-8", grass=L(47.5, 32, 112), soil=L(38.5, 14, 110), rock=L(40, 6, 140), leaf=L(70, 50, 112), path=L(73, 16, 105),
       accent="#FFE14D", accent2="#3FE0D0",
       b=(4, 0.0),
       light=dict(clock=-0.4, density=0.02, sat=0.0, sky_top="#6A727E", sky_horizon="#B4B8A2")),
  dict(key="c", roof="#3A5858", name="Static Marsh", stages="9-12", grass=L(47.5, 18, 195), soil=L(36, 14, 230), rock=L(40, 12, 225), leaf=L(74, 46, 172), path=L(72, 12, 200),
       accent="#FFE14D", accent2="#3FE0D0",
       b=(4, 0.0),
       light=dict(clock=0.2, density=0.05, sat=0.03, sky_top="#527078", sky_horizon="#9CB8C0")),
  dict(key="d", roof="#4A5674", name="Downpour", stages="13-16", grass=L(47.5, 20, 265), soil=L(37, 15, 272), rock=L(39, 12, 262), leaf=L(70, 24, 215), path=L(72, 10, 262),
       accent="#FFE14D", accent2="#3FE0D0",
       b=(4, 0.0),
       light=dict(clock=-0.8, density=0.08, sat=-0.04, sky_top="#525D78", sky_horizon="#939DB4")),
  dict(key="e", roof="#584C6C", name="Thunder Anvil", stages="17-20", grass=L(47.5, 20, 298), soil=L(38.5, 18, 295), rock=L(40, 12, 280), leaf=L(72, 34, 175), path=L(73, 10, 262),
       accent="#FFE14D", accent2="#3FE0D0",
       b=(-4, 0.0),
       light=dict(clock=0.8, density=0.0, sat=0.04, sky_top="#6C7A9A", sky_horizon="#BEC9DE")),
 ],
}

# stage-level lighting from the spec tables, for the Ambient owner (delta on top of the area values)
STAGE_LIGHT_NOTES = {
    "meadow": {18: "Lantern Grove: ClockTime 16.8 (same as its area), Density +0.06"},
    "candy": {13: "Toffee Falls: ClockTime 17.8 (spec)"},
}
