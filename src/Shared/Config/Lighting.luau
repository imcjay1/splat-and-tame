--!strict
-- Island lighting, sky and cloud sea (world spec 2.4 and 2.6). Pure data, read by src/Client/Ambient.
-- Owner: World VFX (Ambient). Not listed in Config/init.luau on purpose: only the client reads it, by path
-- (ReplicatedStorage.Shared.Config.Lighting), so Schema and the economy files stay untouched.
--
-- Source of truth: the palette lighting brief (tools/voxel/palettes/specs.py PRESETS and AREAS, written out to
-- tools/voxel/palettes/<island>_<area>.json "lighting" and docs/palettes.md "Lighting brief"). ClockTime,
-- OutdoorAmbient, ColorShift_Top, Atmosphere Color/Decay/Density, Saturation and Tint come from there unchanged.
-- Values the palette brief does not carry (Brightness, Bloom, Glare, Haze, Contrast, SunRays, exposure, clouds,
-- cloud sea) start from world spec 2.6 and were tuned for readable, vibrant colour. Deliberate departures
-- from the spec 2.6 table are marked "spec:" with the original value.
--
-- Colours are 0xRRGGBB. Every island preset has the same fields, so the client can blend any two.

export type Preset = {
	clockTime: number, -- absolute ClockTime of area A (other areas add Area.clockDelta)
	brightness: number,
	exposure: number, -- Lighting.ExposureCompensation
	ambient: number, -- Lighting.Ambient: what shaded / indoor spots fall to; kept high so nothing turns to mud
	outdoorAmbient: number,
	shiftTop: number, -- ColorShift_Top
	shiftBottom: number, -- ColorShift_Bottom
	atmoDensity: number,
	atmoOffset: number,
	atmoColor: number, -- area fog replaces this per area (palette "fog")
	atmoDecay: number,
	atmoGlare: number,
	atmoHaze: number,
	ccSaturation: number,
	ccContrast: number,
	ccBrightness: number,
	ccTint: number,
	bloomIntensity: number,
	bloomSize: number,
	bloomThreshold: number,
	raysIntensity: number,
	raysSpread: number,
	cloudCover: number, -- Workspace.Terrain Clouds (sky layer, not voxels)
	cloudDensity: number,
	cloudColor: number,
	seaColor: number, -- cloud sea plane under the islands
	seaPuff: number, -- colour of the soft puff texture layers on the sea
	seaTransparency: number,
	sky: string, -- key into Lighting.skies
}

export type Area = {
	name: string,
	clockDelta: number,
	densityDelta: number,
	saturationDelta: number,
	skyTop: number, -- zenith of the palette sky swatch; blended into Atmosphere.Decay (the far sky)
	skyHorizon: number,
	fog: number, -- Atmosphere.Color at ground level
}

export type Sky = {
	-- Six skybox faces. Empty strings = the engine's procedural sky, which Atmosphere colours per island.
	-- Fill only with ids verified in Studio (search_asset) and free to use.
	faces: { bk: string, dn: string, ft: string, lf: string, rt: string, up: string },
	starCount: number,
	sunAngularSize: number,
	moonAngularSize: number,
	celestialBodiesShown: boolean,
}

local Lighting = {}

-- Place-wide settings (spec 2.6). Technology is not scriptable at runtime; the orchestrator sets it on the
-- place. The client applies the rest once.
Lighting.global = {
	technology = "ShadowMap",
	globalShadows = true,
	shadowSoftness = 0.2,
	environmentDiffuseScale = 0.4,
	environmentSpecularScale = 0.2,
	-- GeographicLatitude stays as the place sets it: measured in Studio, sunset is ClockTime 18.0 at any latitude
}

-- Crossfade seconds (spec 2.6): island change, stage tweak change inside an island.
Lighting.fade = { island = 2.0, stage = 1.5 }

-- Stage tweak caps (spec 2.6), measured against the island preset.
Lighting.caps = { clock = 2.5, saturation = 0.1, density = 0.1 }

-- Readability guard on the rendered ClockTime. Measured in Studio (12 Dec): the sun sits at 19 degrees at
-- ClockTime 16.6, 11 at 17.2, 2.8 at 17.8, 0 at 18.0 and -8 at 18.6, at any latitude. At 17.8 the voxel ground
-- falls into shadow and reads flat and olive (screenshot check on Toffee Falls); at 16.6 it is bright and
-- vibrant. So palette clocks above `knee` are compressed by `slope` and capped at `max`: their order is kept
-- (Toffee Falls 17.8 still renders later than Sugar Shelf's 17.2), but the sun never drops below about
-- 15 degrees. min is a plain floor. Set Lighting.readableClock = nil to render the palette clocks raw.
Lighting.readableClock = { min = 7.0, knee = 16.0, slope = 0.3, max = 17.0 }

-- Haze (render3, 13 Dec 2026; the review's item 9): from the hub the haze washed the other islands to pale blocks.
-- Every preset now has less density and haze, a higher atmosphere offset (distant islands keep their colour
-- against the sky) and a little more contrast, each island keeping its own character: Candy still the pinkest and
-- softest, Crystal the clearest, Storm still the densest and darkest. Was (density, offset, haze, contrast):
-- Hub and Meadow 0.28, 0.15, 1.2, 0.08; Candy 0.32, 0.2, 1.4, 0.06; Crystal 0.30, 0.1, 0.8, 0.12; Storm 0.42, 0.05,
-- 1.7, 0.1. Sea colours are a little bluer (their island's tint) with seaTransparency 0.15 (the disc sea).
Lighting.presets = {
	-- Hub and Puffmeadow share the spec row. Warm sun, cool sky, gentle grade.
	Hub = {
		clockTime = 15.3, brightness = 2.6, exposure = 0.1,
		ambient = 0x7A7E96, outdoorAmbient = 0x8C8FA8, shiftTop = 0xFFE2B8, shiftBottom = 0x9FB4D8,
		atmoDensity = 0.2, atmoOffset = 0.3, atmoColor = 0xCFE6FF, atmoDecay = 0x9FC4FF, atmoGlare = 0.1, atmoHaze = 0.8, -- spec: density 0.28; render3: offset 0.15 -> 0.3, haze 1.2 -> 0.6; render5: haze 0.8 (softer horizon)
		ccSaturation = 0.12, ccContrast = 0.14, ccBrightness = 0.02, ccTint = 0xFFF7EC, -- render3: contrast 0.08 -> 0.14
		bloomIntensity = 0.35, bloomSize = 22, bloomThreshold = 1.6,
		raysIntensity = 0.08, raysSpread = 0.7,
		cloudCover = 0.55, cloudDensity = 0.3, cloudColor = 0xFFFFFF,
		seaColor = 0xCFE6FF, seaPuff = 0xEAF4FF, seaTransparency = 0.15,
		sky = "Day",
	},
	Meadow = {
		clockTime = 15.3, brightness = 2.6, exposure = 0.1,
		ambient = 0x7A7E96, outdoorAmbient = 0x8C8FA8, shiftTop = 0xFFE2B8, shiftBottom = 0x9FB4D8,
		atmoDensity = 0.2, atmoOffset = 0.3, atmoColor = 0xCFE6FF, atmoDecay = 0x9FC4FF, atmoGlare = 0.1, atmoHaze = 0.8, -- spec: density 0.28; render3: offset 0.15 -> 0.3, haze 1.2 -> 0.6; render5: haze 0.8 (softer horizon)
		ccSaturation = 0.12, ccContrast = 0.14, ccBrightness = 0.02, ccTint = 0xFFF7EC, -- render3: contrast 0.08 -> 0.14
		bloomIntensity = 0.35, bloomSize = 22, bloomThreshold = 1.6,
		raysIntensity = 0.08, raysSpread = 0.7,
		cloudCover = 0.55, cloudDensity = 0.3, cloudColor = 0xFFFFFF,
		seaColor = 0xCFE6FF, seaPuff = 0xEAF4FF, seaTransparency = 0.15,
		sky = "Day",
	},
	-- Sugar Shelf: late-afternoon pink.
	Candy = {
		clockTime = 17.2, brightness = 2.4, exposure = 0.15, -- spec: brightness 2.3
		ambient = 0x8E7A96, outdoorAmbient = 0xA48CA8, shiftTop = 0xFFD0E4, shiftBottom = 0xC8A8E0,
		atmoDensity = 0.24, atmoOffset = 0.3, atmoColor = 0xFFD3E8, atmoDecay = 0xFF9CC8, atmoGlare = 0.15, atmoHaze = 0.8, -- spec: density 0.32, haze 1.6; render3: haze 1.4 -> 0.8
		ccSaturation = 0.18, ccContrast = 0.12, ccBrightness = 0.02, ccTint = 0xFFF0F6,
		bloomIntensity = 0.4, bloomSize = 24, bloomThreshold = 1.5,
		raysIntensity = 0.1, raysSpread = 0.75,
		cloudCover = 0.5, cloudDensity = 0.3, cloudColor = 0xFFE4F0,
		seaColor = 0xF4D8EC, seaPuff = 0xFFEAF4, seaTransparency = 0.15,
		sky = "Dusk",
	},
	-- Glassreach: crisp, high, cold morning light.
	Crystal = {
		clockTime = 10.5, brightness = 3.0, exposure = 0,
		ambient = 0x8894B4, outdoorAmbient = 0x9AA8C8, shiftTop = 0xE6F2FF, shiftBottom = 0xB4C8F0,
		atmoDensity = 0.22, atmoOffset = 0.3, atmoColor = 0xDDF0FF, atmoDecay = 0xA9C8FF, atmoGlare = 0.3, atmoHaze = 0.6, -- spec: density 0.30; render3: haze 0.8 -> 0.45; render5: 0.6 (softer horizon)
		ccSaturation = 0.05, ccContrast = 0.16, ccBrightness = 0, ccTint = 0xF2F8FF,
		bloomIntensity = 0.5, bloomSize = 20, bloomThreshold = 1.4,
		raysIntensity = 0.12, raysSpread = 0.6,
		cloudCover = 0.4, cloudDensity = 0.25, cloudColor = 0xF4F8FF,
		seaColor = 0xC8E2FF, seaPuff = 0xE8F4FF, seaTransparency = 0.15,
		sky = "Day",
	},
	-- Thunderhead: moody slate, but lifted so slate creatures still read (the spec row is darker; see "spec:").
	Storm = {
		clockTime = 18.6, brightness = 2.1, exposure = 0.3, -- spec: brightness 1.6, no exposure lift
		ambient = 0x58627E, outdoorAmbient = 0x56627E, shiftTop = 0xB8C8E6, shiftBottom = 0x6A7894,
		atmoDensity = 0.32, atmoOffset = 0.2, atmoColor = 0x8A9AB4, atmoDecay = 0x3C4A5C, atmoGlare = 0, atmoHaze = 1.0, -- spec: density 0.42, haze 2.4; render3: haze 1.7 -> 1.0
		ccSaturation = -0.05, ccContrast = 0.15, ccBrightness = 0.04, ccTint = 0xE6F0FF, -- spec: contrast 0.15
		bloomIntensity = 0.6, bloomSize = 18, bloomThreshold = 1.2,
		raysIntensity = 0.02, raysSpread = 0.5,
		cloudCover = 0.85, cloudDensity = 0.65, cloudColor = 0x8E9AB0,
		seaColor = 0x6E7C96, seaPuff = 0x8C98B0, seaTransparency = 0.15,
		sky = "Storm",
	},
} :: { [string]: Preset }

-- Palette areas A..E per island (stages 1-4, 5-8, 9-12, 13-16, 17-20), copied from the generated palette
-- JSON "lighting" blocks. The hub is one area, equal to its preset.
Lighting.areas = {
	Hub = {
		{ name = "Hub Plaza", clockDelta = 0, densityDelta = 0, saturationDelta = 0, skyTop = 0x5DB4FF, skyHorizon = 0xD3ECFF, fog = 0xD1E9FF },
	},
	Meadow = {
		{ name = "Spring Green", clockDelta = 0.0, densityDelta = 0.0, saturationDelta = 0.0, skyTop = 0x5DB4FF, skyHorizon = 0xD3ECFF, fog = 0xD1E9FF }, -- meadow_a
		{ name = "Sunflower", clockDelta = 0.4, densityDelta = -0.02, saturationDelta = 0.03, skyTop = 0x62B2F5, skyHorizon = 0xFFE3B0, fog = 0xE7E4D8 }, -- meadow_b
		{ name = "Old Oak", clockDelta = -0.6, densityDelta = 0.05, saturationDelta = -0.03, skyTop = 0x5A8FD0, skyHorizon = 0xBCCBDA, fog = 0xC6D8EC }, -- meadow_c
		{ name = "Blossom", clockDelta = 0.7, densityDelta = 0.02, saturationDelta = 0.05, skyTop = 0x8CB6F0, skyHorizon = 0xFFD3E2, fog = 0xE7DCF0 }, -- meadow_d
		{ name = "Golden Crown", clockDelta = 1.5, densityDelta = 0.03, saturationDelta = 0.06, skyTop = 0x9AAEE0, skyHorizon = 0xFFD99A, fog = 0xE7E0CC }, -- meadow_e
	},
	Candy = {
		{ name = "Sprinkle Shore", clockDelta = 0.0, densityDelta = 0.0, saturationDelta = 0.0, skyTop = 0xFFB5D8, skyHorizon = 0xFFE7F1, fog = 0xFFDDEC }, -- candy_a
		{ name = "Mint Garden", clockDelta = -0.3, densityDelta = -0.02, saturationDelta = 0.02, skyTop = 0x9FE3D8, skyHorizon = 0xE4FFF4, fog = 0xF2E9EE }, -- candy_b
		{ name = "Cocoa", clockDelta = 0.6, densityDelta = 0.03, saturationDelta = 0.0, skyTop = 0xE6A4C2, skyHorizon = 0xFFDFC4, fog = 0xFFD9D6 }, -- candy_c
		{ name = "Lemon Fizz", clockDelta = 0.8, densityDelta = 0.0, saturationDelta = 0.06, skyTop = 0xFFE08A, skyHorizon = 0xFFF6D2, fog = 0xFFE4DD }, -- candy_d
		{ name = "Sugarloaf", clockDelta = -0.6, densityDelta = 0.05, saturationDelta = 0.08, skyTop = 0xD9A8F0, skyHorizon = 0xFFD3EC, fog = 0xFFD3EA }, -- candy_e
	},
	Crystal = {
		{ name = "Frostgate", clockDelta = 0.0, densityDelta = 0.0, saturationDelta = 0.0, skyTop = 0x8CCBFF, skyHorizon = 0xE4F4FF, fog = 0xE0F2FF }, -- crystal_a
		{ name = "Glint Pools", clockDelta = 0.3, densityDelta = 0.0, saturationDelta = 0.02, skyTop = 0x86C8FF, skyHorizon = 0xD6F2F8, fog = 0xDAF1FC }, -- crystal_b
		{ name = "Lilac Ice", clockDelta = 0.6, densityDelta = 0.02, saturationDelta = 0.04, skyTop = 0xB7B8FF, skyHorizon = 0xEEE6FF, fog = 0xE6EBFF }, -- crystal_c
		{ name = "Mirror Deep", clockDelta = -0.8, densityDelta = 0.03, saturationDelta = 0.0, skyTop = 0x74B4F0, skyHorizon = 0xD2E8FA, fog = 0xD8ECFC }, -- crystal_d
		{ name = "Glass Crown", clockDelta = 1.0, densityDelta = 0.0, saturationDelta = 0.05, skyTop = 0xA9D4FF, skyHorizon = 0xFFF0F4, fog = 0xEEF0FA }, -- crystal_e
	},
	Storm = {
		{ name = "Squall", clockDelta = 0.0, densityDelta = 0.0, saturationDelta = 0.0, skyTop = 0x647292, skyHorizon = 0xA8B6CC, fog = 0x99A8C0 }, -- storm_a
		{ name = "Rod Fields", clockDelta = -0.4, densityDelta = 0.02, saturationDelta = 0.0, skyTop = 0x6A727E, skyHorizon = 0xB4B8A2, fog = 0x9FA9AB }, -- storm_b
		{ name = "Static Marsh", clockDelta = 0.2, densityDelta = 0.05, saturationDelta = 0.03, skyTop = 0x527078, skyHorizon = 0x9CB8C0, fog = 0x93A9BA }, -- storm_c
		{ name = "Downpour", clockDelta = -0.8, densityDelta = 0.08, saturationDelta = -0.04, skyTop = 0x525D78, skyHorizon = 0x939DB4, fog = 0x8E9CB4 }, -- storm_d
		{ name = "Thunder Anvil", clockDelta = 0.8, densityDelta = 0.0, saturationDelta = 0.04, skyTop = 0x6C7A9A, skyHorizon = 0xBEC9DE, fog = 0xA4B2C9 }, -- storm_e
	},
} :: { [string]: { Area } }

-- How much of the area's sky top goes into Atmosphere.Decay (the rest is the preset decay). The procedural
-- sky has no zenith colour of its own to set, so this is how each area's sky identity shows.
Lighting.skyTopIntoDecay = 0.5

-- Sky looks. Procedural by default (empty faces): Roblox's sky shaded by the island's Atmosphere. The
-- celestial settings switch at the midpoint of a crossfade (they cannot blend).
local NO_FACES = { bk = "", dn = "", ft = "", lf = "", rt = "", up = "" }
Lighting.skies = {
	Day = { faces = NO_FACES, starCount = 0, sunAngularSize = 18, moonAngularSize = 9, celestialBodiesShown = true },
	Dusk = { faces = NO_FACES, starCount = 600, sunAngularSize = 22, moonAngularSize = 11, celestialBodiesShown = true },
	Storm = { faces = NO_FACES, starCount = 0, sunAngularSize = 14, moonAngularSize = 9, celestialBodiesShown = false },
} :: { [string]: Sky }

-- Cloud sea (render3, 13 Dec 2026; the review's item 2): a soft disc, not a tile. The old sea was one opaque
-- 2048-stud square at y -340 whose edges and corners showed from the hub and the island rims. Now an invisible
-- part carries Decals of the radial soft-glow image over its top face: opaque in the middle, faded to nothing well
-- inside the square, so no edge or corner ever shows. It follows the camera (tile 0: no snapping, a disc has no
-- pattern), 600 under the island origins, below every island's bounds. 2048 is the largest a Part may be; the fade
-- does the rest. Cost: 1 part, 2 decals, no textures scrolling, no particles.
Lighting.cloudSea = {
	enabled = true,
	y = -600,
	size = 2048,
	tile = 0, -- follow the camera exactly
	image = "glow_soft", -- FxAssets key: white, alpha 1 in the middle falling to 0 at the edge
	layers = {
		{ transparency = 0 }, -- the sea colour (the preset's seaTransparency, about 0.15, applies on top)
		{ transparency = 0.55 }, -- the puff colour over it, widening the opaque middle
	},
	lowEffectsLayers = 1, -- lowEffects keeps only the first layer
}

-- Cloud bank (render5, 13 Dec 2026; the review of v112, item 7): the disc alone read as an empty blue void with a
-- white blob and a crisp horizon line, so layers of clouds between y -320 and -580 fill the view down there, scattered
-- over a tile that wraps round the camera, drifting slowly, fading out with horizontal distance so nothing pops at
-- the wrap. The deepest layer is the widest and biggest: far away it sits on the horizon and blurs the line.
--
-- render6 (14 Dec 2026; the review of v118, item 6): the billboard puffs were flat 2D cut-outs that clashed with the
-- voxel style. The clouds are now the kit's own voxel clouds (tools/voxel/defs/sky/K_Cloud_*.py): `variants` lists
-- four of them, BuildStages.buildSkyClouds() puts one template MeshPart each (RenderFidelity Performance, no
-- collision, no shadow) in ReplicatedStorage.<folder>, and the client clones them into a client-only folder. Each
-- cloud keeps a variant, a scale between the layer's scale[1] and scale[2] and a yaw (LightingModel.cloudLook). A soft
-- fog plane (`fog`: one glow_soft disc like the cloud sea) lies between the middle and deep layers, so the deep
-- clouds read as further away. Cost: 22 MeshParts (lowEffects: the first two layers, 14, and no fog plane), each a
-- 1,000 to 1,900 triangle kit mesh that Roblox thins out with distance, moved by one BulkMoveTo 15 times a second.
-- Until the templates exist (an older place file) the billboard puffs stand in, with the same layers.
Lighting.cloudBank = {
	enabled = true,
	folder = "SkyClouds", -- ReplicatedStorage.SkyClouds: one MeshPart per variant (BuildStages.buildSkyClouds)
	clientFolder = "ClientSkyClouds", -- Workspace.ClientSkyClouds: the clones (made by the client, never replicated)
	variants = { "K_Cloud_L_B", "K_Cloud_L_D", "K_Cloud_M_B", "K_Cloud_M_D" }, -- all uploaded; the first `big` are large
	big = 2,
	palette = "meadow_a",
	image = "vfx_smoke_puff", -- billboard fallback: FxAssets key of a flat-bottomed cartoon cloud
	halo = "glow_soft", -- billboard fallback: drawn behind it, 1.5 times the size, so the edge reads soft
	haloTransparency = 0.72,
	updateHz = 15,
	-- size: the billboard fallback's width in studs. scale: the voxel cloud's scale range (a large kit cloud is 44
	-- studs long, so 5 to 8 makes it 220 to 350). bigOnly: the layer uses only the first `big` variants.
	layers = {
		{ y = -320, count = 6, size = 240, scale = { 5, 8 }, tile = 1800, fadeStart = 0.45, transparency = 0, drift = { 3.0, 1.2 } },
		{ y = -440, count = 8, size = 380, scale = { 8, 12 }, tile = 2800, fadeStart = 0.5, transparency = 0, drift = { 2.0, -0.8 } },
		{ y = -580, count = 8, size = 760, scale = { 13, 20 }, tile = 4800, fadeStart = 0.55, transparency = 0.1, drift = { 1.2, 0.5 }, bigOnly = true },
	},
	lowEffectsLayers = 2,
	-- the soft fog plane: 2048 is the largest a Part may be; the glow_soft image fades it to nothing inside the square
	fog = { enabled = true, y = -500, size = 2048, transparency = 0.55, image = "glow_soft" },
}

-- Stage extras Stages.luau leaves to Ambient (its closing note): particle rate multipliers per emitter group
-- (petal, pollen, sprinkle, snow, rain) and look overrides that Stage.lighting cannot express.
Lighting.stageAmbience = {
	Meadow_13 = { petal = 1.6 }, -- Weather: blossom drift
	Meadow_18 = { petal = 1.3, pollen = 1.8 }, -- Weather: lantern-lit motes at dusk
	Storm_11 = { rain = 1.5 },
} :: { [string]: { [string]: number } }

Lighting.stageLooks = {
	Storm_18 = { raysIntensity = 0.28, raysSpread = 0.35, cloudCover = 0.6 }, -- Eye of the Storm: the sun shaft
} :: { [string]: { [string]: number } }

return Lighting
