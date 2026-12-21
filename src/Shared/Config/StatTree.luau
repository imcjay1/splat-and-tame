--!strict
-- Pass 4 stat tree (docs/pass4_design.md section 4). Pure data; the rules are Shared/Logic/Design4.
-- 42 nodes: 4 branches of 9 plus the pass 11 Luck branch of 6 (springs off Fortune). A rank costs `cost` skill points (Config.Progression). To buy a rank: every node in
-- `requires` holds at least 1 rank, the player level is at least `level`, highestStage is at least `stage`
-- (the capstones, row 6, are gated by island progress), and the feature StatTree is unlocked (Config.Unlocks).
-- Effects add up per stat: total[stat] = sum of perRank x ranks. Stats (all fractions unless noted):
--   PaintDamage, FireRate, Range, CritChance, CritDamage, Splash (share of a hit that also paints creatures within
--   splashRadius studs), TamePower (damage to Rare and above), FleeSlow, PaintHold (slower paint decay), DodgeDown (creatures dodge less),
--   AlphaDamage, PlayerXp, SecondVariantRoll (flag: Legendary and above roll the variant twice, best kept), Coins,
--   Luck, ShinyLuck, TierLuck (pass 11: the tame tier upgrade roll), OfflineRate (added to Retention.offline.rate), OfflineHours (hours added to the cap),
--   RewardCoins (chest, quest and first-entry coins), PetBoost, PetDamage, PetXp, PetAttackSpeed, PetRange,
--   PetUpgradeDiscount, FuseDiscount.
-- The whole tree costs 259 points; a level 50 player with 2 rebirths and 3 summits holds 59, so a build is a
-- choice, never a checklist. The walk-up stands stay: stands are the COIN sink, the tree is the POINT sink, and the
-- tree multiplies what the stands give. Rebirth never touches the tree.
-- Combat stats reach the blaster through CombatService.registerStatProvider("StatTree", fn), where
--   stat = (base + flat) x (1 + percent) and percents from every provider ADD: PaintDamage -> damage.percent,
--   FireRate -> fireRate.percent, Range -> range.percent, CritChance -> critChance.flat, CritDamage -> critMultiplier.flat.
-- TamePower, AlphaDamage, Splash, FleeSlow, PaintHold and DodgeDown need the combat pipeline to read them per target
-- (the combat follow-up in the design doc, section 10); until then those nodes show "Coming soon" and cannot be bought.
-- row and col place the node in its branch panel (row 1 at the top, col 1 to 3).

export type Node = {
	id: string,
	branch: string,
	row: number,
	col: number,
	maxRank: number,
	cost: number,
	stat: string,
	perRank: number,
	requires: { string },
	level: number, -- player level needed (0 = none)
	stage: number, -- highestStage needed (0 = none)
}

local StatTree = {
	branches = { "Blaster", "Taming", "Fortune", "Companion", "Luck" },
	-- Pass 11 one-page tree: a branch can spring off a node of another branch. Its row 1 nodes require that node
	-- (Schema allows exactly this one cross-branch link). Luck grows out of Fortune's Lucky Streak.
	springs = { Luck = "LuckyStreak" } :: { [string]: string },
	-- The stat W3's tier roll (Normal, Gold, Rainbow, Cosmic) adds from the tree (LuckTier reads tree(s, "TierLuck");
	-- general "Luck" also multiplies it). StatTreeService.getLuck(player) returns it (0.4 = +0.4 tier luck).
	luckStat = "TierLuck",
	splashRadius = 8,
	-- Stats whose nodes show "Coming soon" and cannot be bought. Empty since combat/feel4b (13 Dec) reads TamePower,
	-- AlphaDamage, Splash, FleeSlow, PaintHold and DodgeDown per target; list a stat here to hold its nodes back.
	pendingCombatStats = {} :: { string },
	-- Respec refunds every point. The first is free; after that it costs gateFraction x the next gate's coins
	-- (never below minCoins) and can be done once per cooldownSeconds.
	respec = { freeCount = 1, gateFraction = 0.10, minCoins = 500, cooldownSeconds = 600 },
	nodes = {
		{ id = "HeavyPaint", branch = "Blaster", row = 1, col = 2, maxRank = 5, cost = 1, stat = "PaintDamage", perRank = 0.04, requires = {}, level = 0, stage = 0 },
		{ id = "QuickTrigger", branch = "Blaster", row = 2, col = 1, maxRank = 5, cost = 1, stat = "FireRate", perRank = 0.02, requires = { "HeavyPaint" }, level = 0, stage = 0 },
		{ id = "LongBarrel", branch = "Blaster", row = 2, col = 3, maxRank = 5, cost = 1, stat = "Range", perRank = 0.04, requires = { "HeavyPaint" }, level = 0, stage = 0 },
		{ id = "SplatCrit", branch = "Blaster", row = 3, col = 1, maxRank = 5, cost = 1, stat = "CritChance", perRank = 0.03, requires = { "QuickTrigger" }, level = 8, stage = 0 },
		{ id = "ThickPaint", branch = "Blaster", row = 3, col = 3, maxRank = 5, cost = 2, stat = "PaintDamage", perRank = 0.08, requires = { "LongBarrel" }, level = 12, stage = 0 },
		{ id = "BigSplat", branch = "Blaster", row = 4, col = 1, maxRank = 5, cost = 2, stat = "CritDamage", perRank = 0.15, requires = { "SplatCrit" }, level = 16, stage = 0 },
		{ id = "Splash", branch = "Blaster", row = 4, col = 3, maxRank = 5, cost = 2, stat = "Splash", perRank = 0.08, requires = { "ThickPaint" }, level = 20, stage = 0 },
		{ id = "RapidFire", branch = "Blaster", row = 5, col = 2, maxRank = 5, cost = 2, stat = "FireRate", perRank = 0.02, requires = { "BigSplat" }, level = 26, stage = 0 },
		{ id = "Overcharge", branch = "Blaster", row = 6, col = 2, maxRank = 1, cost = 5, stat = "PaintDamage", perRank = 0.5, requires = { "Splash", "RapidFire" }, level = 0, stage = 30 },
		{ id = "FirmGrip", branch = "Taming", row = 1, col = 2, maxRank = 5, cost = 1, stat = "TamePower", perRank = 0.05, requires = {}, level = 0, stage = 0 },
		{ id = "Lasso", branch = "Taming", row = 2, col = 1, maxRank = 5, cost = 1, stat = "FleeSlow", perRank = 0.04, requires = { "FirmGrip" }, level = 0, stage = 0 },
		{ id = "StickyPaint", branch = "Taming", row = 2, col = 3, maxRank = 5, cost = 1, stat = "PaintHold", perRank = 0.1, requires = { "FirmGrip" }, level = 0, stage = 0 },
		{ id = "QuickStudy", branch = "Taming", row = 3, col = 1, maxRank = 5, cost = 1, stat = "PlayerXp", perRank = 0.04, requires = { "Lasso" }, level = 8, stage = 0 },
		{ id = "AlphaHunter", branch = "Taming", row = 3, col = 3, maxRank = 5, cost = 2, stat = "AlphaDamage", perRank = 0.1, requires = { "StickyPaint" }, level = 12, stage = 0 },
		{ id = "Tracker", branch = "Taming", row = 4, col = 1, maxRank = 5, cost = 2, stat = "TamePower", perRank = 0.08, requires = { "QuickStudy" }, level = 16, stage = 0 },
		{ id = "Patience", branch = "Taming", row = 4, col = 3, maxRank = 5, cost = 2, stat = "DodgeDown", perRank = 0.04, requires = { "AlphaHunter" }, level = 20, stage = 0 },
		{ id = "Scholar", branch = "Taming", row = 5, col = 2, maxRank = 5, cost = 2, stat = "PlayerXp", perRank = 0.04, requires = { "Tracker" }, level = 26, stage = 0 },
		{ id = "MasterTamer", branch = "Taming", row = 6, col = 2, maxRank = 1, cost = 5, stat = "SecondVariantRoll", perRank = 1, requires = { "Patience", "Scholar" }, level = 0, stage = 40 },
		{ id = "CoinSense", branch = "Fortune", row = 1, col = 2, maxRank = 5, cost = 1, stat = "Coins", perRank = 0.04, requires = {}, level = 0, stage = 0 },
		{ id = "LuckyStreak", branch = "Fortune", row = 2, col = 1, maxRank = 5, cost = 1, stat = "Luck", perRank = 0.03, requires = { "CoinSense" }, level = 0, stage = 0 },
		{ id = "NightShift", branch = "Fortune", row = 2, col = 3, maxRank = 5, cost = 1, stat = "OfflineRate", perRank = 0.04, requires = { "CoinSense" }, level = 0, stage = 0 },
		{ id = "DeepPockets", branch = "Fortune", row = 3, col = 1, maxRank = 5, cost = 2, stat = "Coins", perRank = 0.06, requires = { "LuckyStreak" }, level = 8, stage = 0 },
		{ id = "LongNap", branch = "Fortune", row = 3, col = 3, maxRank = 4, cost = 1, stat = "OfflineHours", perRank = 1, requires = { "NightShift" }, level = 12, stage = 0 },
		{ id = "Glint", branch = "Fortune", row = 4, col = 1, maxRank = 5, cost = 2, stat = "ShinyLuck", perRank = 0.1, requires = { "DeepPockets" }, level = 16, stage = 0 },
		{ id = "TreasureNose", branch = "Fortune", row = 4, col = 3, maxRank = 5, cost = 2, stat = "RewardCoins", perRank = 0.05, requires = { "LongNap" }, level = 20, stage = 0 },
		{ id = "Fortune", branch = "Fortune", row = 5, col = 2, maxRank = 5, cost = 2, stat = "Luck", perRank = 0.04, requires = { "Glint" }, level = 26, stage = 0 },
		{ id = "GoldenTouch", branch = "Fortune", row = 6, col = 2, maxRank = 1, cost = 5, stat = "Coins", perRank = 0.25, requires = { "TreasureNose", "Fortune" }, level = 0, stage = 41 },
		{ id = "PackBond", branch = "Companion", row = 1, col = 2, maxRank = 5, cost = 1, stat = "PetBoost", perRank = 0.04, requires = {}, level = 0, stage = 3 },
		{ id = "Fetch", branch = "Companion", row = 2, col = 1, maxRank = 5, cost = 1, stat = "PetDamage", perRank = 0.12, requires = { "PackBond" }, level = 0, stage = 0 },
		{ id = "Trainer", branch = "Companion", row = 2, col = 3, maxRank = 5, cost = 1, stat = "PetXp", perRank = 0.1, requires = { "PackBond" }, level = 0, stage = 0 },
		{ id = "Frenzy", branch = "Companion", row = 3, col = 1, maxRank = 5, cost = 1, stat = "PetAttackSpeed", perRank = 0.05, requires = { "Fetch" }, level = 8, stage = 0 },
		{ id = "Thrifty", branch = "Companion", row = 3, col = 3, maxRank = 5, cost = 2, stat = "PetUpgradeDiscount", perRank = 0.03, requires = { "Trainer" }, level = 12, stage = 0 },
		{ id = "Whistle", branch = "Companion", row = 4, col = 1, maxRank = 5, cost = 2, stat = "PetRange", perRank = 0.2, requires = { "Frenzy" }, level = 16, stage = 0 },
		{ id = "Forgemaster", branch = "Companion", row = 4, col = 3, maxRank = 5, cost = 2, stat = "FuseDiscount", perRank = 0.05, requires = { "Thrifty" }, level = 20, stage = 8 },
		{ id = "PackHunter", branch = "Companion", row = 5, col = 2, maxRank = 5, cost = 2, stat = "PetDamage", perRank = 0.16, requires = { "Whistle" }, level = 26, stage = 0 },
		{ id = "AlphaPack", branch = "Companion", row = 6, col = 2, maxRank = 1, cost = 5, stat = "PetBoost", perRank = 0.25, requires = { "Forgemaster", "PackHunter" }, level = 0, stage = 30 },
		-- Pass 11 Luck branch (springs off LuckyStreak). Luck feeds every luck roll, ShinyLuck the variant roll, and
		-- TierLuck adds to the Gold / Rainbow / Cosmic tame upgrade roll (Server/Data/LuckTier, like the Luck stand).
		{ id = "LuckyCharm", branch = "Luck", row = 1, col = 2, maxRank = 5, cost = 1, stat = "Luck", perRank = 0.03, requires = { "LuckyStreak" }, level = 0, stage = 0 },
		{ id = "FourLeaf", branch = "Luck", row = 2, col = 1, maxRank = 5, cost = 1, stat = "ShinyLuck", perRank = 0.05, requires = { "LuckyCharm" }, level = 0, stage = 0 },
		{ id = "GoldRush", branch = "Luck", row = 2, col = 3, maxRank = 5, cost = 2, stat = "TierLuck", perRank = 0.08, requires = { "LuckyCharm" }, level = 10, stage = 0 },
		{ id = "RainbowEye", branch = "Luck", row = 3, col = 1, maxRank = 5, cost = 2, stat = "ShinyLuck", perRank = 0.08, requires = { "FourLeaf" }, level = 18, stage = 0 },
		{ id = "Clover", branch = "Luck", row = 3, col = 3, maxRank = 5, cost = 2, stat = "Luck", perRank = 0.03, requires = { "GoldRush" }, level = 14, stage = 0 },
		{ id = "Jackpot", branch = "Luck", row = 4, col = 2, maxRank = 1, cost = 5, stat = "TierLuck", perRank = 0.5, requires = { "RainbowEye", "Clover" }, level = 0, stage = 21 },
	} :: { Node },
	totalCost = 304,
}

return StatTree
