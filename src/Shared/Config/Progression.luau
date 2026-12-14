--!strict
-- Pass 4 player level (docs/pass4_design.md section 4.1). Pure data; the maths is Shared/Logic/Design4.
-- Player XP is separate from pet XP. The level never resets (rebirth keeps it).
--   xp to go from level L to L + 1 = round(xpBase x L ^ xpExponent)   (level 2 needs 30, level 10 a total of 2,527)
-- Sources (all x islandXp of the island the event happened on, then x (1 + tree PlayerXp)):
--   tame       tameXp[rarity]; a species new to the Index pays x firstCatchMultiplier instead
--   stage      stageUnlockBase x order ^ stageUnlockExponent on first entry (no island multiplier: order carries it)
--   quest      questXp[tier]; rush quests rushXp; chest chestXp; Alpha tame alphaXp; daily gift dailyXp x streak day (1..7)
-- Skill points: pointsPerLevel for every level gained, pointsPerRebirth per rebirth, pointsPerSummit for each
-- island summit (stage 20) first entry. Points are spent in Config.StatTree.

local Progression = {
	levelCap = 100,
	xpBase = 30, -- pass 9: was 60; a level-up every 3 to 5 minutes through the first hour
	xpExponent = 1.5, -- pass 9: was 1.6, so levels keep coming every 5 to 10 minutes in hours 1 to 10
	islandXp = { Home = 1, Meadow = 1, Candy = 2, Crystal = 4, Storm = 8 },
	tameXp = { Common = 5, Uncommon = 9, Rare = 16, Epic = 30, Legendary = 80, Mythic = 400, Secret = 2000 },
	firstCatchMultiplier = 5,
	stageUnlockBase = 40,
	stageUnlockExponent = 1.15,
	questXp = { easy = 30, medium = 60, hard = 120 },
	rushXp = 90,
	chestXp = 25,
	alphaXp = 150,
	dailyXp = 50,
	pointsPerLevel = 1,
	pointsPerRebirth = 2,
	pointsPerSummit = 2,
	-- Level-up moments (section 5.7). Every level: banner plus the point. every5: a free pod of the player's
	-- current island and the big celebration. every10: a luck boost on top.
	levelRewards = {
		every5 = { kind = "Egg", pod = "CurrentIsland" },
		every10 = { kind = "LuckBoost", minutes = 15 },
	},
}

return Progression
