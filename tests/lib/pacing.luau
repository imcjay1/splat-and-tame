--!strict
-- Pacing model, pass 4 (docs/pass4_design.md section 9), fed from the real Config and the real shared Logic so
-- a tuning change that breaks pacing shows up in tests. It is the in-repo twin of tools/sim/pass4_sim.py: the
-- same TYPICAL free player, but every number comes from Config (Stages, Upgrades, Combat, RarityTables,
-- PetPower, Progression, StatTree maxima, Retention, Economy) and every roll and price from Logic (Rolls, Costs,
-- Progress, Gates, Design4).
--
-- The typical player (PROFILE below; the engaged player is the same model with ENGAGED):
--   * one 30-minute session a day, 70% accuracy, 5 s to find the next creature, active 75% of the time
--     (reach times are minutes of play INCLUDING that idle quarter, as the design's are);
--   * takes whatever is nearest (the stage's weights), pen replaces its weakest, variants are rolled;
--   * damage = Paint Power stand x (1 + tree + pet Damage boost), shots = Fire Rate stand x (1 + tree), crits
--     at the base rate, equipped pets add their hits; time to tame = hp / dps x 1 / (1 - dodge chance of the tier);
--   * income = the best `pen capacity` creatures x rebirth x (1 + pet Coins + tree Coins + streak), and from the
--     second session on one capped offline claim a day (Retention.offline), spread evenly over the session;
--   * 35% of everything earned goes to sinks: stands are bought cheapest first from 60% of that pot (the rest
--     is pets, fusion and pods, which the model does not buy), 65% is banked for the gate;
--   * skill points: 30% go on damage and 30% on coins at 4% a point, half a percent of fire rate a point;
--   * pets: the best pen creatures by rarity fill the open slots, levelled as play goes on, no fusion;
--   * rewards: first-entry coins, 70% of chests, a quest every 14 minutes (9 a day), free pods, luck boosts,
--     Index first catches and milestones (Logic/Progress);
--   * player XP from tames, first catches, quests, chests and stages (Design4.addXp); gates check the level;
--   * rebirth when the next gate needs one: coins reset, stands kept (Economy.rebirth.keepUpgrades), x2 income.
-- The state lives in a plain table with its own generator so the tuner (pacing_tune.luau) can clone it.
local Creatures = require("../../src/Shared/Config/Creatures") :: { any }
local Rarities = require("../../src/Shared/Config/Rarities") :: { any }
local Upgrades = require("../../src/Shared/Config/Upgrades") :: { any }
local Economy = require("../../src/Shared/Config/Economy") :: any
local Combat = require("../../src/Shared/Config/Combat") :: any
local Tables = require("../../src/Shared/Config/RarityTables") :: any
local PetPower = require("../../src/Shared/Config/PetPower") :: any
local Progression = require("../../src/Shared/Config/Progression") :: any
local Retention = require("../../src/Shared/Config/Retention") :: any
local Quests = require("../../src/Shared/Config/Quests") :: any
local EggsCfg = require("../../src/Shared/Config/Eggs") :: any
local Costs = require("../../src/Shared/Logic/Costs")
local Rolls = require("../../src/Shared/Logic/Rolls")
local Progress = require("../../src/Shared/Logic/Progress")
local Gates = require("../../src/Shared/Logic/Gates")
local Design4 = require("../../src/Shared/Logic/Design4")

local Pacing = {}
Pacing.SEEDS = 6

export type Profile = {
	name: string, accuracy: number, seekSeconds: number, active: number, bestOf: number, chest: number,
	questMinutes: number, sink: number, damagePoints: number, coinPoints: number, sessionMinutes: number,
	sessionsPerDay: number, starRate: number,
}
Pacing.TYPICAL = {
	name = "typical", accuracy = 0.70, seekSeconds = 5.0, active = 0.75, bestOf = 1, chest = 0.7, questMinutes = 14,
	sink = 0.35, damagePoints = 0.30, coinPoints = 0.30, sessionMinutes = 30, sessionsPerDay = 1, starRate = 0,
} :: Profile
Pacing.ENGAGED = {
	name = "engaged", accuracy = 0.90, seekSeconds = 3.5, active = 0.90, bestOf = 2, chest = 1.0, questMinutes = 7,
	sink = 0.30, damagePoints = 0.40, coinPoints = 0.40, sessionMinutes = 60, sessionsPerDay = 2, starRate = 1,
} :: Profile

local STAND_SHARE = 0.6 -- of the sink pot; the other 40% is pets, fusion and pods
local POINT_VALUE = 0.04 -- a skill point spent on damage or coins (most nodes are 4% a rank)
local TREE_CAP = 1.1 -- the tree tops out at +110% damage (design 4.2)
local TREE_COIN_CAP = 0.75
local FIRE_POINT_VALUE = 0.005
local TREE_FIRE_CAP = 0.2
local PEN_KEEP = 40 -- creatures remembered (the pen itself is smaller)

local rarityById: { [string]: any } = {}
for _, r in Rarities do rarityById[r.id] = r end
local upgradeById: { [string]: any } = {}
for _, u in Upgrades do upgradeById[u.id] = u end
local creatureById: { [string]: any } = {}
for _, c in Creatures do creatureById[c.id] = c end
local stageEggById: { [string]: any } = {}
for _, e in EggsCfg.StageEggs do stageEggById[e.id] = e end
local podById: { [string]: any } = {}
for _, e in EggsCfg.Eggs do podById[e.id] = e end
local variantIncome: { [string]: number } = { None = 1 }
for _, v in Tables.variants do variantIncome[v.finishId] = v.incomeMultiplier end

local STANDS = { "FireRate", "PaintStrength", "PenSpace", "BlasterRange" }
local RANK: { [string]: number } = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6, Secret = 7 }
local LAD: { [string]: number } = {}
for _, c in Creatures do LAD[c.rarity] = c.incomePerSecond end

-- Slots open at these stage orders (the PetSlot first-entry rewards).
local function slotOrders(stages: { any }): { number }
	local out = {}
	for _, st in stages do
		for _, r in st.firstEntry do
			if r.kind == "PetSlot" then
				table.insert(out, st.order)
			end
		end
	end
	return out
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

function Pacing.newState(seed: number, profile: Profile?): any
	local p = profile or Pacing.TYPICAL
	return {
		rs = bit32.band(seed * 7919 + 17, 0xFFFFFFFF), p = p,
		bank = 0, sink = 0, pen = {} :: { any }, s = 1, tm = 0, reb = 0, perks = {} :: { [string]: number },
		stand = { FireRate = 1, PaintStrength = 1, PenSpace = 1, BlasterRange = 1 } :: { [string]: number },
		level = 1, xp = 0, tames = 0, luckUntil = 0,
		index = {} :: { [string]: { count: number } }, species = 0, milestones = 0,
		questsToday = 0, nextQuest = p.questMinutes * 60, sessionLeft = p.sessionMinutes * 60, session = 1, day = 1,
		arrive = { [1] = 0 } :: { [number]: number }, arriveDay = { [1] = 1 } :: { [number]: number },
		arriveLevel = { [1] = 1 } :: { [number]: number }, arriveInfo = {} :: { [number]: any },
		levelAt = {} :: { [number]: number }, rebirthAt = {} :: { number },
		ttk = {} :: { [string]: { number } }, rewardCoins = 0, earned = 0, standCoins = 0, gateCoins = 0,
		stuckOn = nil :: string?,
	}
end

function Pacing.clone(state: any): any
	local c = table.clone(state)
	c.pen = table.clone(state.pen)
	c.perks = table.clone(state.perks)
	c.stand = table.clone(state.stand)
	c.index = table.clone(state.index)
	c.arrive = table.clone(state.arrive)
	c.arriveDay = table.clone(state.arriveDay)
	c.arriveLevel = table.clone(state.arriveLevel)
	c.arriveInfo = table.clone(state.arriveInfo)
	c.levelAt = table.clone(state.levelAt)
	c.rebirthAt = table.clone(state.rebirthAt)
	c.ttk = {} -- the log is per run segment; clones start their own
	return c
end

local function rngFn(state: any): () -> number
	return function(): number
		return rand(state)
	end
end

------------------------------------------------------------------------ power
local function standValue(state: any, id: string): number
	return Costs.upgradeValue(upgradeById[id], state.stand[id])
end
local function perk(state: any, id: string): number
	return Costs.perkBonus(Economy.rebirth.perks, state.perks, id)
end
local function points(state: any): number
	return Design4.pointsTotal(Progression, state.level, state.reb, 0)
end
local function treeDamage(state: any): number
	return math.min(TREE_CAP, POINT_VALUE * points(state) * state.p.damagePoints)
end
local function treeCoins(state: any): number
	return math.min(TREE_COIN_CAP, POINT_VALUE * points(state) * state.p.coinPoints)
end
local function treeFire(state: any): number
	return math.min(TREE_FIRE_CAP, FIRE_POINT_VALUE * points(state))
end
local function penCap(state: any): number
	return math.floor(standValue(state, "PenSpace")) + math.floor(perk(state, "Pen"))
end

-- The equipped team: the best pen creatures by rarity in the open slots. Returns { power, trait }.
local function team(state: any, stages: { any }): { any }
	local slots = 0
	if state.slotOrders == nil then
		state.slotOrders = slotOrders(stages)
	end
	for _, o in state.slotOrders do
		if state.s >= o then
			slots += 1
		end
	end
	local out = {}
	if slots == 0 or #state.pen == 0 then
		return out
	end
	local best = table.clone(state.pen)
	table.sort(best, function(a: any, b: any)
		if RANK[a.rarity] ~= RANK[b.rarity] then
			return RANK[a.rarity] > RANK[b.rarity]
		end
		return a.order > b.order
	end)
	local islandNo = math.floor((state.s - 1) / 20)
	local star = math.min(PetPower.maxStar, math.floor(state.p.starRate * (1 + islandNo)))
	for i = 1, math.min(slots, #best) do
		local pet = best[i]
		local st = stages[pet.order]
		local cap = Design4.petLevelCap(PetPower, pet.rarity, star)
		local lvl = math.clamp(1 + math.floor((state.s - pet.order) * 1.5) + math.floor(state.tames / 150), 1, cap)
		table.insert(out, {
			power = Design4.petPower(PetPower, Tables.variants, {
				rarity = pet.rarity, finish = pet.finish, petLevel = lvl, star = star, islandId = st.island, stageIndex = st.index,
			}),
			trait = creatureById[pet.creatureId].petTrait, star = star, rarity = pet.rarity,
		})
	end
	return out
end

-- Boosts of the team. The model's pets are whatever the pen holds, so traits are whatever came; a player picks
-- their pets, so the model counts every equipped pet at its Damage and at its Coins value (python sim: the same).
local function teamBoosts(state: any, stages: { any }): (number, number, number)
	local damage, coins = 0, 0
	local list = team(state, stages)
	for _, pet in list do
		damage += PetPower.traitScale.Paint * (pet.power / 100) ^ PetPower.traitExponent.Paint
		coins += PetPower.traitScale.Coins * (pet.power / 100) ^ PetPower.traitExponent.Coins
	end
	return math.min(PetPower.caps.Paint, damage), math.min(PetPower.caps.Coins, coins), #list
end

local function hitDamage(state: any, stages: { any }): number
	local petDamage = teamBoosts(state, stages)
	return standValue(state, "PaintStrength") * (1 + treeDamage(state) + petDamage + perk(state, "Paint"))
end

local function fireRate(state: any): number
	return math.min(Combat.blaster.caps.fireRate, standValue(state, "FireRate") * (1 + treeFire(state)))
end

local function dps(state: any, stages: { any }): number
	local d = hitDamage(state, stages)
	local _, _, pets = teamBoosts(state, stages)
	local attack = PetPower.attack
	local petHits = attack.hitShare * d * math.min(pets / attack.attackSeconds, 1 / Combat.pets.minIntervalPerOwner)
	local crit = 1 + Combat.blaster.baseCritChance * (Combat.blaster.critMultiplier - 1)
	return d * fireRate(state) * state.p.accuracy * crit + petHits
end
Pacing.dps = dps
Pacing.hitDamage = hitDamage
Pacing.fireRate = fireRate

local function streakCoins(state: any): number
	-- One session a day keeps the streak alive: its tier follows the day count.
	local tier = Design4.streakTier(Retention, state.day)
	return if tier then tier.coins else 0
end

local function income(state: any, stages: { any }): number
	local cap = penCap(state)
	local sum = 0
	-- pen is kept sorted best first
	for i = 1, math.min(cap, #state.pen) do
		sum += state.pen[i].income
	end
	local _, petCoins = teamBoosts(state, stages)
	return sum * Costs.rebirthMultiplier(Economy, state.reb) * (1 + perk(state, "Income")) * (1 + petCoins + treeCoins(state) + streakCoins(state))
end
Pacing.income = income
Pacing.penCap = penCap

local function luckNow(state: any): number
	local l = (if state.tm < state.luckUntil then Economy.luck.luckBoostMultiplier else 1) * (1 + perk(state, "Luck"))
	return math.min(Economy.luck.cap, l)
end

------------------------------------------------------------------------ progression
local function addXp(state: any, amount: number)
	local before = state.level
	state.level, state.xp = Design4.addXp(Progression, state.level, state.xp, amount)
	for l = before + 1, state.level do
		state.levelAt[l] = state.tm
	end
end

local function nextGateCoins(state: any, stages: { any }): number
	return Progress.nextGateCoins(stages, state.s, Economy)
end

local function buyStands(state: any)
	while true do
		local bestId, bestCost = nil, math.huge
		for _, id in STANDS do
			local c = Costs.upgradeCost(upgradeById[id], state.stand[id] + 1)
			if c < bestCost then
				bestId, bestCost = id, c
			end
		end
		if bestId == nil or bestCost > state.sink * STAND_SHARE then
			return
		end
		state.sink -= bestCost
		state.standCoins += bestCost
		state.stand[bestId] += 1
	end
end

local function earn(state: any, coins: number)
	state.earned += coins
	state.bank += coins * (1 - state.p.sink)
	state.sink += coins * state.p.sink
	buyStands(state)
end

-- A reward is paid whole into the bank (it is aimed at the gate).
local function reward(state: any, coins: number)
	state.bank += coins
	state.rewardCoins += coins
end

local function addCreature(state: any, creatureId: string, rarity: string, finish: string, order: number, stages: { any })
	local pen = state.pen
	table.insert(pen, {
		income = LAD[rarity] * stages[order].incomeScale * (variantIncome[finish] or 1),
		rarity = rarity, order = order, finish = finish, creatureId = creatureId,
	})
	table.sort(pen, function(a: any, b: any)
		return a.income > b.income
	end)
	while #pen > PEN_KEEP do
		table.remove(pen)
	end
end

-- Index: first catch coins and milestones (the coin and luck parts; pet XP is not modelled).
local function indexCatch(state: any, stages: { any }, creatureId: string, rarity: string): boolean
	local entry = state.index[creatureId]
	if entry then
		entry.count += 1
		return false
	end
	state.index[creatureId] = { count = 1 }
	state.species += 1
	local base = Progress.indexRewardBase(stages, state.s, Economy)
	reward(state, Progress.firstCatchCoins(rarity, base, Economy))
	local reached = math.floor(state.species / Economy.index.milestoneEvery)
	while state.milestones < reached do
		state.milestones += 1
		local r = Progress.milestoneReward(state.milestones, Economy)
		if r.kind == "Coins" then
			reward(state, Progress.milestoneCoins(r, base))
		elseif r.kind == "LuckBoost" then
			state.luckUntil = math.max(state.luckUntil, state.tm) + r.minutes * 60
		end
	end
	return true
end

local function tameXp(state: any, st: any, rarity: string, isNew: boolean)
	local base = (Progression.tameXp[rarity] or 0) * (Progression.islandXp[st.island] or 1)
	addXp(state, base * (if isNew then Progression.firstCatchMultiplier else 1))
end

-- One creature from a stage's own list (a wild tame or a pod): the band's Mythic and Secret roll, the variant.
local function rollAt(state: any, st: any, rarity: string, luck: number): (string, string, string)
	local rng = rngFn(state)
	local creatureId = Rolls.pickStageSpecies(Creatures, st.species, rarity, st.spotlight, rng)
	local upgrade = Rolls.rollTameUpgradeAt(Rarities, Tables, st.island, st.index, luck, rng, false)
	if upgrade then
		rarity, creatureId = upgrade, Rolls.pickRareSpecies(Creatures, upgrade, rng)
	end
	local finish = Rolls.rollTameVariant(Tables, st.island, luck, st.finishLuck, false, rng)
	return creatureId, rarity, finish
end

-- One free pod (first-entry Egg reward): a stage egg rolls its own stage, an island pod the stage it is won on.
local function eggTame(state: any, stages: { any }, eggId: string, here: any)
	local se = stageEggById[eggId]
	local stage = here
	local luck = luckNow(state)
	if se then
		for _, st in stages do
			if st.id == se.stageId then
				stage = st
			end
		end
		luck = math.min(Economy.luck.cap, luck * se.luckBonus)
	else
		local pod = podById[eggId]
		if pod == nil or pod.island ~= here.island then
			return
		end
	end
	local rarity = Rolls.pickStageRarity(Rarities, stage.rarityWeights, luck, rngFn(state))
	local creatureId, finalRarity, finish = rollAt(state, stage, rarity, luck)
	addCreature(state, creatureId, finalRarity, finish, stage.order, stages)
	tameXp(state, stage, finalRarity, indexCatch(state, stages, creatureId, finalRarity))
end

-- Everything the first entry into state.s pays (first-entry rewards, the chest, the stage's XP).
function Pacing.arrivalRewards(state: any, stages: { any })
	local st = stages[state.s]
	for _, r in st.firstEntry do
		if r.kind == "Coins" then
			reward(state, Progress.firstEntryCoins(st, r, stages, Economy, nil))
		elseif r.kind == "LuckBoost" then
			state.luckUntil = math.max(state.luckUntil, state.tm) + r.minutes * 60
		elseif r.kind == "Egg" then
			eggTame(state, stages, r.eggId, st)
		end
	end
	-- The typical player finds 70% of chests: paid as that share of every chest, so no seed swings on one.
	reward(state, state.p.chest * Progress.chestCoins(st, stages, Economy))
	addXp(state, state.p.chest * Progression.chestXp * (Progression.islandXp[st.island] or 1))
	if state.s > 1 then
		addXp(state, math.floor(Progression.stageUnlockBase * st.order ^ Progression.stageUnlockExponent + 0.5))
	end
	state.arriveInfo[state.s] = {
		income = income(state, stages), pen = penCap(state), damage = hitDamage(state, stages), fireRate = fireRate(state),
	}
end

-- Seconds of the offline claim credited per second of play: one capped claim a day spread over the day's
-- sessions, none in the first session.
local function offlineFactor(state: any): number
	if state.session <= 1 then
		return 0
	end
	local tier = Design4.streakTier(Retention, state.day)
	local _, seconds, _, rate = Design4.offlineCoins(Retention, 1, 24 * 3600, 0, 0, if tier then tier.offlineCapHours else 0)
	return rate * seconds / (state.p.sessionMinutes * 60 * state.p.sessionsPerDay)
end

local function passTime(state: any, stages: { any }, dt: number)
	local wall = dt / state.p.active
	earn(state, income(state, stages) * wall * (1 + offlineFactor(state)))
	state.tm += wall
	state.sessionLeft -= wall
	if state.tm >= state.nextQuest and state.questsToday < Quests.dailyClaimCap then
		state.nextQuest = state.tm + state.p.questMinutes * 60
		state.questsToday += 1
		reward(state, math.floor(Quests.tiers.medium.fraction * nextGateCoins(state, stages)))
		addXp(state, Progression.questXp.medium * (Progression.islandXp[stages[state.s].island] or 1))
	end
	if state.sessionLeft <= 0 then
		state.sessionLeft = state.p.sessionMinutes * 60
		state.session += 1
		if (state.session - 1) % state.p.sessionsPerDay == 0 then
			state.day += 1
			state.questsToday = 0
		end
	end
end

local function dodgeFactor(st: any, rarity: string): number
	local ev = Combat.evasion
	local tier = math.min(ev.maxTier, (ev.byRarity[rarity] or 1) + (ev.islandBonus[st.island] or 0))
	return 1 / (1 - ev.tiers[tier].dodgeChance)
end

local function playerView(state: any): any
	return {
		coins = state.bank, tames = state.tames, rebirths = state.reb, upgrades = state.stand, index = state.index,
		stages = {}, level = state.level,
	}
end

-- A gate that asks for a stand level is met from the bank (the player walks to the stand and buys it).
local function meetUpgradeGate(state: any, nxt: any)
	local g = gateOf(nxt, "Upgrade")
	if g == nil then
		return
	end
	while state.stand[g.upgradeId] < g.level do
		local c = Costs.upgradeCost(upgradeById[g.upgradeId], state.stand[g.upgradeId] + 1)
		if state.bank < c then
			return
		end
		state.bank -= c
		state.standCoins += c
		state.stand[g.upgradeId] += 1
	end
end

-- One tame, then spending. Returns true when the player entered the next stage (state.s moved on).
local function tameOnce(state: any, stages: { any }, endgame: boolean): boolean
	local st = stages[state.s]
	local rng = rngFn(state)
	local luck = luckNow(state)
	local best = "Common"
	for i = 1, state.p.bestOf do
		local r = Rolls.pickStageRarity(Rarities, st.rarityWeights, luck, rng)
		if i == 1 or RANK[r] > RANK[best] then
			best = r
		end
	end
	local hp = rarityById[best].hitsToTame * Combat.hp.hpMultiplier[best] * st.toughness
	local seconds = hp / dps(state, stages) * dodgeFactor(st, best)
	local key = st.island .. ":" .. Rolls.bandOf(st.index) .. ":" .. best
	local log = state.ttk[key]
	if log == nil then
		log = {}
		state.ttk[key] = log
	end
	table.insert(log, seconds)
	passTime(state, stages, state.p.seekSeconds + seconds)
	state.tames += 1
	local creatureId, rarity, finish = rollAt(state, st, best, luck)
	addCreature(state, creatureId, rarity, finish, st.order, stages)
	tameXp(state, st, rarity, indexCatch(state, stages, creatureId, rarity))

	while true do
		local nxt = stages[state.s + 1]
		local need = 0
		if nxt then
			local rg = gateOf(nxt, "Rebirths")
			need = if rg then rg.count else 0
		end
		if endgame or state.reb < need then
			local rc = Costs.rebirthCost(Economy, state.reb)
			if state.bank >= rc and state.s >= Economy.rebirth.minHighestStage then
				-- Coins reset; every stand in keepUpgrades stays (all four since pass 4).
				state.bank, state.sink = 0, 0
				local kept: { [string]: boolean } = {}
				for _, id in Economy.rebirth.keepUpgrades do
					kept[id] = true
				end
				for id in state.stand do
					if not kept[id] then
						state.stand[id] = 1
					end
				end
				state.reb += 1
				local p = Economy.rebirth.defaultPerk
				state.perks[p] = (state.perks[p] or 0) + 1
				table.insert(state.rebirthAt, state.tm)
				if endgame then
					return false
				end
				continue
			end
			return false
		end
		if nxt == nil then
			return false
		end
		meetUpgradeGate(state, nxt)
		local status = Gates.status(nxt, nil, playerView(state), Creatures)
		if #status.missing > 0 then
			state.stuckOn = status.missing[1].kind
			return false
		end
		state.stuckOn = nil
		if state.bank >= status.coinCost then
			state.bank -= status.coinCost
			state.gateCoins += status.coinCost
			state.s += 1
			state.arrive[state.s] = state.tm
			state.arriveDay[state.s] = state.day
			state.arriveLevel[state.s] = state.level
			return true
		end
		return false
	end
end

Pacing.tameOnce = tameOnce

-- Plays from the current state until the next stage is entered (true) or the horizon passes (false).
-- Arrival rewards of the new stage are NOT paid here (the tuner prices the gate after it first).
-- stopOnRebirth: also stop (false) as soon as a rebirth happens (the tuner prices rebirths with it).
function Pacing.runToNext(state: any, stages: { any }, horizonSeconds: number?, stopOnRebirth: boolean?): boolean
	local horizon = horizonSeconds or 6000 * 60
	if state.slotOrders == nil then
		state.slotOrders = slotOrders(stages)
	end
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

-- Full run with details: the final state (arrive, arriveDay, arriveLevel, arriveInfo, levelAt, rebirthAt, ttk).
function Pacing.run(stages: { any }, seed: number, profile: Profile?, lastOrder: number?): any
	local state = Pacing.newState(seed, profile)
	state.slotOrders = slotOrders(stages)
	Pacing.arrivalRewards(state, stages)
	local last = lastOrder or #stages
	while state.s < last do
		if not Pacing.runToNext(state, stages) then
			break
		end
		Pacing.arrivalRewards(state, stages)
	end
	return state
end

-- Seconds to first entry of every stage for one seed.
function Pacing.simulate(stages: { any }, seed: number, profile: Profile?): { [number]: number }
	return Pacing.run(stages, seed, profile).arrive
end

-- Minutes to first entry of every stage, averaged over SEEDS seeds.
function Pacing.averageReach(stages: { any }, profile: Profile?, lastOrder: number?): { [number]: number }
	local sums: { [number]: number } = {}
	local last = lastOrder or #stages
	for seed = 1, Pacing.SEEDS do
		local state = Pacing.run(stages, seed, profile, last)
		for order = 1, last do
			assert(state.arrive[order] ~= nil, "seed " .. seed .. " never reaches stage " .. order .. " (stuck on " .. tostring(state.stuckOn) .. ")")
			sums[order] = (sums[order] or 0) + state.arrive[order] / Pacing.SEEDS / 60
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
