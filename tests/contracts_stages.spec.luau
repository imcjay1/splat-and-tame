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
	local meadow = { 0, 250, 1200, 4500, 11000, 35000, 60000, 100000, 160000, 230000, 330000, 480000, 680000, 900000,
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
		Hopsprout = "Meadow_04", Burrowpup = "Meadow_07", Mossloth = "Meadow_09", Pebblit = "Meadow_11", Bloomtrunk = "Meadow_12",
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

-- Luau port of the appendix A3 model, fed from Config (gate costs, rebirth gates, upgrades, rarity
-- hits, base incomes, income scale and toughness) so a tuning change that breaks the pacing shows up
-- here. Real Logic.Costs is used for upgrade and rebirth costs.
--
-- Weights: the A3 model rolls the section 4.1 formula with every rarity present (Epic from local
-- stage 3, Legendary from 6), ignoring which species a stage actually has. "model" reproduces that;
-- "stages" uses each Stage.rarityWeights, i.e. only rarities with a species on the stage.
local UPGRADE_FOR = { Range = "BlasterRange", Fire = "FireRate", Paint = "PaintStrength", Pen = "PenSpace" }
local RANKED = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }

local function baseIncome(): { [string]: number }
	local m = {}
	for _, c in Creatures do
		m[c.rarity] = c.incomePerSecond
	end
	return m
end

local function modelWeights(st: any): { [string]: number }
	local k = st.index
	local tt = (k - 1) / 19
	return {
		Common = 60 - 35 * tt, Uncommon = 25 + 5 * tt, Rare = 10 + 12 * tt,
		Epic = if k >= 3 then 4 + 10 * tt else 0, Legendary = if k >= 6 then 0.8 + 3.2 * tt else 0,
	}
end

local function simulate(seed: number, weights: "model" | "stages"): { [number]: number }
	local rng = Prng.new(seed)
	local LAD = baseIncome()
	local coins, pen, s, tm, reb = 0, {} :: { number }, 1, 0, 0
	local level: { [string]: number } = { Range = 1, Fire = 1, Paint = 1, Pen = 1 }
	local arrive: { [number]: number } = { [1] = 0 }
	local function val(u: string): number
		return Costs.upgradeValue(upgradeById[UPGRADE_FOR[u]], level[u])
	end
	local horizon = 2000 * 60
	while s < 80 and tm < horizon do
		local st = Stages[s]
		local w: { [string]: number } = if weights == "model" then modelWeights(st) else st.rarityWeights
		local total = 0
		for _, r in RANKED do
			total += w[r] or 0
		end
		local best = 1
		for _ = 1, 4 do -- best of 4 visible creatures
			local x = rng() * total
			for i, r in RANKED do
				x -= w[r] or 0
				if x <= 0 and (w[r] or 0) > 0 then
					best = math.max(best, i)
					break
				end
			end
		end
		local r = RANKED[best]
		local petPaint = 1 + (if s >= 3 then 0.25 else 0) + (if s >= 25 then 0.25 else 0)
		local shots = math.ceil(rarityById[r].hitsToTame * st.toughness / (val("Paint") * petPaint))
		local dt = (5 + shots / val("Fire") / 0.75 + (if r ~= "Common" then 2 else 0)) / 0.7
		local mult = Costs.rebirthMultiplier(Economy, reb) * (1 + (if s >= 8 then 0.15 else 0))
		local cap = math.floor(val("Pen"))
		local v = LAD[r] * st.incomeScale
		local sum = 0
		for _, p in pen do
			sum += p
		end
		coins += sum * mult * dt
		tm += dt
		if #pen < cap then
			table.insert(pen, v)
		else
			local m = pen[1]
			if v > m then
				table.remove(pen, 1); table.insert(pen, v); coins += m * 30 * mult -- release weakest
			else
				coins += v * 30 * mult
			end
		end
		table.sort(pen)
		while true do
			local nxt = Stages[s + 1]
			local rg = gateOf(nxt, "Rebirths")
			local need = if rg then rg.count else 0
			local target
			if reb < need then
				local rc = Costs.rebirthCost(Economy, reb)
				if coins >= rc then
					coins = 0
					for u in level do
						level[u] = 1
					end
					reb += 1
					continue
				end
				target = rc
			else
				local gc = coinsOf(nxt)
				if coins >= gc then
					coins -= gc; s += 1; arrive[s] = tm
					break
				end
				target = gc
			end
			local bestCost, bestU = math.huge, nil
			for _, u in { "Fire", "Paint", "Pen", "Range" } do
				local c = Costs.upgradeCost(upgradeById[UPGRADE_FOR[u]], level[u] + 1)
				if c < bestCost then
					bestCost, bestU = c, u
				end
			end
			if bestU and coins >= bestCost and bestCost <= 0.3 * target then
				coins -= bestCost
				level[bestU] += 1
				continue
			end
			break
		end
	end
	return arrive
end

local SEEDS = 8
local function averageReach(weights: "model" | "stages"): { [number]: number }
	local sums: { [number]: number } = {}
	for seed = 1, SEEDS do
		local a = simulate(seed, weights)
		for order = 1, 80 do
			assert(a[order] ~= nil, "seed " .. seed .. " never reaches stage " .. order)
			sums[order] = (sums[order] or 0) + a[order] / SEEDS / 60
		end
	end
	return sums
end

t.test("pacing model on Config reproduces reachMinutes (appendix A3)", function()
	local sums: { [number]: number } = {}
	for seed = 1, SEEDS do
		local a = simulate(seed, "model")
		for order = 1, 80 do
			t.ok(a[order] ~= nil, "seed " .. seed .. " never reaches stage " .. order)
			sums[order] = (sums[order] or 0) + a[order]
		end
	end
	local worst, worstAt = 0, 0
	for order = 2, 80 do
		local minutes = sums[order] / SEEDS / 60
		local want = Stages[order].reachMinutes
		-- The spec quotes a +-10% seed spread; the port uses a different random stream and the
		-- tables round to whole minutes, so allow 12% or 1.5 minutes.
		local tol = math.max(1.5, 0.12 * want)
		if DEBUG then print(order, string.format("%.1f", minutes), want) end
		t.near(minutes, want, tol, Stages[order].id .. " reach minutes")
		-- relative error only where whole-minute rounding is small next to the value
		local rel = if want >= 10 then math.abs(minutes - want) / want else 0
		if rel > worst then
			worst, worstAt = rel, order
		end
	end
	-- Totals: finishing each island within 5% of the spec's 69.5 / 247 / 503 / 957 minutes.
	for order, total in { [20] = 69.5, [40] = 247, [60] = 503, [80] = 957 } do
		t.near(sums[order] / SEEDS / 60, total, total * 0.05, "total to stage " .. order)
	end
	t.ok(worst < 0.08, string.format("worst stage %d off by %.1f%%", worstAt, worst * 100))
end)

-- Known gap, reported to Economy (11 Dec): with each stage's real species the early game is slower
-- than the model, because the model assumes Epics from local stage 3 and Legendaries from 6, while
-- the tables put no Epic on Meadow_03/04, no Legendary on Meadow_06..11, and only a Common on each
-- island's stage 1. Measured with this port: stage 5 at ~11 min (model 7.3), stage 20 at ~84 (69.5),
-- stage 80 at ~1,030 (957). This test pins that gap so it cannot silently grow; Economy tightens the
-- bounds (towards the model) when it retunes costs or spawn lists.
t.test("pacing with the stages' real species stays within the known gap", function()
	local real = averageReach("stages")
	local model = averageReach("model")
	for order = 2, 80 do
		t.ok(real[order] >= model[order] * 0.95, Stages[order].id .. ": real species should not be faster than the model")
	end
	t.ok(real[5] <= 13, string.format("stage 5 at %.1f min (target 7.3)", real[5]))
	t.ok(real[20] <= 90, string.format("stage 20 at %.1f min (target 69.5)", real[20]))
	t.ok(real[40] <= 320, string.format("stage 40 at %.1f min (target 247)", real[40]))
	t.ok(real[80] <= 1100, string.format("stage 80 at %.1f min (target 957)", real[80]))
end)

return t.finish()
