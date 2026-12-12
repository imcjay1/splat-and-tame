--!strict
-- Pacing model (Luau port of world spec appendix A3, extended in the 12 Dec economy rework), fed from the
-- real Config so a tuning change that breaks pacing shows up in tests. Shared Logic does the maths the
-- game does: Costs (upgrades, rebirth), Rolls (rarity, species, finish), Progress (rewards).
--
-- One modelled free player, no purchases, no offline earnings, no flock:
--   * a tame takes (5 s seek + shots / FireRate / 0.75 + 2 s chase for non-Commons) / 0.7 efficiency;
--   * the player takes the best of 4 visible creatures (Stage.rarityWeights x luck), fills the pen and
--     replaces the weakest; finishes are rolled (with the Stage.finishLuck bonus) and count in income;
--   * upgrades are bought when one costs no more than 30 percent of the next goal;
--   * pets: +25% paint from stage 3, +50% from stage 25, +15% coins from stage 8, all x the island tier
--     (Config.Pets.islandTier) of the island being played;
--   * rewards (12 Dec): first-entry coins, the stage's chest, free eggs, luck boosts, Index first-catch coins
--     and milestones (Logic/Progress), all paid on arrival or on the tame that earns them;
--   * rebirth when the next gate needs one (coins and upgrades except Pen Space reset, income x multiplierGrowth, the
--     defaultPerk levels up); after stage 80, endgameRebirths more if asked.
-- The state lives in a plain table with its own generator so the tuner (pacing_tune.luau) can clone it.
local Creatures = require("../../src/Shared/Config/Creatures") :: { any }
local Rarities = require("../../src/Shared/Config/Rarities") :: { any }
local Upgrades = require("../../src/Shared/Config/Upgrades") :: { any }
local Finishes = require("../../src/Shared/Config/Finishes") :: { any }
local Economy = require("../../src/Shared/Config/Economy") :: any
local Pets = require("../../src/Shared/Config/Pets") :: any
local EggsCfg = require("../../src/Shared/Config/Eggs") :: any
local Costs = require("../../src/Shared/Logic/Costs")
local Rolls = require("../../src/Shared/Logic/Rolls")
local Progress = require("../../src/Shared/Logic/Progress")

local Pacing = {}
export type Mode = "model" | "stages"
Pacing.SEEDS = 8

local rarityById: { [string]: any } = {}
for _, r in Rarities do rarityById[r.id] = r end
local upgradeById: { [string]: any } = {}
for _, u in Upgrades do upgradeById[u.id] = u end
local creatureById: { [string]: any } = {}
for _, c in Creatures do creatureById[c.id] = c end
local finishById: { [string]: any } = {}
for _, f in Finishes do finishById[f.id] = f end
local stageEggById: { [string]: any } = {}
for _, e in EggsCfg.StageEggs do stageEggById[e.id] = e end
local podById: { [string]: any } = {}
for _, e in EggsCfg.Eggs do podById[e.id] = e end

local UPGRADE_FOR = { Range = "BlasterRange", Fire = "FireRate", Paint = "PaintStrength", Pen = "PenSpace" }
local RANKED = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local RANK: { [string]: number } = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5 }

local function baseIncome(): { [string]: number }
	local m = {}
	for _, c in Creatures do
		m[c.rarity] = c.incomePerSecond
	end
	return m
end
local LAD = baseIncome()

local function modelWeights(st: any): { [string]: number }
	local k = st.index
	local tt = (k - 1) / 19
	return {
		Common = 60 - 35 * tt, Uncommon = 25 + 5 * tt, Rare = 10 + 12 * tt,
		Epic = if k >= 3 then 4 + 10 * tt else 0, Legendary = if k >= 6 then 0.8 + 3.2 * tt else 0,
	}
end

local function gateOf(st: any, kind: string): any?
	for _, g in st.gate do
		if g.kind == kind then
			return g
		end
	end
	return nil
end

------------------------------------------------------------------------ state
-- mulberry32 with its state in the table (clonable).
local function mul32(a: number, b: number): number
	local ah, al = bit32.rshift(a, 16), bit32.band(a, 0xFFFF)
	local bh, bl = bit32.rshift(b, 16), bit32.band(b, 0xFFFF)
	return bit32.band(al * bl + bit32.lshift(bit32.band(ah * bl + al * bh, 0xFFFF), 16), 0xFFFFFFFF)
end
local function rand(state: any): number
	local s = bit32.band(state.rs + 0x6D2B79F5, 0xFFFFFFFF)
	state.rs = s
	local t = mul32(bit32.bxor(s, bit32.rshift(s, 15)), bit32.bor(s, 1))
	t = bit32.bxor(t, bit32.band(t + mul32(bit32.bxor(t, bit32.rshift(t, 7)), bit32.bor(t, 61)), 0xFFFFFFFF))
	return bit32.bxor(t, bit32.rshift(t, 14)) / 4294967296
end

function Pacing.newState(seed: number, weights: Mode?): any
	return {
		rs = bit32.band(seed * 7919 + 17, 0xFFFFFFFF), weights = weights or "stages",
		coins = 0, pen = {} :: { number }, s = 1, tm = 0, reb = 0, perks = {} :: { [string]: number },
		level = { Range = 1, Fire = 1, Paint = 1, Pen = 1 } :: { [string]: number },
		luckUntil = 0, index = {} :: { [string]: boolean }, species = 0, milestones = 0,
		arrive = { [1] = 0 } :: { [number]: number }, rebirthAt = {} :: { number },
		rewardCoins = 0, -- coins from rewards (first entry, chests, index) for the report
	}
end

function Pacing.clone(state: any): any
	local c = table.clone(state)
	c.pen = table.clone(state.pen)
	c.perks = table.clone(state.perks)
	c.level = table.clone(state.level)
	c.index = table.clone(state.index)
	c.arrive = table.clone(state.arrive)
	c.rebirthAt = table.clone(state.rebirthAt)
	return c
end

local function val(state: any, u: string): number
	return Costs.upgradeValue(upgradeById[UPGRADE_FOR[u]], state.level[u])
end
local function perk(state: any, id: string): number
	return Costs.perkBonus(Economy.rebirth.perks, state.perks, id)
end
local function luckNow(state: any): number
	local l = (if state.tm < state.luckUntil then Economy.luck.luckBoostMultiplier else 1) * (1 + perk(state, "Luck"))
	return math.min(Economy.luck.cap, l)
end
local function incomeMult(state: any, stages: { any }): number
	local tier = Pets.islandTier[stages[state.s].island] or 1
	local petCoins = if state.s >= 8 then math.min(Pets.caps.Coins, 0.15 * tier) else 0
	return Costs.rebirthMultiplier(Economy, state.reb) * (1 + perk(state, "Income")) * (1 + petCoins)
end
local function penCap(state: any): number
	return math.floor(val(state, "Pen")) + math.floor(perk(state, "Pen"))
end

local function addCreature(state: any, v: number, mult: number)
	local pen = state.pen
	if #pen < penCap(state) then
		table.insert(pen, v)
	else
		local m = pen[1]
		if v > m then
			table.remove(pen, 1); table.insert(pen, v)
			state.coins += m * Economy.releaseValueSeconds * mult
		else
			state.coins += v * Economy.releaseValueSeconds * mult
		end
	end
	table.sort(pen)
end

-- Index: first catch coins and milestones (the coin and luck parts; pet XP is not modelled).
local function indexCatch(state: any, stages: { any }, creatureId: string, rarity: string)
	if state.index[creatureId] then
		return
	end
	state.index[creatureId] = true
	state.species += 1
	local base = Progress.indexRewardBase(stages, state.s, Economy)
	local c = Progress.firstCatchCoins(rarity, base, Economy)
	state.coins += c; state.rewardCoins += c
	local reached = math.floor(state.species / Economy.index.milestoneEvery)
	while state.milestones < reached do
		state.milestones += 1
		local r = Progress.milestoneReward(state.milestones, Economy)
		if r.kind == "Coins" then
			local mc = Progress.milestoneCoins(r, base)
			state.coins += mc; state.rewardCoins += mc
		elseif r.kind == "LuckBoost" then
			state.luckUntil = math.max(state.luckUntil, state.tm) + r.minutes * 60
		end
	end
end

local function rngFn(state: any): () -> number
	return function(): number
		return rand(state)
	end
end

-- One free egg roll (first-entry Egg reward): a stage egg rolls its own stage, an island pod the island pool.
local function eggTame(state: any, stages: { any }, eggId: string, here: any)
	local rng = rngFn(state)
	local mult = incomeMult(state, stages)
	local se = stageEggById[eggId]
	local stage, rarity, creatureId
	local luck = luckNow(state)
	if se then
		for _, st in stages do
			if st.id == se.stageId then
				stage = st
			end
		end
		luck = math.min(Economy.luck.cap, luck * se.luckBonus)
		rarity = Rolls.pickStageRarity(Rarities, stage.rarityWeights, luck, rng)
		creatureId = Rolls.pickStageSpecies(Creatures, stage.species, rarity, stage.spotlight, rng)
	else
		local pod = podById[eggId]
		stage = here
		local avail = Rolls.availableRarities(Rarities, Creatures, pod.island, 1)
		rarity = Rolls.pickSpawnRarity(Rarities, avail, luck, rng)
		creatureId = Rolls.pickSpecies(Creatures, pod.island, rarity, rng)
	end
	local finish = Rolls.stageFinishBonus(Finishes, Rolls.rollFinish(Finishes, luck, rng), luck, stage.finishLuck, rng)
	addCreature(state, LAD[rarity] * stage.incomeScale * finishById[finish].incomeMultiplier, mult)
	indexCatch(state, stages, creatureId, rarity)
end

-- Everything the first entry into state.s pays (first-entry rewards and the stage's chest).
function Pacing.arrivalRewards(state: any, stages: { any })
	local st = stages[state.s]
	for _, r in st.firstEntry do
		if r.kind == "Coins" then
			local c = Progress.firstEntryCoins(st, r, stages, Economy, nil)
			state.coins += c; state.rewardCoins += c
		elseif r.kind == "LuckBoost" then
			state.luckUntil = math.max(state.luckUntil, state.tm) + r.minutes * 60
		elseif r.kind == "Egg" then
			eggTame(state, stages, r.eggId, st)
		end
	end
	local chest = Progress.chestCoins(st, stages, Economy)
	state.coins += chest; state.rewardCoins += chest
end

local function doRebirth(state: any)
	state.coins = 0
	for u in state.level do
		if u ~= "Pen" then -- rebirth keeps Pen Space (Economy.rebirth.keepUpgrades)
			state.level[u] = 1
		end
	end
	state.reb += 1
	local p = Economy.rebirth.defaultPerk
	state.perks[p] = (state.perks[p] or 0) + 1
	table.insert(state.rebirthAt, state.tm)
end

-- One tame, then spending. Returns true when the player entered the next stage (state.s moved on).
local function tameOnce(state: any, stages: { any }, endgame: boolean): boolean
	local st = stages[state.s]
	local w: { [string]: number } = if state.weights == "model" then modelWeights(st) else st.rarityWeights
	local rng = rngFn(state)
	local luck = luckNow(state)
	local best = "Common"
	for _ = 1, 4 do -- best of 4 visible creatures
		local r = Rolls.pickStageRarity(Rarities, w, luck, rng)
		if RANK[r] > RANK[best] then
			best = r
		end
	end
	local tier = Pets.islandTier[st.island] or 1
	local petPaint = 1 + math.min(Pets.caps.Paint, tier * ((if state.s >= 3 then 0.25 else 0) + (if state.s >= 25 then 0.25 else 0)))
	local paint = val(state, "Paint") * petPaint * (1 + perk(state, "Paint"))
	local shots = math.ceil(rarityById[best].hitsToTame * st.toughness / paint)
	local dt = (5 + shots / val(state, "Fire") / 0.75 + (if best ~= "Common" then 2 else 0)) / 0.7
	local mult = incomeMult(state, stages)
	local sum = 0
	for _, p in state.pen do
		sum += p
	end
	state.coins += sum * mult * dt
	state.tm += dt
	local finish = Rolls.stageFinishBonus(Finishes, Rolls.rollFinish(Finishes, luck, rng), luck, st.finishLuck, rng)
	addCreature(state, LAD[best] * st.incomeScale * finishById[finish].incomeMultiplier, mult)
	if state.weights ~= "model" then
		local creatureId = Rolls.pickStageSpecies(Creatures, st.species, best, st.spotlight, rng)
		indexCatch(state, stages, creatureId, best)
	end

	while true do
		local nxt = stages[state.s + 1]
		local need = 0
		if nxt then
			local rg = gateOf(nxt, "Rebirths")
			need = if rg then rg.count else 0
		end
		local target
		if endgame or state.reb < need then
			local rc = Costs.rebirthCost(Economy, state.reb)
			if state.coins >= rc and state.s >= Economy.rebirth.minHighestStage then
				doRebirth(state)
				if endgame then
					return false
				end
				continue
			end
			target = rc
		else
			local gc = Progress.gateCoins(nxt)
			if state.coins >= gc then
				state.coins -= gc
				state.s += 1
				state.arrive[state.s] = state.tm
				return true
			end
			target = gc
		end
		local bestCost, bestU = math.huge, nil
		for _, u in { "Fire", "Paint", "Pen", "Range" } do
			local c = Costs.upgradeCost(upgradeById[UPGRADE_FOR[u]], state.level[u] + 1)
			if c < bestCost then
				bestCost, bestU = c, u
			end
		end
		if bestU and state.coins >= bestCost and bestCost <= 0.3 * target then
			state.coins -= bestCost
			state.level[bestU] += 1
			continue
		end
		return false
	end
end

Pacing.tameOnce = tameOnce

-- Plays from the current state until the next stage is entered (true) or the horizon passes (false).
-- Arrival rewards of the new stage are NOT paid here (the tuner prices the gate after it first).
-- stopOnRebirth: also stop (false) as soon as a rebirth happens (the tuner prices rebirths with it).
function Pacing.runToNext(state: any, stages: { any }, horizonSeconds: number?, stopOnRebirth: boolean?): boolean
	local horizon = horizonSeconds or 3000 * 60
	local reb = state.reb
	while state.tm < horizon do
		if tameOnce(state, stages, false) then
			return true
		end
		if stopOnRebirth and state.reb > reb then
			return false
		end
	end
	return false
end

-- Endgame: after the last stage, rebirth `count` more times. Returns the minutes each took.
function Pacing.runEndgame(state: any, stages: { any }, count: number): { number }
	local out: { number } = {}
	local from = state.tm
	local horizon = state.tm + 5000 * 60
	while #out < count and state.tm < horizon do
		local before = state.reb
		tameOnce(state, stages, true)
		if state.reb > before then
			table.insert(out, (state.tm - from) / 60)
			from = state.tm
		end
	end
	return out
end

-- Seconds to first entry of every stage for one seed.
function Pacing.simulate(stages: { any }, seed: number, weights: Mode?): { [number]: number }
	local state = Pacing.newState(seed, weights)
	Pacing.arrivalRewards(state, stages)
	while state.s < #stages do
		if not Pacing.runToNext(state, stages) then
			break
		end
		Pacing.arrivalRewards(state, stages)
	end
	return state.arrive
end

-- Full run with details: arrive (seconds), rebirthAt (seconds), endgame (minutes per extra rebirth).
function Pacing.run(stages: { any }, seed: number, endgameRebirths: number?): any
	local state = Pacing.newState(seed, "stages")
	Pacing.arrivalRewards(state, stages)
	while state.s < #stages do
		if not Pacing.runToNext(state, stages) then
			break
		end
		Pacing.arrivalRewards(state, stages)
	end
	local endgame = if endgameRebirths and state.s >= #stages then Pacing.runEndgame(state, stages, endgameRebirths) else {}
	return { arrive = state.arrive, rebirthAt = state.rebirthAt, endgame = endgame, state = state }
end

-- Minutes to first entry of every stage, averaged over SEEDS seeds.
function Pacing.averageReach(stages: { any }, weights: Mode?): { [number]: number }
	local sums: { [number]: number } = {}
	for seed = 1, Pacing.SEEDS do
		local a = Pacing.simulate(stages, seed, weights)
		for order = 1, #stages do
			assert(a[order] ~= nil, "seed " .. seed .. " never reaches stage " .. order)
			sums[order] = (sums[order] or 0) + a[order] / Pacing.SEEDS / 60
		end
	end
	return sums
end

-- Per island: minutes to its last stage and the longest gap between consecutive first entries.
function Pacing.islandSummary(stages: { any }, reach: { [number]: number }): { any }
	local out = {}
	for _, st in stages do
		local row = out[#out]
		if row == nil or row.island ~= st.island then
			row = { island = st.island, endMinutes = 0, maxGap = 0, maxGapAt = "" }
			table.insert(out, row)
		end
		row.endMinutes = reach[st.order]
		if st.order > 1 then
			local gap = reach[st.order] - reach[st.order - 1]
			if gap > row.maxGap then
				row.maxGap, row.maxGapAt = gap, st.id
			end
		end
	end
	return out
end

return Pacing
