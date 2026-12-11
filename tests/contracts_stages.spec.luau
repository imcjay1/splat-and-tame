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

t.test("gate costs rise strictly and match appendix A2 exactly", function()
	-- Meadow_03..10 are the 11 Dec pacing retune (see the note in Config/Stages.luau); the rest is appendix A2.
	local meadow = { 0, 250, 700, 2500, 6500, 24000, 42000, 80000, 140000, 210000, 330000, 480000, 680000, 900000,
		1200000, 1500000, 1900000, 2400000, 2900000, 3500000 }
	local function sig2(x: number): number
		local p = 10 ^ (math.floor(math.log10(x)) - 1)
		return math.floor(x / p + 0.5) * p
	end
	local formula = {
		Candy = { 5e6, 5.5e6, 1.20 }, Crystal = { 2.5e8, 2.8e8, 1.205 }, Storm = { 1.2e10, 1.4e10, 1.212 },
	}
	local last = 0
	for _, st in Stages do
		local c = coinsOf(st)
		if st.order > 1 then
			t.ok(c > last, st.id .. " costs more than the stage before")
		end
		last = c
		local want
		if st.island == "Meadow" then
			want = meadow[st.index]
		else
			local f = formula[st.island]
			want = if st.index == 1 then f[1] else sig2(f[2] * f[3] ^ (st.index - 2))
		end
		t.near(c, want, want * 1e-9, st.id .. " cost")
		-- every displayed cost already has 2 significant figures
		if c > 0 then
			t.eq(sig2(c), c, st.id .. " 2 significant figures")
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

t.test("rarity weights follow section 4.1", function()
	for _, st in Stages do
		local tt = (st.index - 1) / 19
		local formula = {
			Common = 60 - 35 * tt, Uncommon = 25 + 5 * tt, Rare = 10 + 12 * tt,
			Epic = if st.index >= 3 then 4 + 10 * tt else nil,
			Legendary = if st.index >= 6 then 0.8 + 3.2 * tt else nil,
		}
		for rid, w in st.rarityWeights do
			t.ok(formula[rid] ~= nil, st.id .. ": " .. rid .. " not allowed yet")
			t.near(w, formula[rid], 1e-4, st.id .. " " .. rid)
		end
	end
end)

t.test("income scale and toughness reach the spec's end values", function()
	t.near(Stages[20].incomeScale, 16.78, 0.01)
	t.near(Stages[80].toughness, 47.2, 0.1) -- "stage 80 needs 47 x base"
	t.near(Stages[80].toughness * rarityById.Legendary.hitsToTame, 282, 1.5) -- "a Legendary needs 282 paint"
	for _, st in Stages do
		t.near(st.incomeScale, Economy.stage.incomeGrowth ^ (st.order - 1), st.incomeScale * 1e-9, st.id)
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
t.test("reachMinutes: rises with order and hits the section 4.4 milestones", function()
	local last = -1
	for _, st in Stages do
		t.ok(st.reachMinutes >= last, st.id .. " reach does not go backwards")
		last = st.reachMinutes
	end
	local milestones = { [2] = 1.2, [3] = 2.8, [5] = 7.3, [7] = 13.7, [10] = 23.5, [15] = 43.6, [20] = 69.5, [21] = 76,
		[40] = 247, [60] = 503, [80] = 957 }
	for order, minutes in milestones do
		-- the tables round to whole minutes
		t.near(Stages[order].reachMinutes, minutes, 0.85, "stage " .. order)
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

-- Puffmeadow (stages 2..20) is checked with each stage's REAL species, because that is what ships and
-- what the 11 Dec retune (Config/Stages.luau header) tuned: the section 4.4 milestones are the target.
-- Islands 2 to 4 are checked with the model weights (every rarity from its local stage), the original
-- appendix A3 reproduction; their real-species gap is pinned separately below.
t.test("pacing on Config reproduces reachMinutes (appendix A3)", function()
	local real: { [number]: number } = {}
	local model: { [number]: number } = {}
	for seed = 1, SEEDS do
		local a, b = simulate(seed, "stages"), simulate(seed, "model")
		for order = 1, 80 do
			t.ok(a[order] ~= nil and b[order] ~= nil, "seed " .. seed .. " never reaches stage " .. order)
			real[order] = (real[order] or 0) + a[order]
			model[order] = (model[order] or 0) + b[order]
		end
	end
	local function minutesAt(order: number): number
		return (if order <= 20 then real[order] else model[order]) / SEEDS / 60
	end
	local worst, worstAt = 0, 0
	for order = 2, 80 do
		local minutes = minutesAt(order)
		local want = Stages[order].reachMinutes
		-- The spec quotes a +-10% seed spread; the port uses a different random stream and the
		-- tables round to whole minutes, so allow 12% or 1.5 minutes.
		local tol = math.max(1.5, 0.12 * want)
		t.near(minutes, want, tol, Stages[order].id .. " reach minutes")
		-- relative error only where whole-minute rounding is small next to the value
		local rel = if want >= 10 then math.abs(minutes - want) / want else 0
		if rel > worst then
			worst, worstAt = rel, order
		end
	end
	-- Totals: finishing each island within 5% of the spec's 69.5 / 247 / 503 / 957 minutes.
	for order, total in { [20] = 69.5, [40] = 247, [60] = 503, [80] = 957 } do
		t.near(minutesAt(order), total, total * 0.05, "total to stage " .. order)
	end
	t.ok(worst < 0.08, string.format("worst stage %d off by %.1f%%", worstAt, worst * 100))
end)

-- Real species vs the model. Before the 11 Dec retune the early game ran slow (stage 5 at 11 min, stage 7
-- at 19, stage 20 at 84) because the model assumes Epics from local stage 3 and Legendaries from 6.
-- Economy added Glimmerhorn to Meadow_03/04, moved Bloomtrunk to Meadow_08 and trimmed the Meadow_03..10
-- gates. The 4 Jan kill gate needs a new player through 6 or 7 gates in one 12-minute session, so the
-- early limits below are tight; islands 2 to 4 still run about 14 percent slow (stage 40 at ~285 vs 247,
-- stage 80 at ~1,020 vs 957), pinned here so it cannot silently grow.
t.test("pacing with the stages' real species meets the first-session targets", function()
	local real = averageReach("stages")
	local model = averageReach("model")
	for order = 2, 80 do
		t.ok(real[order] >= model[order] * 0.95, Stages[order].id .. ": real species should not be faster than the model")
	end
	t.ok(real[5] <= 8, string.format("stage 5 at %.1f min (limit 8, target 7.3)", real[5]))
	t.ok(real[7] <= 15, string.format("stage 7 at %.1f min (limit 15, target 13.7)", real[7]))
	t.ok(real[20] <= 75, string.format("stage 20 at %.1f min (limit 75, target 69.5)", real[20]))
	t.ok(real[40] <= 295, string.format("stage 40 at %.1f min (known gap, target 247)", real[40]))
	t.ok(real[80] <= 1040, string.format("stage 80 at %.1f min (known gap, target 957)", real[80]))
end)

return t.finish()
