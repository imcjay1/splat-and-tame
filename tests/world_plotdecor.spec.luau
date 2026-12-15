--!strict
-- Pass 9 hub: plot decoration tiers (Config.PlotDecor, Server/World/PlotDecorLogic), the pen sign and signpost text
-- (Client/World/HubSignLogic), the new contract names, and the hub layout's plot dressing and reserved spots.
local t = require("./lib/t")
local PlotDecorCfg = require("../src/Shared/Config/PlotDecor")
local Upgrades = require("../src/Shared/Config/Upgrades")
local Schema = require("../src/Shared/Config/Schema")
local Analytics = require("../src/Shared/Contracts/Analytics")
local World = require("../src/Shared/Contracts/World")
local Logic = require("../src/Server/World/PlotDecorLogic")
local Sign = require("../src/Client/World/HubSignLogic")
local Copy = require("../src/Client/World/WorldCopy")
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local function penMax(): number
	for _, u in Upgrades do
		if u.id == "PenSpace" then
			return u.maxLevel
		end
	end
	return 0
end

t.test("config: shipped PlotDecor passes Schema; broken ones fail", function()
	local errs: { string } = {}
	Schema.validatePlotDecor(PlotDecorCfg, penMax(), function(fmt: string, ...)
		table.insert(errs, string.format(fmt, ...))
	end)
	t.eq(#errs, 0, table.concat(errs, "; "))
	for _, bad in {
		{ penLevel = { 3, 2 }, rebirths = { 1, 2 }, incomeRefreshSeconds = 2 }, -- decreasing
		{ penLevel = { 3 }, rebirths = { 1, 2 }, incomeRefreshSeconds = 2 }, -- lengths differ
		{ penLevel = { 99 }, rebirths = { 1 }, incomeRefreshSeconds = 2 }, -- above Pen Space max
		{ penLevel = { 3 }, rebirths = { 1 }, incomeRefreshSeconds = 0 },
	} do
		local n = 0
		Schema.validatePlotDecor(bad, penMax(), function()
			n += 1
		end)
		t.ok(n > 0, "expected an error")
	end
end)

t.test("tiers: Pen Space level or rebirths, whichever is first; free plot is 0", function()
	local c = { penLevel = { 3, 6, 10 }, rebirths = { 1, 2, 3 } }
	t.eq(Logic.tierFor(1, 0, c), 0)
	t.eq(Logic.tierFor(nil, nil, c), 0)
	t.eq(Logic.tierFor(3, 0, c), 1)
	t.eq(Logic.tierFor(5, 0, c), 1)
	t.eq(Logic.tierFor(6, 0, c), 2)
	t.eq(Logic.tierFor(1, 2, c), 2)
	t.eq(Logic.tierFor(12, 0, c), 3)
	t.eq(Logic.tierFor(1, 9, c), 3)
	t.eq(Logic.source(6, 2, c), "pen")
	t.eq(Logic.source(1, 2, c), "rebirth")
end)

t.test("roles: decor<n> parses, anything else is not decor; shows when n <= tier", function()
	t.eq(Logic.roleTier("decor2"), 2)
	t.eq(Logic.roleTier("decor0"), 0)
	t.eq(Logic.roleTier("stand1"), nil)
	t.eq(Logic.roleTier(nil), nil)
	t.ok(Logic.shows(1, 1))
	t.ok(not Logic.shows(2, 1))
	t.eq(Logic.cleanIncome(0 / 0), 0)
	t.eq(Logic.cleanIncome(-5), 0)
	t.eq(Logic.cleanIncome(12.5), 12.5)
end)

t.test("pen sign lines and coin stream", function()
	local a, b = Sign.penLines(Copy, nil, false, nil)
	t.eq(a, Copy.penFree)
	t.eq(b, "")
	a, b = Sign.penLines(Copy, "Sam", false, "1.2K")
	t.eq(a, "Sam's Pen")
	t.eq(b, "+1.2K / sec")
	a = Sign.penLines(Copy, "Sam", true, "3")
	t.eq(a, Copy.penYours)
	a = Sign.penLines(Copy, "AVeryLongDisplayNameIndeed", false, "3")
	t.ok(#a <= 16 + #"'s Pen", a)
	t.eq(Sign.coinRate(0), 0)
	t.ok(Sign.coinRate(1) >= 0.6 and Sign.coinRate(1) < 1)
	t.eq(Sign.coinRate(1e12), 3)
end)

t.test("signposts: roles parse and every key in the layout has words", function()
	local up, low = Sign.parseWaypost("waypost:Bridge:Shop")
	t.eq(up, "Bridge")
	t.eq(low, "Shop")
	up, low = Sign.parseWaypost("waypost:Plaza:")
	t.eq(up, "Plaza")
	t.eq(low, nil)
	t.eq((Sign.parseWaypost("decor1")), nil)
	local hub = serde.decode("json", fs.readFile("assets/world/layouts/Hub/hub.json"))
	local n = 0
	for _, pc in hub.pieces do
		local u, l = Sign.parseWaypost(pc.role)
		if u then
			n += 1
			t.ok(Copy.signs[u] ~= nil, "no words for " .. u)
			t.ok(l == nil or Copy.signs[l] ~= nil, "no words for " .. tostring(l))
			t.ok(string.sub(pc.kit, 1, 10) == "H_WayPost_", pc.kit)
		end
	end
	t.ok(n >= 8, "signposts in the hub: " .. n)
end)

t.test("hub layout: every plot has decor tiers 0..3, the reserved spots near the spawn, and 3 board mounts", function()
	local hub = serde.decode("json", fs.readFile("assets/world/layouts/Hub/hub.json"))
	local tiers: { [string]: { [number]: boolean } } = {}
	for _, pc in hub.pieces do
		if pc.plot then
			local tr = Logic.roleTier(pc.role) or (if pc.role == nil and string.sub(pc.kit, 1, 11) == "H_FlowerBed" then 0 else nil)
			if tr then
				tiers[pc.plot] = tiers[pc.plot] or {}
				tiers[pc.plot][tr] = true
			end
		end
	end
	for pid, pl in hub.functional.plots do
		for tier = 1, #PlotDecorCfg.penLevel do
			t.ok(tiers[pid] and tiers[pid][tier], pid .. " has no tier " .. tier .. " pieces")
		end
		local sp = pl.spawn.p
		local function near(p: { number }, r: number): boolean
			return math.sqrt((p[1] - sp[1]) ^ 2 + (p[3] - sp[3]) ^ 2) <= r
		end
		t.ok(near(pl.dailyGift.p, 20), pid .. " gift chest within 20 studs of the spawn")
		local found = { PlotNestSpot = false, PlotShowcaseSpot = false }
		for _, mk in pl.markers do
			for _, tag in mk.tags or {} do
				if found[tag] ~= nil then
					found[tag] = near(mk.p, 20)
				end
			end
		end
		t.ok(found.PlotNestSpot and found.PlotShowcaseSpot, pid .. " nest and showcase spots within 20 studs")
		local paintNest = false
		for _, mk in pl.markers do
			if table.find(mk.tags or {}, World.Tags.PaintNest or "PaintNest") then
				paintNest = true
			end
		end
		t.ok(paintNest, pid .. " has a PaintNest-tagged pedestal spot")
	end
	local mounts = 0
	for _, mk in hub.functional.markers do
		for _, tag in mk.tags or {} do
			if tag == World.Tags.LeaderboardMount then
				mounts += 1
			end
		end
	end
	t.eq(mounts, 3)
	-- the mounts also carry the Social hub boards (tag Leaderboard, Board = a Config.Achievements board id)
	local boardsSeen = {}
	for _, mk in hub.functional.markers do
		if mk.attributes and mk.attributes.Board then
			boardsSeen[mk.attributes.Board] = table.find(mk.tags, World.Tags.Leaderboard) ~= nil
		end
	end
	t.ok(boardsSeen.TopIncome and boardsSeen.TotalTames and boardsSeen.Rebirths, "TopIncome, TotalTames, Rebirths mounts")
end)

t.test("contracts: tags, plot attributes and the analytics event exist", function()
	t.eq(World.Tags.LeaderboardMount, "LeaderboardMount")
	t.eq(World.Tags.PlotNestSpot, "PlotNestSpot")
	t.eq(World.Tags.PlotShowcaseSpot, "PlotShowcaseSpot")
	t.eq(World.PlotAttributes.DecorTier, "PlotDecorTier")
	t.eq(World.Tags.GroupBoard, "GroupBoard")
	t.ok(Analytics.Custom.GroupBoardUsed ~= nil and Analytics.Custom.GroupBoardUsed.clientReported == true)
	local v, f = Analytics.parseClientValue("GroupBoardUsed", "0")
	t.eq(v, 0)
	t.ok(f ~= nil)
	local hub = serde.decode("json", fs.readFile("assets/world/layouts/Hub/hub.json"))
	local found = false
	for _, it in hub.functional.interactables do
		if it.name == "GroupBoard" then
			found = table.find(it.tags, World.Tags.GroupBoard) ~= nil
		end
	end
	t.ok(found, "the hub layout has the GroupBoard interactable")
	t.ok(Analytics.Custom.PlotDecorTier ~= nil)
	t.eq(Analytics.Custom.PlotDecorTier.clientReported, false)
end)

return t.finish()
