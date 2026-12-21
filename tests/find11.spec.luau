--!strict
-- Pass 11 W5: finding altars and stands again, and every board type reads live data.
local t = require("./lib/t")
local F = require("../src/Shared/Logic/FindLogic")
local B = require("../src/Shared/Logic/BoardText")
local Config = (require("./lib/econ_env") :: any).Config

local ctx: any = { islandName = function(id: string) return id end, upgradeName = function(id: string) return id end, stageName = function(id: string) return id end }

local stages = {
	{ id = "S1", eggId = nil, mechanics = {} },
	{ id = "S2", eggId = "PodA", mechanics = { "Chest", "Outpost" } },
	{ id = "S3", eggId = "PodB", mechanics = {} },
	{ id = "S4", eggId = "PodC", mechanics = { "Outpost" } },
}

t.test("map pins: only unlocked stages, altar on eggId, stands on outposts", function()
	local open = { S1 = true, S2 = true, S3 = true }
	local pins = F.pins(stages, function(id) return open[id] == true end)
	t.eq(#pins, 3) -- S2 altar, S2 stand, S3 altar; S4 is locked
	t.eq(pins[1].stageId, "S2")
	local f = F.pinsFor(pins, "S2")
	t.ok(f.altar and f.stand)
	t.ok(F.pinsFor(pins, "S3").altar and not F.pinsFor(pins, "S3").stand)
	t.ok(not F.pinsFor(pins, "S4").altar)
	t.eq(F.FEATURE, "map_pins")
end)

t.test("every real altar and outpost stage gets a pin once unlocked", function()
	local pins = F.pins(Config.Stages, function() return true end)
	local altars, stands = 0, 0
	for _, p in pins do
		if p.kind == "altar" then altars += 1 else stands += 1 end
	end
	local wantA, wantS = 0, 0
	for _, s in Config.Stages do
		if s.eggId then wantA += 1 end
		for _, m in s.mechanics or {} do
			if m == "Outpost" then wantS += 1 end
		end
	end
	t.eq(altars, wantA)
	t.eq(stands, wantS)
	t.ok(altars > 0 and stands > 0)
end)

t.test("nearest picks the closest and handles empty", function()
	local c = { { x = 100, z = 0, key = "far" }, { x = 10, z = 10, key = "near" }, { x = -50, z = 5, key = "mid" } }
	t.eq((F.nearest(0, 0, c) :: any).key, "near")
	t.eq((F.nearest(-60, 0, c) :: any).key, "mid")
	t.eq(F.nearest(0, 0, {}), nil)
end)

t.test("altar board: price matches the server rule and follows coins", function()
	local se = { PodA = { price = 500 } }
	local pods = { PodB = { price = 100 } }
	t.eq(F.altarPrice({ eggId = "PodA" }, se, pods, 0.1), 500)
	t.eq(F.altarPrice({ eggId = "PodB", gate = { { kind = "Coins", amount = 12345 } } }, se, pods, 0.1), 1200) -- 2 sig figs
	t.eq(F.altarPrice({ eggId = "PodB", gate = {} }, se, pods, 0.1), 100) -- never below the pod
	t.eq(F.altarPrice({ eggId = "Nope" }, se, pods, 0.1), nil)
	t.eq(F.altarLook(500, 499, true), "save")
	t.eq(F.altarLook(500, 500, true), "open")
	t.eq(F.altarLook(500, 9999, false), "locked")
	t.eq(F.altarLook(nil, 9999, true), "save")
end)

t.test("stand board: level, pips, price and state on each board type of owner", function()
	-- my plot reads my level; another plot its owner's attribute; a free plot 1; an outpost (no plot) reads mine
	t.eq(B.standLevel(2, 2, 7, true, 3), 7)
	t.eq(B.standLevel(3, 2, 7, true, 12), 12)
	t.eq(B.standLevel(3, 2, 7, false, nil), 1)
	t.eq(B.standLevel(nil, 2, 54, false, nil), 54)
	t.eq(B.standLevel(nil, nil, nil, false, nil), 1)
	-- it goes up live: 5 -> 6 changes level text, pips and price together
	local a = B.standSign("Paint Power", 5, 100, 1200, true, ctx, 5000)
	local b = B.standSign("Paint Power", 6, 100, 1800, true, ctx, 5000)
	t.eq(a.levelNum, "5")
	t.eq(b.levelNum, "6")
	t.eq(a.price, "1.2K")
	t.eq(b.price, "1.8K")
	t.eq(a.state, "buy")
	t.eq(B.standSign("Paint Power", 5, 100, 1200, true, ctx, 100).state, "save")
	t.eq(B.standSign("Paint Power", 5, 100, 1200, true, ctx, nil).state, "buy") -- another player's: unknown coins
end)

t.test("stand board: pips fill with progress, start at one, full only at max", function()
	t.eq(B.pips(1, 12), 1)
	t.eq(B.pips(6, 12), 2)
	t.eq(B.pips(11, 12), 4)
	t.eq(B.pips(12, 12), B.PIPS)
	t.eq(B.pips(1, 0), 0)
end)

t.test("stand board: maxed and locked states", function()
	local m = B.standSign("Fire Rate", 12, 12, nil, true, ctx, 0)
	t.eq(m.state, "max")
	t.eq(m.levelNum, "MAX")
	t.eq(m.pipsOn, B.PIPS)
	t.eq(m.price, nil)
	local l = B.standSign("Pen Space", 1, 12, 300, "Tames:5", ctx, 9999)
	t.eq(l.state, "locked")
	t.eq(l.lockLine, "Unlocks at 5 tames")
	t.eq(l.pipsOn, 0)
	for id, _ in B.STAND_FEATURE do
		t.ok(Config.UpgradeById[id] ~= nil, id .. " is a real upgrade")
	end
end)

t.test("plot sign: free, owned, clipped", function()
	t.eq(B.plotLabel(3, nil), "Plot 3 - Free")
	t.eq(B.plotLabel(3, "  Sam "), "Sam")
	t.eq(#B.plotLabel(1, string.rep("x", 40)), B.MAX_NAME)
	t.eq(B.plotIndexFromName("Plot7"), 7)
end)

t.test("portal and stage boards: palette per island, requirements read", function()
	for _, id in { "Hub", "Meadow", "Candy", "Crystal", "Storm" } do
		t.ok(B.palette(id).panel ~= nil, id)
	end
	t.eq(B.portalIsland("H_Portal_Candy"), "Candy")
	local s = B.stageSign({ index = 4, displayName = "Dewdrop", gate = { { kind = "Coins", amount = 1250 }, { kind = "Tames", count = 3 } } }, ctx)
	t.eq(s.heading, "Stage 4")
	t.eq(B.needsLine(s.reqs), "Needs 1,250 coins, 3 tames")
	t.eq(B.needsLine(B.stageSign({ index = 1, displayName = "A" }, ctx).reqs), "Open")
end)

return t.finish()
