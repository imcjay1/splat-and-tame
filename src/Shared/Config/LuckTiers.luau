--!strict
-- Pass 11 Luck tiers (W3, docs: /home/claude/briefs/luck11_research.md). Every tame rolls one tier upgrade on top
-- of its rarity and finish: Normal, Gold, Rainbow, Cosmic. The tier is an AURA around the pet (the finish keeps the
-- body look), so a Gold-aura Shiny reads as both. Pure data; Logic/Luck holds the maths and mirrors these numbers
-- (tests/luck11.spec.luau pins the mirror).
--
-- Odds: chance(tier) = min(cap, luck / oneIn), rarest first, so luck can never make Gold certain. Luck for tiers =
-- the general luck (Economy.luck: boost, VIP, pets, tree Luck, friends, events) x (1 + Luck stand + tree TierLuck
-- + other sources), capped at luckCap. Gold 1 in 15, Rainbow 1 in 150, Cosmic 1 in 1500 at luck 1.
-- power multiplies pet power (Design4.petPower), income multiplies pen income (Income.ownedIncome).

export type Tier = { id: string, oneIn: number, cap: number, power: number, income: number, colour: number, spinSeconds: number }

local LuckTiers = {
	tiers = {
		{ id = "Normal", oneIn = 0, cap = 1, power = 1, income = 1, colour = 0xFFFFFF, spinSeconds = 0 },
		{ id = "Gold", oneIn = 15, cap = 0.5, power = 1.5, income = 1.5, colour = 0xFFC83D, spinSeconds = 1.2 },
		{ id = "Rainbow", oneIn = 150, cap = 0.15, power = 2.5, income = 2.5, colour = 0xFF5FD2, spinSeconds = 1.8 },
		{ id = "Cosmic", oneIn = 1500, cap = 0.03, power = 4, income = 4, colour = 0x7B5CFF, spinSeconds = 2.4 },
	} :: { Tier },
	luckCap = 10,
	-- The Luck stand (bought with coins; the odds panel and any part tagged "LuckStand" sell it): +perLevel luck
	-- per level. cost(level) = round(costBase x costGrowth ^ (level - 1)) to go from level - 1 to level.
	stand = { perLevel = 0.1, maxLevel = 10, costBase = 400, costGrowth = 2.2 },
	-- First-session jackpot (W1 hook): the account's atTame-th tame is forced to this tier, once ever. 0 = off
	-- (W1 can then force it itself with input.forceTier = Luck.forceTier("Rainbow")).
	-- Off here (ftue/nolook11): Config.FirstSession.jackpot forces it on the 6th tame, about 60 s in, the TameFive beat.
	jackpot = { atTame = 0, tier = "Rainbow" },
	-- Server pushes LuckState at most this often for a stat change it did not cause (boost ending, pets swapped).
	pushSeconds = 5,
}

return LuckTiers
