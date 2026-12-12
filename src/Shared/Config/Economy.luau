--!strict
-- Global economy and timing numbers. Every number here is a starting point to tune from data.
-- Pure data.

local Economy = {
	startCoins = 0,
	incomeTickSeconds = 1,

	-- Pen
	penFullPolicy = "ReplaceWeakest", -- new tame worth more than the weakest pen creature replaces it
	-- (the weakest is auto-released for coins); otherwise the new tame is auto-released. Index always counts it.
	releaseValueSeconds = 30, -- release pays this many seconds of that creature's income

	-- Offline
	offlineRate = 0.5, -- fraction of income earned while away
	offlineCapSeconds = 8 * 3600,
	offlineMinSeconds = 120, -- below this nothing is shown
	offlineAutoClaimSeconds = 60,

	-- Rebirth (world spec 4.5.4, Cameron 11 Dec): resets coins and upgrade levels ONLY (see
	-- PlayerData.resetForRebirth). Keeps islands, stages, waypoints, chests, pen, index, pets and pet levels.
	-- Glassreach's gate needs 1 rebirth and Thunderhead's needs 2 (Config.Stages gates).
	-- 12 Dec rework (rebirth as a goal, not a toll): every rebirth DOUBLES income (multiplierGrowth) and levels
	-- one permanent perk the player picks (perks; Rebirth remote's perkId, defaultPerk when none is sent).
	-- Costs come from costSchedule (rebirth 1 for Glassreach, 2 for Thunderhead, 3 the first after stage 80),
	-- then x endgameGrowth each: endgame rebirths after stage 80 repeat for ever, each a little longer.
	-- baseCost, costGrowth and multiplierPerRebirth are the pre-rework formula (Logic/Costs falls back to them).
	rebirth = {
		baseCost = 2e8,
		costGrowth = 6, -- legacy: cost = baseCost * costGrowth ^ rebirths when costSchedule is nil
		multiplierPerRebirth = 0.5, -- legacy: income multiplier = 1 + rebirths * this when multiplierGrowth is nil
		minHighestStage = 40, -- rebirth is offered once PlayerData.highestStage >= this
		multiplierGrowth = 2, -- income multiplier = multiplierGrowth ^ rebirths
		costSchedule = { 1.8e9, 5e11, 1.7e14 }, -- cost of rebirth 1, 2, 3 (tuned by tests/lib/pacing_tune.luau)
		endgameGrowth = 2.2, -- rebirth 4+ costs the previous x this (income doubles each time, so each takes a little longer)
		defaultPerk = "Income",
		-- Upgrades a rebirth keeps (tester, 12 Dec: Pen Space reset left 26 creatures in an 18-slot pen). The
		-- pen is the player's collection, so it never shrinks; over-capacity pens (old saves, a lost pass) rest
		-- their weakest creatures instead (Logic/Pen.earningSet).
		keepUpgrades = { "PenSpace" },
		-- Each rebirth adds one level to the chosen perk (up to maxLevel; a maxed perk cannot be picked).
		perks = {
			{ id = "Income", perLevel = 0.25, maxLevel = 20 }, -- +25% all income per level
			{ id = "Luck", perLevel = 0.10, maxLevel = 10 }, -- +10% luck per level (luck cap still applies)
			{ id = "Paint", perLevel = 0.10, maxLevel = 10 }, -- +10% paint per hit per level
			{ id = "Pen", perLevel = 1, maxLevel = 10 }, -- +1 pen slot per level
		},
	},

	-- Stages (world spec 4.1). Config.Stages holds the per-stage values; these are the formulas they follow.
	stage = {
		incomeGrowth = 1.16, -- Stage.incomeScale = incomeGrowth ^ (order - 1)
		toughnessGrowth = 1.05, -- Stage.toughness = toughnessGrowth ^ (order - 1)
		-- 12 Dec: income also steps up x islandIncomeStep at every new island (Stage.incomeScale =
		-- incomeGrowth ^ (order - 1) x islandIncomeStep ^ (island - 1)), so a new island's first creatures
		-- beat the old pen at once instead of income going flat for 5 stages.
		islandIncomeStep = 3,
		hubEggStageOffset = 2, -- hub egg tames record stageOrder = max(1, highestStage - this), kept inside the pod's island
		gateRadius = 24, -- studs from a StageGate for UnlockStage and the gate prompt
		travelCooldownSeconds = 3, -- TravelToStage
	},

	-- Paint Chest: one hidden per stage, first open only (world spec 4.1). 12 Dec: pays a fraction of the
	-- next gate's coin cost (gateFractionFirst at stage 1 rising to gateFractionLast at stage 80, see
	-- Logic/Progress), never below min. incomeSeconds is the pre-rework rule, kept for old readers.
	chest = {
		incomeSeconds = 120, -- legacy (pre 12 Dec): seconds of current income
		min = 50, -- never below this
		islandSetBonus = 0.05, -- all 20 chests of an island: +5% income for that island's creatures
		gateFractionFirst = 0.30,
		gateFractionLast = 0.45,
	},

	-- First-entry coin rewards (12 Dec): Config.Stages Coins rewards carry gateFraction (this range, by order).
	-- lastStageGrowth: the "next gate" of Storm_20 (and of a player past it) is its own gate x this.
	rewards = {
		firstEntryGateFractionFirst = 0.15,
		firstEntryGateFractionLast = 0.30,
		lastStageGrowth = 1.25,
	},

	-- Index (12 Dec): a first catch of any species pays a fraction of the player's current gate (the one they
	-- last opened, Logic/Progress.indexRewardBase) by rarity, and
	-- every milestoneEvery species found is a milestone whose reward cycles through milestoneRewards
	-- (granted automatically on the tame that reaches it; PlayerData.indexMilestone records the last one).
	index = {
		firstCatchGateFraction = { Common = 0.02, Uncommon = 0.03, Rare = 0.04, Epic = 0.06, Legendary = 0.10, Mythic = 0.25, Secret = 0.5 },
		milestoneEvery = 3,
		milestoneRewards = {
			{ kind = "Coins", gateFraction = 0.20, min = 100 },
			{ kind = "LuckBoost", minutes = 15 },
			{ kind = "Coins", gateFraction = 0.30, min = 100 },
			{ kind = "PetXp", amount = 100 },
		},
	},

	-- Wild spawns per stage scaled by players present (Logic/Spawning; Creatures applies it). Stage.maxAlive
	-- and respawnSeconds are the one-player values.
	spawn = {
		extraAlivePerPlayer = 0.5, -- +50% of the stage's maxAlive per extra player...
		maxAliveCap = 24, -- ...up to this many per stage
		respawnSpeedupPerPlayer = 0.5, -- respawn = base / (1 + 0.5 x extra players)...
		minRespawnSeconds = 1, -- ...never faster than this
	},

	-- Late-stage finishes (12 Dec): Stage.finishLuck (local stages 13 to 20) gives every tame there a bonus
	-- finish roll at luck x (finishLuck - 1); the better finish wins (Engine.grantTame, stage eggs too).

	-- Alpha: reserved creature on stages 10 and 20 of each island, first entry only
	alpha = { scale = 1.6, hitsMultiplier = 3, respawnSeconds = 45 }, -- respawnSeconds: a lost Alpha comes back after this long

	-- Luck: all sources multiply together, then cap
	luck = {
		cap = 10,
		vipMultiplier = 1.25,
		luckBoostMultiplier = 2,
		paintStormMultiplier = 2,
	},

	-- Pity: after this many tames without Legendary or better, a Legendary spawns reserved for the player
	pity = { legendaryEvery = 300 },

	-- Golden Flock (plan name kept; the finish names avoid Gold)
	flock = {
		intervalSeconds = 600,
		warningSeconds = 10,
		durationSeconds = 30,
		perPlayer = 2, -- creatures spawned per player in the server
		minCount = 4,
		maxCount = 12,
		rarityWeights = { Rare = 70, Epic = 25, Legendary = 5 },
		hitsMultiplier = 0.5, -- flock creatures are easier to tame
		finishLuckMultiplier = 5,
		tameRewardIncomeSeconds = 60, -- bonus coins on a flock tame
	},

	-- Paint Storm server luck event (off for launch; turn on once the flock is proven)
	paintStorm = { enabled = false, everySeconds = 2700, durationSeconds = 180 },

	-- Daily gift: 7-day streak; a missed UTC day resets to day 1. "incomeSeconds" pays that many
	-- seconds of current income, never less than min.
	dailyGift = {
		{ kind = "Coins", incomeSeconds = 600, min = 100 },
		{ kind = "LuckBoost", minutes = 10 },
		{ kind = "Coins", incomeSeconds = 1200, min = 250 },
		{ kind = "Egg", eggId = "CandyPod" },
		{ kind = "Coins", incomeSeconds = 1800, min = 500 },
		{ kind = "LuckBoost", minutes = 30 },
		{ kind = "Egg", eggId = "PrismPod" },
	},

	-- Collection index: each completed and claimed island set adds this to the income multiplier
	indexSetBoost = 0.10,

	-- Invite: both players earn double for this long (nothing requires the friend to stay online)
	inviteDoubleSeconds = 30 * 60,

	-- First three minutes (plan targets)
	onboarding = {
		firstCreatureDistance = 15, -- studs from spawn, reserved Common with a glowing ring
		goalCardTames = 3, -- "Cross the Puff Bridge", then "Tame 3 to open Mushroom Hollow" (Meadow_03 gate)
	},

	-- Offers: nothing paid is shown before BOTH of these are true
	offers = {
		minMinutesPlayed = 8,
		requirePenFull = true,
		cooldownMinutes = 10,
		-- GateStuck (world spec 4.5.9): within radius of a locked gate, holding less than shortFraction
		-- of its coin cost, for seconds -> the server may offer 2x Coins (the two rules above still apply).
		gateStuck = { radius = 24, seconds = 60, shortFraction = 0.5, offerId = "DoubleCoins" },
	},

	-- Player paint colours, assigned on join (no two players in a server share one)
	paintColours = { 0xFF4F6D, 0x3DA5FF, 0x5BD46B, 0xFFB31A, 0xB45CFF, 0x3FE0D0, 0xFF8FC7, 0xFF7A1A },
}

return Economy
