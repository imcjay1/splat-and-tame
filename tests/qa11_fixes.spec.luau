--!strict
-- Pass 11 QA1 (independent Studio tester): items 4 to 9 — jackpot camera clear of bushes, Players tile for new
-- players, the Stage Map close and icon-led cards, plot signs off the HUD, the luck tier on pen models, DevHooks
-- actions, and the EconBudget entry for the free first-hatch pod.
local t = require("./lib/t")
local fs = require("@lune/fs")
local Rig = require("../src/Client/UI/CameraRig") :: any
local HubSignLogic = require("../src/Client/World/HubSignLogic") :: any
local LuckTier = require("../src/Server/Data/LuckTier") :: any
local Luck = require("../src/Shared/Logic/Luck") :: any
local LuckTiers = require("../src/Shared/Config/LuckTiers") :: any
local EconBudgetCfg = require("../src/Shared/Config/EconBudget") :: any
local EconBudget = require("../src/Shared/Logic/EconBudget") :: any
local FeatureGate = require("../src/Shared/Logic/FeatureGate") :: any

local function read(p: string): string
	return fs.readFile(p)
end

t.test("4: an occluded camera spot loses to a clear one, raising the camera if every angle is blocked", function()
	t.ok(Rig.occluded(3, 10, false), "a bush 3 studs from the camera on a 10 stud line")
	t.ok(not Rig.occluded(nil, 10, false), "clear line")
	t.ok(not Rig.occluded(9.5, 10, false), "a hit at the subject itself does not count")
	t.ok(Rig.occluded(nil, 10, true), "camera inside scenery")
	local cands = {
		{ delta = 0, len = 10, wantLen = 10, blocked = false, occluded = true, lift = 0 },
		{ delta = 0.5, len = 10, wantLen = 10, blocked = false, occluded = true, lift = 0 },
		{ delta = 0, len = 10, wantLen = 10, blocked = false, occluded = false, lift = 4 },
	}
	local d, l = Rig.pickView(cands, 0, 0)
	t.eq(d, 0)
	t.eq(l, 4, "lifted above the bush")
	local cands2 = {
		{ delta = 0, len = 10, wantLen = 10, blocked = false, occluded = false, lift = 0 },
		{ delta = 0, len = 10, wantLen = 10, blocked = false, occluded = false, lift = 4 },
	}
	local d2, l2 = Rig.pickView(cands2, 0, 0)
	t.eq(l2, 0, "no lift when the wanted height is clear")
	t.eq(d2, 0)
	local cin = read("src/Client/UI/Cinematics.luau")
	t.ok(string.find(cin, "CameraRig.occluded(castHitLen(at, look, model), l, insideScenery(at, model))", 1, true) ~= nil, "the orbit checks the view from the camera side")
	t.ok(string.find(cin, "for _, lift in CameraRig.LIFTS do", 1, true) ~= nil, "it tries higher spots")
end)

t.test("5: Settings and Players show for a brand-new player on every device", function()
	t.eq(FeatureGate.hud.settings, "always")
	t.eq(FeatureGate.hud.players, "always")
	local hud = read("src/Client/UI/Hud.luau")
	t.ok(string.find(hud, "local function wantsPlayersTile(): boolean\n\treturn true\nend", 1, true) ~= nil, "the Players tile is not touch-only")
end)

t.test("6: the Stage Map closes reliably and is icon-led; plot signs move off HUD cards", function()
	local p = read("src/Client/UI/Panels/init.luau")
	t.ok(string.find(p, "a close that was lost mid-animation", 1, true) ~= nil, "a stale window is closed by the next close")
	t.ok(string.find(p, "watchdog: if the close tween was cancelled", 1, true) ~= nil, "a cancelled close still ends with no blur")
	local map = read("src/Client/UI/Panels/Map.luau")
	for _, gone in { "M.gateOpen", "M.gateNext", "M.opensAfter", "M.nextGate", "M.visited", "M.travel", "M.stageOf", "text = M.here" } do
		t.eq(string.find(map, gone, 1, true), nil, "no sentence: " .. gone)
	end
	-- plot signs: the side fence is covered by the goal card, so the sign moves to the first clear spot
	local avoid = { { x = 0, y = 0, w = 300, h = 120 } }
	local rects = { { x = 100, y = 50, w = 80, h = 30 }, { x = 120, y = 100, w = 80, h = 30 }, { x = 500, y = 60, w = 80, h = 30 } }
	t.eq(HubSignLogic.pickSpot(rects, avoid, 8, 1), 3)
	t.eq(HubSignLogic.pickSpot(rects, avoid, 8, 3), 3, "a clear spot is kept")
	t.eq(HubSignLogic.pickSpot({ { x = 500, y = 300, w = 10, h = 10 } }, avoid, 8, 1), 1)
	t.eq(#HubSignLogic.spots({ 4, 0 }, 8), 5)
	t.ok(string.find(read("src/Client/World/PlotSigns.luau"), "Logic.pickSpot(rects, avoid, HUD_GAP, s.spot)", 1, true) ~= nil)
	t.ok(string.find(read("src/Client/UI/Hud.luau"), "function Hud.blockRects()", 1, true) ~= nil)
end)

t.test("7: pen models carry LuckTier and the aura reads it", function()
	local pd = read("src/Server/Creatures/PenDisplay.luau")
	t.ok(string.find(pd, "model:SetAttribute(World.CreatureAttributes.LuckTier, owned.tier)", 1, true) ~= nil, "set on add")
	t.ok(string.find(pd, "have.model:SetAttribute(World.CreatureAttributes.LuckTier, want)", 1, true) ~= nil, "follows a change")
	local aura = read("src/Client/UI/LuckAura.luau")
	t.ok(string.find(aura, '"PenUid"', 1, true) ~= nil, "pen copies are found by PenUid")
	t.ok(string.find(aura, "LuckAura.tierFor(model:GetAttribute(TIER_ATTR), uid, tiers)", 1, true) ~= nil, "the attribute wins")
	t.ok(string.find(read("src/Shared/Contracts/World.luau"), 'LuckTier = "LuckTier"', 1, true) ~= nil)
end)

t.test("8: DevHooks luck, tutorial_done and forcetier", function()
	local E: any = { luck = function() return 1 end }
	LuckTier.install(E, { Config = { LuckTiers = LuckTiers }, Logic = { Luck = Luck }, touch = function() end, spend = function() end, tree = function() return 0 end })
	local s: any = { data = { stats = { tames = 50 }, luck = { stand = 0, jackpot = true, upgrades = 0 }, boosts = {} } }
	local ctx: any = { rng = function() return 0.999 end }
	local base = E.tierLuck(s, ctx)
	s.devTierLuck = 7
	t.eq(E.tierLuck(s, ctx), 7, "luck <mult> pins the tier luck")
	s.devTierLuck = nil
	t.eq(E.tierLuck(s, ctx), base)
	s.devForceTier = "Rainbow"
	t.eq(E.rollLuckTier(s, ctx, {}).tier, "Rainbow", "forcetier lands exactly that tier")
	s.devForceTier = "Normal"
	t.eq(E.rollLuckTier(s, ctx, { forceTier = "Gold" }).tier, "Normal", "forcetier Normal holds even over a forced Gold")
	local dc = read("src/Server/Data/DevCommands.luau")
	for _, a in { 'action == "luck"', 'action == "tutorial_done"', 'action == "forcetier"' } do
		t.ok(string.find(dc, a, 1, true) ~= nil, a)
	end
	t.ok(string.find(dc, "if not RunService:IsStudio() then", 1, true) ~= nil, "Studio only")
	local ds = read("src/Server/Data/DataService.luau")
	t.ok(string.find(ds, "E.setOnboarding(s, s.data.onboarding.step or 1, true)", 1, true) ~= nil, "tutorial_done finishes onboarding")
end)

t.test("9: EconBudget prices the free first-hatch pod and stays inside the pod cap", function()
	local found = nil
	for _, src in EconBudgetCfg.sources do
		if src.id == "FirstHatch" then
			found = src
		end
	end
	t.ok(found ~= nil, "FirstHatch source")
	t.eq(found and found.live, true)
	t.ok(found and found.podsPerHour > 0, "pods budgeted")
	t.eq(#EconBudget.check(EconBudgetCfg), 0, table.concat(EconBudget.check(EconBudgetCfg), "; "))
end)

return t.finish()
