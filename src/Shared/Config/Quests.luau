--!strict
-- Rotating quests (12 Dec, retention). Pure data; the rules are Shared/Logic/Quests (draw, advance, price) and
-- the session glue is Server/Data/QuestFlow. Strings the player sees live in the UI copy table (Copy.quests),
-- keyed by `def` id, so nothing here is text.
--
-- Every player holds `slots` quests at a time. A claimed quest is replaced straight away until the player has
-- claimed `dailyClaimCap` that UTC day (30: pass 9 sized it and the targets so quests last a 60-minute first sitting),
-- which keeps the trivial ones from being farmed and gives
-- the "all done, new quests in Hh Mm" state its meaning. At 00:00 UTC the set rotates: quests still in progress
-- are replaced, finished ones stay until claimed.
--
-- Rewards: coins = tier fraction x the NEXT gate's coin cost (Logic/Progress.nextGateCoins), so they scale with
-- the player's progress exactly like chests and first entries do. 25 percent of quests also add a LuckBoost or
-- pet XP on top (PetXp only when a pet is equipped, else the luck boost).
--
-- Pool entry:
--   id        unique; the UI copy key
--   kind      the event that advances it: Tame, Chest, EquipPet, EarnCoins, VisitStage, PetLevel, Alpha
--   tier      easy | medium | hard (picks the coin fraction)
--   weight    draw weight among eligible entries (cut by 1 / (1 + times already drawn today))
--   target    { min, max } at the first and last stage; scales by stage order. coinsFraction instead: the target is
--             that share of the next gate in coins (EarnCoins)
--   scope     "island": counts tames on the player's current island only (stored on the quest when drawn)
--   minRank   Tame: rarity rank at least this (Common 1 .. Secret 7)
--   newOnly   Tame: only a species new to the Index
--   flockOnly Tame: only Golden Flock tames
--   needs     eligibility the glue computes: chest, equip, income, visit, species, levelable, alpha
--   minStage  not drawn before the player's highest stage reaches this order
--   group     two active quests never share a group (defaults to the id)
--   repeatable  may be drawn up to `repeatCap` times a UTC day (others once)
local Quests = {
	slots = 3,
	dailyClaimCap = 30, -- pass 9: was 9, which a new player cleared in the first 10 minutes of the first sitting
	repeatCap = 6, -- pass 9: was 3; with 24 claims a day the repeatable easy ones must not run out first
	minCoins = 25, -- a reward never pays less than this
	bonusChance = 0.25,
	luckBonusMinutes = 5,
	petXpBonus = { easy = 20, medium = 40, hard = 80 },
	retrySeconds = 30, -- how often a slot left empty (nothing eligible yet) is tried again
	tiers = {
		-- Pass 4 (design 9.3): 4 / 6 / 9% of the next gate (was 8 / 11 / 15, which with chests and first entries
		-- paid 45 to 75% of every gate before a single tame). Player XP per claim is Progression.questXp.
		easy = { fraction = 0.04 },
		medium = { fraction = 0.06 },
		hard = { fraction = 0.09 },
	},
	-- Only these CoinReasons count toward an earn-coins quest: income earned by playing, never gifts, rewards,
	-- refunds or quest payouts (which would let one quest feed another).
	earnReasons = { PenIncome = true, Flock = true },
	pool = {
		{ id = "TameHere", kind = "Tame", tier = "easy", weight = 30, repeatable = true, scope = "island", group = "tamecount", target = { min = 20, max = 25 } },
		{ id = "TameMore", kind = "Tame", tier = "medium", weight = 10, repeatable = true, scope = "island", group = "tamecount", minStage = 4, target = { min = 45, max = 50 } },
		{ id = "TameRare", kind = "Tame", tier = "medium", weight = 16, minRank = 3, group = "tamerank", target = { min = 2, max = 4 } },
		{ id = "TameEpic", kind = "Tame", tier = "hard", weight = 8, minRank = 4, group = "tamerank", minStage = 6, target = { min = 1, max = 2 } },
		{ id = "NewSpecies", kind = "Tame", tier = "medium", weight = 14, newOnly = true, needs = "species", target = { min = 1, max = 2 } },
		{ id = "OpenChest", kind = "Chest", tier = "easy", weight = 14, needs = "chest", target = { min = 1, max = 1 } },
		{ id = "EquipPet", kind = "EquipPet", tier = "easy", weight = 24, needs = "equip", target = { min = 1, max = 1 } },
		{ id = "EarnCoins", kind = "EarnCoins", tier = "medium", weight = 20, repeatable = true, needs = "income", group = "coins", coinsFraction = 0.50 },
		{ id = "EarnBig", kind = "EarnCoins", tier = "hard", weight = 6, repeatable = true, needs = "income", group = "coins", minStage = 3, coinsFraction = 1.0 },
		{ id = "VisitStage", kind = "VisitStage", tier = "medium", weight = 14, needs = "visit", target = { min = 1, max = 1 } },
		{ id = "LevelPet", kind = "PetLevel", tier = "medium", weight = 14, needs = "levelable", target = { min = 2, max = 4 } },
		{ id = "TameAlpha", kind = "Alpha", tier = "hard", weight = 10, needs = "alpha", target = { min = 1, max = 1 } },
		{ id = "JoinFlock", kind = "Tame", tier = "medium", weight = 8, flockOnly = true, target = { min = 2, max = 5 } },
	},
}

return Quests
