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
COMMON = dict(metal="#7E8796", gold="#FFC93C", snow="#F4F8FF", window="#3A4A6B", ink="#2A2340", trim="#FFF1D6")

ISLAND_DEFAULTS = {
    "meadow": dict(COMMON, wood="#B9824A", bark="#7A5233", roof="#E0764A", cloth="#FFD166", cloth2="#FF9F6B",
                   glow="#FFE9A0", water="#5FBDEB", stone="#C2B8A6", window="#3A4A6B"),
    "candy": dict(COMMON, wood="#F2C58A", bark="#7A4630", roof="#FF8FC7", cloth="#FFF1A8", cloth2="#8FF0D0",
                  glow="#8FF0D0", water="#7FD6F2", stone="#FFF1D6", window="#5A4A7A", trim="#FFF8E8"),
    "crystal": dict(COMMON, wood="#8C80B5", bark="#5D5A88", roof="#9680E0", cloth="#C9B6FF", cloth2="#9AD8FF",
                    glow="#9AD8FF", water="#6EC8F5", stone="#CDDDF0", window="#4A5A8A", trim="#F4F8FF"),
    "storm": dict(COMMON, wood="#7A6656", bark="#4F433A", roof="#3C4A5C", cloth="#FFE14D", cloth2="#3FE0D0",
                  glow="#3FE0D0", water="#3FA8C8", stone="#7D8B9C", window="#2A3A55", trim="#C9D2DC"),
}

# ---- areas -------------------------------------------------------------------------------------------------------
# Keys: name, grass, soil, rock, leaf, path, accent (Accent1, also flower_a), accent2 (also leaf_alt, flower_b), plus
# optional overrides for any role. lighting: clock/density/sat deltas (caps: 2.5 / 0.1 / 0.1), sky colours.
# b: (hue, lightness) of the sub-variant shift. Spec: at most 6 degrees and 0.04. Direction points at the next area.

AREAS = {
 "hub": [dict(key="hub", name="Hub Plaza", grass=("lch", 67, 56, 138), soil="#A86F45", rock="#B9B2A6", leaf=("lch", 54, 54, 140), path="#E9DEC6",
              accent="#FF8FC7", accent2="#3DA5FF", stone="#D9D0BC", roof="#3DA5FF", cloth="#FF8FC7", cloth2="#FFD166",
              flower_a="#FF8FC7", flower_b="#FFF1D6",
              light=dict(clock=0.0, density=0.0, sat=0.0, sky_top="#5DB4FF", sky_horizon="#D3ECFF"))],
 "meadow": [
  dict(key="a", name="Spring Green", stages="1-4", grass=("lch", 66, 56, 136), soil="#A06A44", rock="#B0A89C", leaf=("lch", 54, 54, 140), path="#E8D3A0",
       accent="#FF9F6B", accent2="#FFD166", b=(-5, -0.02),
       light=dict(clock=0.0, density=0.0, sat=0.0, sky_top="#5DB4FF", sky_horizon="#D3ECFF")),
  dict(key="b", name="Sunflower", stages="5-8", grass=("lch", 66.5, 57, 126), soil="#9C683C", rock="#C2B49A", leaf=("lch", 53, 55, 130), path="#F0D99A",
       accent="#FFD166", accent2="#FF9F6B", roof="#D98F3A", b=(5, -0.02),
       light=dict(clock=0.4, density=-0.02, sat=0.03, sky_top="#62B2F5", sky_horizon="#FFEBC4")),
  dict(key="c", name="Old Oak", stages="9-12", grass=("lch", 64.5, 52, 142), soil="#8E5E3C", rock="#9FA29A", leaf=("lch", 49, 50, 146), path="#D9C08C",
       accent="#FF8F6B", accent2="#FFE9A0", roof="#B95A38", b=(3, 0.02),
       light=dict(clock=-0.5, density=0.04, sat=-0.02, sky_top="#5A9BE0", sky_horizon="#C9DDF0")),
  dict(key="d", name="Blossom", stages="13-16", grass=("lch", 66, 46, 152), soil="#9A6A4A", rock="#B3AFA8", leaf=("lch", 53, 48, 156), path="#E3D2AE",
       accent="#FFB0A0", accent2="#FFE9A0", roof="#D9667A", flower_a="#FFB0C4", b=(-6, -0.02),
       light=dict(clock=0.7, density=0.02, sat=0.05, sky_top="#7FB8F5", sky_horizon="#FFD9E2")),
  dict(key="e", name="Golden Crown", stages="17-20", grass=("lch", 67.2, 54, 124), soil="#A5703F", rock="#D6CBB5", leaf=("lch", 56, 52, 128), path="#FFE6A8",
       accent="#FFD166", accent2="#FFF3B0", roof="#D9A03A", glow="#FFE18A", b=(-5, -0.02),
       light=dict(clock=1.5, density=0.03, sat=0.06, sky_top="#8FB0E8", sky_horizon="#FFE2B0")),
 ],
 "candy": [
  dict(key="a", name="Sprinkle Shore", stages="1-4", grass=("lch", 56, 56, 2), soil="#E3B07A", rock="#FFF1A8", leaf=("lch", 76, 38, 350), path="#FFF1D6",
       accent="#8FF0D0", accent2="#9AD8FF", b=(-5, 0.02),
       light=dict(clock=0.0, density=0.0, sat=0.0, sky_top="#FFB5D8", sky_horizon="#FFE7F1")),
  dict(key="b", name="Mint Garden", stages="5-8", grass=("lch", 55, 56, 346), soil="#EBC08C", rock="#FFE2B8", leaf=("lch", 90, 32, 165), path="#FFF6E0",
       accent="#FF8FC7", accent2="#FFF1A8", roof="#FF8FC7", b=(5, -0.02),
       light=dict(clock=-0.3, density=-0.02, sat=0.02, sky_top="#9FE3D8", sky_horizon="#E4FFF4")),
  dict(key="c", name="Cocoa", stages="9-12", grass=("lch", 52, 44, 10), soil="#D9A47A", rock="#C99070", leaf=("lch", 76, 40, 350), path="#FFE2B8",
       accent="#8FF0D0", accent2="#FFF1A8", wood="#C98A5A", bark="#6E4433", roof="#8A5A44", b=(-5, -0.02),
       light=dict(clock=0.6, density=0.03, sat=0.0, sky_top="#E6A4C2", sky_horizon="#FFDFC4")),
  dict(key="d", name="Lemon Fizz", stages="13-16", grass=("lch", 56, 54, 334), soil="#F0C27E", rock="#FFE9C9", leaf=("lch", 90, 40, 165), path="#FFF8E8",
       accent="#FF8FC7", accent2="#9AD8FF", roof="#FFD36E", b=(-5, -0.02),
       light=dict(clock=0.8, density=0.0, sat=0.06, sky_top="#FFE08A", sky_horizon="#FFF6D2")),
  dict(key="e", name="Sugarloaf", stages="17-20", grass=("lch", 55, 52, 314), soil="#D9A47A", rock="#FFF1D6", leaf=("lch", 90, 30, 170), path="#FFF1D6",
       accent="#FFF1A8", accent2="#FFFFFF", glow="#C4FFEC", b=(-5, -0.02),
       light=dict(clock=-0.6, density=0.05, sat=0.08, sky_top="#D9A8F0", sky_horizon="#FFD3EC")),
 ],
 "crystal": [
  dict(key="a", name="Frostgate", stages="1-4", grass="#EEF6FF", soil="#8FB3D9", rock="#7F9FC8", leaf="#6EBCF0", path="#C6D8EE",
       accent="#C9B6FF", accent2="#FFFFFF",
       light=dict(clock=0.0, density=0.0, sat=0.0, sky_top="#8CCBFF", sky_horizon="#E4F4FF")),
  dict(key="b", name="Glint Pools", stages="5-8", grass="#E8F3FF", soil="#7FB0E0", rock="#7298C4", leaf="#5BB4F2", path="#C0D4EA",
       accent="#9AD8FF", accent2="#C9B6FF",
       light=dict(clock=0.3, density=0.0, sat=0.02, sky_top="#86C8FF", sky_horizon="#DDF2FF")),
  dict(key="c", name="Lilac Ice", stages="9-12", grass="#F1ECFF", soil="#A89AD8", rock="#8E80C0", leaf="#B6A4F0", path="#D6CCF2",
       accent="#9AD8FF", accent2="#FFFFFF",
       light=dict(clock=0.6, density=0.02, sat=0.04, sky_top="#B7B8FF", sky_horizon="#EEE6FF")),
  dict(key="d", name="Mirror Deep", stages="13-16", grass="#E6F0FC", soil="#6F9ED4", rock="#5D7FA6", leaf="#4FA6E6", path="#BBCFE6",
       accent="#A98FF5", accent2="#9AD8FF",
       light=dict(clock=-0.8, density=0.03, sat=0.0, sky_top="#74B4F0", sky_horizon="#D2E8FA")),
  dict(key="e", name="Glass Crown", stages="17-20", grass="#F7FBFF", soil="#9CC4EA", rock="#8CA3C8", leaf="#BCA8F2", path="#CFDDF1",
       accent="#9AD8FF", accent2="#FFFFFF", glow="#C9E8FF",
       light=dict(clock=1.0, density=0.0, sat=0.05, sky_top="#A9D4FF", sky_horizon="#F0F8FF")),
 ],
 "storm": [
  dict(key="a", name="Squall", stages="1-4", grass="#2F3C50", soil="#4A5870", rock="#333F52", leaf="#3E8C7E", path="#8C9AAE",
       accent="#3FE0D0", accent2="#FFE14D",
       light=dict(clock=0.0, density=0.0, sat=0.0, sky_top="#56627E", sky_horizon="#9AA8C0")),
  dict(key="b", name="Rod Fields", stages="5-8", grass="#2C3A4E", soil="#4A5870", rock="#323F54", leaf="#2FB3A6", path="#98A6B8",
       accent="#FFE14D", accent2="#3FE0D0",
       light=dict(clock=-0.4, density=0.02, sat=0.0, sky_top="#4F5C78", sky_horizon="#94A2BC")),
  dict(key="c", name="Static Marsh", stages="9-12", grass="#2A3C46", soil="#456070", rock="#2F4250", leaf="#3FC8BC", path="#7E909C",
       accent="#9CF5EC", accent2="#FFE14D",
       light=dict(clock=0.2, density=0.05, sat=0.03, sky_top="#46606A", sky_horizon="#8FAAB4")),
  dict(key="d", name="Downpour", stages="13-16", grass="#2E384A", soil="#4C566C", rock="#313A4C", leaf="#4F8F9C", path="#8A93A8",
       accent="#FFE14D", accent2="#9CF5EC",
       light=dict(clock=-0.8, density=0.08, sat=-0.04, sky_top="#454F68", sky_horizon="#858FA8")),
  dict(key="e", name="Thunder Anvil", stages="17-20", grass="#313E54", soil="#4A5870", rock="#2C3649", leaf="#3E8C7E", path="#A7B3C6",
       accent="#FFE14D", accent2="#3FE0D0",
       light=dict(clock=0.8, density=0.0, sat=0.04, sky_top="#5E6C8C", sky_horizon="#B2BFD6")),
 ],
}

# stage-level lighting from the spec tables, for the Ambient owner (delta on top of the area values)
STAGE_LIGHT_NOTES = {
    "meadow": {18: "Lantern Grove: ClockTime 18.2, Density +0.06 (spec)"},
    "candy": {13: "Toffee Falls: ClockTime 17.8 (spec)"},
}
