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
	-- pass 4 (design section 1): Clover Steps 640, Mushroom Hollow 1,900 (the onboarding copy quotes them)
	t.eq(coinsOf(Stages[2]), 640); t.eq(coinsOf(Stages[3]), 1900)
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
		Bloomtrunk = "Meadow_11", -- pass 4: no Legendary on Puffmeadow's first ten stages (design section 2)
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

t.test("rarity weights are the island band's row (pass 4 design section 2), for the rarities on the stage", function()
	local Tables = require("../src/Shared/Config/RarityTables") :: any
	local Rolls = require("../src/Shared/Logic/Rolls")
	for _, st in Stages do
		local band = Tables.bands[st.island][math.floor((st.index - 1) / 5) + 1]
		local want = Rolls.stageWeights(Tables, Creatures, st)
		local n = 0
		for rid, w in st.rarityWeights do
			t.eq(w, band.weights[rid], st.id .. " " .. rid)
			t.eq(want[rid], w, st.id .. " " .. rid .. " (Rolls.stageWeights)")
			n += 1
		end
		for _ in want do n -= 1 end
		t.eq(n, 0, st.id .. " lists exactly the rarities it has species for")
		-- every rarity the band can give has a species here, so the band's odds are the stage's odds
		if st.order > 4 then
			for rid, w in band.weights do
				t.ok(w == 0 or st.rarityWeights[rid] ~= nil, st.id .. " has no " .. rid .. " species")
			end
		end
	end
	-- the rule Cameron asked for: nothing Epic before Meadow_06, nothing Legendary before Meadow_11
	for k = 1, 5 do t.eq(Stages[k].rarityWeights.Epic, nil, Stages[k].id) end
	for k = 1, 10 do t.eq(Stages[k].rarityWeights.Legendary, nil, Stages[k].id) end
end)

t.test("income scale (x1.16 a stage, x islandIncomeStep an island) and toughness (Config.Rebalance)", function()
	local Rebalance = require("../src/Shared/Config/Rebalance") :: any
	t.near(Stages[20].incomeScale, 16.78, 0.01)
	t.eq(Stages[1].toughness, 1)
	for i, g in Rebalance.gates do
		t.eq(Stages[i + 1].toughness, g.toughness, g.stageId)
		t.ok(Stages[i + 1].toughness > Stages[i].toughness, g.stageId .. " is tougher than the stage before")
	end
	t.near(Stages[10].toughness, 12.1, 0.05); t.near(Stages[20].toughness, 95.1, 0.05); t.near(Stages[80].toughness, 12140, 1)
	local step = Economy.stage.islandIncomeStep
	t.ok(step > 1)
	for _, st in Stages do
		local want = Economy.stage.incomeGrowth ^ (st.order - 1) * step ^ (table.find(ISLANDS, st.island) :: number - 1)
		t.near(st.incomeScale, want, st.incomeScale * 1e-9, st.id)
	end
end)

t.test("player level gates: every island gate and every 5th stage, exactly as Config.Rebalance asks", function()
	local Rebalance = require("../src/Shared/Config/Rebalance") :: any
	local last = 0
	for i, g in Rebalance.gates do
		local st = Stages[i + 1]
		local req = gateOf(st, "PlayerLevel")
		t.eq(if req then req.level else nil, g.playerLevel, st.id)
		t.eq(req ~= nil, st.index == 1 or st.index % 5 == 0, st.id)
		if req then
			t.ok(req.level >= last, st.id .. " level never falls")
			last = req.level
		end
	end
	-- pass 9: never above PlayerData.seedLevel (what a migrated old save at that stage holds)
	t.eq(gateOf(Stages[21], "PlayerLevel").level, 12); t.eq(gateOf(Stages[80], "PlayerLevel").level, 45)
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
				t.ok(fe >= 0.10 - 1e-9 and fe <= 0.15 + 1e-9, st.id .. " first entry 10 to 15 percent (pass 4)")
				t.ok(fe >= lastFe, st.id .. " first-entry fraction never falls")
				lastFe = fe
			end
		end
		t.ok(fe > 0 or st.id == "Meadow_03", st.id .. " pays first-entry coins")
		local ch = Progress.chestFraction(st.order, #Stages, Economy)
		t.ok(ch >= 0.15 - 1e-9 and ch <= 0.20 + 1e-9 and ch >= lastCh, st.id .. " chest 15 to 20 percent, rising (pass 4)")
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

t.test("stage eggs: one per outpost 5/10/15/20, priced at priceGateFraction x gate", function()
	local frac = Eggs.StageShop.priceGateFraction
	local stageById = byId(Stages)
	t.eq(#Eggs.StageEggs, 16)
	for _, e in Eggs.StageEggs do
		local st = stageById[e.stageId]
		t.ok(st.index % 5 == 0, e.id .. " sits on stage 5, 10, 15 or 20")
		t.eq(st.eggId, e.id)
		t.near(e.price, frac * coinsOf(st), frac * coinsOf(st) * 0.05, e.id)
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
-- Pass 4 (docs/pass4_design.md section 9): the targets are Config.Rebalance.gates[].reachMinutes, the design's
-- minutes of play to first entry for a typical free player. Gate coins are tuned by tests/lib/pacing_tune.luau so
-- the in-repo model (tests/lib/pacing.luau, real Config and Logic) lands on them; Stage.reachMinutes records what
-- the model gives. The contract: within 15% of the design everywhere.
local Rebalance = require("../src/Shared/Config/Rebalance") :: any
local Pacing = require("./lib/pacing")

t.test("reachMinutes: rises with order and stays within 15% of the design's targets", function()
	local last = -1
	for _, st in Stages do
		t.ok(st.reachMinutes >= last, st.id .. " reach does not go backwards")
		last = st.reachMinutes
	end
	for i, g in Rebalance.gates do
		local got = Stages[i + 1].reachMinutes
		t.near(got, g.reachMinutes, math.max(0.5, 0.15 * g.reachMinutes), g.stageId)
	end
	-- the first session, as the pass 9 plan reads (Config.Rebalance.pass9.timeTargets, docs/economy9.md)
	for order, minutes in { [2] = 2.2, [3] = 4.7, [4] = 7.1, [5] = 9.6, [6] = 14.1, [10] = 34, [20] = 68, [21] = 76 } do
		t.near(Stages[order].reachMinutes, minutes, math.max(0.5, 0.08 * minutes), "stage " .. order)
	end
end)

local reachTypical = Pacing.averageReach(Stages, Pacing.TYPICAL)

t.test("pacing on Config reproduces reachMinutes and the design targets (typical player)", function()
	for order = 2, 80 do
		local want = Stages[order].reachMinutes
		-- Set 3 (21 Dec): 15 more species on Puffmeadow pay first-catch coins and XP, so its middle stages come up to 12% sooner
		-- 23 Dec: pets hit about 1.8x as often as they did, which brings the middle stages about 5% sooner (0.05 -> 0.1)
		-- past Glassreach a single tame early on moves the seeds' paths, so the tolerance widens (pass 9)
		t.near(reachTypical[order], want, math.max(1.5, (if order <= 25 then 0.13 else 0.1) * want), Stages[order].id .. " reach minutes")
		local target = Rebalance.gates[order - 1].reachMinutes
		t.near(reachTypical[order], target, math.max(1, 0.15 * target), Stages[order].id .. " against the design target")
	end
	-- no gate is a wall: the longest wait inside an island stays near the design's own longest step
	local MAX_GAP = { Meadow = 9, Candy = 20, Crystal = 45, Storm = 90 } -- pass 9 length: 26 to 28 h to Storm_20
	for _, row in Pacing.islandSummary(Stages, reachTypical) do
		local firstOrder = (table.find(ISLANDS, row.island) :: number - 1) * 20 + 1
		local inside = 0
		for order = firstOrder + 1, firstOrder + 19 do
			inside = math.max(inside, reachTypical[order] - reachTypical[order - 1])
		end
		t.ok(inside <= MAX_GAP[row.island], string.format("%s: longest gate %.1f min (cap %d)", row.island, inside, MAX_GAP[row.island]))
	end
	-- pass 9 (docs/economy9.md): the design review's 15-minute gate cap to Candy_10 and the 1.07 growth after it
	-- coordinator, 14 Dec: keep the first two hours, restore the whole game to 25 to 30 hours to Storm_20
	t.ok(reachTypical[80] / 60 >= 24 and reachTypical[80] / 60 <= 30, string.format("Storm_20 at %.1f hours (24 to 30)", reachTypical[80] / 60))
end)

t.test("pacing: every seed finishes, level gates never stop a typical player, the level curve is the design's", function()
	for seed = 1, 3 do
		local st = Pacing.run(Stages, seed, Pacing.TYPICAL)
		t.eq(st.s, 80, "seed " .. seed .. " stopped at " .. st.s .. " on " .. tostring(st.stuckOn))
		for _, stage in Stages do
			local req = gateOf(stage, "PlayerLevel")
			if req then
				t.ok(st.arriveLevel[stage.order] >= req.level, stage.id)
				-- 80% of the level held: playing normally never notices the gate
				t.ok(st.arriveLevel[stage.order] >= req.level + 1 or stage.order <= 5, stage.id .. " has headroom")
			end
		end
		-- pass 9 curve (xpBase 30, exponent 1.5): level 3 at about 2 minutes, 10 at about 19, 20 at 1.2 hours,
		-- 50 at about 8 hours (a level-up every 3 to 6 minutes through the first hour)
		t.ok(st.levelAt[3] / 60 <= 4, "level 3 by 4 minutes")
		t.near(st.levelAt[10] / 60, 16, 5); t.near(st.levelAt[20] / 3600, 1.25, 0.4); t.near(st.levelAt[50] / 3600, 8.2, 2)
	end
end)

t.test("difficulty: seconds of sustained fire to tame sit in the design's ranges on every island band", function()
	local st = Pacing.run(Stages, 1, Pacing.TYPICAL)
	local function median(key: string): number?
		local list = st.ttk[key]
		if list == nil or #list < 5 then
			return nil
		end
		table.sort(list)
		return list[math.floor(#list / 2) + 1]
	end
	-- design section 1: a Common is a 2 to 3 s burst, a Rare 6 to 14 s, an Epic 15 to 28 s, a Legendary 35 to 60 s
	-- (a third either side here: the model's player is not the sim's to the decimal)
	-- pass 9: faster levels (more skill points) put early Commons near 1.2 s, so Common's floor is 1.0
	local RANGE = { Common = { 1.0, 5.5 }, Uncommon = { 1.8, 10 }, Rare = { 4.5, 23 }, Epic = { 10, 42 }, Legendary = { 20, 80 } }
	local seen = 0
	for _, island in ISLANDS do
		for band = 1, 4 do
			for rarity, range in RANGE do
				local m = median(island .. ":" .. band .. ":" .. rarity)
				if m then
					seen += 1
					t.ok(m >= range[1] and m <= range[2], string.format("%s band %d %s: %.1f s", island, band, rarity, m))
				end
			end
		end
	end
	t.ok(seen >= 60, "bands measured: " .. seen)
	-- and it was "really easy": a Meadow_01 Common is no longer one shot
	t.ok((median("Meadow:1:Common") :: number) >= 1.2)
end)

t.test("an engaged player is faster through the first session and never slower than 1.4 x the typical clock", function()
	local reachEngaged = Pacing.averageReach(Stages, Pacing.ENGAGED)
	for _, order in { 2, 3, 6, 8, 11 } do
		t.ok(reachEngaged[order] < reachTypical[order], Stages[order].id .. " engaged is faster early")
	end
	-- later the once-a-day player leans on away earnings and the streak (per minute played); the engaged player
	-- plays 4 times as long a day and still finishes in a fraction of the calendar days
	for order = 12, 80 do
		t.ok(reachEngaged[order] <= reachTypical[order] * 1.4, Stages[order].id)
	end
end)

t.test("income never goes flat after an island gate (pen income at entry rises every stage)", function()
	for seed = 1, 3 do
		local st = Pacing.newState(seed, Pacing.TYPICAL)
		Pacing.arrivalRewards(st, Stages)
		local last = 0
		while st.s < #Stages do
			t.ok(Pacing.runToNext(st, Stages), "seed " .. seed .. " stuck at " .. st.s)
			local income = Pacing.income(st, Stages)
			if Stages[st.s].index <= 6 and Stages[st.s].island ~= "Meadow" then
				t.ok(income > last, string.format("seed %d %s: income %.3g after %.3g", seed, Stages[st.s].id, income, last))
			end
			last = income
			Pacing.arrivalRewards(st, Stages)
		end
	end
end)

t.test("rebirths: the first at hour 2 to 3 on Sugar Shelf, the Thunderhead one in its gap, endgame rebirths repeat", function()
	local st = Pacing.run(Stages, 1, Pacing.TYPICAL)
	t.eq(#st.rebirthAt, 2)
	-- pass 9: rebirth 1 opens at Economy.rebirth.minHighestStage (Candy_16) and is taken at once
	t.ok(st.rebirthAt[1] > st.arrive[Economy.rebirth.minHighestStage] and st.rebirthAt[1] < st.arrive[41], "rebirth 1 on Sugar Shelf")
	t.ok(st.rebirthAt[1] >= 2 * 3600 and st.rebirthAt[1] <= 3 * 3600, "rebirth 1 at hour 2 to 3")
	t.ok(st.rebirthAt[2] > st.arrive[60] and st.rebirthAt[2] < st.arrive[61], "rebirth 2 between Crystal_20 and Storm_01")
	t.ok(st.arrive[61] - st.rebirthAt[2] >= 10 * 60, "rebirth 2 comes well before the Thunderhead gate")
	-- stands survive a rebirth (design 9.4)
	t.ok(st.stand.PaintStrength > 50 and st.stand.FireRate > 6)
	Pacing.arrivalRewards(st, Stages)
	local endgame = Pacing.runEndgame(st, Stages, 4)
	t.eq(#endgame, 4)
	for i, m in endgame do
		t.ok(m > 4 and m < 240, string.format("endgame rebirth %d takes %.1f min", i, m))
	end
end)

return t.finish()
