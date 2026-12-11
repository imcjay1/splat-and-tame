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
	rebirth = {
		baseCost = 2e8,
		costGrowth = 6, -- cost = baseCost * costGrowth ^ rebirths
		multiplierPerRebirth = 0.5, -- income multiplier = 1 + rebirths * this
		minHighestStage = 40, -- rebirth is offered once PlayerData.highestStage >= this
	},

	-- Stages (world spec 4.1). Config.Stages holds the per-stage values; these are the formulas they follow.
	stage = {
		incomeGrowth = 1.16, -- Stage.incomeScale = incomeGrowth ^ (order - 1)
		toughnessGrowth = 1.05, -- Stage.toughness = toughnessGrowth ^ (order - 1)
		hubEggStageOffset = 2, -- hub egg tames record stageOrder = max(1, highestStage - this)
		gateRadius = 24, -- studs from a StageGate for UnlockStage and the gate prompt
		travelCooldownSeconds = 3, -- TravelToStage
	},

	-- Paint Chest: one hidden per stage, first open only (world spec 4.1)
	chest = {
		incomeSeconds = 120, -- pays this many seconds of current income...
		min = 50, -- ...never below this
		islandSetBonus = 0.05, -- all 20 chests of an island: +5% income for that island's creatures
	},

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
