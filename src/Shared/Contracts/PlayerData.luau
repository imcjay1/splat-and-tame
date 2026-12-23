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
	petXp: number, -- v2: lifetime pet XP banked from tames (v3: it only QUALIFIES a level; petLevel is the level)
	petLevel: number, -- v3: 1..Config.PetPower.levelCap[rarity] + 5 x star, bought with coins once the XP is there
	star: number, -- v3: fusion stars 0..5
	tier: string?, -- pass 11 luck tier (Config.LuckTiers): nil = Normal, else Gold | Rainbow | Cosmic
	exclusive: boolean?, -- robux12: a bought animal (Config.StoreAnimals): takes no slot, never replaced, released or fused
	baseIncome: number?, -- robux12, exclusives only: coins a second before the pen-wide multipliers, written by Engine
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
-- v3 (pass 4, 13 Dec): pet levels and stars on pen entries, copies, player level and XP, the stat tree, streak
-- grace, milestones, rush and weekly quests, onboarding, unlock baseline, pods. Nothing is removed.
-- v4 (14 Dec movement): settings.alwaysSprint and settings.autoRun (both off). Nothing is removed.
-- Pass 9 (additive, filled by fillMissing on load; no version bump): spin { lastFreeDay, extra, total } for the
-- daily wheel.
-- Pass 9 retention boosts (14 Dec, docs/retention9.md R4, R6, R8) are additive with NO version bump: boosts.comebackUntil,
-- bonuses { groupPodClaimed, favouriteAsked, friendsTipSeen, comebackAt } and codesRedeemed are filled by fillMissing on load and
-- checked by normaliseBonuses.
-- Pass 9 (14 Dec, long-term goals and social) is additive and has NO version bump: achievements { claimed, told },
-- title (the equipped title id, "" for none), weekBoard (the weekly hub board's baseline) and stats.bestCombo are
-- filled by fillMissing on load and checked by normaliseSocial. Every achievement is worked out from what was
-- already saved, so an old save shows what it has earned as ready to claim.
-- Pass 9 devices (no version bump: additive, filled by fillMissing on every load): settings.uiSmall and
--    settings.uiLarge (both off = Normal), the Settings "UI size" option. Two booleans, so they travel through the
--    existing SetSetting remote; the server keeps them from both being on.
-- Pass 9 audio (no version bump: additive, filled by fillMissing on every load, cleaned by normalise):
--    settings.volMusic, volSfx, volUi, volAmbient (0..1 in quarters, default 1), the Settings volume rows. The music
--    and sfx switches stay as the mutes.
PlayerData.VERSION = 4
-- 16 Dec reward bundling (no version bump, additive): settings.rewardsFull (off = "Compact" reward pop-ups, the default;
--    on = "Full": every reward moment on the combined Rewards card).
-- Volume settings (pass 9), set with the SetVolume remote; values are snapped to quarters.
PlayerData.VOLUME_KEYS = { "volMusic", "volSfx", "volUi", "volAmbient" }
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
	bonusChests: { [string]: boolean }, -- 23 Dec: "<StageId>:<n>" -> one of that stage's extra chests opened (Shared/Logic/BonusChests)
	alphasTamed: { [string]: boolean }, -- StageId -> that stage's Alpha has been tamed (never offered again)
	highestStage: number, -- highest unlocked Stage.order (1 at the start)
	lastStage: string, -- StageId for the "Continue" button

	-- pets (v2)
	pets: { equipped: { string }, slots: number, locked: { string }? }, -- equipped CreatureUids (each in pen); slots from stage rewards (pass slots are not saved: Commerce owns the pass); locked = favourite pets (pass 10: never released or batch-released; fillMissing gives old saves {})

	-- 12 Dec economy rework (additive, filled by fillMissing on load; no version bump)
	rebirthPerks: { [string]: number }, -- Economy.rebirth.perks id -> level (one level per rebirth); kept across rebirths
	indexMilestone: number, -- Index milestones already granted (every Economy.index.milestoneEvery species)

	-- 12 Dec quests and analytics firsts (additive, filled by fillMissing on load; no version bump)
	quests: QuestState,
	firsts: { [string]: boolean }, -- analytics "first time" markers (FirstPetEquip, FirstChest, ...), never shown to the client

	-- creatures
	pen: { OwnedCreature },
	index: { [string]: IndexEntry }, -- CreatureId -> entry
	pity: { sinceLegendary: number, sinceMythic: number }, -- tames since last Legendary or better; pass 4 (additive, econ4): wild tames since the last Mythic or better where Mythic pity runs

	-- time-based
	daily: { streak: number, lastClaimDay: number, best: number, graceDay: number }, -- lastClaimDay = floor(os.time()/86400) UTC; v3: best streak, UTC day the grace was last used (0 = never)
	boosts: { luckUntil: number, doubleCoinsUntil: number, inviteUntil: number, comebackUntil: number }, -- os.time(); comebackUntil: pass 9 welcome-back double coins
	eggShop: { restockId: number, bought: { [string]: number } }, -- slot index (as string) -> bought count
	offline: { pendingCoins: number, pendingSeconds: number },
	lastOnlineAt: number, -- os.time() at last save while online; 0 = never

	-- commerce (receipt de-duplication; Commerce owns writes)
	receipts: { [string]: number }, -- PurchaseId -> os.time(), keep newest PlayerData.RECEIPTS_KEPT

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
		bestCombo: number, -- pass 9: the longest combo ever (0 until a combo system reports one)
	},

	-- pass 9 (additive, filled by fillMissing on load; no version bump)
	achievements: { claimed: { [string]: boolean }, told: { [string]: boolean } }, -- Config.Achievements id -> reward claimed; -> its completion was announced (toast, badge)
	title: string, -- equipped Config.Achievements.titles id, "" = none
	weekBoard: { week: number, tamesAt: number }, -- the weekly hub board: stats.tames when this week (Retention4.weekOf) was first seen; this week's tames = stats.tames - tamesAt

	settings: { lowEffects: boolean, music: boolean, sfx: boolean, skipCinematics: boolean, reducedMotion: boolean, alwaysSprint: boolean, autoRun: boolean, uiSmall: boolean, uiLarge: boolean, rewardsFull: boolean, autoFire: boolean, volMusic: number, volSfx: number, volUi: number, volAmbient: number },

	-- pass 4 (v3)
	copies: { [string]: number }, -- CreatureId -> unspent copies (Config.PetPower: what fusion spends)
	level: number, -- player level, 1..Config.Progression.levelCap; never resets
	xp: number, -- XP into the current level
	tree: { ranks: { [string]: number }, respecs: number, lastRespecAt: number }, -- Config.StatTree node id -> rank
	bonusPoints: number, -- skill points from summits and the weekly chest (level and rebirth points are derived)
	milestones: { [string]: boolean }, -- claimed, "<track>:<threshold>" e.g. "tames:100"
	rush: { def: string, target: number, progress: number, endsAt: number, nextAt: number, accepted: boolean }, -- def "" = none
	weekly: { week: number, progress: { [string]: number }, claimed: { [string]: boolean } }, -- week = floor((day + 3) / 7); claimed.Chest = the chest
	onboarding: { step: number, done: boolean }, -- index into Config.Onboarding.steps
	unlockSeen: { [string]: boolean }, -- Config.Unlocks id -> the unlock moment was shown
	unlockBaseline: { stage: number, level: number, tames: number }, -- features open at or below this were open before pass 4: no unlock moment
	pods: { shiny: number, goldChance: number }, -- pending special pods (streak day 7, weekly chest)
	-- pass 9 (additive, no version bump)
	spin: { lastFreeDay: number, extra: number, total: number }, -- the daily wheel: UTC day of the last free spin, banked extra spins, lifetime spins

	-- pass 9 retention boosts (additive, filled by fillMissing on load; no version bump)
	bonuses: { groupPodClaimed: boolean, favouriteAsked: boolean, friendsTipSeen: boolean, comebackAt: number, busierStays: number, busierOfferAt: number }, -- group pod given once; the favourite prompt and the friends tip shown once; os.time() of the last welcome-back boost (0 = never); pass 10 busier-server offer: Stay answers so far and os.time() of the last offer (0 = never)
	codesRedeemed: { [string]: number }, -- Config.Codes code -> os.time() redeemed (never sent to the client)
	-- pass 9 (additive, filled by fillMissing on load; no version bump)
	stamps: { [string]: boolean }, -- StageId -> Stage Stamp claimed (Logic/StageStamps; kept across rebirths like the Index)
	-- pass 9 egg hatch and Paint Nest (additive, filled by fillMissing on load; no version bump)
	hatch: HatchState,
	nest: NestState,
	-- pass 9 blasters (additive, filled by fillMissing on load; no version bump)
	blasters: BlasterState,
	-- pass 11 luck tiers (additive, filled by fillMissing on load; no version bump)
	luck: LuckState,
	-- robux12 store (additive, filled by fillMissing on load, cleaned by normaliseStore; no version bump)
	store: StoreState,
}

-- robux12 (docs/robux12.md E5). Passes themselves are never saved: Roblox owns them. What is saved is what a receipt
-- gave (tokens, pod pulls, gifts), the once-only contents of a pass, and the limits.
export type StoreAnimal = { source: string, gold: boolean, petLevel: number, petXp: number } -- source: "Pod" | "Pass"; the level is remembered if a pass goes away and comes back
export type GiftOut = { pass: string, toUserId: number, toName: string, at: number }
export type OfferItem = { no: number, restUntil: number } -- "No thanks" so far; os.time() it may pop up again
export type StoreState = {
	animals: { [string]: StoreAnimal },
	pod: { pulls: { string } }, -- the premium pod's animals in the order drawn (Logic/StorePod)
	tokens: { [string]: number }, -- banked, unused: LuckySplat, Gate<Island>, PaintStorm and CoinRush (minutes), OfflineDouble, Gift_<pass>
	gifted: { [string]: boolean }, -- pass id -> owned as a gift
	giftsSeen: { [string]: number }, -- gift id -> os.time() received (a mailbox message is applied once)
	giftsOut: { [string]: GiftOut }, -- gift id -> on its way to the mailbox
	giftIntent: { productId: string, toUserId: number, toName: string, at: number }?, -- who the next gift receipt is for
	gateIntent: { stageId: string, at: number }?, -- the gate the next ticket receipt was bought at
	onceGranted: { [string]: boolean }, -- pass id -> its once-only contents were given
	trials: { [string]: boolean }, -- pass id -> a free trial was running last time; its end is told once
	coinsBought: boolean, -- has ever bought coins (their coin pods are then paid random items)
	offlineOffer: number, -- coins Double it would add now; 0 = nothing to double
	day: { utc: number, robux: number, counts: { [string]: number } }, -- repeatables bought this UTC day
	tickets: { [string]: number }, -- gate tickets bought, by product id (Config.Store.gateTicketsPerIsland)
	offers: { day: number, shown: number, lastAt: number, items: { [string]: OfferItem }, seen: { [string]: boolean } },
}
PlayerData.RECEIPTS_KEPT = 300

-- Pass 9 paint blaster tiers (Config.Blasters, Logic/BlasterTiers): the tiers bought (kept across rebirths), the one
-- in the hand, and the tiers whose opening moment the player has been shown. The starter is always owned.
-- Pass 11 luck tiers: Luck stand level, the first-session jackpot spent, lifetime tier upgrades.
export type LuckState = { stand: number, jackpot: boolean, upgrades: number }
export type BlasterState = { owned: { [string]: boolean }, equipped: string, seen: { [string]: boolean } }
PlayerData.STARTER_BLASTER = "SplatPistol" -- Config.Blasters.starter; tests/blasters9_tiers.spec.luau checks it

-- Pass 9 egg hatch: pods opened (the Faster option unlocks after 10), the one-time intros seen, and the pets hatched
-- and not looked at yet (their NEW tag; newest last, at most HATCH_NEW_MAX).
export type HatchState = { opened: number, intros: { [string]: boolean }, newUids: { string } }
-- Pass 9 Paint Nest (R9): timed pods. slots["1".."3"] is a nested pod: what the pod rolls from (kept from the shop
-- slot it was bought from) and when it was nested. An empty slot has no entry.
export type NestPod = { eggId: string, poolIsland: string, stageOrder: number, luckBonus: number, minRarity: string?, tierId: string, startedAt: number }
export type NestState = { slots: { [string]: NestPod } }
PlayerData.HATCH_NEW_MAX = 60

-- Constants mirrored from Config (pure modules cannot require it); tests/design4_contract.spec.luau checks them.
PlayerData.PET_XP_BASE = 6 -- Config.Pets.xpBase
PlayerData.PET_XP_STEP = 4 -- Config.Pets.xpStep
PlayerData.PET_LEVEL_CAP = { Common = 10, Uncommon = 15, Rare = 20, Epic = 25, Legendary = 30, Mythic = 40, Secret = 50 } :: { [string]: number } -- Config.PetPower.levelCap
PlayerData.STAR_LEVEL_CAP = 5 -- Config.PetPower.starLevelCap
PlayerData.MAX_STAR = 5
PlayerData.COPIES_CAP = 9999
PlayerData.LEVEL_CAP = 100 -- Config.Progression.levelCap
-- A v2 save gets a starting level from its progress, so the new PlayerLevel gate requirements never lock out
-- a player who is already past them: level = floor(1 + highestStage x this), at most SEED_LEVEL_MAX.
PlayerData.SEED_LEVEL_PER_STAGE = 0.55
PlayerData.SEED_LEVEL_MAX = 45

function PlayerData.seedLevel(highestStage: number): number
	return math.clamp(math.floor(1 + highestStage * PlayerData.SEED_LEVEL_PER_STAGE), 1, PlayerData.SEED_LEVEL_MAX)
end

-- Level a banked pet XP total qualifies for (same curve as Logic/PetMath), capped.
function PlayerData.petLevelForXp(xp: any, cap: number): number
	local left = if type(xp) == "number" and xp == xp and xp > 0 and xp ~= math.huge then xp else 0
	local level = 1
	while level < cap do
		local need = PlayerData.PET_XP_BASE + PlayerData.PET_XP_STEP * level
		if left < need then
			break
		end
		left -= need
		level += 1
	end
	return level
end

function PlayerData.emptyStore(): StoreState
	return {
		animals = {}, pod = { pulls = {} }, tokens = {}, gifted = {}, giftsSeen = {}, giftsOut = {}, giftIntent = nil, gateIntent = nil,
		onceGranted = {}, trials = {}, coinsBought = false, offlineOffer = 0, day = { utc = 0, robux = 0, counts = {} }, tickets = {},
		offers = { day = 0, shown = 0, lastAt = 0, items = {}, seen = {} },
	}
end

function PlayerData.default(now: number): Data
	return {
		version = PlayerData.VERSION,
		coins = 0,
		lifetimeCoins = 0,
		rebirths = 0,
		upgrades = { BlasterRange = 1, FireRate = 1, PaintStrength = 1, PenSpace = 1, PetRange = 1, PetPower = 1 },
		islands = { Home = true, Meadow = true },
		indexRewards = {},
		stages = { Meadow_01 = true },
		stageVisited = {},
		chests = {},
		bonusChests = {},
		alphasTamed = {},
		highestStage = 1,
		lastStage = PlayerData.FIRST_STAGE,
		pets = { equipped = {}, slots = 0, locked = {} },
		rebirthPerks = {},
		indexMilestone = 0,
		quests = { day = 0, claimedToday = 0, totalClaimed = 0, counter = 0, active = {}, drawn = {} },
		firsts = {},
		pen = {},
		index = {},
		pity = { sinceLegendary = 0, sinceMythic = 0 },
		daily = { streak = 0, lastClaimDay = 0, best = 0, graceDay = 0 },
		boosts = { luckUntil = 0, doubleCoinsUntil = 0, inviteUntil = 0, comebackUntil = 0 },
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
			bestCombo = 0,
		},
		achievements = { claimed = {}, told = {} },
		title = "",
		weekBoard = { week = 0, tamesAt = 0 },
		-- v4 (14 Dec movement): alwaysSprint is the sprint toggle (touch tile and Settings); autoRun means the player uses
		-- auto-run (the tile is highlighted). It never starts a run on join: running starts with a tap or R each session.
		settings = { lowEffects = false, music = true, sfx = true, skipCinematics = false, reducedMotion = false, alwaysSprint = false, autoRun = false, uiSmall = false, uiLarge = false, rewardsFull = false, autoFire = true, volMusic = 1, volSfx = 1, volUi = 1, volAmbient = 1 },
		copies = {},
		level = 1,
		xp = 0,
		tree = { ranks = {}, respecs = 0, lastRespecAt = 0 },
		bonusPoints = 0,
		milestones = {},
		rush = { def = "", target = 0, progress = 0, endsAt = 0, nextAt = 0, accepted = false },
		weekly = { week = 0, progress = {}, claimed = {} },
		onboarding = { step = 1, done = false },
		unlockSeen = {},
		unlockBaseline = { stage = 0, level = 0, tames = 0 },
		pods = { shiny = 0, goldChance = 0 },
		spin = { lastFreeDay = 0, extra = 0, total = 0 },
		bonuses = { groupPodClaimed = false, favouriteAsked = false, friendsTipSeen = false, comebackAt = 0, busierStays = 0, busierOfferAt = 0 },
		codesRedeemed = {},
		stamps = {},
		hatch = { opened = 0, intros = {}, newUids = {} },
		nest = { slots = {} },
		blasters = { owned = { [PlayerData.STARTER_BLASTER] = true }, equipped = PlayerData.STARTER_BLASTER, seen = { [PlayerData.STARTER_BLASTER] = true } },
		luck = { stand = 0, jackpot = false, upgrades = 0 },
		store = PlayerData.emptyStore(),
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
	-- v2 -> v3 (pass 4). Additive: nothing a player owns is removed or weakened.
	--   * pets keep the level their XP had earned (free; later levels cost coins), capped by the new per-rarity cap;
	--   * every species starts with copies = lifetime tames - 1, so old duplicates count for fusion;
	--   * the player level is seeded from stage progress so no new level gate can lock an old save out;
	--   * onboarding is skipped for anyone past Meadow_02, and every feature already reachable is marked as
	--     seen through unlockBaseline (no burst of unlock popups on the first load).
	[2] = function(data, _now)
		if type(data.pen) == "table" then
			for _, owned in data.pen do
				if type(owned) == "table" then
					local cap = PlayerData.PET_LEVEL_CAP[owned.rarity] or 10
					owned.petLevel = PlayerData.petLevelForXp(owned.petXp, cap)
					owned.star = 0
				end
			end
		end
		local copies: { [string]: number } = {}
		if type(data.index) == "table" then
			for creatureId, entry in data.index do
				if type(creatureId) == "string" and type(entry) == "table" and type(entry.count) == "number" and entry.count == entry.count and entry.count > 1 then
					copies[creatureId] = math.min(PlayerData.COPIES_CAP, math.floor(entry.count) - 1)
				end
			end
		end
		data.copies = copies
		local highest = if type(data.highestStage) == "number" and data.highestStage == data.highestStage then data.highestStage else 1
		local tames = if type(data.stats) == "table" and type(data.stats.tames) == "number" then data.stats.tames else 0
		data.level = PlayerData.seedLevel(highest)
		data.xp = 0
		data.tree = { ranks = {}, respecs = 0, lastRespecAt = 0 }
		data.onboarding = { step = 1, done = highest >= 3 }
		data.unlockSeen = {}
		data.unlockBaseline = { stage = highest, level = data.level, tames = tames }
	end,
	-- v3 -> v4 (14 Dec movement). Additive: the two movement toggles start off; the other settings are kept as saved
	-- (a save with no settings table gets the whole default one from fillMissing).
	[3] = function(data, _now)
		if type(data.settings) == "table" then
			if type(data.settings.alwaysSprint) ~= "boolean" then
				data.settings.alwaysSprint = false
			end
			if type(data.settings.autoRun) ~= "boolean" then
				data.settings.autoRun = false
			end
		end
	end,
}

-- Pass 9: a hand-edited or corrupt save must never crash the achievements reader. Keys are short strings, values
-- true; the title is a short string (whether it is OWNED is checked against Config when it is shown or equipped).
function PlayerData.normaliseSocial(data: any)
	local ach = if type(data.achievements) == "table" then data.achievements else {}
	local function flags(t: any): { [string]: boolean }
		local out: { [string]: boolean } = {}
		if type(t) == "table" then
			for k, v in t do
				if type(k) == "string" and #k <= 40 and v == true then
					out[k] = true
				end
			end
		end
		return out
	end
	data.achievements = { claimed = flags(ach.claimed), told = flags(ach.told) }
	if type(data.title) ~= "string" or #data.title > 40 then
		data.title = ""
	end
	local wb = if type(data.weekBoard) == "table" then data.weekBoard else {}
	local function whole(v: any): number
		return if type(v) == "number" and v == v and v >= 0 and v < 1e15 then math.floor(v) else 0
	end
	data.weekBoard = { week = whole(wb.week), tamesAt = whole(wb.tamesAt) }
	if type(data.stats) == "table" then
		local c = data.stats.bestCombo
		data.stats.bestCombo = if type(c) == "number" and c == c and c > 0 and c < 1e6 then math.floor(c) else 0
	end
end


-- Pass 9 egg hatch and Paint Nest: a corrupt save falls back to empty, never crashes a reader. A nested pod keeps
-- only well-formed fields; slots outside "1".."3" are dropped.
function PlayerData.normaliseHatch(data: any)
	local h = if type(data.hatch) == "table" then data.hatch else {}
	local opened = h.opened
	local intros: { [string]: boolean } = {}
	if type(h.intros) == "table" then
		for k, v in h.intros do
			if type(k) == "string" and #k <= 24 and v == true then
				intros[k] = true
			end
		end
	end
	local uids: { string } = {}
	if type(h.newUids) == "table" then
		for _, u in h.newUids do
			if type(u) == "string" and #u <= 40 and #uids < PlayerData.HATCH_NEW_MAX then
				table.insert(uids, u)
			end
		end
	end
	data.hatch = {
		opened = if type(opened) == "number" and opened == opened and opened >= 0 and opened < 1e9 then math.floor(opened) else 0,
		intros = intros, newUids = uids,
	}
	local n = if type(data.nest) == "table" then data.nest else {}
	local slots: { [string]: any } = {}
	if type(n.slots) == "table" then
		for k, v in n.slots do
			local key = tostring(k)
			if (key == "1" or key == "2" or key == "3") and type(v) == "table" and type(v.eggId) == "string" and type(v.poolIsland) == "string"
				and type(v.tierId) == "string" and type(v.startedAt) == "number" and v.startedAt == v.startedAt
				and type(v.stageOrder) == "number" and v.stageOrder == v.stageOrder and type(v.luckBonus) == "number" and v.luckBonus == v.luckBonus then
				slots[key] = {
					eggId = v.eggId, poolIsland = v.poolIsland, stageOrder = math.floor(v.stageOrder), luckBonus = v.luckBonus,
					minRarity = if type(v.minRarity) == "string" then v.minRarity else nil, tierId = v.tierId, startedAt = v.startedAt,
				}
			end
		end
	end
	data.nest = { slots = slots }
end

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

-- Pass 4 fields (v3): rebuilt from what is valid, like the quests above.
local function cleanMap(raw: any, maxKey: number, clean: (any) -> any?): { [string]: any }
	local out: { [string]: any } = {}
	if type(raw) == "table" then
		for k, v in raw do
			if type(k) == "string" and #k <= maxKey then
				local c = clean(v)
				if c ~= nil then
					out[k] = c
				end
			end
		end
	end
	return out
end
local function trueOnly(v: any): any?
	return if v == true then true else nil
end
function PlayerData.normalisePass4(data: any)
	for _, owned in data.pen do
		if type(owned) == "table" then
			local star = wholeNumber(owned.star, 0, PlayerData.MAX_STAR) or 0
			local cap = (PlayerData.PET_LEVEL_CAP[owned.rarity] or 10) + PlayerData.STAR_LEVEL_CAP * star
			owned.star = star
			owned.petLevel = wholeNumber(owned.petLevel, 1, cap) or math.min(cap, math.max(1, wholeNumber(owned.petLevel, 1, 1e6) or 1))
		end
	end
	data.copies = cleanMap(data.copies, 40, function(v)
		local n = wholeNumber(v, 1, 1e15)
		return if n then math.min(n, PlayerData.COPIES_CAP) else nil
	end)
	data.level = wholeNumber(data.level, 1, PlayerData.LEVEL_CAP) or 1
	data.xp = if type(data.xp) == "number" and data.xp == data.xp and data.xp >= 0 and data.xp ~= math.huge then data.xp else 0
	local tree = if type(data.tree) == "table" then data.tree else {}
	data.tree = {
		ranks = cleanMap(tree.ranks, 40, function(v)
			return wholeNumber(v, 1, 100)
		end),
		respecs = wholeNumber(tree.respecs, 0, 1e6) or 0,
		lastRespecAt = wholeNumber(tree.lastRespecAt, 0, 1e11) or 0,
	}
	data.bonusPoints = wholeNumber(data.bonusPoints, 0, 1000) or 0
	data.milestones = cleanMap(data.milestones, 40, trueOnly)
	data.unlockSeen = cleanMap(data.unlockSeen, 40, trueOnly)
	local rush = if type(data.rush) == "table" then data.rush else {}
	data.rush = {
		def = if type(rush.def) == "string" and #rush.def <= 40 then rush.def else "",
		target = wholeNumber(rush.target, 0, 1e15) or 0,
		progress = if type(rush.progress) == "number" and rush.progress == rush.progress and rush.progress > 0 then rush.progress else 0,
		endsAt = wholeNumber(rush.endsAt, 0, 1e11) or 0,
		nextAt = wholeNumber(rush.nextAt, 0, 1e11) or 0,
		accepted = rush.accepted == true,
	}
	local weekly = if type(data.weekly) == "table" then data.weekly else {}
	data.weekly = {
		week = wholeNumber(weekly.week, 0, 1e7) or 0,
		progress = cleanMap(weekly.progress, 40, function(v)
			return if type(v) == "number" and v == v and v > 0 and v ~= math.huge then v else nil
		end),
		claimed = cleanMap(weekly.claimed, 40, trueOnly),
	}
	local ob = if type(data.onboarding) == "table" then data.onboarding else {}
	data.onboarding = { step = wholeNumber(ob.step, 1, 1000) or 1, done = ob.done == true }
	local base = if type(data.unlockBaseline) == "table" then data.unlockBaseline else {}
	data.unlockBaseline = {
		stage = wholeNumber(base.stage, 0, 1000) or 0,
		level = wholeNumber(base.level, 0, PlayerData.LEVEL_CAP) or 0,
		tames = wholeNumber(base.tames, 0, 1e12) or 0,
	}
	local pods = if type(data.pods) == "table" then data.pods else {}
	data.pods = { shiny = wholeNumber(pods.shiny, 0, 1000) or 0, goldChance = wholeNumber(pods.goldChance, 0, 1000) or 0 }
	if type(data.daily) == "table" then
		data.daily.best = math.max(wholeNumber(data.daily.best, 0, 1e6) or 0, wholeNumber(data.daily.streak, 0, 1e6) or 0)
		data.daily.graceDay = wholeNumber(data.daily.graceDay, 0, 1e7) or 0
	end
end

-- robux12: the store's save rebuilt from what is valid. Paid things are kept whenever they can be read at all: a token
-- count is clamped, never dropped. Which ids exist is Config's business (Server/Data/StoreRules checks).
function PlayerData.normaliseStore(data: any)
	local raw = if type(data.store) == "table" then data.store else {}
	local out = PlayerData.emptyStore()
	out.animals = cleanMap(raw.animals, 40, function(v)
		if type(v) ~= "table" then
			return nil
		end
		return { source = if v.source == "Pod" then "Pod" else "Pass", gold = v.gold == true, petLevel = wholeNumber(v.petLevel, 1, 100) or 1,
			petXp = if type(v.petXp) == "number" and v.petXp == v.petXp and v.petXp >= 0 and v.petXp ~= math.huge then v.petXp else 0 }
	end)
	if type(raw.pod) == "table" and type(raw.pod.pulls) == "table" then
		for _, id in raw.pod.pulls do
			if type(id) == "string" and #id <= 40 and #out.pod.pulls < 60 then
				table.insert(out.pod.pulls, id)
			end
		end
	end
	out.tokens = cleanMap(raw.tokens, 40, function(v)
		return if type(v) == "number" and v == v and v >= 1 then math.min(1e6, math.floor(v)) else nil
	end)
	out.tickets = cleanMap(raw.tickets, 40, function(v)
		return wholeNumber(v, 0, 1000)
	end)
	out.gifted = cleanMap(raw.gifted, 40, trueOnly)
	out.onceGranted = cleanMap(raw.onceGranted, 40, trueOnly)
	out.trials = cleanMap(raw.trials, 40, trueOnly)
	out.giftsSeen = cleanMap(raw.giftsSeen, 80, function(v)
		return wholeNumber(v, 0, 1e11)
	end)
	out.giftsOut = cleanMap(raw.giftsOut, 80, function(v)
		if type(v) ~= "table" or type(v.pass) ~= "string" or wholeNumber(v.toUserId, -1e15, 1e15) == nil then
			return nil
		end
		return { pass = v.pass, toUserId = v.toUserId, toName = if type(v.toName) == "string" then string.sub(v.toName, 1, 60) else "", at = wholeNumber(v.at, 0, 1e11) or 0 }
	end)
	local gi = raw.giftIntent
	if type(gi) == "table" and type(gi.productId) == "string" and wholeNumber(gi.toUserId, -1e15, 1e15) ~= nil then
		out.giftIntent = { productId = gi.productId, toUserId = gi.toUserId, toName = if type(gi.toName) == "string" then string.sub(gi.toName, 1, 60) else "", at = wholeNumber(gi.at, 0, 1e11) or 0 }
	end
	local ga = raw.gateIntent
	if type(ga) == "table" and type(ga.stageId) == "string" and #ga.stageId <= 40 then
		out.gateIntent = { stageId = ga.stageId, at = wholeNumber(ga.at, 0, 1e11) or 0 }
	end
	out.coinsBought = raw.coinsBought == true
	out.offlineOffer = if type(raw.offlineOffer) == "number" and raw.offlineOffer == raw.offlineOffer and raw.offlineOffer > 0 and raw.offlineOffer ~= math.huge then raw.offlineOffer else 0
	local day = if type(raw.day) == "table" then raw.day else {}
	out.day = { utc = wholeNumber(day.utc, 0, 1e7) or 0, robux = wholeNumber(day.robux, 0, 1e9) or 0, counts = cleanMap(day.counts, 40, function(v)
		return wholeNumber(v, 1, 1e6)
	end) }
	local of = if type(raw.offers) == "table" then raw.offers else {}
	out.offers = {
		day = wholeNumber(of.day, 0, 1e7) or 0, shown = wholeNumber(of.shown, 0, 1e6) or 0, lastAt = wholeNumber(of.lastAt, 0, 1e11) or 0,
		items = cleanMap(of.items, 40, function(v)
			return if type(v) == "table" then { no = wholeNumber(v.no, 0, 1000) or 0, restUntil = wholeNumber(v.restUntil, 0, 1e12) or 0 } else nil
		end),
		seen = cleanMap(of.seen, 40, trueOnly),
	}
	data.store = out
end

-- Invariants that hold after every load, whatever the stored data looked like.
-- A stored volume level: a number in 0..1 snapped to quarters, else full (1). Shared with Server/Data's SetVolume.
function PlayerData.cleanVolume(v: any): number
	if type(v) ~= "number" or v ~= v then
		return 1
	end
	return math.floor(math.clamp(v, 0, 1) * 4 + 0.5) / 4
end

local function normalise(data: any)
	if type(data.settings) == "table" then
		for _, k in PlayerData.VOLUME_KEYS do
			data.settings[k] = PlayerData.cleanVolume(data.settings[k])
		end
	end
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
	local extra: { [string]: boolean } = {}
	if type(data.bonusChests) == "table" then
		for k, v in data.bonusChests do
			if type(k) == "string" and v == true then
				extra[k] = true
			end
		end
	end
	data.bonusChests = extra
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
	-- pass 10: favourites are a list of uids still in the pen, once each
	if type(data.pets.locked) ~= "table" then
		data.pets.locked = {}
	end
	local lockedKept, lockedSeen = {}, {}
	for _, uid in data.pets.locked do
		if type(uid) == "string" and inPen[uid] and not lockedSeen[uid] then
			lockedSeen[uid] = true
			table.insert(lockedKept, uid)
		end
	end
	data.pets.locked = lockedKept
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
	PlayerData.normalisePass4(data)
	-- pass 9: the wheel's counters are whole numbers in range (a corrupt save can neither bank endless spins nor
	-- block the free one)
	local sp = data.spin
	if type(sp) ~= "table" then
		sp = {}
		data.spin = sp
	end
	sp.lastFreeDay = wholeNumber(sp.lastFreeDay, 0, 1e7) or 0
	sp.extra = wholeNumber(sp.extra, 0, 1000) or 0
	sp.total = wholeNumber(sp.total, 0, 1e9) or 0
	PlayerData.normaliseSocial(data)
	PlayerData.normaliseHatch(data)
	PlayerData.normaliseStore(data)
end

-- Pass 9: a hand-edited or corrupt save must never crash the boosts readers: wrong types fall back to the defaults,
-- codesRedeemed keeps only short string keys with number values.
function PlayerData.normaliseBonuses(data: any)
	local b = data.bonuses
	if type(b) ~= "table" then
		b = {}
		data.bonuses = b
	end
	b.groupPodClaimed = b.groupPodClaimed == true
	b.favouriteAsked = b.favouriteAsked == true
	b.friendsTipSeen = b.friendsTipSeen == true
	if type(b.comebackAt) ~= "number" or b.comebackAt ~= b.comebackAt then
		b.comebackAt = 0
	end
	for _, k in { "busierStays", "busierOfferAt" } do
		if type(b[k]) ~= "number" or b[k] ~= b[k] or b[k] < 0 then
			b[k] = 0
		end
	end
	if type(data.boosts) == "table" and (type(data.boosts.comebackUntil) ~= "number" or data.boosts.comebackUntil ~= data.boosts.comebackUntil) then
		data.boosts.comebackUntil = 0
	end
	local codes: { [string]: number } = {}
	if type(data.codesRedeemed) == "table" then
		for k, v in data.codesRedeemed do
			if type(k) == "string" and #k <= 40 and type(v) == "number" then
				codes[k] = v
			end
		end
	end
	data.codesRedeemed = codes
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
	PlayerData.normaliseBonuses(data)
	return data :: Data
end

-- Rebirth (world spec 4.5.4, Cameron 11 Dec): resets coins and upgrade levels ONLY. Keeps islands,
-- stages, stageVisited, chests, highestStage, lastStage, pen, index, pets and pet XP, and (v3) the player level,
-- XP, stat tree, copies, pet levels and stars. (12 Dec: Economy then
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
	bonusChests: { [string]: boolean },
	highestStage: number,
	lastStage: string,
	pets: { equipped: { string }, slots: number, locked: { string }? },
	rebirthPerks: { [string]: number }, -- 12 Dec: perk id -> level
	indexMilestone: number, -- 12 Dec: Index milestones granted so far
	quests: QuestState, -- 12 Dec: rotating quests (drawn is server-side bookkeeping, sent anyway)
	pen: { OwnedCreature },
	index: { [string]: IndexEntry },
	pity: { sinceLegendary: number, sinceMythic: number },
	daily: { streak: number, lastClaimDay: number, best: number, graceDay: number },
	boosts: { luckUntil: number, doubleCoinsUntil: number, inviteUntil: number, comebackUntil: number },
	offline: { pendingCoins: number, pendingSeconds: number },
	stats: { tames: number, mythics: number, secrets: number, playSeconds: number, bestCombo: number }, -- pass 9: the last two, for achievement bars
	settings: { lowEffects: boolean, music: boolean, sfx: boolean, skipCinematics: boolean, reducedMotion: boolean, alwaysSprint: boolean, autoRun: boolean, uiSmall: boolean, uiLarge: boolean, rewardsFull: boolean, autoFire: boolean, volMusic: number, volSfx: number, volUi: number, volAmbient: number },
	-- pass 9: achievements claimed, the equipped title, and the alphas tamed (an achievement counts them)
	achievements: { claimed: { [string]: boolean } },
	title: string,
	alphasTamed: { [string]: boolean },
	-- derived by Economy, not saved:
	incomePerSecond: number,
	penCapacity: number,
	passes: { [string]: boolean }, -- ProductId -> owned (game passes only), filled by Commerce
	petBuffs: PetBuffs, -- summed equipped-pet buffs after Config.Pets.caps, derived by Pets/Economy
	-- pass 4 (v3), all saved fields copied as they are:
	copies: { [string]: number },
	level: number,
	xp: number,
	tree: { ranks: { [string]: number }, respecs: number, lastRespecAt: number },
	bonusPoints: number,
	milestones: { [string]: boolean },
	rush: { def: string, target: number, progress: number, endsAt: number, nextAt: number, accepted: boolean },
	weekly: { week: number, progress: { [string]: number }, claimed: { [string]: boolean } },
	onboarding: { step: number, done: boolean },
	unlockSeen: { [string]: boolean },
	unlockBaseline: { stage: number, level: number, tames: number },
	pods: { shiny: number, goldChance: number },
	lastOnlineAt: number, -- for the "while you were away" line
	spin: { lastFreeDay: number, extra: number, total: number }, -- pass 9: the daily wheel
	bonuses: { groupPodClaimed: boolean, favouriteAsked: boolean, friendsTipSeen: boolean, comebackAt: number, busierStays: number, busierOfferAt: number }, -- pass 9 (codesRedeemed stays on the server); pass 10 busier-server offer counters
	stamps: { [string]: boolean }, -- pass 9: StageId -> Stage Stamp claimed
	hatch: HatchState, -- pass 9 egg hatch: pods opened, intros seen, NEW pets
	nest: NestState, -- pass 9 Paint Nest
	blasters: BlasterState, -- pass 9 paint blaster tiers
	luck: LuckState, -- pass 11 luck tiers
	store: StoreClient, -- robux12
}

-- robux12: what the store screen needs. Never the gift ids, the intents or the offer book-keeping.
export type StoreClient = {
	owned: { [string]: boolean }, -- passes really owned (bought, gifted or inside The Full Paintbox); a trial is NOT here
	trial: { [string]: boolean }, -- passes running as a free trial this visit
	restricted: boolean, -- may not buy random items (PolicyService, or no answer from it)
	policyKnown: boolean, -- PolicyService (or its failure) has been read this session
	animals: { [string]: { gold: boolean } },
	pod: { pulls: { string } },
	tokens: { [string]: number },
	offlineOffer: number,
	day: { utc: number, robux: number, counts: { [string]: number } },
	tickets: { [string]: number },
	podsBlocked: boolean, -- coin pods are refused: a restricted player who has bought coins
	paidIds: { [string]: boolean }, -- passes this player paid for one by one (not gifts, not the Paintbox)
	penFull: boolean, -- the pen has been full at least once: the hub's store podiums may appear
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
	petBuffs: { [string]: number }?,
	storeLive: { [string]: any }? -- robux12: this session's ownership and policy (Server/Data/StoreRules.live)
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
		bonusChests = table.clone(d.bonusChests or {}),
		highestStage = d.highestStage,
		lastStage = d.lastStage,
		pets = { equipped = table.clone(d.pets.equipped), slots = d.pets.slots, locked = table.clone(d.pets.locked or {}) },
		rebirthPerks = table.clone(d.rebirthPerks or {}),
		indexMilestone = d.indexMilestone or 0,
		quests = PlayerData.questsForClient(d.quests),
		pen = table.clone(d.pen),
		index = table.clone(d.index),
		pity = table.clone(d.pity),
		daily = table.clone(d.daily),
		boosts = table.clone(d.boosts),
		offline = table.clone(d.offline),
		stats = { tames = d.stats.tames, mythics = d.stats.mythics, secrets = d.stats.secrets, playSeconds = d.stats.playSeconds, bestCombo = d.stats.bestCombo or 0 },
		achievements = { claimed = table.clone(if d.achievements then d.achievements.claimed else {}) },
		title = d.title or "",
		alphasTamed = table.clone(d.alphasTamed or {}),
		settings = table.clone(d.settings),
		incomePerSecond = incomePerSecond,
		penCapacity = penCapacity,
		passes = table.clone(passes),
		petBuffs = { Paint = b.Paint or 0, Coins = b.Coins or 0, Luck = b.Luck or 0, Speed = b.Speed or 0, Reach = b.Reach or 0 },
		copies = table.clone(d.copies),
		level = d.level,
		xp = d.xp,
		tree = { ranks = table.clone(d.tree.ranks), respecs = d.tree.respecs, lastRespecAt = d.tree.lastRespecAt },
		bonusPoints = d.bonusPoints,
		milestones = table.clone(d.milestones),
		rush = table.clone(d.rush),
		weekly = { week = d.weekly.week, progress = table.clone(d.weekly.progress), claimed = table.clone(d.weekly.claimed) },
		onboarding = table.clone(d.onboarding),
		unlockSeen = table.clone(d.unlockSeen),
		unlockBaseline = table.clone(d.unlockBaseline),
		pods = table.clone(d.pods),
		lastOnlineAt = d.lastOnlineAt,
		spin = table.clone(d.spin),
		bonuses = table.clone(d.bonuses or { groupPodClaimed = false, favouriteAsked = false, friendsTipSeen = false, comebackAt = 0, busierStays = 0, busierOfferAt = 0 }),
		stamps = table.clone(d.stamps or {}),
		hatch = PlayerData.hatchForClient(d.hatch),
		nest = PlayerData.nestForClient(d.nest),
		blasters = PlayerData.blastersForClient(d.blasters),
		luck = if type(d.luck) == "table" then table.clone(d.luck) else { stand = 0, jackpot = false, upgrades = 0 },
		store = PlayerData.storeForClient(d.store, storeLive),
	}
end

function PlayerData.storeForClient(st: StoreState?, live: { [string]: any }?): StoreClient
	local s = st or PlayerData.emptyStore()
	local l = live or {}
	local animals: { [string]: { gold: boolean } } = {}
	for id, a in s.animals do
		animals[id] = { gold = a.gold }
	end
	return {
		owned = table.clone(l.owned or {}), trial = table.clone(l.trial or {}), paidIds = table.clone(l.paid or {}),
		restricted = l.restricted ~= false, policyKnown = l.policyKnown == true, podsBlocked = l.podsBlocked == true,
		animals = animals, pod = { pulls = table.clone(s.pod.pulls) }, tokens = table.clone(s.tokens), offlineOffer = s.offlineOffer,
		day = { utc = s.day.utc, robux = s.day.robux, counts = table.clone(s.day.counts) }, tickets = table.clone(s.tickets), penFull = s.offers.seen.PenFull == true,
	}
end

-- Copy of the blaster state with its shape checked (a damaged save never reaches the client as a bad table). Which
-- ids exist is Config's business: the server normalises against Config.Blasters (Logic/BlasterTiers.normalise).
function PlayerData.blastersForClient(b: any): BlasterState
	local out: BlasterState = { owned = {}, equipped = PlayerData.STARTER_BLASTER, seen = {} }
	if type(b) == "table" then
		for _, key in { "owned", "seen" } do
			if type(b[key]) == "table" then
				for id, v in b[key] do
					if type(id) == "string" and v == true then
						(out :: any)[key][id] = true
					end
				end
			end
		end
		if type(b.equipped) == "string" and out.owned[b.equipped] then
			out.equipped = b.equipped
		end
	end
	out.owned[PlayerData.STARTER_BLASTER] = true
	return out
end

function PlayerData.hatchForClient(h: HatchState?): HatchState
	if h == nil then
		return { opened = 0, intros = {}, newUids = {} }
	end
	return { opened = h.opened or 0, intros = table.clone(h.intros or {}), newUids = table.clone(h.newUids or {}) }
end

function PlayerData.nestForClient(n: NestState?): NestState
	local slots: { [string]: NestPod } = {}
	for k, v in (if n then n.slots else nil) or {} do
		slots[k] = table.clone(v)
	end
	return { slots = slots }
end

return PlayerData
