--!strict
-- Pure maths for island lighting (world spec 2.6): builds the target "look" for an island, palette area and
-- stage tweak, blends two looks, and works out the cloud-sea placement. No requires, no Roblox globals, so
-- Lune loads it by path. The runtime (IslandLighting) feeds it Config.Lighting and writes the result.

local LightingModel = {}

export type RGB = { r: number, g: number, b: number } -- 0..1

-- Every number a look carries. Colours are RGB tables; `sky` is a discrete key.
export type Look = {
	clockTime: number,
	brightness: number,
	exposure: number,
	ambient: RGB,
	outdoorAmbient: RGB,
	shiftTop: RGB,
	shiftBottom: RGB,
	fogColor: RGB,
	atmoDensity: number,
	atmoOffset: number,
	atmoColor: RGB,
	atmoDecay: RGB,
	atmoGlare: number,
	atmoHaze: number,
	ccSaturation: number,
	ccContrast: number,
	ccBrightness: number,
	ccTint: RGB,
	bloomIntensity: number,
	bloomSize: number,
	bloomThreshold: number,
	raysIntensity: number,
	raysSpread: number,
	cloudCover: number,
	cloudDensity: number,
	cloudColor: RGB,
	seaColor: RGB,
	seaPuff: RGB,
	seaTransparency: number,
	sky: string,
}

LightingModel.NUMBER_FIELDS = {
	"clockTime", "brightness", "exposure", "atmoDensity", "atmoOffset", "atmoGlare", "atmoHaze",
	"ccSaturation", "ccContrast", "ccBrightness", "bloomIntensity", "bloomSize", "bloomThreshold",
	"raysIntensity", "raysSpread", "cloudCover", "cloudDensity", "seaTransparency",
}
LightingModel.COLOUR_FIELDS = {
	"ambient", "outdoorAmbient", "shiftTop", "shiftBottom", "fogColor", "atmoColor", "atmoDecay", "ccTint",
	"cloudColor", "seaColor", "seaPuff",
}

---------------------------------------------------------------- colour helpers
function LightingModel.rgb(hex: number): RGB
	return {
		r = bit32.extract(hex, 16, 8) / 255,
		g = bit32.extract(hex, 8, 8) / 255,
		b = bit32.extract(hex, 0, 8) / 255,
	}
end

function LightingModel.hex(c: RGB): number
	local function ch(v: number): number
		return math.clamp(math.floor(v * 255 + 0.5), 0, 255)
	end
	return ch(c.r) * 65536 + ch(c.g) * 256 + ch(c.b)
end

function LightingModel.mixRGB(a: RGB, b: RGB, t: number): RGB
	return { r = a.r + (b.r - a.r) * t, g = a.g + (b.g - a.g) * t, b = a.b + (b.b - a.b) * t }
end

---------------------------------------------------------------- targets
-- Palette area (1..5) of a stage index (1..20): four stages per area; anything else is area 1.
function LightingModel.areaForIndex(index: number?): number
	if type(index) ~= "number" or index < 1 then
		return 1
	end
	return math.clamp(math.floor((index - 1) / 4) + 1, 1, 5)
end

-- The ClockTime actually rendered (Config.Lighting.readableClock): clocks past `knee` are compressed by `slope`
-- and capped at `max`, so late palette clocks keep their order but the sun stays high enough to light the
-- ground; `min` is a floor. Monotonic, so a crossfade between two clocks never doubles back.
function LightingModel.renderClock(clock: number, guard: { min: number, max: number, knee: number?, slope: number? }?): number
	if not guard then
		return clock
	end
	local c = clock
	local knee = guard.knee
	if knee and c > knee then
		c = knee + (c - knee) * (guard.slope or 1)
	end
	return math.clamp(c, guard.min, guard.max)
end

-- Builds the look for `presetKey` (Config.Lighting.presets key), palette area `area`, with an optional
-- Stage.lighting tweak on top. The tweak is clamped to the spec caps around the island preset, so bad data
-- can never push a stage outside its island's mood.
-- `stageId` picks up Config.Lighting.stageLooks numeric overrides (things Stage.lighting cannot say).
function LightingModel.target(cfg: any, presetKey: string, area: number?, stageLighting: any?, stageId: string?): Look
	local p = cfg.presets[presetKey] or cfg.presets.Hub
	local areas = cfg.areas[presetKey] or cfg.areas.Hub
	local a = areas[math.clamp(area or 1, 1, #areas)] or areas[1]
	local caps = cfg.caps

	local clock = p.clockTime + a.clockDelta
	local density = p.atmoDensity + a.densityDelta
	local saturation = p.ccSaturation + a.saturationDelta
	local tint = p.ccTint
	if type(stageLighting) == "table" then
		if type(stageLighting.clockTime) == "number" then
			clock = math.clamp(stageLighting.clockTime, p.clockTime - caps.clock, p.clockTime + caps.clock)
		end
		if type(stageLighting.atmosphereDensityAdd) == "number" then
			density += math.clamp(stageLighting.atmosphereDensityAdd, -caps.density, caps.density)
		end
		if type(stageLighting.saturationAdd) == "number" then
			saturation += math.clamp(stageLighting.saturationAdd, -caps.saturation, caps.saturation)
		end
		if type(stageLighting.tint) == "number" then
			tint = stageLighting.tint
		end
	end

	local rgb = LightingModel.rgb
	local decay = LightingModel.mixRGB(rgb(p.atmoDecay), rgb(a.skyTop), cfg.skyTopIntoDecay or 0)
	local look: Look = {
		clockTime = LightingModel.renderClock(clock, cfg.readableClock),
		brightness = p.brightness,
		exposure = p.exposure,
		ambient = rgb(p.ambient),
		outdoorAmbient = rgb(p.outdoorAmbient),
		shiftTop = rgb(p.shiftTop),
		shiftBottom = rgb(p.shiftBottom),
		fogColor = rgb(a.fog),
		atmoDensity = math.clamp(density, 0, 1),
		atmoOffset = p.atmoOffset,
		atmoColor = rgb(a.fog),
		atmoDecay = decay,
		atmoGlare = p.atmoGlare,
		atmoHaze = p.atmoHaze,
		ccSaturation = saturation,
		ccContrast = p.ccContrast,
		ccBrightness = p.ccBrightness,
		ccTint = rgb(tint),
		bloomIntensity = p.bloomIntensity,
		bloomSize = p.bloomSize,
		bloomThreshold = p.bloomThreshold,
		raysIntensity = p.raysIntensity,
		raysSpread = p.raysSpread,
		cloudCover = p.cloudCover,
		cloudDensity = p.cloudDensity,
		cloudColor = rgb(p.cloudColor),
		seaColor = rgb(p.seaColor),
		seaPuff = rgb(p.seaPuff),
		seaTransparency = p.seaTransparency,
		sky = p.sky,
	}
	local extra = if stageId and cfg.stageLooks then cfg.stageLooks[stageId] else nil
	if type(extra) == "table" then
		for _, k in LightingModel.NUMBER_FIELDS do
			local v = extra[k]
			if type(v) == "number" and k ~= "clockTime" then -- the clock only moves through Stage.lighting (capped)
				(look :: any)[k] = v
			end
		end
	end
	return look
end

---------------------------------------------------------------- blending
-- Smoothstep ease, so a crossfade starts and lands gently.
function LightingModel.ease(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Look between `a` (t = 0) and `b` (t = 1). Discrete fields switch at the midpoint.
function LightingModel.lerp(a: Look, b: Look, t: number): Look
	local x = math.clamp(t, 0, 1)
	local out: any = {}
	for _, k in LightingModel.NUMBER_FIELDS do
		local va, vb = (a :: any)[k], (b :: any)[k]
		out[k] = va + (vb - va) * x
	end
	for _, k in LightingModel.COLOUR_FIELDS do
		out[k] = LightingModel.mixRGB((a :: any)[k], (b :: any)[k], x)
	end
	out.sky = if x < 0.5 then a.sky else b.sky
	return out :: Look
end

-- Crossfade state: from, to, elapsed and duration. A retarget mid-fade starts from where the blend is now, so
-- the picture never jumps.
export type Fade = { from: Look, to: Look, elapsed: number, duration: number }

function LightingModel.newFade(look: Look): Fade
	return { from = look, to = look, elapsed = 0, duration = 0 }
end

function LightingModel.current(f: Fade): Look
	if f.duration <= 0 or f.elapsed >= f.duration then
		return f.to
	end
	return LightingModel.lerp(f.from, f.to, LightingModel.ease(f.elapsed / f.duration))
end

function LightingModel.retarget(f: Fade, to: Look, duration: number): Fade
	f.from = LightingModel.current(f)
	f.to = to
	f.elapsed = 0
	f.duration = math.max(0, duration)
	return f
end

-- Advances the fade; returns true while it still needs writing (one last write lands exactly on `to`).
function LightingModel.step(f: Fade, dt: number): boolean
	if f.duration <= 0 then
		return false
	end
	local wasRunning = f.elapsed < f.duration
	f.elapsed = math.min(f.duration, f.elapsed + dt)
	return wasRunning
end

-- Crossfade length for a change: islands take the island fade, a stage change inside one island the stage fade.
function LightingModel.fadeFor(cfg: any, fromPreset: string?, toPreset: string): number
	if fromPreset == nil or fromPreset ~= toPreset then
		return cfg.fade.island
	end
	return cfg.fade.stage
end

---------------------------------------------------------------- cloud sea
-- Plane centre (snapped to whole tiles so the pattern looks fixed to the world) for a camera at x, z.
function LightingModel.seaCentre(camX: number, camZ: number, tile: number): (number, number)
	if tile <= 0 then
		return camX, camZ
	end
	return math.floor(camX / tile + 0.5) * tile, math.floor(camZ / tile + 0.5) * tile
end

-- Cloud bank (render5). Cloud i of `count` in a layer sits at a fixed point of the layer's tile (a low-discrepancy
-- scatter, so clouds never bunch), in [-tile/2, tile/2) on x and z.
function LightingModel.cloudBase(layer: number, i: number, count: number, tile: number): (number, number)
	local g1, g2 = 0.7548776662466927, 0.5698402909980532 -- the R2 sequence
	local u = (0.5 + layer * 0.317 + i * g1) % 1
	local v = (0.5 + layer * 0.611 + i * g2) % 1
	return (u - 0.5) * tile, (v - 0.5) * tile
end

-- Voxel clouds (render6): cloud i of a layer keeps one look: which of the `n` variants (the first `big` only when the
-- layer is bigOnly), a scale in [scaleMin, scaleMax] and a yaw in degrees. A fixed hash of (layer, i), so every
-- client sees the same sky and neighbours differ.
function LightingModel.cloudLook(layer: number, i: number, n: number, big: number, bigOnly: boolean?, scaleMin: number, scaleMax: number): (number, number, number)
	local function h(k: number): number
		local x = math.sin(layer * 127.1 + i * 311.7 + k * 74.7) * 43758.5453
		return x - math.floor(x)
	end
	local pool = if bigOnly then math.clamp(big, 1, n) else n
	local v = math.min(pool, 1 + math.floor(h(1) * pool))
	local scale = scaleMin + (scaleMax - scaleMin) * h(2)
	local yaw = math.floor(h(3) * 360)
	return v, scale, yaw
end

-- Where a drifting point (base + drift) shows for a camera at cam: wrapped into the tile centred on the camera.
function LightingModel.cloudWrap(p: number, cam: number, tile: number): number
	if tile <= 0 then
		return p
	end
	return cam + ((p - cam + tile / 2) % tile) - tile / 2
end

-- A cloud's ImageTransparency at horizontal distance d from the camera: its own transparency up to fadeStart of the
-- half tile, then a smooth fade to fully clear at the half tile, so a cloud is invisible before it wraps.
function LightingModel.cloudFade(d: number, tile: number, fadeStart: number, base: number): number
	local r = if tile > 0 then d / (tile / 2) else 0
	if r <= fadeStart then
		return base
	end
	local t = math.clamp((r - fadeStart) / math.max(1 - fadeStart, 1e-6), 0, 1)
	t = t * t * (3 - 2 * t)
	return base + (1 - base) * t
end

-- A sea layer's Decal.Transparency: its own, and the look's seaTransparency on top (both fractions let through).
function LightingModel.seaLayerTransparency(layer: number, look: number): number
	return 1 - (1 - math.clamp(layer, 0, 1)) * (1 - math.clamp(look, 0, 1))
end

-- Texture offset after `t` seconds of scrolling at `speed` studs per second, wrapped into one tile.
function LightingModel.seaOffset(t: number, speed: number, studsPerTile: number): number
	if studsPerTile <= 0 then
		return 0
	end
	return (t * speed) % studsPerTile
end

return LightingModel
