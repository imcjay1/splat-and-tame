--!strict
-- Luau port of the world spec appendix A3 pacing model, fed from Config (gate costs, rebirth gates,
-- upgrades, rarity hits, base incomes, income scale and toughness) so a tuning change that breaks the
-- pacing shows up in tests. Real Logic.Costs is used for upgrade and rebirth costs.
--
-- Weights: the A3 model rolls the section 4.1 formula with every rarity present (Epic from local
-- stage 3, Legendary from 6), ignoring which species a stage actually has. "model" reproduces that;
-- "stages" uses each Stage.rarityWeights, i.e. only rarities with a species on the stage.
-- Shared by tests/contracts_stages.spec.luau and tests/econ_pacing.spec.luau.
local Creatures = require("../../src/Shared/Config/Creatures") :: { any }
local Rarities = require("../../src/Shared/Config/Rarities") :: { any }
local Upgrades = require("../../src/Shared/Config/Upgrades") :: { any }
local Economy = require("../../src/Shared/Config/Economy") :: any
local Costs = require("../../src/Shared/Logic/Costs")
local Prng = require("../../src/Shared/Logic/Prng")

local Pacing = {}
export type Mode = "model" | "stages"

local rarityById: { [string]: any } = {}
for _, r in Rarities do rarityById[r.id] = r end
local upgradeById: { [string]: any } = {}
for _, u in Upgrades do upgradeById[u.id] = u end

local UPGRADE_FOR = { Range = "BlasterRange", Fire = "FireRate", Paint = "PaintStrength", Pen = "PenSpace" }
local RANKED = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }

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

function Pacing.simulate(stages: { any }, seed: number, weights: Mode): { [number]: number }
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
		local st = stages[s]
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
			local nxt = stages[s + 1]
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

Pacing.SEEDS = 8

-- Minutes to first entry of every stage, averaged over SEEDS seeds.
function Pacing.averageReach(stages: { any }, weights: Mode): { [number]: number }
	local sums: { [number]: number } = {}
	for seed = 1, Pacing.SEEDS do
		local a = Pacing.simulate(stages, seed, weights)
		for order = 1, 80 do
			assert(a[order] ~= nil, "seed " .. seed .. " never reaches stage " .. order)
			sums[order] = (sums[order] or 0) + a[order] / Pacing.SEEDS / 60
		end
	end
	return sums
end

return Pacing
