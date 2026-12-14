--!strict
-- Pass 9 reward budget (docs/economy9.md). Pure data; the maths is Shared/Logic/EconBudget.
--
-- Every reward source added in pass 9 (playtime gifts, daily spin, server events, achievements, combo streaks,
-- mastery) prices its coins through EconBudget.rewardFor instead of a hard-coded amount. The unit is MINUTES OF
-- PROGRESS: what a typical free player at that stage moves toward the next gate in one minute of play,
--   progressRate(order) = next gate coins / (minutes between the two stages' reachMinutes x 60)   coins a second.
-- So "minutes = 0.5" is half a minute of the player's own climb, at any stage, and a budget is a share of an hour:
-- minutes x perHour / 60. Gates already pay about a third of their cost back through first entries, chests,
-- quests, index catches and milestones (the pass 4 rewards); the extra sources together stay under extraShareCap
-- on top, so nothing trivialises a gate.
--
-- Source fields:
--   minutes      average minutes of progress one grant pays (coins only)
--   perHour      expected grants an hour of play for the typical player (30-minute sessions; a once-a-day source
--                therefore counts 2 an hour). Used for the budget, never enforced per player.
--   maxMinutes   the biggest single grant (a jackpot slice, a peak combo); rewardFor clamps to it
--   xpLevelShare player XP per grant as a share of the XP the player needs for their next level (0 = none)
--   podsPerHour  free pods (things, not coins) the source may give an hour, budgeted separately (0 = none)
--   luckMinutesPerHour  luck-boost minutes an hour the source may give
--   live         true once the feature is in the game: the pacing model (tests/lib/pacing.luau) then pays its
--                budget and the gate tuner prices it in. Flip it in the same change that lands the feature.

export type Source = {
	id: string,
	minutes: number,
	perHour: number,
	maxMinutes: number,
	xpLevelShare: number,
	podsPerHour: number,
	luckMinutesPerHour: number,
	live: boolean,
}

local EconBudget = {
	minGapMinutes = 2, -- a gap shorter than this (the first gates) is priced as this, so early grants stay small
	extraShareCap = 0.15, -- every pass 9 source together: at most 15% of an hour's progress (9 minutes an hour)
	maxSingleGateShare = 0.25, -- no single grant pays more than a quarter of the next gate
	minCoins = 10, -- and never less than this
	podsPerHourCap = 2, -- all sources together: free pods an hour
	luckMinutesPerHourCap = 20, -- all sources together: luck-boost minutes an hour
	sources = {
		-- One Gift HUD entry (design review 3.2): gifts at fixed play minutes, stopping at about 30 minutes a day.
		{ id = "PlaytimeGift", minutes = 0.5, perHour = 4, maxMinutes = 1.5, xpLevelShare = 0.05, podsPerHour = 1, luckMinutesPerHour = 5, live = false },
		-- Free, once a day, odds shown. Average slice 1 minute; the jackpot slice at most 5.
		{ id = "DailySpin", minutes = 1.0, perHour = 2, maxMinutes = 5, xpLevelShare = 0.10, podsPerHour = 0.5, luckMinutesPerHour = 5, live = false },
		-- Golden Flock and friends: a server-wide moment about twice an hour, the same for everyone at a stage.
		{ id = "ServerEvent", minutes = 0.75, perHour = 2, maxMinutes = 1.5, xpLevelShare = 0.05, podsPerHour = 0, luckMinutesPerHour = 5, live = false },
		-- Config.Achievements (live since ui9/social): about 25 in the first 10 hours, Bronze 3%, Silver 5%, Gold 8% of
		-- the next gate, which is 0.2 to 0.6 minutes of progress there.
		{ id = "Achievement", minutes = 0.3, perHour = 2.5, maxMinutes = 3, xpLevelShare = 0.15, podsPerHour = 0.25, luckMinutesPerHour = 5, live = true },
		-- Reward the peak, never punish the drop (design review 3.7): a small payout at each streak tier.
		{ id = "ComboStreak", minutes = 0.04, perHour = 30, maxMinutes = 0.2, xpLevelShare = 0, podsPerHour = 0, luckMinutesPerHour = 0, live = false },
		-- Species or stage mastery levels.
		{ id = "Mastery", minutes = 1.0, perHour = 0.5, maxMinutes = 2, xpLevelShare = 0.10, podsPerHour = 0.25, luckMinutesPerHour = 0, live = false },
		-- Stage Stamps (docs/retention9.md R5): frequent early (5 to 8 a session on Puffmeadow), so each is small; the
		-- thing (the stamp, a skill point every 5) is the reward, the coins only a nod.
		{ id = "StageStamp", minutes = 0.25, perHour = 4, maxMinutes = 0.5, xpLevelShare = 0.05, podsPerHour = 0, luckMinutesPerHour = 0, live = false },
	} :: { Source },
}

return EconBudget
