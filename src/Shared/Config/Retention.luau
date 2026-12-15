--!strict
-- Pass 4 retention and reward loop (docs/pass4_design.md sections 5 and 8). Pure data.
-- What already exists stays where it is: Config.Quests (3 rotating daily quests), Economy.dailyGift (7 rewards),
-- Economy.index (first catches and milestones), Economy.indexSetBoost, Config.Eggs. This file adds what was missing.

local Retention = {
	-- Offline earnings (replaces Economy.offlineRate / offlineCapSeconds; offlineMinSeconds and
	-- offlineAutoClaimSeconds there are unchanged). rate and capHours are the base; the tree adds OfflineRate
	-- and OfflineHours, the streak adds streakCapHours. Hard ceilings: maxRate, maxCapHours.
	--   coins = income per second x min(seconds away, cap) x rate
	offline = {
		rate = 0.30, -- pass 9: was 0.40; a welcome-back claim of 2 h x 40% opened four cheap gates in one minute
		-- pass 9 length: past Candy_10 the base rate falls in a straight line to lateRate at lateToStage (the tree
		-- and the ceilings still apply on top). Design4.offlineCoins(..., highestStage).
		lateRate = 0.20,
		lateFromStage = 30,
		lateToStage = 40,
		capHours = 2,
		maxRate = 0.60,
		maxCapHours = 12,
		welcomeBackMinSeconds = 120, -- below this no popup
		explainerStage = 2, -- the "earns while you are away" popup shows once, on first entry to this stage order
		leaveReminderMinutes = 10, -- first session only: one toast after this many minutes played
	},
	-- Daily streak. The 7-reward cycle is Economy.dailyGift (day = ((streak - 1) % 7) + 1). New: the streak is
	-- no longer lost on one missed day (graceDays), it keeps counting past 7, and it pays standing bonuses.
	streak = {
		graceDays = 1, -- one missed UTC day is forgiven...
		graceEveryDays = 7, -- ...once per this many days
		tiers = {
			{ days = 3, coins = 0.05, offlineCapHours = 1 },
			{ days = 7, coins = 0.10, offlineCapHours = 2 },
			{ days = 14, coins = 0.15, offlineCapHours = 3 },
			{ days = 30, coins = 0.25, offlineCapHours = 4 },
		},
		day7 = { kind = "ShinyPod" }, -- every 7th day: the next pod bought or granted tames a Shiny
	},
	-- Milestones: one-off goals with a claim. reward coins = gateFraction x the next gate, xp = player XP.
	milestones = {
		tames = { 10, 50, 100, 120, 160, 200, 250, 500, 1000, 2500, 5000, 10000, 25000, 50000 },
		tameReward = { gateFraction = 0.10, xp = 100 },
		-- pass 10b: extra tame steps at 120, 160 and 200 (about minutes 17, 23 and 28 of a first sitting), 4% of a gate each
		tameRewardAt = { [120] = { gateFraction = 0.04, xp = 60 }, [160] = { gateFraction = 0.04, xp = 60 }, [200] = { gateFraction = 0.04, xp = 60 } },
		species = { 5, 10, 15, 20, 25, 30, 33 },
		speciesReward = { gateFraction = 0.15, xp = 200 },
		shinies = { 1, 5, 10, 25 },
		shinyReward = { gateFraction = 0.20, xp = 300 },
		stars = { 1, 5, 15, 40 }, -- total stars across all pets
		starReward = { gateFraction = 0.20, xp = 300 },
		-- Island summit (stage 20) first entry, on top of the stage's own reward:
		summit = { points = 2, luckMinutes = 30 },
	},
	-- Index set bonuses per island. found: share of that island's Common..Legendary species in the Index. The 100%
	-- step IS the existing ClaimIndexReward (+10% income); the others are new and claimed the same way.
	-- shinySet / goldSet: every species of the island caught in that variant.
	indexSets = {
		steps = {
			{ found = 0.25, coins = 0.02 },
			{ found = 0.50, coins = 0.04 },
			{ found = 0.75, coins = 0.06 },
			{ found = 1.00, coins = 0.10 },
		},
		shinySet = { luck = 0.10 },
		goldSet = { paintDamage = 0.25 },
	},
	-- Stage Stamps (pass 9, docs/retention9.md R5): catch every species of a stage's stamp set to earn its stamp.
	-- The set is the stage's species that spawn there without luck: rarity weight above 0 on the stage and no rarer
	-- than maxRarity (Schema refuses anything above Epic, so a stamp never waits on a Legendary). Each stamp pays
	-- gateFraction x the current gate (the Index reward base) and xp player XP; every pointEvery stamps give one
	-- skill point (PlayerData.bonusPoints). Stamps a save already qualifies for are claimed on load (points only).
	stamps = {
		maxRarity = "Epic",
		gateFraction = 0.015, -- pass 9 economy: was 0.05; 5 to 8 stamps a session early (Config.EconBudget StageStamp)
		xp = 60,
		pointEvery = 5,
	},
	-- Timed quests, on top of the 3 daily ones.
	-- Rush: offered every everyMinutes of play from Meadow_06; the player has seconds to finish it once accepted.
	--   target = tames at the player's stage; reward = gateFraction x next gate + Progression.rushXp.
	-- Weekly: resets Monday 00:00 UTC; 5 objectives; all 5 pays the chest.
	rush = {
		everyMinutes = 12, -- pass 9: was 20; a rush offer is a beat in the quiet middle of a stage
		offerSeconds = 45,
		seconds = 300,
		pool = {
			{ id = "RushTame", kind = "Tame", target = 12 },
			{ id = "RushRare", kind = "Tame", minRank = 3, target = 3 },
			{ id = "RushCoins", kind = "EarnCoins", coinsFraction = 0.25 },
		},
		gateFraction = 0.12,
	},
	weekly = {
		objectives = {
			{ id = "WeekTames", kind = "Tame", target = 300 },
			{ id = "WeekQuests", kind = "QuestClaim", target = 15 },
			{ id = "WeekStages", kind = "StageUnlock", target = 5 },
			{ id = "WeekFuse", kind = "Fuse", target = 3 },
			{ id = "WeekLogin", kind = "DailyClaim", target = 5 },
		},
		eachReward = { gateFraction = 0.10, xp = 150 },
		chest = { kind = "GoldChancePod", goldOneIn = 20, points = 1 }, -- a pod whose tame rolls Gold at 1 in 20
	},
	-- The goal chip: always on screen, one line. First rule that applies wins (Logic owned by retention4).
	nextGoal = {
		"Onboarding", -- the current onboarding step
		"Claim", -- something is claimable: offline, daily, quest, milestone, index set
		"GateReady", -- the next gate is affordable and every requirement is met
		"GateRequirement", -- a non-coin requirement is missing: say which
		"SpendPoints", -- unspent skill points
		"GateCoins", -- progress to the next gate: percent and time left at the current income
	},
	nextUnlockLine = true, -- second line under the chip: the next locked feature and where it opens
	-- Collect presentation (section 8) is decided on the client by UI/CollectRule (ui/motion4) from
	-- TameResult.isNewToIndex and isNewVariant; its thresholds are CollectRule.config. Nothing to tune here but
	-- whether the small toast shows the copies count:
	collectToastShowsCopies = true,
	-- Pass 9 R9 Paint Nest: timed pods on the plot. A pod bought at the pod shop can be opened now or nested; the
	-- longer the nest, the better the luck (the global luck cap still applies). Overnight never gives below Rare.
	-- slotStages: the Stage.order that opens each slot (1 = from the start, 21 = Candy_01). No paid skips, ever:
	-- Quick always exists, so nobody has to wait long.
	nest = {
		tiers = {
			{ id = "Quick", minutes = 10, luck = 1.25 },
			{ id = "Nap", minutes = 60, luck = 2 },
			{ id = "Overnight", minutes = 480, luck = 3, minRarity = "Rare" },
		},
		slotStages = { 1, 21 },
	},
}

return Retention
