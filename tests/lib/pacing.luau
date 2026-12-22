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
local Movement = require("../../src/Shared/Config/Movement") :: any
local QuestsCfg = Quests
local QuestLogic = require("../../src/Shared/Logic/Quests")
local BudgetCfg = require("../../src/Shared/Config/EconBudget") :: any
local EconBudget = require("../../src/Shared/Logic/EconBudget")
local UnlocksCfg = require("../../src/Shared/Config/Unlocks") :: { any }
local SessionsCfg = require("../../src/Shared/Config/Sessions") :: any
local BlastersCfg = require("../../src/Shared/Config/Blasters") :: any
local BlasterTiers = require("../../src/Shared/Logic/BlasterTiers")

local Pacing = {}
Pacing.SEEDS = 6

-- Pass 9 additions to the profile (econ9, docs/economy9.md):
--   aimSeconds + seekStuds / speed = time to reach and line up the next creature. speed comes from Config.Movement
--     (walk 20, sprint x1.5) and the share of travel spent sprinting; pass 4's 5.0 s at Roblox's 16 studs/s was
--     1.5 s + 56 studs. gateWalkStuds: the walk from where the gate opens into the new stage.
--   firstSessionMinutes: a new player's first sitting (the first hour is played in one go, no away coins in it).
--   claimSeconds: how long a finished quest or milestone waits before the player claims it.
--   flockJoin: share of Golden Flocks (every Economy.flock.intervalSeconds of play) the player joins, 2 tames each.
--   rushAccept: share of rush offers taken (all succeed: 12 tames in 5 minutes is about 2 minutes of play).
--   onboarding: true = the first session pays the onboarding cards' seconds (ONBOARDING below).
--   assistRate: share of tames that also give an assist tame (Team Tame, creatures/teamtame9; 0 = solo play).
export type Profile = {
	name: string, accuracy: number, aimSeconds: number, seekStuds: number, sprintShare: number, gateWalkStuds: number,
	active: number, bestOf: number, chest: number, sink: number, damagePoints: number, coinPoints: number,
	sessionMinutes: number, firstSessionMinutes: number, sessionsPerDay: number, starRate: number, claimSeconds: number,
	flockJoin: number, rushAccept: number, onboarding: boolean, assistRate: number?,
	buyer: Buyer?, -- robux12: what a paying player adds (nil = the free player every other test pins)
}
-- robux12 (docs/robux12.md F4). Everything the store sells that speeds progress, at once.
export type Buyer = { pen: number, petSlots: number, coins: number, coinBonus: number, animals: number, luck: number, ticketsPerIsland: number }
Pacing.TYPICAL = {
	name = "typical", accuracy = 0.70, aimSeconds = 1.5, seekStuds = 56, sprintShare = 0.3, gateWalkStuds = 90, active = 0.75,
	bestOf = 1, chest = 0.7, sink = 0.35, damagePoints = 0.30, coinPoints = 0.30, sessionMinutes = 30, firstSessionMinutes = 60,
	sessionsPerDay = 1, starRate = 0, claimSeconds = 20, flockJoin = 0.5, rushAccept = 0.6, onboarding = true,
} :: Profile
Pacing.ENGAGED = {
	name = "engaged", accuracy = 0.90, aimSeconds = 1.2, seekStuds = 37, sprintShare = 0.7, gateWalkStuds = 90, active = 0.90,
	bestOf = 2, chest = 1.0, sink = 0.30, damagePoints = 0.40, coinPoints = 0.40, sessionMinutes = 60, firstSessionMinutes = 60,
	sessionsPerDay = 2, starRate = 1, claimSeconds = 8, flockJoin = 0.9, rushAccept = 0.9, onboarding = true,
} :: Profile
-- The design review's day 3 to 7 player (docs/retention9.md 3.1): typical skill, one 20-minute session a day.
Pacing.DAILY20 = table.clone(Pacing.TYPICAL) :: Profile
Pacing.DAILY20.name = "daily20"
Pacing.DAILY20.sessionMinutes = 20
Pacing.DAILY20.firstSessionMinutes = 20

-- The most a buyer can be: every pass, every shop animal (so the 75% cap is reached), luck boosts without a break, the
-- every gate ticket the store will sell, and Auto Tag finding the next creature. Typical in everything money does not
-- touch. (Auto Tag fires at half rate through the same cooldown, so it saves aiming, not hits.)
local StoreCfg = require("../../src/Shared/Config/Store") :: any
Pacing.BUYER = table.clone(Pacing.TYPICAL) :: Profile
Pacing.BUYER.name = "buyer"
Pacing.BUYER.accuracy = 0.75
Pacing.BUYER.aimSeconds = 0.5
Pacing.BUYER.buyer = {
	pen = 10 + StoreCfg.starter.penSlots, petSlots = 2, coins = 2, coinBonus = StoreCfg.vip.coinBonus, animals = StoreCfg.exclusives.penShareCap,
	luck = Economy.luck.luckBoostMultiplier, ticketsPerIsland = StoreCfg.gateTicketsPerIsland,
}

-- Average travel speed (studs/s) from Config.Movement and the share of travel spent sprinting.
function Pacing.speed(p: Profile): number
	local walk = Movement.baseWalkSpeed
	local sprint = math.min(Movement.maxWalkSpeed, walk * Movement.sprintMultiplier)
	return 1 / ((1 - p.sprintShare) / walk + p.sprintShare / sprint)
end
function Pacing.seekSeconds(p: Profile): number
	return p.aimSeconds + p.seekStuds / Pacing.speed(p)
end

-- First-session seconds the onboarding takes on top of play (cards read, the bridge walked), by trigger. A card is
-- about 5 s on a phone; the bridge from the plot to Meadow_01 is 262 studs (Movement.luau: 13.1 s at walk speed).
local ONBOARDING: { [string]: number } = {
	-- R1 quiet first minute (Config.Onboarding, flow9): four cards in ten minutes, the rest are hint chips
	tame0 = 1, -- the "Tap to paint it" chip and the 15-stud walk to the reserved creature
	tame1 = 5, -- PenIntro card
	bridge = 262, -- studs, walked once after the first tame
	stage2 = 2, -- AwayEarnings and QuestsIntro chips
	level3 = 10, -- SkillsIntro card: open the tree, buy a node
	stage3 = 10, -- PetsIntro card: open Pets, equip
	stage4 = 3, -- PetUpgradeIntro chip
	stage5 = 1, -- GoalChip chip
}
Pacing.ONBOARDING = ONBOARDING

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
		blaster = 1, -- pass 9: the blaster tier in hand (Config.Blasters order); bought from the sink pot
		level = 1, xp = 0, tames = 0, luckUntil = 0,
		index = {} :: { [string]: { count: number } }, species = 0, milestones = 0,
		sessionLeft = p.firstSessionMinutes * 60, session = 1, day = 1,
		arrive = { [1] = 0 } :: { [number]: number }, arriveDay = { [1] = 1 } :: { [number]: number },
		arriveLevel = { [1] = 1 } :: { [number]: number }, arriveSession = { [1] = 1 } :: { [number]: number }, arriveInfo = {} :: { [number]: any },
		levelAt = {} :: { [number]: number }, rebirthAt = {} :: { number },
		ttk = {} :: { [string]: { number } }, rewardCoins = 0, earned = 0, standCoins = 0, gateCoins = 0,
		stuckOn = nil :: string?,
		-- pass 9
		q = { day = 1, claimedToday = 0, totalClaimed = 0, counter = 0, active = {}, drawn = {} } :: any,
		pendingClaims = {} :: { any }, -- { at, kind, coins, xp, luck }
		milestoneDone = { tames = 0, species = 0 } :: { [string]: number },
		nextFlock = Economy.flock.intervalSeconds, nextRush = Retention.rush.everyMinutes * 60, rushLeft = 0, rushAt = 0,
		stamps = {} :: { [string]: boolean }, stampCount = 0, alphas = 0, onb = {} :: { [string]: boolean },
		firstFuse = false, sourceCoins = {} :: { [string]: number }, bonusPoints = 0,
		sessionStart = 0, giftIdx = 1, spunToday = false,
		log = nil :: { any }?, samples = nil :: { any }?, nextSample = 0,
	}
end

-- Turns on the event log (timeline runs only; the tuner never logs).
function Pacing.enableLog(state: any)
	state.log = {}
	state.samples = {}
end

local function logEvent(state: any, kind: string, a: any?, b: any?)
	local log = state.log
	if log then
		table.insert(log, { t = state.tm, kind = kind, a = a, b = b })
	end
end
Pacing.logEvent = logEvent

local function cloneQuests(q: any): any
	local c = table.clone(q)
	c.drawn = table.clone(q.drawn)
	c.active = {}
	for i, quest in q.active do
		c.active[i] = table.clone(quest)
	end
	return c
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
	c.arriveSession = table.clone(state.arriveSession)
	c.arriveInfo = table.clone(state.arriveInfo)
	c.levelAt = table.clone(state.levelAt)
	c.rebirthAt = table.clone(state.rebirthAt)
	c.ttk = {} -- the log is per run segment; clones start their own
	c.q = cloneQuests(state.q)
	c.pendingClaims = table.clone(state.pendingClaims)
	c.milestoneDone = table.clone(state.milestoneDone)
	c.stamps = table.clone(state.stamps)
	c.onb = table.clone(state.onb)
	c.sourceCoins = table.clone(state.sourceCoins)
	c.log, c.samples = nil, nil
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
	return Design4.pointsTotal(Progression, state.level, state.reb, state.bonusPoints or 0)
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
	return math.floor(standValue(state, "PenSpace")) + math.floor(perk(state, "Pen")) + (if state.p.buyer then state.p.buyer.pen else 0)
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
	if state.p.buyer and slots > 0 then
		slots += state.p.buyer.petSlots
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
	return standValue(state, "PaintStrength") * (1 + treeDamage(state) + petDamage + perk(state, "Paint") + Pacing.blasterTier(state).damage)
end

local function fireRate(state: any): number
	return math.min(Combat.blaster.caps.fireRate, standValue(state, "FireRate") * (1 + treeFire(state) + Pacing.blasterTier(state).fireRate))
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
	local b = state.p.buyer
	local bonus = petCoins + treeCoins(state) + streakCoins(state) + (if b then b.coinBonus else 0)
	return sum * (if b then (1 + b.animals) * b.coins else 1) * Costs.rebirthMultiplier(Economy, state.reb) * (1 + perk(state, "Income")) * (1 + bonus)
end
Pacing.income = income
Pacing.penCap = penCap

local function luckNow(state: any): number
	local l = (if state.p.buyer then state.p.buyer.luck elseif state.tm < state.luckUntil then Economy.luck.luckBoostMultiplier else 1) * (1 + perk(state, "Luck"))
	return math.min(Economy.luck.cap, l)
end

------------------------------------------------------------------------ progression
local podOfIsland: { [string]: string } = {}
for _, e in EggsCfg.Eggs do
	if e.minRarity == nil and podOfIsland[e.island] == nil then
		podOfIsland[e.island] = e.id
	end
end
local fusionStage = 8
for _, f in UnlocksCfg do
	if f.id == "Fusion" and f.stage then
		fusionStage = f.stage
	end
end

local eggTame: (any, { any }, string, any) -> () -- forward

local function nextGateCoins(state: any, stages: { any }): number
	return Progress.nextGateCoins(stages, state.s, Economy)
end

local function addXp(state: any, amount: number, stages: { any }?)
	local before = state.level
	state.level, state.xp = Design4.addXp(Progression, state.level, state.xp, amount)
	for l = before + 1, state.level do
		state.levelAt[l] = state.tm
		logEvent(state, "Level", l)
		-- Level rewards (Progression.levelRewards, Server/Data/Pass4): a pod of the current island every 5th level,
		-- a luck boost every 10th.
		if stages and l % 5 == 0 and Progression.levelRewards.every5 then
			local here = stages[state.s]
			local pod = podOfIsland[here.island]
			if pod then
				eggTame(state, stages, pod, here)
				logEvent(state, "Pod", "Level")
			end
		end
		if l % 10 == 0 and Progression.levelRewards.every10 then
			state.luckUntil = math.max(state.luckUntil, state.tm) + Progression.levelRewards.every10.minutes * 60
		end
	end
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
		logEvent(state, "Stand", bestId, state.stand[bestId])
	end
end

-- Pass 9 blasters (Config.Blasters): the next tier is bought from the sink pot once its stage is reached and the pot
-- holds its price (the pot is otherwise the stands' and the unmodelled pets'). Its damage and fire rate percents add
-- to the tree's (CombatService's one combiner); splash is left out, so the model is a little slow, never fast.
local BLASTER_LIST = BlasterTiers.list(BlastersCfg)
local BLASTER_CONFIG = { Blasters = BlastersCfg, Stages = require("../../src/Shared/Config/Stages") :: { any }, Economy = Economy }
Pacing.blasters = true
function Pacing.blasterTier(state: any): any
	return BLASTER_LIST[state.blaster or 1] or BLASTER_LIST[1]
end
local function buyBlaster(state: any)
	if not Pacing.blasters then
		return
	end
	local nxt = BLASTER_LIST[(state.blaster or 1) + 1]
	if nxt == nil or state.s < nxt.unlockStage then
		return
	end
	local price = BlasterTiers.price(BLASTER_CONFIG, nxt)
	if price > state.sink * (1 - STAND_SHARE) then
		return -- from the part of the pot the stands leave alone (the pets, fusion and pods share)
	end
	state.sink -= price
	state.blaster = nxt.order
	logEvent(state, "Blaster", nxt.id, price)
end

local function earn(state: any, coins: number)
	state.earned += coins
	state.bank += coins * (1 - state.p.sink)
	state.sink += coins * state.p.sink
	buyStands(state)
	buyBlaster(state)
end

-- A reward is paid whole into the bank (it is aimed at the gate). source: for the share table (timeline only).
local function reward(state: any, coins: number, source: string?)
	state.bank += coins
	state.rewardCoins += coins
	local key = source or "Other"
	state.sourceCoins[key] = (state.sourceCoins[key] or 0) + coins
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

-- Stage Stamps (docs/retention9.md R5): every species of a stage in the Index. Derived; paid only once
-- Config.Retention.stamps exists (gateFraction of the next gate and xp).
local function checkStamps(state: any, stages: { any })
	for o = 1, state.s do
		local st = stages[o]
		if not state.stamps[st.id] then
			-- the stamp set (Logic/StageStamps): species that spawn there without luck, no rarer than maxRarity
			local maxRank = RANK[(Retention.stamps and Retention.stamps.maxRarity) or "Epic"] or 4
			local all = true
			for _, id in st.species do
				local r = creatureById[id] and creatureById[id].rarity
				if r and RANK[r] <= maxRank and (st.rarityWeights[r] or 0) > 0 and state.index[id] == nil then
					all = false
					break
				end
			end
			if all then
				state.stamps[st.id] = true
				state.stampCount += 1
				logEvent(state, "Stamp", st.id)
				local cfg = Retention.stamps
				if cfg then
					-- priced on the current gate, as Engine does (Progress.indexRewardBase)
					reward(state, math.floor((cfg.gateFraction or 0) * Progress.indexRewardBase(stages, state.s, Economy)), "Stamp")
					addXp(state, cfg.xp or 0, stages)
					if cfg.pointEvery and state.stampCount % cfg.pointEvery == 0 then
						state.bonusPoints = (state.bonusPoints or 0) + 1
					end
				end
			end
		end
	end
end

-- Retention milestones (Config.Retention.milestones, Server/Retention): tames and species, claimed by the player.
local function queueClaim(state: any, kind: string, coins: number, xp: number, extra: any?)
	table.insert(state.pendingClaims, { at = state.tm + state.p.claimSeconds, kind = kind, coins = coins, xp = xp, extra = extra })
end

local function checkMilestones(state: any, stages: { any })
	local m = Retention.milestones
	local function track(key: string, list: { number }, count: number, r: any)
		local done = state.milestoneDone[key]
		while done < #list and count >= list[done + 1] do
			done += 1
			local at = if key == "tames" and m.tameRewardAt then m.tameRewardAt[list[done]] else nil
			local rr = at or r
			queueClaim(state, "Milestone", math.floor(rr.gateFraction * nextGateCoins(state, stages)), rr.xp, key)
		end
		state.milestoneDone[key] = done
	end
	track("tames", m.tames, state.tames, m.tameReward)
	track("species", m.species, state.species, m.speciesReward)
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
	logEvent(state, "Species", creatureId, rarity)
	local base = Progress.indexRewardBase(stages, state.s, Economy)
	reward(state, Progress.firstCatchCoins(rarity, base, Economy), "Index")
	local reached = math.floor(state.species / Economy.index.milestoneEvery)
	while state.milestones < reached do
		state.milestones += 1
		local r = Progress.milestoneReward(state.milestones, Economy)
		logEvent(state, "IndexMilestone", state.milestones, r.kind)
		if r.kind == "Coins" then
			reward(state, Progress.milestoneCoins(r, base), "Index")
		elseif r.kind == "LuckBoost" then
			state.luckUntil = math.max(state.luckUntil, state.tm) + r.minutes * 60
		end
	end
	checkStamps(state, stages)
	return true
end

local function tameXp(state: any, st: any, rarity: string, isNew: boolean, stages: { any })
	local base = (Progression.tameXp[rarity] or 0) * (Progression.islandXp[st.island] or 1)
	addXp(state, base * (if isNew then Progression.firstCatchMultiplier else 1), stages)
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

-- One free pod (first-entry Egg reward, level pod): a stage egg rolls its own stage, an island pod the stage it is won on.
eggTame = function(state: any, stages: { any }, eggId: string, here: any)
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
	tameXp(state, stage, finalRarity, indexCatch(state, stages, creatureId, finalRarity), stages)
end

------------------------------------------------------------------------ quests (Config.Quests through Logic/Quests)
local function slotCount(state: any): number
	local n = 0
	for _, o in state.slotOrders or {} do
		if state.s >= o then
			n += 1
		end
	end
	return n
end

local function questCtx(state: any, stages: { any }): any
	local hasNew = false
	for o = 1, state.s do
		for _, id in stages[o].species do
			if state.index[id] == nil then
				hasNew = true
				break
			end
		end
		if hasNew then
			break
		end
	end
	local gate = nextGateCoins(state, stages)
	return {
		position = Progress.position(state.s, #stages), highestStage = state.s, island = stages[state.s].island,
		nextGate = gate, equippedCount = slotCount(state),
		hasUnopenedChest = state.s >= 1, canEquip = false, hasIncome = #state.pen > 0,
		canVisit = state.s < #stages and state.bank >= gate * 0.8, hasNewSpecies = hasNew,
		hasLevelablePet = slotCount(state) > 0, hasAlpha = state.alphas > 0, rng = rngFn(state),
		coinShare = EconBudget.sessionShare(BudgetCfg, state.s),
	}
end

local function fillQuests(state: any, stages: { any })
	if not state.questsOpen then
		return
	end
	local q = state.q
	local open = QuestLogic.openSlots(q, QuestsCfg)
	if open <= 0 then
		return
	end
	local ctx = questCtx(state, stages)
	for _ = 1, open do
		local quest, def = QuestLogic.draw(QuestsCfg, ctx, q.active, q.drawn)
		if quest == nil or def == nil then
			break
		end
		q.counter += 1
		quest.id = "q" .. q.counter
		QuestLogic.noteDrawn(q, def.id)
		table.insert(q.active, quest)
	end
end

local function questEvent(state: any, stages: { any }, ev: any)
	if not state.questsOpen then
		return
	end
	local applied = QuestLogic.apply(state.q, ev, QuestsCfg)
	for _, quest in applied.completed do
		queueClaim(state, "Quest", QuestLogic.rewardCoins(quest, nextGateCoins(state, stages), QuestsCfg.minCoins),
			Progression.questXp[quest.tier] or 0, quest)
	end
end

-- Claims everything whose claim time has come (quests, milestones, rush).
local function settleClaims(state: any, stages: { any })
	if #state.pendingClaims == 0 then
		return
	end
	local keep = {}
	local list = state.pendingClaims
	state.pendingClaims = keep
	for _, c in list do
		if c.at <= state.tm then
			reward(state, c.coins, c.kind)
			addXp(state, c.xp * (Progression.islandXp[stages[state.s].island] or 1), stages)
			logEvent(state, c.kind, if c.kind == "Quest" then c.extra.def else c.extra)
			if c.kind == "Quest" then
				local q = state.q
				-- by id: a cloned state (the tuner's) holds copies of the quest tables, not the ones queued here
				for i, quest in q.active do
					if quest.id == c.extra.id then
						table.remove(q.active, i)
						break
					end
				end
				q.claimedToday += 1
				q.totalClaimed += 1
				if c.extra.bonus and c.extra.bonus.kind == "LuckBoost" then
					state.luckUntil = math.max(state.luckUntil, state.tm) + (c.extra.bonus.minutes or 0) * 60
				end
				fillQuests(state, stages)
			end
		else
			table.insert(keep, c)
		end
	end
end

-- Away coins: one capped claim at the start of every session after the first (a lump on the welcome-back card).
local function offlineClaim(state: any, stages: { any })
	local tier = Design4.streakTier(Retention, state.day)
	local away = 24 * 3600 / state.p.sessionsPerDay - state.p.sessionMinutes * 60
	local _, seconds, _, rate = Design4.offlineCoins(Retention, 1, math.max(0, away), 0, 0, if tier then tier.offlineCapHours else 0, state.s)
	local coins = income(state, stages) * seconds * rate
	if coins > 0 then
		earn(state, coins)
		state.sourceCoins.Offline = (state.sourceCoins.Offline or 0) + coins
		logEvent(state, "Offline", coins)
	end
end

local function newSession(state: any, stages: { any })
	state.sessionLeft = state.p.sessionMinutes * 60
	state.session += 1
	state.sessionStart, state.giftIdx = state.tm, 1
	if (state.session - 1) % state.p.sessionsPerDay == 0 then
		state.day += 1
		state.spunToday = false
		QuestLogic.rotate(state.q, state.day * QuestLogic.SECONDS_PER_DAY)
		fillQuests(state, stages)
		logEvent(state, "Daily", state.day)
	end
	logEvent(state, "Session", state.session)
	offlineClaim(state, stages)
end

-- Extra reward sources still being built (Config.EconBudget, `live` ones only): their budgeted minutes of
-- progress per hour, paid as a steady stream so the tuner prices gates with them in.
local EXPLICIT: { [string]: boolean } = { PlaytimeGift = true, DailySpin = true, StageStamp = true, StarterNest = true } -- paid where they fall
local function budgetStream(state: any, stages: { any }, wall: number)
	for _, src in EconBudget.liveSources(BudgetCfg) do
		if EXPLICIT[src.id] then
			continue
		end
		local rate = EconBudget.progressRate(BudgetCfg, stages, Economy, state.s)
		reward(state, src.minutesPerHour * rate * wall / 60, src.id)
	end
end

-- Golden Flock: every intervalSeconds of play; a joining player tames 2 of its creatures (Rare..Legendary that the
-- stage carries), each paying tameRewardIncomeSeconds of its own income on top.
local function flockTames(state: any, stages: { any })
	local st = stages[state.s]
	local rng = rngFn(state)
	local w: { [string]: number } = {}
	local any = false
	for r, v in Economy.flock.rarityWeights do
		if st.rarityWeights[r] then
			w[r] = v
			any = true
		end
	end
	if not any then
		w = { Rare = 1 }
		if not st.rarityWeights.Rare then
			w = { Uncommon = 1 }
		end
	end
	for _ = 1, 2 do
		local rarity = Rolls.pickStageRarity(Rarities, w, 1, rng)
		local creatureId, finalRarity, finish = rollAt(state, st, rarity, luckNow(state) * Economy.flock.finishLuckMultiplier)
		addCreature(state, creatureId, finalRarity, finish, st.order, stages)
		state.tames += 1
		reward(state, LAD[finalRarity] * st.incomeScale * Economy.flock.tameRewardIncomeSeconds, "Flock")
		local isNew = indexCatch(state, stages, creatureId, finalRarity)
		tameXp(state, st, finalRarity, isNew, stages)
		questEvent(state, stages, { kind = "Tame", rank = RANK[finalRarity], island = st.island, source = "Flock", isNew = isNew })
	end
	logEvent(state, "Flock")
end

-- Config.Sessions: a gift or spin-wheel reward (Logic/Sessions9.bundle; coins on the next gate).
local function sessionReward(state: any, stages: { any }, r: any, source: string)
	if r.gateFraction then
		-- Server/Data/Pass4.grantBundle: gift and spin coins x EconBudget.sessionShare past Candy_10
		local share = EconBudget.sessionShare(BudgetCfg, state.s)
		reward(state, math.max(1, math.floor(math.floor(r.gateFraction * nextGateCoins(state, stages)) * share)), source)
	end
	if r.luckMinutes then
		state.luckUntil = math.max(state.luckUntil, state.tm) + r.luckMinutes * 60
	end
	if r.points then
		state.bonusPoints += r.points
	end
	if r.pod == "CurrentIsland" then
		local here = stages[state.s]
		local pod = podOfIsland[here.island]
		if pod then
			eggTame(state, stages, pod, here)
			logEvent(state, "Pod", source)
		end
	end
	logEvent(state, source, r.gateFraction or r.luckMinutes or r.points or r.pod)
end

local function spin(state: any, stages: { any })
	local total = 0
	for _, seg in SessionsCfg.spin.segments do
		total += seg.weight
	end
	local x = rand(state) * total
	for _, seg in SessionsCfg.spin.segments do
		x -= seg.weight
		if x < 0 then
			sessionReward(state, stages, seg.reward, "Spin")
			return
		end
	end
end

-- Playtime gifts at their minute of the session (the ladder stops at 30 minutes), the daily spin once a day from
-- the DailyGift unlock, and the spin the last gift gives.
local function sessionGifts(state: any, stages: { any })
	local gifts = SessionsCfg.gifts
	while state.giftIdx <= #gifts and state.tm - state.sessionStart >= gifts[state.giftIdx].minute * 60 do
		local r = gifts[state.giftIdx].reward
		state.giftIdx += 1
		sessionReward(state, stages, r, "Gift")
		for _ = 1, r.spins or 0 do
			spin(state, stages)
		end
	end
	if not state.spunToday and Design4.featureUnlocked(UnlocksCfg, "DailyGift", state.s, state.level, state.tames) then
		state.spunToday = true
		spin(state, stages)
	end
end

local function passTime(state: any, stages: { any }, dt: number, direct: boolean?)
	local wall = if direct then dt else dt / state.p.active
	local inc = income(state, stages) * wall
	earn(state, inc)
	budgetStream(state, stages, wall)
	questEvent(state, stages, { kind = "EarnCoins", amount = inc })
	state.tm += wall
	state.sessionLeft -= wall
	if state.samples and state.tm >= state.nextSample then
		state.nextSample += 60
		table.insert(state.samples, { t = state.tm, coins = state.bank + state.sink, bank = state.bank, income = income(state, stages), stage = state.s, level = state.level, tames = state.tames })
	end
	-- Golden Flock (from Meadow_02: before that the first-session player is still in the tutorial)
	if state.tm >= state.nextFlock then
		state.nextFlock += Economy.flock.intervalSeconds
		if state.s >= 2 and rand(state) < state.p.flockJoin then
			flockTames(state, stages)
		end
	end
	-- Rush quests (Retention.rush): offered every everyMinutes of play once RushQuests unlocks.
	if state.rushOpen and state.tm >= state.nextRush and state.rushLeft <= 0 then
		state.nextRush = state.tm + Retention.rush.everyMinutes * 60
		if rand(state) < state.p.rushAccept then
			state.rushLeft = 12
			state.rushAt = state.tm
		end
	end
	settleClaims(state, stages)
	sessionGifts(state, stages)
	if state.sessionLeft <= 0 then
		newSession(state, stages)
	end
end

-- Wall seconds that are not tames (cards, walking): time passes and income ticks, nothing is tamed.
local function overhead(state: any, stages: { any }, seconds: number)
	if seconds > 0 then
		passTime(state, stages, seconds, true)
	end
end

local function onboardingStep(state: any, stages: { any }, key: string, seconds: number)
	if state.p.onboarding and state.session == 1 and not state.onb[key] then
		state.onb[key] = true
		overhead(state, stages, seconds)
	end
end

-- Everything the first entry into state.s pays (first-entry rewards, the chest, the stage's XP).
function Pacing.arrivalRewards(state: any, stages: { any })
	local st = stages[state.s]
	if state.s > 1 then
		logEvent(state, "Gate", st.id)
		-- the walk from the gate into the new stage
		overhead(state, stages, state.p.gateWalkStuds / Pacing.speed(state.p))
	end
	for _, r in st.firstEntry do
		if r.kind == "Coins" then
			reward(state, Progress.firstEntryCoins(st, r, stages, Economy, nil), "FirstEntry")
		elseif r.kind == "LuckBoost" then
			state.luckUntil = math.max(state.luckUntil, state.tm) + r.minutes * 60
			logEvent(state, "Luck", "FirstEntry")
		elseif r.kind == "Egg" then
			eggTame(state, stages, r.eggId, st)
			logEvent(state, "Pod", "FirstEntry")
		elseif r.kind == "PetSlot" then
			logEvent(state, if slotCount(state) == 1 then "FirstPet" else "PetSlot", st.id)
		end
	end
	if table.find(st.mechanics, "Alpha") then
		state.alphas += 1
	end
	-- The typical player finds 70% of chests: paid as that share of every chest, so no seed swings on one.
	reward(state, state.p.chest * Progress.chestCoins(st, stages, Economy), "Chest")
	addXp(state, state.p.chest * Progression.chestXp * (Progression.islandXp[st.island] or 1), stages)
	if rand(state) < state.p.chest then
		logEvent(state, "Chest", st.id)
		questEvent(state, stages, { kind = "Chest" })
	end
	questEvent(state, stages, { kind = "VisitStage" })
	if state.s > 1 then
		addXp(state, math.floor(Progression.stageUnlockBase * st.order ^ Progression.stageUnlockExponent + 0.5), stages)
	end
	-- features that open on this stage (Config.Unlocks)
	if not state.questsOpen and Design4.featureUnlocked(UnlocksCfg, "Quests", state.s, state.level, state.tames) then
		state.questsOpen = true
		fillQuests(state, stages)
	end
	if not state.rushOpen and Design4.featureUnlocked(UnlocksCfg, "RushQuests", state.s, state.level, state.tames) then
		state.rushOpen = true
		state.nextRush = state.tm + Retention.rush.everyMinutes * 60
	end
	if not state.firstFuse and state.s >= fusionStage then
		-- the first fuse: a team pet's species holds the copies for one star (every tame is a copy)
		for _, c in state.pen do
			local e = state.index[c.creatureId]
			local need = PetPower.starCopies[c.rarity] and PetPower.starCopies[c.rarity][1] or math.huge
			if e and e.count >= need then
				state.firstFuse = true
				logEvent(state, "FirstFuse", c.creatureId)
				break
			end
		end
	end
	onboardingStep(state, stages, "stage" .. state.s, ONBOARDING["stage" .. state.s] or 0)
	fillQuests(state, stages)
	state.arriveInfo[state.s] = {
		income = income(state, stages), pen = penCap(state), damage = hitDamage(state, stages), fireRate = fireRate(state),
		gate = if stages[state.s + 1] then Progress.gateCoins(stages[state.s + 1]) else 0,
	}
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

-- First rebirths a player takes as soon as they can afford them (once Economy.rebirth.minHighestStage is
-- reached), not only when a gate asks for one: the pass 9 first rebirth is a goal of its own around hour 2 to 3.
Pacing.EAGER_REBIRTHS = 1

local function doRebirth(state: any)
	-- Coins reset; every stand in keepUpgrades stays (all four since pass 4).
	local before = state.bank + state.sink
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
	logEvent(state, "Rebirth", state.reb, before)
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
	if state.tames == 0 then
		onboardingStep(state, stages, "tame0", ONBOARDING.tame0)
	end
	local before = state.tm
	passTime(state, stages, Pacing.seekSeconds(state.p) + seconds)
	state.tames += 1
	local creatureId, rarity, finish = rollAt(state, st, best, luck)
	addCreature(state, creatureId, rarity, finish, st.order, stages)
	local isNew = indexCatch(state, stages, creatureId, rarity)
	tameXp(state, st, rarity, isNew, stages)
	if state.tames == 1 then
		logEvent(state, "FirstTame", creatureId)
		onboardingStep(state, stages, "tame1", ONBOARDING.tame1)
		onboardingStep(state, stages, "bridge", ONBOARDING.bridge / Movement.baseWalkSpeed)
	end
	if state.level >= 3 then
		onboardingStep(state, stages, "level3", ONBOARDING.level3)
	end
	questEvent(state, stages, { kind = "Tame", rank = RANK[rarity], island = st.island, source = "Tag", isNew = isNew })
	-- Team Tame: a co-op player sometimes gets a second creature for the same painting time (source Assist).
	if (state.p.assistRate or 0) > 0 and rand(state) < (state.p.assistRate :: number) then
		local aId, aRarity, aFinish = rollAt(state, st, best, luck)
		addCreature(state, aId, aRarity, aFinish, st.order, stages)
		state.tames += 1
		local aNew = indexCatch(state, stages, aId, aRarity)
		tameXp(state, st, aRarity, aNew, stages)
		questEvent(state, stages, { kind = "Tame", rank = RANK[aRarity], island = st.island, source = "Assist", isNew = aNew })
	end
	-- Pet levels and Alphas are side trips the model does not walk: a levelable pet gets a level about every
	-- 90 s of play, an open Alpha is tamed about a minute after it is there.
	local dt = state.tm - before
	if slotCount(state) > 0 and rand(state) < dt / 90 then
		questEvent(state, stages, { kind = "PetLevel", count = 1 })
	end
	if state.alphas > 0 and rand(state) < dt / 60 then
		state.alphas -= 1
		addXp(state, Progression.alphaXp * (Progression.islandXp[st.island] or 1), stages)
		questEvent(state, stages, { kind = "Alpha" })
		logEvent(state, "Alpha", st.id)
	end
	if state.rushLeft > 0 then
		if state.tm - state.rushAt > Retention.rush.seconds then
			state.rushLeft = 0
		else
			state.rushLeft -= 1
			if state.rushLeft == 0 then
				queueClaim(state, "Rush", math.floor(Retention.rush.gateFraction * nextGateCoins(state, stages)), Progression.rushXp, "Rush")
			end
		end
	end
	checkMilestones(state, stages)
	settleClaims(state, stages)

	while true do
		local nxt = stages[state.s + 1]
		local need = 0
		if nxt then
			local rg = gateOf(nxt, "Rebirths")
			need = if rg then rg.count else 0
		end
		local eager = state.reb < Pacing.EAGER_REBIRTHS and state.s >= Economy.rebirth.minHighestStage
		if endgame or state.reb < need or eager then
			local rc = Costs.rebirthCost(Economy, state.reb)
			if state.bank >= rc and state.s >= Economy.rebirth.minHighestStage then
				doRebirth(state)
				if endgame then
					return false
				end
				continue
			end
			if not eager or endgame or state.reb < need then
				return false
			end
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
		local b = state.p.buyer
		if b and state.bank < status.coinCost and status.coinCost > 0 then
			-- a gate ticket: the coins are paid with Robux, everything else about the gate was already met
			state.tickets = state.tickets or {}
			local used = state.tickets[nxt.island] or 0
			if used < b.ticketsPerIsland then
				state.tickets[nxt.island] = used + 1
				status.coinCost = 0
			end
		end
		if state.bank >= status.coinCost then
			state.bank -= status.coinCost
			state.gateCoins += status.coinCost
			state.s += 1
			state.arrive[state.s] = state.tm
			state.arriveDay[state.s] = state.day
			state.arriveLevel[state.s] = state.level
			state.arriveSession[state.s] = state.session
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
