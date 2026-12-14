--!strict
-- Pass 9 world VFX: quality tiers, waterfalls, under-island clouds, rare spawn moments and the edge glint, the gate
-- opening, coin floats, and the per-scene particle budget (VFX9_REPORT=1 prints the table).
local t = require("./lib/t")
local process = require("@lune/process")
local Cfg = require("../src/Shared/Config/Fx")
local Islands = require("../src/Shared/Config/Islands")
local Lighting = require("../src/Shared/Config/Lighting")
local Events = require("../src/Shared/Contracts/Events")
local FxQuality = require("../src/Client/Fx/FxQuality")
local FxEdgeModel = require("../src/Client/Fx/FxEdgeModel")
local FxGateModel = require("../src/Client/Fx/FxGateModel")
local FxCoinModel = require("../src/Client/Fx/FxCoinModel")
local FxAmbientModel = require("../src/Client/Fx/FxAmbientModel")
local FxRarity = require("../src/Client/Fx/FxRarity")
local FxBudget = require("../src/Client/Fx/FxBudget")
local AmbientModel = require("../src/Client/Ambient/AmbientModel")
local VfxMath = require("../src/Client/Blaster/VfxMath")

---------------------------------------------------------------- quality tiers
t.test("quality: Automatic keeps the device form; a low manual quality steps it down, never up", function()
	local q = Cfg.quality
	t.eq(FxQuality.levelOf("Automatic"), nil)
	t.eq(FxQuality.levelOf("QualityLevel7"), 7)
	t.eq(FxQuality.levelOf("QualityLevel11"), nil)
	t.eq(FxQuality.levelOf(nil), nil)
	t.eq(FxQuality.tier("desktop", nil, q), "desktop")
	t.eq(FxQuality.tier("desktop", 2, q), "phone")
	t.eq(FxQuality.tier("desktop", 5, q), "tablet")
	t.eq(FxQuality.tier("desktop", 10, q), "desktop")
	t.eq(FxQuality.tier("phone", 10, q), "phone", "never steps up")
	t.eq(FxQuality.tier("tablet", 3, q), "phone")
	t.eq(FxQuality.tier("weird", nil, q), "phone")
	t.eq(FxQuality.pick(Cfg.gateOpen.shards, "desktop", false), 18)
	t.eq(FxQuality.pick(Cfg.gateOpen.shards, "desktop", true), 4, "Low effects uses the low count")
	t.eq(FxQuality.pick(Cfg.waterfalls.caps, "phone", true), 2, "no low key: the tier's own")
end)

t.test("every pass-9 per-tier table has all three tiers and phone never exceeds desktop", function()
	local tables = {
		Cfg.waterfalls.caps, Cfg.waterfalls.deviceScale, Cfg.underClouds.rate, Cfg.rareSpawn.edge.size,
		Cfg.gateOpen.shards, Cfg.gateOpen.path.markers, Cfg.gateOpen.confetti, Cfg.coinFloat.max,
	}
	for i, tb in tables do
		for _, k in { "desktop", "tablet", "phone" } do
			t.ok(type(tb[k]) == "number", "table " .. i .. " has " .. k)
		end
		t.ok(tb.phone <= tb.tablet and tb.tablet <= tb.desktop, "table " .. i .. " phone <= tablet <= desktop")
		if tb.low then
			t.ok(tb.low <= tb.phone, "table " .. i .. " low <= phone")
		end
	end
end)

---------------------------------------------------------------- ambience
t.test("ambience: hub fireflies show a few by day and the swarm at dusk; Crystal gains floating shards", function()
	local A = Cfg.ambient
	local home = A.islands.Home
	t.ok(home ~= nil and home[1].id == "fireflies" and home[1].dusk, "hub fireflies")
	local day = FxAmbientModel.layerRate(A, home[1], "desktop", false, 1, FxAmbientModel.duskWeight(15.3, A.dusk), false, 1)
	local dusk = FxAmbientModel.layerRate(A, home[1], "desktop", false, 1, FxAmbientModel.duskWeight(19.5, A.dusk), false, 1)
	t.near(day, home[1].rate * home[1].duskFloor, 1e-6, "afternoon hub: the dusk floor")
	t.near(dusk, home[1].rate, 1e-6, "dusk: full")
	t.eq(FxAmbientModel.layerRate(A, home[1], "desktop", true, 1, 1, false, 1), 0, "Low effects: off")
	local shards = nil
	for _, l in A.islands.Crystal do
		if l.id == "shards" then
			shards = l
		end
	end
	t.ok(shards ~= nil and shards.lowOff, "Crystal shards, off on Low effects")
end)

t.test("waterfalls: kit ids map to the right look, specific names first", function()
	local S = Cfg.waterfalls.styles
	t.eq(FxAmbientModel.fallStyle("T_Waterfall_8x32_A", S), "water")
	t.eq(FxAmbientModel.fallStyle("T_Waterfall_Lip_H8_B", S), "water")
	t.eq(FxAmbientModel.fallStyle("St_Waterfall_8x32_A", S), "water")
	t.eq(FxAmbientModel.fallStyle("C_Waterfall_A", S), "water")
	t.eq(FxAmbientModel.fallStyle("C_ToffeeFall_B", S), "toffee")
	t.eq(FxAmbientModel.fallStyle("X_FrozenFallWall_C", S), "ice")
	t.eq(FxAmbientModel.fallStyle("X_IceFall_A", S), "ice")
	t.eq(FxAmbientModel.fallStyle("T_Grass_A", S), nil)
	t.eq(FxAmbientModel.fallStyle(nil, S), nil)
	for style in Cfg.waterfalls.looks do
		local found = false
		for _, s in S do
			found = found or s.style == style
		end
		t.ok(found, style .. " is reachable")
	end
end)

t.test("nearest: within range, nearest first, capped", function()
	local got = FxAmbientModel.nearest({ { key = "a", d = 50 }, { key = "b", d = 10 }, { key = "c", d = 500 }, { key = "d", d = 30 } }, 200, 2)
	t.eq(#got, 2)
	t.eq(got[1], "b")
	t.eq(got[2], "d")
	t.eq(#FxAmbientModel.nearest({}, 200, 3), 0)
end)

t.test("under-island clouds sit below every island's floor and inside the island's bounds", function()
	local U = Cfg.underClouds
	for _, isl in Islands do
		local x, y, z, sx, sz = FxAmbientModel.underCloudBox(isl, U, isl.id == "Home")
		t.ok(y + U.height * 0.5 < isl.origin.y - 40, isl.id .. " under the floor")
		t.ok(y - U.height * 0.5 > isl.bounds.min.y, isl.id .. " above the island's deepest point")
		t.ok(y > Lighting.cloudBank.layers[1].y, isl.id .. " above the voxel cloud bank")
		t.ok(x - sx / 2 >= isl.bounds.min.x and x + sx / 2 <= isl.bounds.max.x, isl.id .. " x inside")
		t.ok(z - sz / 2 >= isl.bounds.min.z and z + sz / 2 <= isl.bounds.max.z, isl.id .. " z inside")
		t.ok(sx <= 2048 and sz <= 2048, "a Part can be that big")
	end
end)

---------------------------------------------------------------- rare spawns
t.test("every Rare+ aura has a sky beam whose scale climbs with the rarity", function()
	local last = 0
	for i, id in Cfg.rarityOrder do
		local a = FxRarity.aura(Cfg, id)
		if i < 3 then
			t.eq(a, nil, id .. " has no aura")
		else
			t.ok(a.beam == true, id .. " beam")
			t.ok(a.beamScale > last, id .. " beam bigger than the rarity below")
			last = a.beamScale
		end
	end
end)

t.test("rare spawn cue and gate beats are client bus events", function()
	t.eq(Events.Names.RareSpawnSeen, "RareSpawnSeen")
	t.eq(Events.Names.GateFxBeat, "GateFxBeat")
	local bus = Events.Bus.new()
	local got = nil
	bus:on(Events.Names.RareSpawnSeen, function(p)
		got = p
	end)
	bus:emit(Events.Names.RareSpawnSeen, { uid = "u1", rarity = "Epic" })
	t.eq(got and got.uid, "u1")
end)

t.test("first sight is per uid and forgets the oldest beyond the limit", function()
	local s = { order = {}, set = {} }
	t.ok(FxEdgeModel.firstSight(s, "a", 2))
	t.ok(not FxEdgeModel.firstSight(s, "a", 2), "streamed back in: no second flare")
	t.ok(FxEdgeModel.firstSight(s, "b", 2))
	t.ok(FxEdgeModel.firstSight(s, "c", 2))
	t.ok(FxEdgeModel.firstSight(s, "a", 2), "a was forgotten")
	t.eq(#s.order, 2)
end)

t.test("edge glint: hidden on screen, on the edge in the target's direction off screen, flipped behind", function()
	local W, H = 844, 390 -- iPhone 14 landscape
	local inset, size = 14, 44
	local on = FxEdgeModel.place(400, 200, 10, W, H, inset, size, 0)
	t.ok(on.onScreen)
	local right = FxEdgeModel.place(2000, 195, 10, W, H, inset, size, 0)
	t.ok(not right.onScreen)
	t.near(right.x, W - inset - size / 2, 1e-6, "pinned to the right edge")
	t.ok(math.abs(right.angle) < 0.1, "pointing right")
	local behindRight = FxEdgeModel.place(2000, 195, -10, W, H, inset, size, 0)
	t.near(behindRight.x, inset + size / 2, 1e-6, "behind the camera on the right reads as left")
	local up = FxEdgeModel.place(422, -900, 5, W, H, inset, size, 36)
	t.near(up.y, 36 + inset + size / 2, 1e-6, "clear of the top bar")
	-- always inside the screen, every direction
	for a = 0, 35 do
		local ang = a / 36 * math.pi * 2
		local e = FxEdgeModel.place(W / 2 + math.cos(ang) * 5000, H / 2 + math.sin(ang) * 5000, 1, W, H, inset, size, 0)
		t.ok(e.x - size / 2 >= inset - 1e-6 and e.x + size / 2 <= W - inset + 1e-6, "x inside at " .. a)
		t.ok(e.y - size / 2 >= inset - 1e-6 and e.y + size / 2 <= H - inset + 1e-6, "y inside at " .. a)
	end
	local dead = FxEdgeModel.place(W / 2, H / 2, -1, W, H, inset, size, 0)
	t.ok(not dead.onScreen and dead.y > H / 2, "straight behind points down")
end)

t.test("edge glint: fades in, breathes inside its range, gone after its seconds; rarest then nearest", function()
	local E = Cfg.rareSpawn.edge
	t.eq(FxEdgeModel.alpha(-1, E), 1)
	t.eq(FxEdgeModel.alpha(0, E), 1, "starts hidden")
	for s = 3, math.floor((E.seconds - 1) * 10) do
		local a = FxEdgeModel.alpha(s / 10, E)
		t.ok(a >= E.alpha - 1e-6 and a <= 1, "in range at " .. s / 10)
	end
	t.eq(FxEdgeModel.alpha(E.seconds, E), 1, "gone")
	t.ok(E.alpha >= 0.2, "subtle: never fully opaque")
	t.eq(FxEdgeModel.pick({ { key = "near rare", rank = 3, d = 10 }, { key = "far epic", rank = 4, d = 200 } }), "far epic")
	t.eq(FxEdgeModel.pick({ { key = "a", rank = 4, d = 50 }, { key = "b", rank = 4, d = 20 } }), "b")
	t.eq(FxEdgeModel.pick({}), nil)
end)

t.test("edge glint under reduced motion: steady between its fades, never brighter than the breathing peak", function()
	local E = Cfg.rareSpawn.edge
	t.eq(FxEdgeModel.steadyAlpha(0, E), 1)
	t.eq(FxEdgeModel.steadyAlpha(E.seconds, E), 1)
	local a1, a2 = FxEdgeModel.steadyAlpha(2, E), FxEdgeModel.steadyAlpha(4, E)
	t.eq(a1, a2, "no breathing")
	t.ok(a1 >= E.alpha, "no brighter than the normal peak")
end)

t.test("reduced motion: FX flashes are skipped and the old gate spray steps aside for FxGate", function()
	local fs = require("@lune/fs")
	local kit = fs.readFile("src/Client/Fx/FxKit.luau")
	t.ok(string.find(kit, "FxKit.low() or FxKit.reduced() or lightsOn >= cap", 1, true) ~= nil, "flash skips on reduced motion")
	t.ok(string.find(kit, "Motion.isReduced", 1, true) ~= nil, "reads the UI's Motion toggle")
	local fb = fs.readFile("src/Client/UI/FeedbackFx.luau")
	t.ok(string.find(fb, "lowEffects() or fxGateRunning()", 1, true) ~= nil, "spray retired when FxGate runs")
	t.ok(string.find(fb, 'Audio.play("gateFanfare"', 1, true) ~= nil, "the sound hook stays")
end)

---------------------------------------------------------------- gate opening
t.test("gate path: runs away from the player into the stage, markers step out in order", function()
	local dx, dz = FxGateModel.pathDir(0, 2, 0, 0, 0, -10) -- player on the -z side
	t.near(dx, 0, 1e-6)
	t.near(dz, 1, 1e-6, "away from the player")
	dx, dz = FxGateModel.pathDir(0, 1, 0, 0, 0, 10)
	t.near(dz, -1, 1e-6, "flipped when the player is on +z")
	dx, dz = FxGateModel.pathDir(1, 0, 0, 0, nil, nil)
	t.near(dx, 1, 1e-6, "no player: the normal")
	local P = Cfg.gateOpen.path
	local d1, t1 = FxGateModel.marker(1, P)
	local d2, t2 = FxGateModel.marker(2, P)
	t.eq(d1, P.first)
	t.eq(t1, 0)
	t.ok(d2 > d1 and t2 > t1)
	t.eq(FxGateModel.markerAlpha(-0.1, P), 1)
	t.near(FxGateModel.markerAlpha(1, P), 0.15, 1e-6, "lit")
	t.near(FxGateModel.markerAlpha(P.hold + P.fade, P), 1, 1e-6, "gone")
	t.ok(FxGateModel.pathSeconds(12, P) < 5, "the whole path is a short beat")
end)

t.test("gate shards fly, fall and land on the ground they were over", function()
	local x, y, z, landed = FxGateModel.shardAt(0, 10, 0, 5, 8, 0, 46, 0.1, 0)
	t.ok(not landed and y > 10, "rising at first")
	x, y, z, landed = FxGateModel.shardAt(0, 10, 0, 5, 8, 0, 46, 3, 0)
	t.ok(landed and y == 0, "landed on the ground")
	t.ok(x > 0 and x < 5 * 3, "stopped where it hit, not where it would have been")
	local _, y2, _, l2 = FxGateModel.shardAt(0, 10, 0, 5, 8, 0, 46, 3, nil)
	t.ok(not l2 and y2 < 0, "no ground: keeps falling")
	t.eq(z, 0)
end)

t.test("gate path and confetti wait for the gate card, but never longer than presentWait", function()
	local w = Cfg.gateOpen.presentWait
	t.ok(not FxGateModel.cardReady(nil, "Meadow_02", 0.2, w))
	t.ok(not FxGateModel.cardReady("stage:Meadow_02", "Meadow_02", 0.2, w), "another card")
	t.ok(FxGateModel.cardReady("gate:Meadow_02", "Meadow_02", 0, w), "its card is up")
	t.ok(FxGateModel.cardReady(nil, "Meadow_02", w, w), "timed out")
end)

---------------------------------------------------------------- coins
t.test("coin floats grow with the value on a log scale, capped, and warm up in colour", function()
	local F = Cfg.coinFloat
	t.near(FxCoinModel.scale(1, F), F.minScale, 1e-6)
	t.ok(FxCoinModel.scale(1000, F) > FxCoinModel.scale(10, F))
	t.eq(FxCoinModel.scale(1e30, F), F.maxScale, "capped")
	t.eq(FxCoinModel.scale(0, F), F.minScale)
	t.eq(FxCoinModel.colour(5, F), F.colours[1].colour)
	t.eq(FxCoinModel.colour(5000, F), F.colours[2].colour)
	t.eq(FxCoinModel.colour(2e6, F), F.colours[3].colour)
	local r0, a0 = FxCoinModel.motion(0, F.time)
	local r1, a1 = FxCoinModel.motion(F.time, F.time)
	t.eq(r0, 0)
	t.eq(a0, 1, "pops in from hidden")
	t.eq(r1, 1)
	t.eq(a1, 1, "gone at the end")
	local _, mid = FxCoinModel.motion(F.time * 0.4, F.time)
	t.eq(mid, 0, "solid in the middle")
	t.ok(FxCoinModel.pop(0.08) > 1.2 and FxCoinModel.pop(1) == 1)
end)

t.test("income ticks: at most one per target per minGap", function()
	local last = {}
	t.ok(FxCoinModel.tickAllowed(last, "pen", 0, 0.6))
	t.ok(not FxCoinModel.tickAllowed(last, "pen", 0.3, 0.6))
	t.ok(FxCoinModel.tickAllowed(last, "other", 0.3, 0.6))
	t.ok(FxCoinModel.tickAllowed(last, "pen", 0.7, 0.6))
end)

---------------------------------------------------------------- per-scene particle budget
-- Steady live particles (rate x mean life) per scene and tier, for both ambience layers, plus the one-shot moments.
local CLOCK = { Home = 15.3, Meadow = 15.3, Candy = 17.2, Crystal = 10.5, Storm = 18.6 }
local FALLS = { Home = 0, Meadow = "water", Candy = "water", Crystal = "ice", Storm = "water" }

local function older(island: string, form: string): number
	local rates = AmbientModel.islandRates(island, form, false)
	rates = AmbientModel.fitBudget(rates, VfxMath.budget(form, "ambient", false))
	local n = 0
	for k, v in rates do
		n += v * (AmbientModel.Life :: any)[k]
	end
	if island == "Home" then
		n += AmbientModel.penSparkleRate(form, false) * 1.1
	end
	return n
end

local function fxAmbient(island: string, form: string): number
	local A = Cfg.ambient
	local n = 0
	for _, l in A.islands[island] or {} do
		local r = FxAmbientModel.layerRate(A, l, form, false, 1, FxAmbientModel.duskWeight(CLOCK[island], A.dusk), true, 1)
		n += r * FxAmbientModel.meanLife(l)
	end
	return n
end

local function falls(island: string, form: string): number
	local style = FALLS[island]
	if style == 0 then
		return 0
	end
	local W = Cfg.waterfalls
	local look = W.looks[style]
	local per = 0
	for _, part in { look.mist, look.spray } do
		per += FxAmbientModel.liveOf(part.rate * W.deviceScale[form], part.life)
	end
	return per * W.caps[form]
end

local function clouds(form: string): number
	local U = Cfg.underClouds
	return FxAmbientModel.liveOf(U.rate[form], U.spec.life) * U.islands
end

local rows: { string } = {}
local function row(scene: string, form: string, olderN: number, fxN: number, fxCap: number, olderCap: number)
	table.insert(rows, string.format("%-24s %-8s older %4.0f/%-4d  fx %4.0f/%-4d  total %4.0f", scene, form, olderN, olderCap,
		fxN, fxCap, olderN + fxN))
end

-- The Fx layer's live particles for an island scene plus one-shot bursts, through the real budget: standing ambient
-- loads (camera ambience, falls, clouds) are granted inside the ambient ceiling and squeezed by bursts above them.
local function fxLayer(island: string, form: string, bursts: { { priority: string, n: number } }): number
	local b = FxBudget.new(Cfg.budget, form, false)
	b:setStanding("ambient:" .. island, "ambient", fxAmbient(island, form))
	b:setStanding("fall:all", "ambient", falls(island, form))
	b:setStanding("under:all", "ambient", clouds(form))
	for _, x in bursts do
		b:request(x.priority, x.n, 2, 0)
	end
	return b:live()
end

t.test("per-scene particle counts stay inside both layers' budgets", function()
	for _, form in { "phone", "desktop" } do
		local fxCap = FxBudget.cap(FxBudget.new(Cfg.budget, form, false))
		local olderCap = VfxMath.budget(form, "ambient", false)
		for _, island in { "Home", "Meadow", "Candy", "Crystal", "Storm" } do
			local o = older(island, form)
			t.ok(o <= olderCap + 1, island .. " older layer inside its ambient budget on " .. form)
			local f = fxLayer(island, form, {})
			t.ok(f <= Cfg.budget.ceilings.ambient * fxCap + 1, island .. " Fx ambience inside its ceiling on " .. form)
			row(island .. " idle", form, o, f, fxCap, olderCap)
		end
		-- a rare spawn in Meadow: the flare burst plus the sparkles of every capped aura (Legendary, ~1.1 s life)
		local auras = Cfg.caps.auras[form] * Cfg.aura.Legendary.sparkles * 1.1
		local flare = math.floor(Cfg.rareSpawn.sparkles * (0.6 + 0.4 * Cfg.aura.Legendary.beamScale) + 0.5)
		local rare = fxLayer("Meadow", form, { { priority = "reward", n = auras }, { priority = "reward", n = flare } })
		t.ok(rare <= fxCap, "rare spawn fits the Fx cap on " .. form)
		row("Meadow + rare spawn", form, older("Meadow", form), rare, fxCap, olderCap)
		-- the gate opening: path sparkles, shard droplets and confetti (shards and splats are Parts, not particles)
		local G = Cfg.gateOpen
		local gateN = G.path.markers[form] * G.path.sparkles + G.shards[form] * 2 + G.confetti[form]
		local gate = fxLayer("Meadow", form, { { priority = "cinematic", n = gateN } })
		t.ok(gateN <= fxCap, "the whole gate moment fits the Fx cap on " .. form)
		row("Meadow + gate opening", form, older("Meadow", form), gate, fxCap, olderCap)
		-- a chest: burst, glow, coin billboards (booked as particles), their sparkles and arrivals
		local coins = Cfg.coins.max[form]
		local chestN = Cfg.chest.burst + 1 + coins + 10 + coins * 3
		local chest = fxLayer("Meadow", form, { { priority = "reward", n = chestN } })
		t.ok(chestN <= fxCap * Cfg.budget.ceilings.reward + 1, "a chest fits the reward ceiling on " .. form)
		row("Meadow + chest coins", form, older("Meadow", form), chest, fxCap, olderCap)
	end
	if process.env.VFX9_REPORT then
		print("\n" .. table.concat(rows, "\n"))
	end
end)

return t.finish()
