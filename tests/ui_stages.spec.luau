--!strict
local t = require("./lib/t")
local SM = require("../src/Client/UI/StageModel")
local PV = require("../src/Client/UI/PetView")
local L = require("../src/Client/UI/Layout")
local Copy = require("../src/Client/UI/Copy")
local Format = require("../src/Client/UI/Format")
local StageList = require("../src/Shared/Config/Stages")
local Creatures = require("../src/Shared/Config/Creatures")
local Rarities = require("../src/Shared/Config/Rarities")

local idx = SM.index(StageList :: any)
local rarityById: any = {}
for _, r in Rarities :: any do
	rarityById[r.id] = r
end
local gctx: any = { creatures = Creatures, rarityById = rarityById }

local function state(over: any?): any
	local s: any = { stages = { Meadow_01 = true }, stageVisited = { Meadow_01 = true }, stats = { tames = 0 }, upgrades = {}, index = {}, rebirths = 0 }
	for k, v in over or {} do
		s[k] = v
	end
	return s
end

---------------------------------------------------------------- stage model
t.test("stages: index covers 80 stages, 20 per island, in order", function()
	t.eq(#idx.list, 80)
	t.eq(idx.byOrder[1].id, "Meadow_01")
	local n = 0
	for _, list in idx.byIsland do
		t.eq(#list, 20)
		n += 1
	end
	t.eq(n, 4)
end)

t.test("stages: nextLocked and gateView follow the unlock chain", function()
	local s = state()
	t.eq(SM.nextLocked(s, idx).id, "Meadow_02")
	local g = SM.gateView(s, idx.byId.Meadow_02, 100, gctx)
	t.eq(g.cost, 640)
	t.ok(not g.affordable)
	t.ok(not g.ready)
	g = SM.gateView(s, idx.byId.Meadow_02, 640, gctx)
	t.ok(g.affordable)
	t.ok(g.ready)
	-- stage 3 also wants 3 tames
	s.stages.Meadow_02 = true
	local g3 = SM.gateView(s, idx.byId.Meadow_03, 5000, gctx)
	t.ok(g3.affordable)
	t.ok(not g3.ready, "tames missing")
	s.stats.tames = 3
	t.ok(SM.gateView(s, idx.byId.Meadow_03, 5000, gctx).ready)
end)

t.test("stages: coinRatio clamps", function()
	t.near(SM.coinRatio(50, 100), 0.5, 1e-9)
	t.near(SM.coinRatio(500, 100), 1, 1e-9)
	t.near(SM.coinRatio(0, 0), 1, 1e-9)
end)

t.test("stages: pips mark current, visited, open, next and locked", function()
	local s = state({ stages = { Meadow_01 = true, Meadow_02 = true }, stageVisited = { Meadow_01 = true } })
	local pips = SM.pips(s, idx, "Meadow", "Meadow_01")
	t.eq(#pips, 20)
	t.eq(pips[1].state, "current")
	t.eq(pips[2].state, "open")
	t.eq(pips[3].state, "next")
	t.eq(pips[4].state, "locked")
	pips = SM.pips(s, idx, "Meadow", nil)
	t.eq(pips[1].state, "visited")
end)

t.test("stages: continue goes to the highest visited stage", function()
	local fresh = state({ stageVisited = {} })
	t.eq((SM.continueTarget(fresh, idx)).id, "Meadow_01")
	local s = state({ stages = { Meadow_01 = true, Meadow_02 = true, Meadow_03 = true }, stageVisited = { Meadow_01 = true, Meadow_02 = true } })
	local target, ahead = SM.continueTarget(s, idx)
	t.eq(target.id, "Meadow_02")
	t.ok(ahead)
end)

t.test("stages: map grid keeps touch targets and fits the width", function()
	for _, w in { 330, 358, 520, 700, 1100 } do
		local g = SM.mapGrid(w, 56, 20)
		t.ok(g.width <= w, "fits " .. w)
		t.eq(g.cols * g.rows >= 20, true)
		t.ok(g.node >= 56 or g.cols == 4, "node size at " .. w)
	end
	t.eq(SM.mapGrid(1100, 56, 20).cols, 10)
	t.eq(SM.mapGrid(358, 56, 20).cols, 5)
end)

t.test("stages: nodes run in a serpentine so neighbours touch", function()
	local g = SM.mapGrid(358, 56, 20)
	local x5, y5 = SM.nodePos(5, g)
	local x6, y6 = SM.nodePos(6, g)
	t.eq(x5, x6)
	t.eq(y6 - y5, g.node + g.gap)
	local x1, y1 = SM.nodePos(1, g)
	t.eq(x1, 0)
	t.eq(y1, 0)
end)

t.test("stages: node actions and cost text", function()
	local s = state({ stages = { Meadow_01 = true, Meadow_02 = true } })
	t.eq(SM.nodeAction(s, "Meadow_01", "Meadow_01"), "here")
	t.eq(SM.nodeAction(s, "Meadow_01", nil), "travel")
	t.eq(SM.nodeAction(s, "Meadow_02", "Meadow_01"), "walk")
	t.eq(SM.nodeAction(s, "Meadow_03", "Meadow_01"), "locked")
	t.eq(SM.costText(1200, Format.coins), Format.coins(1200))
	t.eq(Format.coins(1200), "1.2K")
end)

---------------------------------------------------------------- pet view
local cfg: any = {
	maxLevel = 10, xpBase = 100, xpStep = 50, levelBonus = 0.1, slotsMax = 5, passSlots = 2, passProductId = "PetSlots",
	traitBase = { Common = 1, Rare = 3 }, finishMultiplier = { None = 1, Gold = 2 },
	traits = { "Paint", "Coins" }, caps = { Paint = 1, Coins = 0.5 },
}

t.test("pets: level from xp and trait value", function()
	local lv = PV.level(0, cfg)
	t.eq(lv.level, 1)
	t.near(lv.ratio, 0, 1e-9)
	lv = PV.level(150, cfg) -- level 1 needs 150
	t.eq(lv.level, 2)
	t.eq(PV.level(1e9, cfg).max, true)
	t.near(PV.traitValue("Rare", "Gold", 3, cfg), 3 * 2 * 1.2, 1e-9)
end)

t.test("pets: slots show the stage or the pass that opens them", function()
	local s: any = { pets = { equipped = { "a" }, slots = 2 }, passes = {} }
	local slots = PV.slots(s, cfg, StageList :: any)
	t.eq(#slots, 7)
	t.eq(slots[1].status, "equipped")
	t.eq(slots[2].status, "empty")
	t.eq(slots[3].status, "locked")
	t.eq(slots[3].unlock, "stage")
	t.eq(slots[6].unlock, "pass")
	t.eq(PV.openSlots(slots), 2)
	local copy = Copy.pets
	local label = PV.slotLabel(slots[3], copy :: any)
	t.ok(string.find(label, "Stage") ~= nil, label)
	t.eq(PV.slotLabel(slots[6], copy :: any), copy.slotPass)
	s.passes.PetSlots = true
	t.eq(PV.openSlots(PV.slots(s, cfg, StageList :: any)), 4)
end)

t.test("pets: buffs list every trait with caps", function()
	local b = PV.buffs({ Paint = 1 }, cfg)
	t.eq(#b, 2)
	t.ok(b[1].atCap)
	t.ok(not b[2].atCap)
end)

---------------------------------------------------------------- layout
t.test("stage strip fits and never overlaps other HUD blocks with six side buttons", function()
	local views = { { 390, 844, true }, { 844, 390, true }, { 640, 360, true }, { 820, 1180, true }, { 1180, 820, true }, { 1280, 720, false }, { 667, 375, true }, { 1920, 1080, false } }
	for _, v in views do
		local info = L.compute(v[1], v[2], v[3], { top = 0, left = 0, bottom = 0, right = 0 })
		local hud = L.hud(info, 6)
		local name = tostring(v[1]) .. "x" .. tostring(v[2])
		local blocks: any = { coins = hud.coins, goal = hud.goal, flock = hud.flock, pen = hud.pen, strip = hud.strip, side = hud.side, toasts = hud.toasts, paint = hud.paint }
		local names = { "coins", "goal", "flock", "pen", "strip", "side", "toasts", "paint" }
		for _, n in names do
			t.ok(L.inside(blocks[n], info.viewW, info.viewH, info.margin), name .. ": " .. n .. " off screen")
			if v[3] then
				t.ok(not L.overlaps(blocks[n], hud.fireZone), name .. ": " .. n .. " in fire zone")
			end
		end
		for i = 1, #names do
			for j = i + 1, #names do
				local shared = hud.compact and ((names[i] == "goal" and names[j] == "toasts") or (names[i] == "toasts" and names[j] == "goal"))
				t.ok(shared or not L.overlaps(blocks[names[i]], blocks[names[j]]), name .. ": " .. names[i] .. " overlaps " .. names[j])
			end
		end
		t.ok(hud.strip.h >= 56 / info.scale * 0.5, name .. " strip tall enough to read")
		t.ok(hud.sideRows * hud.sideCols >= 6, name .. " holds 6 buttons")
	end
end)

---------------------------------------------------------------- copy lint
local function walk(v: any, path: string, out: { { string } })
	if type(v) == "string" then
		table.insert(out, { path, v })
	elseif type(v) == "table" then
		for k, x in v do
			walk(x, path .. "." .. tostring(k), out)
		end
	end
end

t.test("copy: stage, pet and alpha strings are plain ASCII with no emoji and no bot", function()
	local all: { { string } } = {}
	walk(Copy.stage, "stage", all)
	walk(Copy.pets, "pets", all)
	walk(Copy.alpha, "alpha", all)
	walk(Copy.offerKickers, "offerKickers", all)
	walk(Copy.goals, "goals", all)
	walk(Copy.toasts, "toasts", all)
	walk(Copy.prompts, "prompts", all)
	for _, e in all do
		t.ok(not string.find(e[2], "[\128-\255]"), e[1] .. " is not ASCII")
		t.ok(not string.find(string.lower(e[2]), "bot%f[%W]"), e[1] .. " mentions bot")
	end
	t.eq(Copy.prompts.gate.action, "Open gate")
	t.eq(Copy.prompts.chest.object, "Paint Chest")
end)

return t.finish()
