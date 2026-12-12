--!strict
-- Config/Stages.luau against docs/world_spec.md section 4 and appendix A1 to A3.
local fs = require("@lune/fs")
local t = require("./lib/t")
local Schema = require("../src/Shared/Config/Schema")
local Stages = require("../src/Shared/Config/Stages") :: { any }
local Creatures = require("../src/Shared/Config/Creatures") :: { any }
local Rarities = require("../src/Shared/Config/Rarities") :: { any }
local Upgrades = require("../src/Shared/Config/Upgrades") :: { any }
local Economy = require("../src/Shared/Config/Economy") :: any
local Eggs = require("../src/Shared/Config/Eggs") :: any
local Islands = require("../src/Shared/Config/Islands") :: { any }
local Costs = require("../src/Shared/Logic/Costs")
local Prng = require("../src/Shared/Logic/Prng")
local PlayerData = require("../src/Shared/Contracts/PlayerData")

local function byId(list: { any }): { [string]: any }
	local m = {}
	for _, v in list do
		m[v.id] = v
	end
	return m
end
local creatureById = byId(Creatures)
local rarityById = byId(Rarities)
local upgradeById = byId(Upgrades)
local ISLANDS = { "Meadow", "Candy", "Crystal", "Storm" }

local function gateOf(st: any, kind: string): any?
	for _, g in st.gate do
		if g.kind == kind then
			return g
		end
	end
	return nil
end
local function coinsOf(st: any): number
	local g = gateOf(st, "Coins")
	return if g then g.amount else 0
end

local function load()
	return {
		Rarities = Rarities, Finishes = require("../src/Shared/Config/Finishes"), Creatures = Creatures,
		Islands = Islands, Upgrades = Upgrades, Eggs = Eggs, Economy = Economy,
		Products = require("../src/Shared/Config/Products"), Stages = Stages,
		Pets = require("../src/Shared/Config/Pets"), Badges = require("../src/Shared/Config/Badges"),
	}
end

t.test("schema passes on the shipped stages", function()
	local errors = Schema.validate(load() :: any)
	if #errors > 0 then
		error(table.concat(errors, "; "))
	end
end)

t.test("80 stages, 20 per island, in unlock order with matching ids", function()
	t.eq(#Stages, 80)
	for i, st in Stages do
		local island = ISLANDS[math.floor((i - 1) / 20) + 1]
		local k = (i - 1) % 20 + 1
		t.eq(st.order, i, st.id)
		t.eq(st.island, island, st.id)
		t.eq(st.index, k, st.id)
		t.eq(st.id, string.format("%s_%02d", island, k))
	end
	t.eq(Stages[1].id, "Meadow_01"); t.eq(Stages[21].id, "Candy_01"); t.eq(Stages[80].id, "Storm_20")
end)

t.test("spiral path: cells and floor heights follow section 3.1", function()
	local cells = {
		{ 2, 4 }, { 1, 4 }, { 0, 4 }, { 0, 3 }, { 0, 2 }, { 0, 1 }, { 0, 0 }, { 1, 0 }, { 2, 0 }, { 3, 0 },
		{ 4, 0 }, { 4, 1 }, { 4, 2 }, { 4, 3 }, { 4, 4 }, { 3, 4 }, { 3, 3 }, { 3, 2 }, { 3, 1 }, { 2, 1 },
	}
	for _, st in Stages do
		local want = cells[st.index]
		t.eq(st.cell.col, want[1], st.id .. " col"); t.eq(st.cell.row, want[2], st.id .. " row")
		local y = if st.index <= 16 then 5 * (st.index - 1) else ({ 90, 100, 110, 125 })[st.index - 16]
		t.eq(st.floorY, y, st.id .. " floorY")
	end
end)

t.test("gate costs: 2 significant figures, rising (a rebirth gate may dip), first-session gates pinned", function()
	-- 12 Dec rework: costs come from tests/lib/pacing_tune.luau (rewards are a fraction of the next gate);
	-- Meadow_02 and Meadow_03 keep the onboarding numbers. A gate that needs a rebirth may cost less than the
	-- gate before it (the rebirth just reset coins); the gate after it is above every gate before.
	local function sig2(x: number): number
		local p = 10 ^ (math.floor(math.log10(x)) - 1)
		return math.floor(x / p + 0.5) * p
	end
	t.eq(coinsOf(Stages[2]), 250); t.eq(coinsOf(Stages[3]), 700)
	local highest = 0
	for _, st in Stages do
		local c = coinsOf(st)
		if st.order > 1 then
			t.ok(c > 0 and sig2(c) == c, st.id .. " 2 significant figures")
			if gateOf(st, "Rebirths") == nil then
				t.ok(c > highest, st.id .. " costs more than every gate before it")
				highest = c
			end
		end
	end
end)

t.test("island gates: index sets and rebirths (A1, 4.5.4)", function()
	local function req(id: string, kind: string): any
		for _, st in Stages do
			if st.id == id then
				return gateOf(st, kind)
			end
		end
		return nil
	end
	t.eq(req("Candy_01", "IndexSpecies").islandId, "Meadow"); t.eq(req("Candy_01", "IndexSpecies").count, 7)
	t.eq(req("Crystal_01", "Rebirths").count, 1); t.eq(req("Crystal_01", "IndexSpecies").islandId, "Candy")
	t.eq(req("Storm_01", "Rebirths").count, 2); t.eq(req("Storm_01", "IndexSpecies").islandId, "Crystal")
	t.eq(req("Meadow_03", "Tames").count, 3)
	t.eq(req("Meadow_16", "Upgrade").level, 6)
	t.eq(req("Storm_16", "Upgrade").level, upgradeById.BlasterRange.maxLevel, "Range 12 is the top level")
	local rebirthStages = 0
	for _, st in Stages do
		if gateOf(st, "Rebirths") then
			rebirthStages += 1
			t.ok(st.order > Economy.rebirth.minHighestStage, st.id .. " needs a rebirth after rebirth opens")
		end
	end
	t.eq(rebirthStages, 2)
end)

t.test("every species and egg id resolves; species stay on their island", function()
	local eggIds = {}
	for _, e in Eggs.Eggs do eggIds[e.id] = true end
	for _, e in Eggs.StageEggs do eggIds[e.id] = true end
	local seen: { [string]: boolean } = {}
	for _, st in Stages do
		for _, cid in st.species do
			local c = creatureById[cid]
			t.ok(c ~= nil, st.id .. ": unknown species " .. cid)
			t.eq(c.island, st.island, st.id .. ": " .. cid)
			t.ok(st.rarityWeights[c.rarity] ~= nil and st.rarityWeights[c.rarity] > 0, st.id .. ": " .. cid .. " can spawn")
			seen[cid] = true
		end
		if st.eggId then
			t.ok(eggIds[st.eggId], st.id .. ": egg " .. st.eggId)
		end
		for _, r in st.firstEntry do
			if r.kind == "Egg" then
				t.ok(eggIds[r.eggId], st.id .. ": reward egg " .. r.eggId)
				t.eq(r.eggId, st.eggId, st.id .. ": the free pod is the altar's egg")
			end
		end
	end
	for _, c in Creatures do
		if c.island ~= nil then
			t.ok(seen[c.id], c.id .. " spawns on some stage")
		end
	end
end)

t.test("new species first appear where the spec says (spotlight stages)", function()
	local firstSeen: { [string]: string } = {}
	for _, st in Stages do
		for _, cid in st.species do
			firstSeen[cid] = firstSeen[cid] or st.id
		end
	end
	local want = {
		Hopsprout = "Meadow_04", Burrowpup = "Meadow_07", Mossloth = "Meadow_09", Pebblit = "Meadow_11",
		Bloomtrunk = "Meadow_08", -- spec 4.2 had Meadow_12; moved earlier for pacing (Economy, 11 Dec)
		Jellybob = "Candy_06", Mallowseal = "Candy_07", Swirlpus = "Candy_11", Sugarsphinx = "Candy_12",
		Glintpip = "Crystal_01", Spiralshell = "Crystal_08", Lanternfin = "Crystal_10", Geodeback = "Crystal_12",
		Zapwing = "Storm_01", Rumblecrab = "Storm_06", Gustfin = "Storm_09", Thunderback = "Storm_12",
	}
	for cid, sid in want do
		t.eq(firstSeen[cid], sid, cid)
	end
	for _, st in Stages do
		if st.spotlight then
			t.eq(firstSeen[st.spotlight], st.id, st.id .. " spotlights a species that is new here")
		end
	end
end)

t.test("palettes: band and odd/even rule, and every palette has a file", function()
	-- Palette files are tools/voxel/palettes/<island>_<area>[b].json (docs/palettes.md). Glassreach and
	-- Thunderhead "b" sub-variants are not made yet (cut order item 1): those fall back to the base file.
	local pendingB = { Crystal = true, Storm = true }
	local dir = "tools/voxel/palettes"
	local haveDir = fs.isDir(dir)
	for _, st in Stages do
		local band = string.sub("ABCDE", math.floor((st.index - 1) / 4) + 1, math.floor((st.index - 1) / 4) + 1)
		local want = st.island .. "_" .. band .. (if st.index % 2 == 0 then "b" else "")
		t.eq(st.palette, want, st.id)
		if haveDir then
			local file = string.lower(st.palette) .. ".json"
			local ok = fs.isFile(dir .. "/" .. file)
			if not ok and pendingB[st.island] and string.sub(st.palette, -1) == "b" then
				ok = fs.isFile(dir .. "/" .. string.lower(string.sub(st.palette, 1, -2)) .. ".json")
			end
			t.ok(ok, st.id .. ": no palette file for " .. st.palette)
		end
	end
	t.ok(haveDir, "tools/voxel/palettes is missing (palette builder's folder)")
end)

t.test("rarity weights follow section 4.1 (Epic from stage 1 on islands 2 to 4)", function()
	for _, st in Stages do
		local tt = (st.index - 1) / 19
		local formula = {
			Common = 60 - 35 * tt, Uncommon = 25 + 5 * tt, Rare = 10 + 12 * tt,
			-- 12 Dec flat-start fix: islands 2 to 4 have Rare and Epic species from their first stage
			Epic = if st.index >= 3 or st.island ~= "Meadow" then 4 + 10 * tt else nil,
			Legendary = if st.index >= 6 then 0.8 + 3.2 * tt else nil,
		}
		for rid, w in st.rarityWeights do
			t.ok(formula[rid] ~= nil, st.id .. ": " .. rid .. " not allowed yet")
			t.near(w, formula[rid], 1e-4, st.id .. " " .. rid)
		end
	end
end)

t.test("income scale (x1.16 a stage, x islandIncomeStep an island) and toughness", function()
	t.near(Stages[20].incomeScale, 16.78, 0.01)
	t.near(Stages[80].toughness, 47.2, 0.1) -- "stage 80 needs 47 x base"
	t.near(Stages[80].toughness * rarityById.Legendary.hitsToTame, 282, 1.5) -- "a Legendary needs 282 paint"
	local step = Economy.stage.islandIncomeStep
	t.ok(step > 1)
	for _, st in Stages do
		local want = Economy.stage.incomeGrowth ^ (st.order - 1) * step ^ (table.find(ISLANDS, st.island) :: number - 1)
		t.near(st.incomeScale, want, st.incomeScale * 1e-9, st.id)
	end
end)

t.test("no flat start: every island's first stages have Rare and Epic species, and a new island's Rare beats the old Epic", function()
	for _, island in { "Candy", "Crystal", "Storm" } do
		for k = 1, 4 do
			local st = Stages[(table.find(ISLANDS, island) :: number - 1) * 20 + k]
			t.ok(st.rarityWeights.Rare ~= nil and st.rarityWeights.Epic ~= nil, st.id .. " has Rare and Epic")
			t.ok(#st.species >= 4, st.id .. " has at least 4 species")
		end
		local first = Stages[(table.find(ISLANDS, island) :: number - 1) * 20 + 1]
		local before = Stages[first.order - 1]
		t.ok(6 * first.incomeScale > 15 * before.incomeScale, first.id .. ": a Rare beats the last island's summit Epic")
		t.ok(15 * first.incomeScale > 40 * before.incomeScale, first.id .. ": an Epic beats the last island's summit Legendary")
	end
end)

t.test("late stages (local 13 to 20) carry a finish bonus that rises", function()
	for _, st in Stages do
		if st.index >= 13 then
			t.ok(st.finishLuck ~= nil and st.finishLuck > 1, st.id)
			local prev = Stages[st.order - 1]
			if st.index > 13 then
				t.ok(st.finishLuck >= prev.finishLuck, st.id .. " never falls")
			end
		else
			t.eq(st.finishLuck, nil, st.id)
		end
	end
end)

t.test("rewards: coins on every stage but Meadow_03, as a rising fraction of the next gate", function()
	local Progress = require("../src/Shared/Logic/Progress")
	local lastFe, lastCh = 0, 0
	for _, st in Stages do
		local fe = 0
		for _, r in st.firstEntry do
			if r.kind == "Coins" then
				t.ok(r.gateFraction ~= nil, st.id .. " gateFraction")
				fe = r.gateFraction
				t.ok(fe >= 0.15 - 1e-9 and fe <= 0.35, st.id .. " first entry 15 to 35 percent")
				t.ok(fe >= lastFe, st.id .. " first-entry fraction never falls")
				lastFe = fe
			end
		end
		t.ok(fe > 0 or st.id == "Meadow_03", st.id .. " pays first-entry coins")
		local ch = Progress.chestFraction(st.order, #Stages, Economy)
		t.ok(ch >= 0.30 - 1e-9 and ch <= 0.60 and ch >= lastCh, st.id .. " chest 30 to 60 percent, rising")
		lastCh = ch
		-- the audit's inversion: Meadow_04's chest paid 207% of the next gate, Storm_02's 5%
		local next = Progress.nextGateCoins(Stages, st.order, Economy)
		t.ok(Progress.chestCoins(st, Stages, Economy) <= math.max(0.6 * next, Economy.chest.min), st.id .. " chest below 60% of the next gate")
	end
end)

t.test("rewards: from stage 31 something that is not coins is at most 2 stages away", function()
	local Progress = require("../src/Shared/Logic/Progress")
	for order = 30, #Stages - 1 do
		local nxt = Progress.nextRewards(Stages, order, 1)[1]
		t.ok(nxt ~= nil and nxt.stagesAway <= 2, Stages[order].id .. ": next non-coin reward " .. (if nxt then nxt.stageId else "none"))
	end
	-- and the island stage-1 altars give their pod on entry
	for _, id in { "Candy_01", "Crystal_01", "Storm_01" } do
		local found = false
		for _, r in Stages[(table.find(ISLANDS, string.split(id, "_")[1]) :: number - 1) * 20 + 1].firstEntry do
			if r.kind == "Egg" then found = true end
		end
		t.ok(found, id .. " free pod")
	end
end)

t.test("pet slots on stages 3, 8, 15, 21, 30 and Alphas on 10 and 20", function()
	local slots, alphas = {}, {}
	for _, st in Stages do
		for _, r in st.firstEntry do
			if r.kind == "PetSlot" then
				table.insert(slots, st.order)
			elseif r.kind == "Alpha" then
				table.insert(alphas, st.id .. ":" .. r.creatureId)
			end
		end
	end
	t.eq(table.concat(slots, ","), "3,8,15,21,30")
	t.eq(table.concat(alphas, ","), "Meadow_10:Glimmerhorn,Meadow_20:Bloomtrunk,Candy_10:Taffycat,Candy_20:Sugarsphinx,"
		.. "Crystal_10:Glacier,Crystal_20:Tundrabell,Storm_10:Thunderpaw,Storm_20:Stormmane")
end)

t.test("stage eggs: one per outpost 5/10/15/20, priced at 0.4 x gate", function()
	local stageById = byId(Stages)
	t.eq(#Eggs.StageEggs, 16)
	for _, e in Eggs.StageEggs do
		local st = stageById[e.stageId]
		t.ok(st.index % 5 == 0, e.id .. " sits on stage 5, 10, 15 or 20")
		t.eq(st.eggId, e.id)
		t.near(e.price, 0.4 * coinsOf(st), 0.4 * coinsOf(st) * 0.05, e.id)
		t.eq(e.luckBonus, if st.index == 20 then 1.5 else 1, e.id)
	end
	t.eq(stageById.Candy_01.eggId, "CandyPod"); t.eq(stageById.Meadow_01.eggId, nil)
end)

t.test("PlayerData's island first-stage orders match Config.Stages", function()
	for _, st in Stages do
		if st.index == 1 then
			t.eq(PlayerData.ISLAND_FIRST_ORDER[st.island], st.order, st.island)
		end
	end
	t.eq(PlayerData.FIRST_STAGE, Stages[1].id)
end)

------------------------------------------------------------------------------------------- pacing
-- Spec milestones (section 4.4) for the reachMinutes column itself.
-- 12 Dec retune targets (tests/lib/pacing_tune.luau): islands 1 to 3 end within 5% of the spec (69.5, 247,
-- 503); island gaps stay at or under about 12 minutes on islands 2 and 3 and about 15 on Thunderhead. The spec's
-- 957 for Thunderhead needed 20 to 27-minute gates, so Thunderhead ends earlier (about 770) by design.
local ISLAND_END = { Meadow = { 69.5, 0.05 }, Candy = { 247, 0.05 }, Crystal = { 503, 0.05 } }
local MAX_GAP = { Meadow = 7, Candy = 12, Crystal = 14, Storm = 17 }

t.test("reachMinutes: rises with order and hits the first-session milestones", function()
	local last = -1
	for _, st in Stages do
		t.ok(st.reachMinutes >= last, st.id .. " reach does not go backwards")
		last = st.reachMinutes
	end
	for order, minutes in { [2] = 1.2, [3] = 2.8, [5] = 7.3, [7] = 13.7, [10] = 23.5, [15] = 43.6, [20] = 69.5 } do
		t.near(Stages[order].reachMinutes, minutes, math.max(1, 0.08 * minutes), "stage " .. order)
	end
end)

local Pacing = require("./lib/pacing")
local SEEDS = Pacing.SEEDS
local function simulate(seed: number, weights: Pacing.Mode): { [number]: number }
	return Pacing.simulate(Stages, seed, weights)
end
local function averageReach(weights: Pacing.Mode): { [number]: number }
	return Pacing.averageReach(Stages, weights)
end

t.test("pacing on Config reproduces reachMinutes, island ends and the gap caps", function()
	local reach = averageReach("stages")
	for order = 2, 80 do
		local want = Stages[order].reachMinutes
		t.near(reach[order], want, math.max(1.5, 0.05 * want), Stages[order].id .. " reach minutes")
	end
	for _, row in Pacing.islandSummary(Stages, reach) do
		local e = ISLAND_END[row.island]
		if e then
			t.near(row.endMinutes, e[1], e[1] * e[2], row.island .. " ends within 5% of the spec")
		end
		t.ok(row.maxGap <= MAX_GAP[row.island], string.format("%s: longest gate %.1f min at %s (cap %d)", row.island, row.maxGap, row.maxGapAt, MAX_GAP[row.island]))
	end
	t.ok(reach[80] < 957, "Thunderhead ends before the spec's 957 (gap caps)")
	t.ok(reach[5] <= 8, string.format("stage 5 at %.1f min (limit 8, target 7.3)", reach[5]))
	t.ok(reach[7] <= 15, string.format("stage 7 at %.1f min (limit 15, target 13.7)", reach[7]))
end)

t.test("income never goes flat after an island gate (pen income at entry rises every stage)", function()
	for seed = 1, 3 do
		local st = Pacing.newState(seed, "stages")
		Pacing.arrivalRewards(st, Stages)
		local last = 0
		while st.s < #Stages do
			t.ok(Pacing.runToNext(st, Stages), "seed " .. seed .. " stuck at " .. st.s)
			local sum = 0
			for _, v in st.pen do sum += v end
			if Stages[st.s].index <= 6 and Stages[st.s].island ~= "Meadow" then
				t.ok(sum > last, string.format("seed %d %s: pen %.3g after %.3g", seed, Stages[st.s].id, sum, last))
			end
			last = sum
			Pacing.arrivalRewards(st, Stages)
		end
	end
end)

t.test("rebirths: Glassreach and Thunderhead rebirths happen in their gap, endgame rebirths repeat", function()
	local r = Pacing.run(Stages, 1, 6)
	t.eq(#r.rebirthAt, 2 + 6)
	t.ok(r.rebirthAt[1] > r.arrive[40] and r.rebirthAt[1] < r.arrive[41], "rebirth 1 between Candy_20 and Crystal_01")
	t.ok(r.rebirthAt[2] > r.arrive[60] and r.rebirthAt[2] < r.arrive[61], "rebirth 2 between Crystal_20 and Storm_01")
	t.eq(#r.endgame, 6)
	for i, m in r.endgame do
		t.ok(m > 5 and m < 90, string.format("endgame rebirth %d takes %.1f min", i, m))
	end
end)

return t.finish()
