--!strict
-- Island lighting presets, palette-area and stage tweaks, crossfade maths, CurrentStage resolution, music
-- track choice and the cloud-sea placement (world spec 2.4 and 2.6; owner World VFX / Ambient).
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local t = require("./lib/t")

local Cfg = require("../src/Shared/Config/Lighting") :: any
local Islands = require("../src/Shared/Config/Islands") :: any
local Stages = require("../src/Shared/Config/Stages") :: any
local LM = require("../src/Client/Ambient/LightingModel")
local IR = require("../src/Client/Ambient/IslandResolve")
local AA = require("../src/Client/Ambient/AmbientAudio")
local AmbientModel = require("../src/Client/Ambient/AmbientModel")

local function hexOf(s: string): number
	return tonumber(string.sub(s, 2), 16) :: number
end

local PALETTE_ISLAND = { Hub = "hub", Meadow = "meadow", Candy = "candy", Crystal = "crystal", Storm = "storm" }

local function paletteLighting(preset: string, area: number): any
	local isl = PALETTE_ISLAND[preset]
	local file = if preset == "Hub" then "hub" else isl .. "_" .. string.sub("abcde", area, area)
	return (serde.decode("json", fs.readFile("tools/voxel/palettes/" .. file .. ".json")) :: any).lighting
end

---------------------------------------------------------------- config
t.test("every island's lightingPreset has a preset and its palette areas", function()
	for _, isl in Islands do
		local p = Cfg.presets[isl.lightingPreset]
		t.ok(p, "preset " .. isl.lightingPreset)
		local n = #Cfg.areas[isl.lightingPreset]
		t.eq(n, if isl.lightingPreset == "Hub" then 1 else 5, "areas of " .. isl.lightingPreset)
		t.ok(Cfg.skies[p.sky], "sky look " .. p.sky)
	end
end)

t.test("every preset carries every field the blend needs", function()
	local look = LM.target(Cfg, "Hub", 1)
	for key, p in Cfg.presets do
		for _, f in LM.NUMBER_FIELDS do
			if f ~= "clockTime" then
				t.ok(type((look :: any)[f]) == "number", "look field " .. f)
			end
		end
		for _, f in { "brightness", "exposure", "ambient", "outdoorAmbient", "shiftTop", "shiftBottom", "atmoDensity",
			"atmoOffset", "atmoColor", "atmoDecay", "atmoGlare", "atmoHaze", "ccSaturation", "ccContrast", "ccBrightness",
			"ccTint", "bloomIntensity", "bloomSize", "bloomThreshold", "raysIntensity", "raysSpread", "cloudCover",
			"cloudDensity", "cloudColor", "seaColor", "seaPuff", "seaTransparency", "clockTime" } do
			t.ok(type(p[f]) == "number", key .. "." .. f)
		end
	end
end)

t.test("presets and areas match the palette lighting brief (source of truth)", function()
	for preset, areas in Cfg.areas do
		local p = Cfg.presets[preset]
		for i, a in areas do
			local pl = paletteLighting(preset, i)
			local where = preset .. " area " .. i
			t.near(p.clockTime + a.clockDelta, pl.clockTime, 1e-6, where .. " clock")
			t.near(a.densityDelta, pl.densityDelta, 1e-6, where .. " density")
			t.near(a.saturationDelta, pl.saturationDelta, 1e-6, where .. " saturation")
			t.eq(a.skyTop, hexOf(pl.skyTop), where .. " sky top")
			t.eq(a.skyHorizon, hexOf(pl.skyHorizon), where .. " sky horizon")
			t.eq(a.fog, hexOf(pl.fog), where .. " fog")
			t.eq(p.outdoorAmbient, hexOf(pl.outdoorAmbient), where .. " outdoor ambient")
			t.eq(p.shiftTop, hexOf(pl.colourShiftTop), where .. " colour shift")
			t.eq(p.atmoDecay, hexOf(pl.atmosphereDecay), where .. " decay")
			t.eq(p.ccTint, hexOf(pl.colourCorrectionTint), where .. " tint")
		end
	end
end)

t.test("island densities and saturations: spec 2.6 saturations, render3 densities", function()
	-- densities are deliberate departures since render3 (13 Dec 2026, review item 9; spec 2.6: Meadow and Hub 0.28,
	-- Candy 0.32, Crystal 0.30, Storm 0.42), marked "spec:" in Config/Lighting.luau; their order is kept
	local spec = {
		Meadow = { 0.2, 0.12 }, Hub = { 0.2, 0.12 }, Candy = { 0.24, 0.18 }, Crystal = { 0.22, 0.05 }, Storm = { 0.32, -0.05 },
	}
	for k, v in spec do
		t.near(Cfg.presets[k].atmoDensity, v[1], 1e-9, k .. " density")
		t.near(Cfg.presets[k].ccSaturation, v[2], 1e-9, k .. " saturation")
	end
end)

t.test("Thunderhead stays moody but readable: lifted, never darker than the spec row", function()
	local s = Cfg.presets.Storm
	t.ok(s.brightness >= 1.6, "brightness at least the spec 1.6")
	t.ok(s.brightness + s.exposure >= 2.2, "net light lifted for slate creatures")
	t.ok(s.atmoHaze <= 2.4, "haze no thicker than the spec")
	local look = LM.target(Cfg, "Storm", 1)
	t.ok(look.clockTime <= Cfg.readableClock.max, "the sun has not set")
	t.ok(look.atmoDensity < 0.5, "density keeps the island visible")
end)

---------------------------------------------------------------- targets
local byId: { [string]: any } = {}
for _, s in Stages do
	byId[s.id] = s
end

t.test("palette areas: four stages each", function()
	t.eq(LM.areaForIndex(1), 1)
	t.eq(LM.areaForIndex(4), 1)
	t.eq(LM.areaForIndex(5), 2)
	t.eq(LM.areaForIndex(17), 5)
	t.eq(LM.areaForIndex(20), 5)
	t.eq(LM.areaForIndex(nil), 1)
	t.eq(LM.areaForIndex(99), 5)
end)

local G = Cfg.readableClock

t.test("Toffee Falls uses ClockTime 17.8 from Stage.lighting (rendered through the guard)", function()
	local s = byId.Candy_13
	local look = LM.target(Cfg, "Candy", LM.areaForIndex(s.index), s.lighting, s.id)
	t.near(look.clockTime, LM.renderClock(17.8, G), 1e-9)
	t.ok(look.clockTime > LM.target(Cfg, "Candy", 1).clockTime, "still later than Sugar Shelf's 17.2")
	t.near(LM.target(Cfg, "Candy", 4, nil).clockTime, LM.renderClock(18.0, G), 1e-9, "Lemon Fizz area 18.0 without the tweak")
end)

t.test("Golden Crown area clock is 16.8; Old Oak is 14.7", function()
	t.near(LM.target(Cfg, "Meadow", 5).clockTime, LM.renderClock(16.8, G), 1e-9)
	t.near(LM.target(Cfg, "Meadow", 3).clockTime, 14.7, 1e-9, "below the knee: raw")
	local raw = LM.target(Cfg, "Meadow", 5)
	t.near(LM.target({ presets = Cfg.presets, areas = Cfg.areas, caps = Cfg.caps, skyTopIntoDecay = 0, skies = Cfg.skies }, "Meadow", 5).clockTime, 16.8, 1e-9, "no guard: raw palette clock")
	t.ok(raw.clockTime < 16.8)
end)

t.test("stage tweaks: density and saturation add, tint replaces", function()
	local base = LM.target(Cfg, "Meadow", 5)
	local lg = byId.Meadow_18
	local look = LM.target(Cfg, "Meadow", 5, lg.lighting, lg.id)
	t.near(look.atmoDensity, base.atmoDensity + 0.06, 1e-9)
	local au = byId.Crystal_09
	local a = LM.target(Cfg, "Crystal", 3, au.lighting, au.id)
	t.near(a.ccSaturation, LM.target(Cfg, "Crystal", 3).ccSaturation + 0.08, 1e-9)
	t.eq(LM.hex(a.ccTint), 0xE6F4FF)
end)

t.test("stage tweaks are clamped to the spec caps around the island preset", function()
	local wild = { clockTime = 23, atmosphereDensityAdd = 0.9, saturationAdd = -0.9 }
	local base = LM.target(Cfg, "Crystal", 1)
	local look = LM.target(Cfg, "Crystal", 1, wild)
	t.near(look.clockTime, LM.renderClock(10.5 + 2.5, G), 1e-9, "clock capped at preset + 2.5")
	t.near(look.atmoDensity, base.atmoDensity + 0.1, 1e-9)
	t.near(look.ccSaturation, base.ccSaturation - 0.1, 1e-9)
	local early = LM.target(Cfg, "Crystal", 1, { clockTime = 1 })
	t.near(early.clockTime, 8.0, 1e-9, "clock floor at preset - 2.5")
end)

t.test("the readability guard compresses late clocks, keeps their order and leaves the day alone", function()
	t.ok(LM.target(Cfg, "Storm", 5).clockTime <= G.max, "Storm_E 19.4 is guarded")
	t.ok(G.max < 17.2, "the sun stays well above the horizon (11 degrees at 17.2)")
	t.near(LM.target(Cfg, "Crystal", 4).clockTime, 9.7, 1e-9, "Mirror Deep untouched")
	t.near(LM.renderClock(12, nil), 12, 1e-9)
	t.near(LM.renderClock(G.knee, G), G.knee, 1e-9, "continuous at the knee")
	local prev = -1
	for c = 6, 20, 0.1 do
		local r = LM.renderClock(c, G)
		t.ok(r >= prev - 1e-9, "monotonic at " .. c)
		prev = r
	end
	t.ok(LM.renderClock(17.8, G) > LM.renderClock(17.2, G), "order kept above the knee")
	t.eq(LM.renderClock(3, G), G.min, "floor")
end)

t.test("Eye of the Storm gets its sun shaft from stageLooks", function()
	local s = byId.Storm_18
	local look = LM.target(Cfg, "Storm", LM.areaForIndex(s.index), s.lighting, s.id)
	t.near(look.raysIntensity, Cfg.stageLooks.Storm_18.raysIntensity, 1e-9)
	t.ok(look.raysIntensity > LM.target(Cfg, "Storm", 5).raysIntensity)
end)

t.test("every stage builds a sane look", function()
	for _, s in Stages do
		local isl = nil
		for _, i in Islands do
			if i.id == s.island then
				isl = i
			end
		end
		local look = LM.target(Cfg, isl.lightingPreset, LM.areaForIndex(s.index), s.lighting, s.id)
		t.ok(look.clockTime >= Cfg.readableClock.min and look.clockTime <= Cfg.readableClock.max, s.id .. " clock")
		t.ok(look.atmoDensity > 0 and look.atmoDensity < 0.6, s.id .. " density")
		t.ok(look.brightness >= 2, s.id .. " brightness")
	end
end)

---------------------------------------------------------------- blending
t.test("lerp blends numbers and colours, sky switches at the midpoint", function()
	local a = LM.target(Cfg, "Meadow", 1)
	local b = LM.target(Cfg, "Storm", 1)
	local m = LM.lerp(a, b, 0.5)
	t.near(m.brightness, (a.brightness + b.brightness) / 2, 1e-9)
	t.near(m.atmoColor.r, (a.atmoColor.r + b.atmoColor.r) / 2, 1e-9)
	t.eq(LM.lerp(a, b, 0.49).sky, a.sky)
	t.eq(LM.lerp(a, b, 0.5).sky, b.sky)
	t.near(LM.lerp(a, b, 0).clockTime, a.clockTime, 1e-9)
	t.near(LM.lerp(a, b, 1).clockTime, b.clockTime, 1e-9)
	t.near(LM.lerp(a, b, 7).clockTime, b.clockTime, 1e-9, "clamped")
end)

t.test("ease is smooth and bounded", function()
	t.eq(LM.ease(0), 0)
	t.eq(LM.ease(1), 1)
	t.near(LM.ease(0.5), 0.5, 1e-9)
	t.ok(LM.ease(0.1) < 0.1, "slow start")
	t.eq(LM.ease(-1), 0)
	t.eq(LM.ease(2), 1)
end)

t.test("a 2 s island fade lands exactly on the target and stops writing", function()
	local a = LM.target(Cfg, "Hub", 1)
	local b = LM.target(Cfg, "Candy", 1)
	local f = LM.newFade(a)
	t.eq(LM.step(f, 0.1), false, "idle fade needs no writes")
	LM.retarget(f, b, LM.fadeFor(Cfg, "Hub", "Candy"))
	t.eq(f.duration, 2.0)
	local writes = 0
	for _ = 1, 40 do
		if LM.step(f, 1 / 15) then
			writes += 1
		end
	end
	t.ok(writes >= 30 and writes <= 31, "about 2 s of writes, got " .. writes)
	t.near(LM.current(f).clockTime, b.clockTime, 1e-9)
	t.eq(LM.step(f, 0.1), false)
end)

t.test("a retarget mid-fade starts from the blend on screen (no jump)", function()
	local a = LM.target(Cfg, "Meadow", 1)
	local b = LM.target(Cfg, "Crystal", 1)
	local c = LM.target(Cfg, "Storm", 1)
	local f = LM.newFade(a)
	LM.retarget(f, b, 2)
	LM.step(f, 0.7)
	local before = LM.current(f)
	LM.retarget(f, c, 2)
	local after = LM.current(f)
	t.near(after.clockTime, before.clockTime, 1e-9)
	t.near(after.atmoDecay.g, before.atmoDecay.g, 1e-9)
end)

t.test("fade length: island change 2.0 s, stage tweak inside an island 1.5 s", function()
	t.eq(LM.fadeFor(Cfg, "Meadow", "Candy"), 2.0)
	t.eq(LM.fadeFor(Cfg, nil, "Candy"), 2.0)
	t.eq(LM.fadeFor(Cfg, "Candy", "Candy"), 1.5)
end)

t.test("colour helpers round-trip", function()
	t.eq(LM.hex(LM.rgb(0x8A9AB4)), 0x8A9AB4)
	t.eq(LM.hex(LM.mixRGB(LM.rgb(0x000000), LM.rgb(0xFFFFFF), 0.5)), 0x808080)
end)

---------------------------------------------------------------- cloud sea
t.test("cloud sea: a disc that follows the camera, layer transparency on top of the look's", function()
	local x, z = LM.seaCentre(300.5, -1000.25, 0)
	t.eq(x, 300.5, "tile 0: centred under the camera")
	t.eq(z, -1000.25)
	x, z = LM.seaCentre(300, -1000, 256)
	t.eq(x, 256)
	t.eq(z, -1024)
	t.near(LM.seaLayerTransparency(0, 0.15), 0.15, 1e-9)
	t.near(LM.seaLayerTransparency(0.55, 0.15), 1 - 0.45 * 0.85, 1e-9)
	t.eq(LM.seaLayerTransparency(1, 0), 1, "a hidden layer stays hidden")
	t.eq(LM.seaLayerTransparency(-1, 2), 1, "clamped")
end)

t.test("cloud sea config is safe: well under every island, one part, a known image, no edge", function()
	local sc = Cfg.cloudSea
	for _, isl in Islands do
		t.ok(sc.y < isl.bounds.min.y - 100, "well under " .. isl.id .. "'s bounds")
	end
	t.ok(sc.y <= -550 and sc.y >= -700, "about y -600 (review item 2)")
	t.ok(sc.size <= 2048, "a Part can be this big")
	t.eq(sc.tile, 0, "follows the camera: a disc has no pattern to keep fixed")
	t.eq(sc.image, "glow_soft", "the radial soft-glow image: the fade is in the image, so no square edge shows")
	t.ok(#sc.layers >= 1 and sc.lowEffectsLayers <= #sc.layers)
	for _, l in sc.layers do
		t.ok(l.transparency >= 0 and l.transparency < 1)
		t.eq(l.studsPerTile, nil, "no tiled textures (their square ends would show)")
	end
	for name, p in Cfg.presets do
		t.ok(p.seaTransparency > 0 and p.seaTransparency <= 0.3, name .. ": slightly see-through sea")
	end
end)

t.test("haze: every preset lets distant islands keep their silhouette (review item 9)", function()
	for name, p in Cfg.presets do
		t.ok(p.atmoHaze <= 1.0, name .. " haze at most 1.0")
		t.ok(p.atmoDensity <= 0.32, name .. " density at most 0.32")
		t.ok(p.atmoOffset >= 0.2, name .. " offset at least 0.2")
		t.ok(p.ccContrast >= 0.12, name .. " contrast at least 0.12")
	end
	t.near(Cfg.presets.Hub.atmoHaze, 0.8, 1e-9) -- render5: 0.6 -> 0.8 softens the horizon line
	t.near(Cfg.presets.Hub.atmoDensity, 0.2, 1e-9)
	t.ok(Cfg.presets.Storm.atmoDensity > Cfg.presets.Crystal.atmoDensity, "Storm stays the densest")
	t.ok(Cfg.presets.Crystal.atmoHaze < Cfg.presets.Candy.atmoHaze, "Crystal stays the clearest")
end)

t.test("cloud bank: clouds scatter, wrap round the camera and fade out before they wrap", function()
	local cb = Cfg.cloudBank
	t.ok(cb and cb.enabled, "the cloud bank is on")
	t.ok(#cb.layers >= 2 and #cb.layers <= 3, "2 or 3 layers (review item 7)")
	local n = 0
	for li, l in cb.layers do
		n += l.count
		t.ok(l.y <= -300 and l.y >= -600, "layer " .. li .. " between y -300 and -600")
		-- the tallest voxel cloud (a large kit cloud is 12 studs tall, centred on the layer) stays under every island
		local top = l.y + 6 * l.scale[2]
		for _, isl in Islands do
			t.ok(top < isl.bounds.min.y, "layer " .. li .. " clouds under " .. isl.id)
		end
		t.ok(l.scale[1] > 0 and l.scale[1] <= l.scale[2], "layer " .. li .. " scale range")
		if li > 1 then
			t.ok(l.y < cb.layers[li - 1].y and l.scale[2] >= cb.layers[li - 1].scale[2], "deeper layers lie lower and bigger")
		end
		t.ok(l.fadeStart > 0 and l.fadeStart < 1)
		local seen = {}
		for i = 1, l.count do
			local x, z = LM.cloudBase(li, i, l.count, l.tile)
			t.ok(math.abs(x) <= l.tile / 2 and math.abs(z) <= l.tile / 2, "inside the tile")
			for _, q in seen do
				t.ok(math.abs(q[1] - x) + math.abs(q[2] - z) > l.tile * 0.05, "no two clouds on top of each other")
			end
			table.insert(seen, { x, z })
		end
	end
	t.ok(n <= 24, "cheap: at most 24 voxel clouds")
	local low = 0
	for li = 1, cb.lowEffectsLayers do
		low += cb.layers[li].count
	end
	t.ok(low < n, "lowEffects draws fewer")
	-- wrapping keeps a cloud within half a tile of the camera, whatever the drift
	for _, p in { -5000, -1, 0, 123.4, 9999 } do
		local w = LM.cloudWrap(p, 300, 1800)
		t.ok(w >= 300 - 900 and w < 300 + 900, "wrapped into the tile round the camera")
		local k = (w - p) / 1800
		t.near(k, math.floor(k + 0.5), 1e-6, "by whole tiles")
	end
	-- fade: own transparency near, clear at the half tile, never popping in between
	t.eq(LM.cloudFade(0, 1800, 0.5, 0.2), 0.2)
	t.near(LM.cloudFade(900, 1800, 0.5, 0.2), 1, 1e-9, "clear where it wraps")
	t.near(LM.cloudFade(2000, 1800, 0.5, 0.2), 1, 1e-9)
	local prev = 0
	for d = 0, 900, 30 do
		local v = LM.cloudFade(d, 1800, 0.5, 0.2)
		t.ok(v >= prev - 1e-9, "fades monotonically")
		prev = v
	end
end)

t.test("voxel clouds (render6): 3-4 kit cloud variants, a fixed varied look per cloud, a soft fog plane", function()
	local cb = Cfg.cloudBank
	t.ok(#cb.variants >= 3 and #cb.variants <= 4, "3 or 4 variants (review item 6)")
	for _, id in cb.variants do
		t.ok(string.sub(id, 1, 8) == "K_Cloud_", id .. " is a kit cloud")
	end
	t.ok(cb.big >= 1 and cb.big <= #cb.variants)
	t.ok(type(cb.folder) == "string" and type(cb.clientFolder) == "string" and cb.folder ~= cb.clientFolder)
	for li, l in cb.layers do
		local used, scales, yaws = {}, {}, {}
		for i = 1, l.count do
			local v, sc, yaw = LM.cloudLook(li, i, #cb.variants, cb.big, l.bigOnly, l.scale[1], l.scale[2])
			t.ok(v >= 1 and v <= (if l.bigOnly then cb.big else #cb.variants), "variant in the layer's pool")
			t.ok(sc >= l.scale[1] and sc <= l.scale[2], "scale in range")
			t.ok(yaw >= 0 and yaw < 360, "yaw in degrees")
			local v2, sc2, yaw2 = LM.cloudLook(li, i, #cb.variants, cb.big, l.bigOnly, l.scale[1], l.scale[2])
			t.ok(v == v2 and sc == sc2 and yaw == yaw2, "fixed per cloud")
			used[v] = true
			scales[math.floor(sc)] = true
			yaws[math.floor(yaw / 45)] = true
		end
		local nv, ns, ny = 0, 0, 0
		for _ in used do
			nv += 1
		end
		for _ in scales do
			ns += 1
		end
		for _ in yaws do
			ny += 1
		end
		t.ok(nv >= 2, "layer " .. li .. " mixes variants")
		t.ok(ns >= 2 and ny >= 3, "layer " .. li .. " mixes scales and turns")
	end
	local fc = cb.fog
	t.ok(fc and fc.enabled, "a soft fog plane")
	t.ok(fc.size <= 2048, "a legal part size")
	t.ok(fc.transparency > 0 and fc.transparency < 1)
	t.ok(fc.y < cb.layers[1].y and fc.y > cb.layers[#cb.layers].y, "between the near and deep layers")
	t.ok(fc.y > Cfg.cloudSea.y, "over the cloud sea")
end)

---------------------------------------------------------------- where am I
local islands = {}
for _, i in Islands do
	table.insert(islands, { id = i.id, lightingPreset = i.lightingPreset, bounds = i.bounds })
end
local stagesById = {}
for _, s in Stages do
	stagesById[s.id] = { id = s.id, island = s.island, index = s.index, lighting = s.lighting }
end
local function centre(id: string): (number, number, number)
	for _, i in Islands do
		if i.id == id then
			local b = i.bounds
			return (b.min.x + b.max.x) / 2, i.origin.y + 20, (b.min.z + b.max.z) / 2
		end
	end
	error("no island " .. id)
end

t.test("CurrentStage drives island, area and tweak", function()
	local x, y, z = centre("Candy")
	local p = IR.resolve("Candy_13", x, y, z, islands, stagesById)
	t.eq(p.island, "Candy")
	t.eq(p.preset, "Candy")
	t.eq(p.area, 4)
	t.eq(p.stageId, "Candy_13")
	t.near(p.lighting.clockTime, 17.8, 1e-9)
end)

t.test("CurrentStage wins even when the camera is outside every island", function()
	local p = IR.resolve("Storm_03", 5000, 5000, 5000, islands, stagesById)
	t.eq(p.island, "Storm")
	t.eq(p.area, 1)
end)

t.test("Home is the hub preset", function()
	local p = IR.resolve("Home", 0, 10, 0, islands, stagesById)
	t.eq(p.island, "Home")
	t.eq(p.preset, "Hub")
	t.eq(p.stageId, nil)
end)

t.test("no attribute yet: Config bounds decide, outside them the hub", function()
	local x, y, z = centre("Crystal")
	t.eq(IR.resolve(nil, x, y, z, islands, stagesById).island, "Crystal")
	t.eq(IR.resolve(nil, 0, 10, 0, islands, stagesById).island, "Home")
	t.eq(IR.resolve("NotAStage", x, y, z, islands, stagesById).island, "Crystal", "unknown id falls back to bounds")
end)

t.test("gliding into another island's bounds switches before the server's CurrentStage does", function()
	local x, y, z = centre("Candy")
	local p = IR.resolve("Meadow_20", x, y, z, islands, stagesById)
	t.eq(p.island, "Candy")
	t.eq(p.stageId, nil)
	local hx, hy, hz = centre("Storm")
	t.eq(IR.resolve("Home", hx, hy, hz, islands, stagesById).island, "Storm")
end)

t.test("keys: stages sharing an area look share a key, tweaked stages get their own", function()
	local x, y, z = centre("Meadow")
	local a = IR.resolve("Meadow_01", x, y, z, islands, stagesById)
	local b = IR.resolve("Meadow_02", x, y, z, islands, stagesById)
	local c = IR.resolve("Meadow_05", x, y, z, islands, stagesById)
	local d = IR.resolve("Meadow_18", x, y, z, islands, stagesById)
	local e = IR.resolve("Meadow_17", x, y, z, islands, stagesById)
	t.eq(a.key, b.key)
	t.ok(a.key ~= c.key, "new area refades")
	t.ok(d.key ~= e.key, "Lantern Grove tweak refades")
end)

---------------------------------------------------------------- music and ambience
t.test("music: a track per island, the hub falls back to the meadow track until it has an id", function()
	local ids = { musicMeadow = "rbxassetid://1", musicCandy = "rbxassetid://2", musicCrystal = "rbxassetid://3", musicStorm = "rbxassetid://4" }
	local k, id = AA.trackFor("Candy", ids)
	t.eq(k, "musicCandy")
	t.eq(id, "rbxassetid://2")
	k, id = AA.trackFor("Storm", ids)
	t.eq(k, "musicStorm")
	local hubKey, hubId = AA.trackFor("Home", ids)
	if AA.extraIds.musicHub ~= "" then
		t.eq(hubKey, "musicHub")
		t.eq(hubId, AA.extraIds.musicHub)
	else
		t.eq(hubKey, "musicMeadow")
		t.eq(hubId, "rbxassetid://1")
	end
	t.eq(select(1, AA.trackFor(nil, ids)), hubKey, "nil is the hub")
	t.eq(select(1, AA.trackFor("Unknown", ids)), "musicMeadow")
	local _, none = AA.trackFor("Candy", {})
	t.eq(none, nil, "no ids at all: nothing to play")
	local k2 = AA.trackFor("Home", { musicHub = "rbxassetid://9", musicMeadow = "rbxassetid://1" })
	t.eq(k2, "musicHub", "Sounds.ids wins once the UI adds musicHub")
end)

t.test("stage ambience multipliers scale emitter groups", function()
	local r = AmbientModel.islandRates("Meadow", "desktop", false)
	local s = AmbientModel.scaleGroups(r, { petal = 2 })
	t.near(s.petal1, r.petal1 * 2, 1e-9)
	t.near(s.pollen, r.pollen, 1e-9)
	t.eq(AmbientModel.scaleGroups(r, nil), r)
	local storm = AmbientModel.islandRates("Storm", "desktop", false)
	t.near(AmbientModel.scaleGroups(storm, Cfg.stageAmbience.Storm_11).rain, storm.rain * 1.5, 1e-9)
	for id in Cfg.stageAmbience do
		t.ok(byId[id], "stageAmbience names a real stage: " .. id)
	end
	for id in Cfg.stageLooks do
		t.ok(byId[id], "stageLooks names a real stage: " .. id)
	end
end)

---------------------------------------------------------------- purity
for _, file in {
	"src/Client/Ambient/LightingModel.luau",
	"src/Client/Ambient/IslandResolve.luau",
	"src/Client/Ambient/AmbientAudio.luau",
	"src/Shared/Config/Lighting.luau",
} do
	t.test("pure: " .. file, function()
		local source = fs.readFile(file)
		t.ok(string.sub(source, 1, 9) == "--!strict", "--!strict")
		t.ok(not string.find(source, "require%("), "no require")
		t.ok(not string.find(source, "game:"), "no game")
		t.ok(not string.find(source, "Instance%.new"), "no Instance")
	end)
end

t.test("no island detection from model bounding boxes or Ground parts", function()
	local amb = fs.readFile("src/Client/Ambient/AmbientController.luau")
	t.ok(not string.find(amb, "refreshBoxes"), "AmbientController has no bounding-box island scan")
	local music = fs.readFile("src/Client/UI/Music.luau")
	t.ok(not string.find(music, "\"Ground\""), "Music has no Ground-part search")
	t.ok(string.find(music, "AmbientZone"), "Music follows AmbientZone")
end)

return t.finish()
