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

	-- Rebirth: keeps pen and index; resets coins, upgrades and islands (except Home and Meadow)
	rebirth = {
		baseCost = 1000000,
		costGrowth = 3, -- cost = baseCost * costGrowth ^ rebirths
		multiplierPerRebirth = 0.5, -- income multiplier = 1 + rebirths * this
	},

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
		goalCardTames = 3, -- "Tame 3 to unlock the Sky Ladder"
	},

	-- Offers: nothing paid is shown before BOTH of these are true
	offers = { minMinutesPlayed = 8, requirePenFull = true, cooldownMinutes = 10 },

	-- Player paint colours, assigned on join (no two players in a server share one)
	paintColours = { 0xFF4F6D, 0x3DA5FF, 0x5BD46B, 0xFFB31A, 0xB45CFF, 0x3FE0D0, 0xFF8FC7, 0xFF7A1A },
}

return Economy
