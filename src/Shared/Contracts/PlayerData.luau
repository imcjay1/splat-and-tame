--!strict
-- Saved player profile: the versioned shape every role agrees on. Orchestrator-owned.
-- Economy and data owns saving/loading (src/Server/Data) and must call PlayerData.migrate
-- on every load. Any new field = bump VERSION + add a migration step here (ask the orchestrator).
-- Pure module: Lune-testable.

-- Pure modules never require each other (Roblox and Lune resolve paths differently).
-- Mirror of Types.OwnedCreature; keep the two identical.
export type OwnedCreature = {
	uid: string,
	creatureId: string,
	rarity: string,
	finish: string,
	tamedAt: number,
	islandId: string,
	stageOrder: number, -- v2: Stage.order where tamed; income = base x Stages[stageOrder].incomeScale
	petXp: number, -- v2: lifetime pet XP (level from Config.Pets)
}

-- 12 Dec quests (additive, no version bump). One rotating quest; see Config/Quests and Logic/Quests.
export type BonusReward = { kind: string, minutes: number?, amount: number? }
export type Quest = {
	id: string, -- unique per player, "q<counter>"
	def: string, -- Config.Quests.pool id
	kind: string, -- event kind that advances it (Config.Quests.kinds)
	tier: string, -- "easy" | "medium" | "hard" (decides the coin fraction)
	target: number, -- whole number >= 1 (EarnCoins: coins)
	progress: number, -- 0..target, only the server writes it
	fraction: number, -- share of the next gate the coin reward was priced at (tier fraction)
	coins: number?, -- 13 Dec QA 2: the coin reward, locked when the quest is drawn (older saves are locked on load)
	island: string?, -- IslandId for island-scoped quests (tame on this island)
	bonus: BonusReward?, -- occasional extra: LuckBoost minutes or PetXp amount
}
export type QuestState = {
	day: number, -- UTC day (floor(os.time() / 86400)) the set was drawn for
	claimedToday: number, -- claims this UTC day (capped by Config.Quests.dailyClaimCap)
	totalClaimed: number, -- lifetime
	counter: number, -- ids drawn so far (also seeds the draw)
	active: { Quest }, -- up to Config.Quests.slots; finished quests stay until claimed
	drawn: { [string]: number }, -- def id -> times drawn today (keeps repeats down)
}

local PlayerData = {}

-- v2 (world spec 8.5, 11 Dec): stages, first visits, chests, highest/last stage, pets; pen entries
-- gain stageOrder and petXp. Rebirth keeps stages (Cameron's decision): see resetForRebirth.
PlayerData.VERSION = 2
-- The DataStore name stays "PlayerData_v1": profiles carry their own version and migrate on load.
PlayerData.DATASTORE_NAME = "PlayerData_v1" -- Economy: one key per player, "u_<userId>"

-- Order of each island's first stage (Config.Stages: 20 per island). Pure modules cannot require
-- Config, so this mirrors it; tests/contracts_playerdata_v2.spec.luau checks the two agree.
PlayerData.ISLAND_FIRST_ORDER = { Home = 1, Meadow = 1, Candy = 21, Crystal = 41, Storm = 61 } :: { [string]: number }
PlayerData.FIRST_STAGE = "Meadow_01"

export type IndexEntry = {
	count: number, -- lifetime tames of this creature
	firstAt: number, -- os.time() of first tame
	finishes: { [string]: boolean }, -- FinishId -> seen
}

export type Data = {
	version: number,

	-- currency
	coins: number,
	lifetimeCoins: number, -- total ever earned, never decreases (analytics, leaderboards)

	-- progression
	rebirths: number,
	upgrades: { [string]: number }, -- UpgradeId -> level, starts at 1
	islands: { [string]: boolean }, -- IslandId -> unlocked. Kept by Economy as "<id>_01 stage unlocked" so old readers work
	indexRewards: { [string]: boolean }, -- IslandId -> set reward claimed

	-- stages (v2)
	stages: { [string]: boolean }, -- StageId -> unlocked (Meadow_01 always true)
	stageVisited: { [string]: boolean }, -- StageId -> first-entry reward granted (also = waypoint attuned)
	chests: { [string]: boolean }, -- StageId -> Paint Chest opened
	alphasTamed: { [string]: boolean }, -- StageId -> that stage's Alpha has been tamed (never offered again)
	highestStage: number, -- highest unlocked Stage.order (1 at the start)
	lastStage: string, -- StageId for the "Continue" button

	-- pets (v2)
	pets: { equipped: { string }, slots: number }, -- equipped CreatureUids (each in pen); slots from stage rewards (pass slots are not saved: Commerce owns the pass)

	-- 12 Dec economy rework (additive, filled by fillMissing on load; no version bump)
	rebirthPerks: { [string]: number }, -- Economy.rebirth.perks id -> level (one level per rebirth); kept across rebirths
	indexMilestone: number, -- Index milestones already granted (every Economy.index.milestoneEvery species)

	-- 12 Dec quests and analytics firsts (additive, filled by fillMissing on load; no version bump)
	quests: QuestState,
	firsts: { [string]: boolean }, -- analytics "first time" markers (FirstPetEquip, FirstChest, ...), never shown to the client

	-- creatures
	pen: { OwnedCreature },
	index: { [string]: IndexEntry }, -- CreatureId -> entry
	pity: { sinceLegendary: number }, -- tames since last Legendary or better

	-- time-based
	daily: { streak: number, lastClaimDay: number }, -- lastClaimDay = floor(os.time()/86400) UTC
	boosts: { luckUntil: number, doubleCoinsUntil: number, inviteUntil: number }, -- os.time()
	eggShop: { restockId: number, bought: { [string]: number } }, -- slot index (as string) -> bought count
	offline: { pendingCoins: number, pendingSeconds: number },
	lastOnlineAt: number, -- os.time() at last save while online; 0 = never

	-- commerce (receipt de-duplication; Commerce owns writes)
	receipts: { [string]: number }, -- PurchaseId -> os.time(), keep newest 100

	-- onboarding and analytics
	funnelStep: number, -- highest Analytics.Funnel step logged
	firstOfferAt: number, -- os.time() an offer was first shown, 0 = never
	stats: {
		tames: number,
		shots: number,
		hits: number,
		playSeconds: number,
		sessions: number,
		firstJoinAt: number,
		mythics: number,
		secrets: number,
		robuxSpent: number,
	},

	settings: { lowEffects: boolean, music: boolean, sfx: boolean, skipCinematics: boolean, reducedMotion: boolean },
}

function PlayerData.default(now: number): Data
	return {
		version = PlayerData.VERSION,
		coins = 0,
		lifetimeCoins = 0,
		rebirths = 0,
		upgrades = { BlasterRange = 1, FireRate = 1, PaintStrength = 1, PenSpace = 1 },
		islands = { Home = true, Meadow = true },
		indexRewards = {},
		stages = { Meadow_01 = true },
		stageVisited = {},
		chests = {},
		alphasTamed = {},
		highestStage = 1,
		lastStage = PlayerData.FIRST_STAGE,
		pets = { equipped = {}, slots = 0 },
		rebirthPerks = {},
		indexMilestone = 0,
		quests = { day = 0, claimedToday = 0, totalClaimed = 0, counter = 0, active = {}, drawn = {} },
		firsts = {},
		pen = {},
		index = {},
		pity = { sinceLegendary = 0 },
		daily = { streak = 0, lastClaimDay = 0 },
		boosts = { luckUntil = 0, doubleCoinsUntil = 0, inviteUntil = 0 },
		eggShop = { restockId = 0, bought = {} },
		offline = { pendingCoins = 0, pendingSeconds = 0 },
		lastOnlineAt = 0,
		receipts = {},
		funnelStep = 0,
		firstOfferAt = 0,
		stats = {
			tames = 0,
			shots = 0,
			hits = 0,
			playSeconds = 0,
			sessions = 0,
			firstJoinAt = now,
			mythics = 0,
			secrets = 0,
			robuxSpent = 0,
		},
		settings = { lowEffects = false, music = true, sfx = true, skipCinematics = false, reducedMotion = false },
	}
end

-- Fill any missing fields from defaults (deep, tables only). Never overwrites existing values.
local function fillMissing(target: { [any]: any }, defaults: { [any]: any })
	for k, v in defaults do
		if target[k] == nil then
			target[k] = if type(v) == "table" then table.clone(v) else v
		elseif type(v) == "table" and type(target[k]) == "table" and next(v) ~= nil and #v == 0 then
			fillMissing(target[k], v)
		end
	end
end

local function firstOrder(islandId: any): number
	return PlayerData.ISLAND_FIRST_ORDER[islandId] or 1
end

-- Migration steps: MIGRATIONS[n] upgrades a version-n profile to version n+1.
local MIGRATIONS: { [number]: (any, number) -> () } = {
	-- v1 -> v2 (pre-launch saves only). Every island the player had keeps its first stage, so nobody
	-- loses access; coins, pen, index and everything else are untouched.
	[1] = function(data, _now)
		local stages = { [PlayerData.FIRST_STAGE] = true }
		local highest = 1
		if type(data.islands) == "table" then
			for islandId, unlocked in data.islands do
				if unlocked == true and islandId ~= "Home" and islandId ~= "Meadow" and PlayerData.ISLAND_FIRST_ORDER[islandId] then
					stages[islandId .. "_01"] = true
					highest = math.max(highest, firstOrder(islandId))
				end
			end
		end
		data.stages = stages
		data.stageVisited = {}
		data.chests = {}
		data.highestStage = highest
		data.lastStage = PlayerData.FIRST_STAGE
		data.pets = { equipped = {}, slots = 0 }
		if type(data.pen) == "table" then
			for _, owned in data.pen do
				if type(owned) == "table" then
					owned.stageOrder = firstOrder(owned.islandId)
					owned.petXp = 0
				end
			end
		end
	end,
}


-- Quests (12 Dec). A hand-edited or corrupt save must never block the quest system or crash a reader, so every
-- field is rebuilt from what is valid. Defined before `normalise` runs (it is called at load, not at require).
local MAX_ACTIVE_QUESTS = 6 -- hard cap on stored quests, above any Config.Quests.slots
local function wholeNumber(v: any, min: number, max: number): number?
	if type(v) == "number" and v == v and v >= min and v <= max then
		return math.floor(v)
	end
	return nil
end
local function cleanBonus(b: any): BonusReward?
	if type(b) ~= "table" or type(b.kind) ~= "string" then
		return nil
	end
	if b.kind == "LuckBoost" then
		local m = wholeNumber(b.minutes, 1, 120)
		return if m then { kind = "LuckBoost", minutes = m } else nil
	elseif b.kind == "PetXp" then
		local a = wholeNumber(b.amount, 1, 100000)
		return if a then { kind = "PetXp", amount = a } else nil
	end
	return nil
end
function PlayerData.normaliseQuests(data: any)
	local raw = data.quests
	local out: QuestState = { day = 0, claimedToday = 0, totalClaimed = 0, counter = 0, active = {}, drawn = {} }
	if type(raw) == "table" then
		out.day = wholeNumber(raw.day, 0, 1e7) or 0
		out.claimedToday = wholeNumber(raw.claimedToday, 0, 1000) or 0
		out.totalClaimed = wholeNumber(raw.totalClaimed, 0, 1e9) or 0
		out.counter = wholeNumber(raw.counter, 0, 1e9) or 0
		if type(raw.drawn) == "table" then
			for k, v in raw.drawn do
				local n = wholeNumber(v, 1, 100)
				if type(k) == "string" and #k <= 40 and n then
					out.drawn[k] = n
				end
			end
		end
		if type(raw.active) == "table" then
			local seen: { [string]: boolean } = {}
			for _, q in raw.active do
				if #out.active >= MAX_ACTIVE_QUESTS then
					break
				end
				if type(q) == "table" and type(q.id) == "string" and #q.id <= 24 and not seen[q.id]
					and type(q.def) == "string" and type(q.kind) == "string" and type(q.tier) == "string" then
					local target = wholeNumber(q.target, 1, 1e12)
					local fraction = if type(q.fraction) == "number" and q.fraction == q.fraction and q.fraction >= 0 and q.fraction <= 1 then q.fraction else nil
					if target and fraction then
						seen[q.id] = true
						local progress = if type(q.progress) == "number" and q.progress == q.progress and q.progress > 0 then math.min(q.progress, target) else 0
						table.insert(out.active, {
							id = q.id, def = q.def, kind = q.kind, tier = q.tier, target = target, progress = progress,
							fraction = fraction, coins = wholeNumber(q.coins, 0, 1e15),
							island = if type(q.island) == "string" then q.island else nil, bonus = cleanBonus(q.bonus),
						})
					end
				end
			end
		end
	end
	data.quests = out
	local firsts: { [string]: boolean } = {}
	if type(data.firsts) == "table" then
		for k, v in data.firsts do
			if type(k) == "string" and #k <= 40 and v == true then
				firsts[k] = true
			end
		end
	end
	data.firsts = firsts
end

-- Invariants that hold after every load, whatever the stored data looked like.
local function normalise(data: any)
	if type(data.stages) ~= "table" then
		data.stages = {}
	end
	if type(data.pen) ~= "table" then
		data.pen = {}
	end
	if type(data.pets) ~= "table" then
		data.pets = { equipped = {}, slots = 0 }
	end
	-- Only true entries keyed by string survive (a hand-edited or corrupt save cannot block an Alpha forever
	-- with junk, nor crash readers)
	local alphas: { [string]: boolean } = {}
	if type(data.alphasTamed) == "table" then
		for k, v in data.alphasTamed do
			if type(k) == "string" and v == true then
				alphas[k] = true
			end
		end
	end
	data.alphasTamed = alphas
	if type(data.pets.equipped) ~= "table" then
		data.pets.equipped = {}
	end
	if type(data.pets.slots) ~= "number" then
		data.pets.slots = 0
	end
	data.stages[PlayerData.FIRST_STAGE] = true
	local inPen: { [string]: boolean } = {}
	for _, owned in data.pen do
		if type(owned) == "table" then
			if type(owned.stageOrder) ~= "number" then
				owned.stageOrder = firstOrder(owned.islandId)
			end
			if type(owned.petXp) ~= "number" then
				owned.petXp = 0
			end
			if type(owned.uid) == "string" then
				inPen[owned.uid] = true
			end
		end
	end
	-- An equipped pet must still be in the pen, and appear once (it may have been released elsewhere).
	local kept, seen = {}, {}
	for _, uid in data.pets.equipped do
		if type(uid) == "string" and inPen[uid] and not seen[uid] then
			seen[uid] = true
			table.insert(kept, uid)
		end
	end
	data.pets.equipped = kept
	if type(data.highestStage) ~= "number" or data.highestStage < 1 then
		data.highestStage = 1
	end
	-- 12 Dec: perk levels are whole numbers >= 0 keyed by string; the milestone count is a whole number >= 0.
	local perks: { [string]: number } = {}
	if type(data.rebirthPerks) == "table" then
		for k, v in data.rebirthPerks do
			if type(k) == "string" and type(v) == "number" and v == v and v >= 1 then
				perks[k] = math.floor(v)
			end
		end
	end
	data.rebirthPerks = perks
	if type(data.indexMilestone) ~= "number" or data.indexMilestone ~= data.indexMilestone or data.indexMilestone < 0 then
		data.indexMilestone = 0
	end
	PlayerData.normaliseQuests(data)
end

-- Accepts nil (new player), an older version or the current version. Returns a valid Data.
-- Errors if the stored version is NEWER than this code (never downgrade-save; Data must not save it).
function PlayerData.migrate(stored: any, now: number): Data
	if type(stored) ~= "table" then
		return PlayerData.default(now)
	end
	local data = stored
	-- There was never a version 0: profiles before versioning had no field and are version 1.
	local v = tonumber(data.version) or 1
	if v > PlayerData.VERSION then
		error(string.format("PlayerData: stored version %d is newer than code version %d", v, PlayerData.VERSION))
	end
	while v < PlayerData.VERSION do
		local step = MIGRATIONS[v]
		assert(step, "PlayerData: missing migration from version " .. v)
		step(data, now)
		v += 1
		data.version = v
	end
	fillMissing(data, PlayerData.default(now))
	normalise(data)
	return data :: Data
end

-- Rebirth (world spec 4.5.4, Cameron 11 Dec): resets coins and upgrade levels ONLY. Keeps islands,
-- stages, stageVisited, chests, highestStage, lastStage, pen, index, pets and pet XP. (12 Dec: Economy then
-- restores the upgrades in Economy.rebirth.keepUpgrades, i.e. Pen Space, and levels a rebirth perk.) Economy calls this
-- from its rebirth handler (after checking the cost) and patches the returned ClientState paths.
function PlayerData.resetForRebirth(d: Data, startCoins: number): { string }
	d.coins = startCoins
	for id in d.upgrades do
		d.upgrades[id] = 1
	end
	return { "coins", "upgrades" }
end

-- What the client is allowed to see. Field names here are the StatePatch paths.
export type ClientState = {
	coins: number,
	rebirths: number,
	upgrades: { [string]: number },
	islands: { [string]: boolean },
	indexRewards: { [string]: boolean },
	stages: { [string]: boolean },
	stageVisited: { [string]: boolean },
	chests: { [string]: boolean },
	highestStage: number,
	lastStage: string,
	pets: { equipped: { string }, slots: number },
	rebirthPerks: { [string]: number }, -- 12 Dec: perk id -> level
	indexMilestone: number, -- 12 Dec: Index milestones granted so far
	quests: QuestState, -- 12 Dec: rotating quests (drawn is server-side bookkeeping, sent anyway)
	pen: { OwnedCreature },
	index: { [string]: IndexEntry },
	pity: { sinceLegendary: number },
	daily: { streak: number, lastClaimDay: number },
	boosts: { luckUntil: number, doubleCoinsUntil: number, inviteUntil: number },
	offline: { pendingCoins: number, pendingSeconds: number },
	stats: { tames: number, mythics: number, secrets: number },
	settings: { lowEffects: boolean, music: boolean, sfx: boolean, skipCinematics: boolean, reducedMotion: boolean },
	-- derived by Economy, not saved:
	incomePerSecond: number,
	penCapacity: number,
	passes: { [string]: boolean }, -- ProductId -> owned (game passes only), filled by Commerce
	petBuffs: PetBuffs, -- summed equipped-pet buffs after Config.Pets.caps, derived by Pets/Economy
}

export type PetBuffs = { Paint: number, Coins: number, Luck: number, Speed: number, Reach: number }

-- Copy of the quest state for the client (the active list is replaced whole on every patch, arrays are never
-- patched per index). Old saves without the field read as an empty state.
function PlayerData.questsForClient(q: QuestState?): QuestState
	if q == nil then
		return { day = 0, claimedToday = 0, totalClaimed = 0, counter = 0, active = {}, drawn = {} }
	end
	local active: { Quest } = {}
	for i, quest in q.active do
		active[i] = table.clone(quest)
	end
	return { day = q.day, claimedToday = q.claimedToday, totalClaimed = q.totalClaimed, counter = q.counter, active = active, drawn = {} }
end

-- petBuffs is optional so callers written before v2 keep working; missing traits read as 0.
function PlayerData.toClientState(
	d: Data,
	incomePerSecond: number,
	penCapacity: number,
	passes: { [string]: boolean },
	petBuffs: { [string]: number }?
): ClientState
	local b = petBuffs or {}
	return {
		coins = d.coins,
		rebirths = d.rebirths,
		upgrades = table.clone(d.upgrades),
		islands = table.clone(d.islands),
		indexRewards = table.clone(d.indexRewards),
		stages = table.clone(d.stages),
		stageVisited = table.clone(d.stageVisited),
		chests = table.clone(d.chests),
		highestStage = d.highestStage,
		lastStage = d.lastStage,
		pets = { equipped = table.clone(d.pets.equipped), slots = d.pets.slots },
		rebirthPerks = table.clone(d.rebirthPerks or {}),
		indexMilestone = d.indexMilestone or 0,
		quests = PlayerData.questsForClient(d.quests),
		pen = table.clone(d.pen),
		index = table.clone(d.index),
		pity = table.clone(d.pity),
		daily = table.clone(d.daily),
		boosts = table.clone(d.boosts),
		offline = table.clone(d.offline),
		stats = { tames = d.stats.tames, mythics = d.stats.mythics, secrets = d.stats.secrets },
		settings = table.clone(d.settings),
		incomePerSecond = incomePerSecond,
		penCapacity = penCapacity,
		passes = table.clone(passes),
		petBuffs = { Paint = b.Paint or 0, Coins = b.Coins or 0, Luck = b.Luck or 0, Speed = b.Speed or 0, Reach = b.Reach or 0 },
	}
end

return PlayerData
