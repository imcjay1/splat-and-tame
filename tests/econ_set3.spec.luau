--!strict
-- Set 3 (21 Dec): the 21 new pets, and the summit-only species. Pure modules only.
local t = require("./lib/t")
local Rolls = require("../src/Shared/Logic/Rolls") :: any
local PodOdds = require("../src/Shared/Logic/PodOdds") :: any
local TameLogic = require("../src/Server/Creatures/TameLogic") :: any
local Creatures = require("../src/Shared/Config/Creatures") :: any
local Stages = require("../src/Shared/Config/Stages") :: any
local Rarities = require("../src/Shared/Config/Rarities") :: any
local Tables = require("../src/Shared/Config/RarityTables") :: any

local byId: { [string]: any } = {}
for _, c in Creatures do
	byId[c.id] = c
end
local stage: { [string]: any } = {}
for _, s in Stages do
	stage[s.id] = s
end
local function fixed(x: number): () -> number
	return function()
		return x
	end
end
local LOCKED = { Cloudmane = "Meadow_20", Skyroot = "Meadow_20", Macarousel = "Candy_20", Glasswyrm = "Crystal_20", Zenithorn = "Storm_20" }

-- every species the roll can return across the whole unit interval
local function reach(rarity: string, island: string, stageId: string?, lockedOnly: boolean?): { [string]: number }
	local seen: { [string]: number } = {}
	for i = 0, 999 do
		local id = Rolls.pickRareSpecies(Creatures, rarity, fixed(i / 1000), island, stageId, lockedOnly)
		if id then
			seen[id] = (seen[id] or 0) + 1
		end
	end
	return seen
end

t.test("summit species: only from their own stage", function()
	for id, home in LOCKED do
		local def = byId[id]
		t.eq(def.rareStages[1], home, id)
		for _, s in Stages do
			local seen = reach(def.rarity, s.island, s.id)
			t.eq(seen[id] ~= nil, s.id == home, id .. " on " .. s.id)
		end
		for _, island in { "Meadow", "Candy", "Crystal", "Storm" } do
			t.eq(reach(def.rarity, island, nil)[id], nil, id .. " without a stage (egg, flock)")
		end
	end
end)

t.test("summit species take half the roll where there is a general pool", function()
	t.eq(reach("Mythic", "Candy", "Candy_20").Macarousel, 500)
	t.eq(reach("Secret", "Crystal", "Crystal_20").Glasswyrm, 500)
	t.eq(reach("Secret", "Storm", "Storm_20").Zenithorn, 500)
	t.eq(reach("Mythic", "Meadow", "Meadow_20", true).Cloudmane, 1000)
	t.eq(reach("Secret", "Meadow", "Meadow_20", true).Skyroot, 1000)
end)

t.test("an empty pool is nil, never an error", function()
	t.eq(Rolls.pickRareSpecies({}, "Mythic", fixed(0.5), "Meadow", "Meadow_20", true), nil)
	local plan = TameLogic.resolve({
		rarities = {}, creatures = {}, finishes = {},
		rollTameUpgrade = function() return "Secret" end,
		pickRareSpecies = function() return nil end,
		rollFinish = function() return "None" end,
		oddsOneIn = function() return 2 end,
	}, { speciesId = "PuffBun", speciesRarity = "Common", available = {}, luck = 1, finishLuckMultiplier = 1, rng = fixed(0) })
	t.eq(plan.creatureId, "PuffBun"); t.eq(plan.rarity, "Common"); t.eq(plan.upgraded, false)
end)

t.test("Meadow summit odds: opened on the stage only, luck never helps, a missing model keeps them shut", function()
	local m20 = stage.Meadow_20
	-- the band itself still gives nothing
	local pm, ps = Rolls.bandUpgradeChances(Rarities, Tables, "Meadow", 20, 10)
	t.eq(pm, 0); t.eq(ps, 0)
	local r, only, oneIn = Rolls.rollStageUpgrade(Rarities, Tables, Creatures, m20, true, 10, fixed(0))
	t.eq(r, "Secret"); t.eq(only, true); t.eq(oneIn, 25000)
	r, only, oneIn = Rolls.rollStageUpgrade(Rarities, Tables, Creatures, m20, true, 10, fixed(1 / 25000 + 1e-7))
	t.eq(r, "Mythic"); t.eq(only, true); t.eq(oneIn, 2500)
	t.eq(Rolls.rollStageUpgrade(Rarities, Tables, Creatures, m20, true, 10, fixed(1 / 25000 + 1 / 2500 + 1e-7)), nil)
	t.eq(Rolls.rollStageUpgrade(Rarities, Tables, Creatures, m20, false, 10, fixed(0)), nil)
	t.eq(Rolls.rollStageUpgrade(Rarities, Tables, {}, m20, true, 10, fixed(0)), nil)
	t.eq(Rolls.rollStageUpgrade(Rarities, Tables, Creatures, stage.Meadow_19, true, 10, fixed(0)), nil)
end)

t.test("Meadow summit odds barely move average income", function()
	-- expected base coins/s of one tame on Meadow_20, before variants
	local w = stage.Meadow_20.rarityWeights
	local rung = { Common = 1, Uncommon = 2.5, Rare = 6, Epic = 15, Legendary = 40 }
	local mean, total = 0, 0
	for r, weight in w do
		mean += weight * (rung :: any)[r]
		total += weight
	end
	mean /= total
	local extra = 400 / 2500 + 4000 / 25000
	t.ok(extra / mean < 0.12, "summit rares add " .. tostring(extra / mean))
end)

t.test("pods never list a summit species", function()
	local rows = PodOdds.rows(Rarities, Creatures, stage.Meadow_20.rarityWeights, stage.Meadow_20.species, 1, 0.1, 0.1)
	for _, row in rows do
		for _, id in row.species do
			t.eq((LOCKED :: any)[id], nil, id)
		end
	end
end)

t.test("new pets sit on their stages, stage 1 still starts with Puff Bun", function()
	local ranges: { [string]: { number } } = {
		Acornip = { 1, 9 }, Daisycalf = { 3, 12 }, Ladyblot = { 5, 14 }, Honeybumble = { 6, 16 }, Lilyhop = { 7, 15 },
		Windmillow = { 12, 18 }, Kitewing = { 15, 20 }, Rootusk = { 17, 20 }, Crownbloom = { 18, 20 }, Cherrynip = { 8, 16 },
		Cocoacalf = { 9, 17 }, Nightblot = { 13, 19 }, Rosebumble = { 14, 20 }, Sunsethop = { 16, 20 }, Duskmill = { 17, 20 },
	}
	for id, range in ranges do
		for _, s in Stages do
			if s.island == "Meadow" then
				local want = s.index >= range[1] and s.index <= range[2]
				t.eq(table.find(s.species, id) ~= nil, want, id .. " on " .. s.id)
				if want then
					t.ok(s.rarityWeights[byId[id].rarity] ~= nil, id .. " has weight on " .. s.id)
				end
			end
		end
	end
	t.eq(stage.Meadow_01.species[1], "PuffBun")
	t.eq(byId.Acornip.fleeSpeed, 0)
	t.eq(byId.Daisycalf.fleeSpeed, 0)
end)

return t.finish()
