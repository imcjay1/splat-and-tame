--!strict
-- Pass 11 island11: the island portals. Cameron (21 Dec, tablet): "There is currently no way to purchase onto the second
-- island or to get to any other islands ... there should be the teleport at the very end which allows to purchase the
-- new island with a cool animation and VFX."
-- Root cause pinned here: an island's stage 1 gate (UnlockStage) needs the player within gateRadius of that gate, and
-- the gate stands on the NEXT island; the summit glider only flew once that gate was open. So nothing could open it.
local t = require("./lib/t")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Env = require("./lib/econ_env")
local IslandPortal = require("../src/Shared/Logic/IslandPortal")
local FeatureGate = require("../src/Shared/Logic/FeatureGate")
local TravelLogic = require("../src/Server/World/TravelLogic")
local WalkUp = require("../src/Client/UI/WalkUp")
local StageModel = require("../src/Client/UI/StageModel")
local UnlockSummaryModel = require("../src/Client/UI/UnlockSummaryModel")

local Config, E, NOW = Env.Config, Env.E, Env.NOW
local ORDER = IslandPortal.ISLAND_ORDER

local function read(path: string): string
	return fs.readFile(path)
end
local function has(s: string, needle: string): boolean
	return string.find(s, needle, 1, true) ~= nil
end
local function layout(stageId: string): any
	local isl = string.match(stageId, "^(%a+)_") :: string
	return serde.decode("json", read("assets/world/layouts/" .. isl .. "/" .. stageId .. ".json"))
end

------------------------------------------------------------------------------ the layouts

t.test("every island but the last has a summit portal to the next island, every island but the first a way back", function()
	local n = 0
	for k, isl in ORDER do
		for _, idx in { "01", "20" } do
			local sid = isl .. "_" .. idx
			local want = IslandPortal.wanted(sid)
			local po = layout(sid).functional.islandPortal
			if want then
				t.ok(po ~= nil, sid .. " has an island portal")
				t.eq(po and po.to, want.to, sid .. " portal goes to " .. want.to)
				t.eq(po and po.back == true, want.back, sid .. " back flag")
				t.ok(po and Config.StageById[po.to] ~= nil, sid .. " portal target is a real stage")
				n += 1
			else
				t.eq(po, nil, sid .. " carries no portal")
			end
		end
		if k < #ORDER then
			t.ok(IslandPortal.wanted(isl .. "_20") ~= nil, isl .. " summit needs one")
		end
	end
	t.eq(n, 6, "3 summit portals + 3 ways back")
	t.eq(IslandPortal.wanted("Storm_20"), nil, "the last island has no portal on")
	t.eq(IslandPortal.wanted("Meadow_01"), nil, "Puffmeadow's way home is the bridge")
end)

t.test("portals stand on the stage floor, inside the stage, clear of the waypoint, and validate checks them on foot", function()
	for _, isl in ORDER do
		for _, idx in { "01", "20" } do
			local sid = isl .. "_" .. idx
			local L = layout(sid)
			local po = L.functional.islandPortal
			if po then
				t.eq(po.p[2], 0, sid .. " portal at floor level")
				local z = L.functional.stageZone
				local half = if z then { z.size[1] / 2, z.size[3] / 2 } else { 56, 56 }
				local c = if z then z.p else { 0, 0, 0 }
				t.ok(math.abs(po.p[1] - c[1]) <= half[1] - 6 and math.abs(po.p[3] - c[3]) <= half[2] - 6, sid .. " portal inside the stage")
				local wp = L.functional.waypoint
				t.ok(math.sqrt((po.p[1] - wp[1]) ^ 2 + (po.p[3] - wp[3]) ^ 2) >= 12, sid .. " portal 12+ from the waypoint (arrivals)")
				t.ok(po.yaw % 90 == 0, sid .. " yaw on the grid")
			end
		end
	end
	local v = read("tools/voxel/validate_layout.py")
	t.ok(has(v, 'check("island-portal"') and has(v, "reached if wp else set()"), "validate_layout walks to every portal (island-portal)")
end)

t.test("the composer scripts and the Studio layout modules carry the same portals as the JSON", function()
	for _, isl in ORDER do
		local py = read("tools/voxel/compose/islands/" .. string.lower(isl) .. ".py")
		local lua = read("assets/kit/Layouts/" .. isl .. ".luau")
		for _, idx in { "01", "20" } do
			local po = layout(isl .. "_" .. idx).functional.islandPortal
			if po then
				local line = string.format('s.func["islandPortal"] = {"p": [%d, %d, %d], "yaw": %d, "to": "%s"', po.p[1], po.p[2], po.p[3], po.yaw, po.to)
				t.ok(has(py, line), isl .. "_" .. idx .. " composer line: " .. line)
				t.ok(has(lua, string.format('islandPortal={p={%d,%d,%d},yaw=%d,to="%s"', po.p[1], po.p[2], po.p[3], po.yaw, po.to)), isl .. "_" .. idx .. " in Layouts/" .. isl .. ".luau")
			end
		end
	end
end)

t.test("BuildStages builds the arch, tags the doorway IslandPortal and drops the old glider there", function()
	local bs = read("tools/studio/BuildStages.luau")
	t.ok(has(bs, 'tag(door, "IslandPortal", { StageId = stageId, To = to, Back = po.back == true })'))
	t.ok(has(bs, "if glider and not f.islandPortal then"), "the portal replaces the summit glider")
	t.ok(has(bs, 'beam.Name = "Beacon"') and has(bs, '"Swirl"') and has(bs, '"Keystone"'))
	local w = read("src/Shared/Contracts/World.luau")
	t.ok(has(w, 'IslandPortal = "IslandPortal"'), "World.Tags.IslandPortal (LandmarkLabels draws its approach label)")
end)

------------------------------------------------------------------------------ buying

t.test("the root cause: the server takes an island gate buy at its portal (or the hub arch), within the walk-up reach", function()
	local h = read("src/Server/Data/Handlers.luau")
	t.ok(has(h, "not nearIslandPortal(player, stageId)"), "UnlockStage accepts the portal's reach")
	t.ok(IslandPortal.covers({ to = "Candy_01" }, "Candy_01", 20))
	t.ok(not IslandPortal.covers({ to = "Candy_01" }, "Candy_02", 1), "a portal only sells its own island")
	t.ok(not IslandPortal.covers({ to = "Candy_01" }, "Candy_01", IslandPortal.RADIUS + 0.5))
	t.ok(IslandPortal.covers({ islandId = "Crystal" }, "Crystal_01", 5), "the hub arch sells its island")
	t.ok(not IslandPortal.covers({ islandId = "Crystal" }, "Crystal_02", 5))
	t.ok(not IslandPortal.covers({ to = "Meadow_20" }, "Meadow_20", 1), "a way-back portal never buys a summit")
	-- approach11: a card stays open to R + CLOSE_EXTRA; the server must take a buy up to 2 studs past that
	t.ok(IslandPortal.RADIUS >= IslandPortal.NEAR + WalkUp.CLOSE_EXTRA + 2, "server reach covers an open card")
end)

t.test("buying at the portal charges the island's gate coins and opens the island", function()
	local s, ctx = Env.newSession(), Env.ctxAt(NOW)
	Env.openStages(s, 20)
	s.data.level = Config.Progression.levelCap
	for _, id in { "PuffBun", "Mudlet", "Emberbrush", "Glimmerhorn", "Hopsprout", "Burrowpup", "Mossloth" } do Env.tame(s, ctx, id) end
	local stage = Config.StageById.Candy_01
	local cost = IslandPortal.coinCost(stage)
	t.eq(cost, stage.gate[1].amount, "the card's price is the gate's coins")
	s.data.coins = cost + 1234
	local r = E.unlockStage(s, ctx, "Candy_01")
	t.ok(r.ok, "opened")
	t.eq(s.data.coins, 1234, "charged exactly the gate cost")
	t.ok(s.data.stages.Candy_01 and E.isIslandUnlocked(s, "Candy"))
	t.eq(E.unlockStage(s, ctx, "Candy_01").code, "Invalid", "a second tap never charges twice")
end)

t.test("portal state: far, short, buy, open; the card only for short or buy and only after the feature", function()
	local base = { targetUnlocked = false, previousUnlocked = true, requirementsMet = true, coins = 100, cost = 100 }
	t.eq(IslandPortal.state(base), "buy")
	t.eq(IslandPortal.state({ targetUnlocked = false, previousUnlocked = true, requirementsMet = true, coins = 99, cost = 100 }), "short")
	t.eq(IslandPortal.state({ targetUnlocked = false, previousUnlocked = true, requirementsMet = false, coins = 1e9, cost = 100 }), "short")
	t.eq(IslandPortal.state({ targetUnlocked = false, previousUnlocked = false, requirementsMet = true, coins = 1e9, cost = 100 }), "far")
	t.eq(IslandPortal.state({ targetUnlocked = true, previousUnlocked = true, requirementsMet = true, coins = 0, cost = 100 }), "open")
	t.ok(IslandPortal.cardEligible("buy", true) and IslandPortal.cardEligible("short", true))
	t.ok(not IslandPortal.cardEligible("buy", false), "absent until the feature")
	t.ok(not IslandPortal.cardEligible("open", true) and not IslandPortal.cardEligible("far", true))
	t.eq(IslandPortal.guideStyle("buy"), "bright"); t.eq(IslandPortal.guideStyle("short"), "dim"); t.eq(IslandPortal.guideStyle("open"), nil)
	t.eq(IslandPortal.beacon("short", false, true), "beacon"); t.eq(IslandPortal.beacon("open", false, true), "thread")
	t.eq(IslandPortal.beacon("short", true, true), nil, "no beacon on a way back"); t.eq(IslandPortal.beacon("buy", false, false), nil)
end)

t.test("the walk-up card never flickers at the portal's edge (WalkUp with the portal radius)", function()
	local w = WalkUp.new()
	local acts = 0
	local now = 0
	for i = 1, 200 do
		now += 0.15
		local d = IslandPortal.NEAR + math.sin(i) * 3 -- jitter round the edge
		local act = WalkUp.step(w, now, { p = { d = d, r = IslandPortal.NEAR } }, w.current ~= nil or true, false)
		if act then
			acts += 1
		end
	end
	t.ok(acts <= 1, "opened once, never closed while hovering at the edge (" .. acts .. ")")
end)

------------------------------------------------------------------------------ travel

t.test("travel both ways: each summit portal and its way back pair up, and an open portal is a free trip", function()
	for k = 1, #ORDER - 1 do
		local a, b = ORDER[k], ORDER[k + 1]
		local up = layout(a .. "_20").functional.islandPortal
		local down = layout(b .. "_01").functional.islandPortal
		t.eq(up.to, b .. "_01"); t.eq(down.to, a .. "_20"); t.ok(down.back)
		-- once b_01 is open, both targets are unlocked stages: TravelToStage says Ok both ways, no coins involved
		t.eq(TravelLogic.decide({ known = true, isHome = false, unlocked = true, visited = false, alive = true }), "Ok")
	end
	t.eq(TravelLogic.decide({ known = true, isHome = false, unlocked = false, visited = false, alive = true }), "Locked", "a shut island is never a free trip")
	t.ok(IslandPortal.shouldHop("open", 2, -5.6, 10, 0, false), "walking into an open doorway carries the player")
	t.ok(not IslandPortal.shouldHop("buy", 2, 0, 10, 0, false), "a shut portal never carries")
	t.ok(not IslandPortal.shouldHop("open", 2, 0, 2, 0, false), "cooldown: an arrival never bounces back")
	t.ok(not IslandPortal.shouldHop("open", IslandPortal.ENTER + 1, 0, 10, 0, false))
	local seq = IslandPortal.SEQUENCE
	t.ok(seq.ignite < seq.burst and seq.burst < seq.travel and seq.travel < seq.arrive and seq.arrive < seq.done)
	t.ok(seq.done <= 4, "the unlock moment stays short")
end)

t.test("the map travels straight to a bought island's first stage", function()
	local st = { stages = { Meadow_01 = true, Meadow_20 = true, Candy_01 = true }, stageVisited = { Meadow_01 = true } }
	t.eq(StageModel.nodeAction(st, "Candy_01", "Meadow_20"), "travel", "unlocked, never walked to: still a trip")
	t.eq(StageModel.nodeAction(st, "Crystal_01", "Meadow_20"), "locked")
end)

------------------------------------------------------------------------------ FeatureGate, guidance and the summary

t.test("FeatureGate: island_portal opens with the summit (stage 20); its reveal is at most four words", function()
	local f = FeatureGate.get("island_portal")
	t.ok(f ~= nil)
	t.ok(FeatureGate.wordCount((f :: any).reveal.words) <= FeatureGate.MAX_WORDS)
	t.ok(not FeatureGate.isUnlocked({ highestStage = 19 }, "island_portal"))
	t.ok(FeatureGate.isUnlocked({ highestStage = 20 }, "island_portal"))
	t.eq(IslandPortal.FEATURE, "island_portal")
end)

t.test("guidance points at the summit portal for an island gate; the new island lands on the one unlock summary", function()
	local ui = read("src/Client/UI/UI.client.luau")
	t.ok(has(ui, "IslandPortals.portalFor(b.stageId)") and has(ui, "IslandPortals.init()"))
	t.ok(IslandPortal.isIslandGate("Candy_01") and IslandPortal.isIslandGate("Storm_01"))
	t.ok(not IslandPortal.isIslandGate("Meadow_01") and not IslandPortal.isIslandGate("Candy_02"))
	local sb = read("src/Client/UI/StageBanner.luau")
	t.ok(has(sb, 'kind = "island"'), "the island tile")
	t.ok(UnlockSummaryModel.rank("island") > UnlockSummaryModel.rank("stage"), "it leads the summary")
	local ip = read("src/Client/UI/IslandPortals.luau")
	t.ok(has(ip, 'Present.hold("islandPortal")') and has(ip, 'Present.release("islandPortal")'), "the summary waits for the landing")
	t.ok(has(ip, 'Audio.play("Jackpot"') and has(ip, '"Reveal"'), "Sounds.Jackpot and Reveal keys")
	t.ok(not has(ip, "RenderStepped") and not has(ip, "Heartbeat"), "no per-frame handler")
end)

return t.finish()
