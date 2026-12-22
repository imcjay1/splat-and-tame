--!strict
-- first10 (22 Dec): what a test player with no passes ran into in the first ten minutes. The first animal stood behind
-- their own body, nothing pointed anywhere while they saved for the first gate, and that gate then brought five buttons
-- and a panel of 14 tiles at once.
local fs = require("@lune/fs")
local t = require("./lib/t")
local FG = require("../src/Shared/Logic/FeatureGate")
local HubLayout = require("../src/Shared/Config/HubLayout")
local Zones = require("../src/Server/Creatures/Zones")
local Model = require("../src/Client/UI/UnlockSummaryModel")

local function data(stage: number, level: number, tames: number): any
	return { highestStage = stage, level = level, stats = { tames = tames }, onboarding = { done = stage >= 6 } }
end

t.test("a gate brings at most two new HUD buttons", function()
	local before: { [string]: boolean } = {}
	for slot, _ in FG.hud do
		before[slot] = FG.hudVisible(data(1, 3, 6), slot)
	end
	for stage = 2, 40 do
		local fresh = {}
		for slot, _ in FG.hud do
			local now = FG.hudVisible(data(stage, math.max(3, stage), 6 + stage * 4), slot)
			if now and not before[slot] then
				table.insert(fresh, slot)
			end
			before[slot] = now
		end
		t.ok(#fresh <= 2, "stage " .. stage .. ": " .. table.concat(fresh, ", "))
	end
	for slot, on in before do
		t.ok(on, slot .. " does open in the end")
	end
end)

t.test("no offer before the shop it opens", function()
	local src = fs.readFile("src/Server/Commerce/CommerceService.luau")
	t.ok(string.find(src, 'tutorialDone = FeatureGate.isUnlocked(d, "Shop")', 1, true) ~= nil)
end)

t.test("the first animal is beside the player's body on every plot, never behind it", function()
	-- the camera sits about 12.5 studs behind the player; the body hides roughly 2 studs either side of the straight
	-- line at the body, so 2 * (12.5 + d) / 12.5 at d studs in front
	for i, p in HubLayout.plots do
		local px, pz = HubLayout.pad(i)
		local lx, lz = p.side, 0
		local zone = Zones.make(p.side * HubLayout.zoneX, 3, p.z + p.side * HubLayout.zoneSide, HubLayout.zoneSize[1], 6, HubLayout.zoneSize[2], 0)
		local sign = Zones.outward(zone, px, pz, lx, lz)
		for _, side in { 1, 2, 2.4, 3 } do
			local x, z = Zones.firstTamePoint(zone, px, pz, 12, side * sign, true)
			local ahead, off = (x - px) * lx + (z - pz) * lz, math.abs((x - px) * lz - (z - pz) * lx)
			t.ok(ahead > 4, "in front, plot " .. i)
			t.ok(off > 2 * (12.5 + ahead) / 12.5, string.format("plot %d: %.1f studs beside the line at %.1f", i, off, ahead))
			t.ok(off < ahead * 1.4, "and still in view, plot " .. i)
		end
		-- wherever it wanders in its zone
		for _, dx in { -1, 1 } do
			local x = zone.cx + dx * HubLayout.zoneSize[1] / 2
			local near = math.abs(zone.cz - pz) - HubLayout.zoneSize[2] / 2
			t.ok(near >= 4 * 0.9, string.format("plot %d: the zone starts %.1f studs beside the line", i, near))
			t.ok(math.abs(x - px) >= 6, "clear of the pad")
		end
	end
end)

t.test("the first stages' unlock panel shows only what the player can go and use", function()
	local onHud = {}
	for _, id in FG.hud do
		onHud[id] = true
	end
	local tiles: { any } = {
		{ key = "stage:Meadow_02", kind = "stage", icon = "gate", value = 2 }, { key = "stage:Meadow_01", kind = "stage", icon = "gate", value = 1 },
		{ key = "feature:Quests", kind = "feature", icon = "quests", featureId = "Quests" }, { key = "feature:StandPaint", kind = "feature", icon = "stat_paint", featureId = "StandPaint" },
		{ key = "level", kind = "level", icon = "star" }, { key = "coins", kind = "coins", icon = "coin", count = 90 }, { key = "stamp:1", kind = "stamp", icon = "stamp" },
	}
	local few = Model.early(tiles, onHud)
	t.eq(#few, 2)
	t.eq(few[1].key, "stage:Meadow_02")
	t.eq(few[2].key, "feature:Quests")
	t.eq(#Model.early({}, onHud), 0)
	local src = fs.readFile("src/Client/UI/UnlockSummary.luau")
	t.ok(string.find(src, "if FeatureGateClient.firstStages() then", 1, true) ~= nil, "until the last button has come")
	local hud = fs.readFile("src/Client/UI/Hud.luau")
	t.ok(string.find(hud, '"Quests", ClientState.get()) and not FeatureGateClient.wordless()', 1, true) ~= nil, "no open quest list yet")
end)

t.test("while the first gate is out of reach the arrow leads to the next animal", function()
	local src = fs.readFile("src/Client/Onboarding/Director.luau")
	t.ok(string.find(src, "if room and not FirstGate.ready() then Targets.creatures(1)[1]", 1, true) ~= nil)
end)

return t.finish()
