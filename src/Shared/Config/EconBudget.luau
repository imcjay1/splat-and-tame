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
	-- Session rewards (playtime gifts, the spin, quests) are paid per session, not per minute of progress, so past
	-- Candy_10 their share of the gate falls: x perStage a stage from fromStage, never below floor (econ9 length
	-- pass, coordinator 14 Dec: Storm_20 at 25 to 30 hours). EconBudget.sessionShare.
	sessionDecay = { fromStage = 30, perStage = 0.93, floor = 0.15 },
	podsPerHourCap = 3, -- all sources together: free pods an hour (things, not coins: design review 3.1)
	luckMinutesPerHourCap = 25, -- all sources together: luck-boost minutes an hour
	sources = {
		-- Config.Sessions gifts (live since retention/sessions9): G1, G2, G4, G7 pay 1, 2, 3, 4% of the next gate
		-- (about a minute of progress a session, 2 an hour of 30-minute sessions), G5 a pod, G3 and G8 5 luck minutes.
		-- The pacing model pays them where they fall (tests/lib/pacing.luau), so it never streams this source.
		{ id = "PlaytimeGift", minutes = 0.25, perHour = 8, maxMinutes = 1.5, xpLevelShare = 0.05, podsPerHour = 2, luckMinutesPerHour = 10, live = true },
		-- Config.Sessions spin (live): free, once a day plus one from G9, odds shown. The coin slices average 5.7% of
		-- a gate (about 0.5 minutes); the jackpot slice is a quarter of a gate (maxSingleGateShare).
		{ id = "DailySpin", minutes = 1.0, perHour = 2, maxMinutes = 5, xpLevelShare = 0.10, podsPerHour = 0.5, luckMinutesPerHour = 5, live = true },
		-- Config.Sessions events (live): Coin Rush x1.5 coins for 5 minutes an hour is 2.5 minutes of income, about
		-- 1.5 minutes of progress; Lucky Hour and Rare Rain are luck. The same for everyone at a stage.
		{ id = "ServerEvent", minutes = 0.75, perHour = 2, maxMinutes = 1.5, xpLevelShare = 0.05, podsPerHour = 0, luckMinutesPerHour = 5, live = true },
		-- Config.Achievements (live since ui9/social): about 25 in the first 10 hours, Bronze 3%, Silver 5%, Gold 8% of
		-- the next gate, which is 0.2 to 0.6 minutes of progress there.
		{ id = "Achievement", minutes = 0.3, perHour = 2.5, maxMinutes = 4, xpLevelShare = 0.15, podsPerHour = 0.25, luckMinutesPerHour = 5, live = true },
		-- Combat.combo (live since feel/juice9): every tame at step k pays the creature's income for 1.5 x (k - 1)
		-- seconds, at most 12, banked (a break never costs). About 0.2 s of pen income a tame, 1 minute of progress
		-- an hour. Reward the peak, never punish the drop (design review 3.7).
		{ id = "ComboStreak", minutes = 0.04, perHour = 25, maxMinutes = 0.2, xpLevelShare = 0, podsPerHour = 0, luckMinutesPerHour = 0, live = true },
		-- Species or stage mastery levels.
		-- (pass 10: its pod reservation 0.25 -> 0.2 an hour, to make room for StarterNest below; it is not built yet)
		-- (pass 11 QA1: 0.2 -> 0.175 an hour, to make room for FirstHatch below)
		{ id = "Mastery", minutes = 1.0, perHour = 0.5, maxMinutes = 2, xpLevelShare = 0.10, podsPerHour = 0.175, luckMinutesPerHour = 0, live = false },
		-- Retention.stamps (live since progression/stamps9): frequent early (5 to 8 a session on Puffmeadow), so each
		-- pays 1.5% of the current gate; the thing (the stamp, a skill point every 5) is the reward. The pacing model
		-- pays stamps where they happen, so it never streams this source.
		{ id = "StageStamp", minutes = 0.15, perHour = 8, maxMinutes = 0.5, xpLevelShare = 0.05, podsPerHour = 0, luckMinutesPerHour = 0, live = true },
		-- Config.FirstSession.starterNest (live since ftue/first10): two free nested pods per account, ever (a Quick egg
		-- at minute 3 of the first session, then an Overnight egg once that is collected). No coins; about 0.05 pods an
		-- hour over the first 40 hours. minutes is the validator's floor, not a payout.
		{ id = "StarterNest", minutes = 0.01, perHour = 0.05, maxMinutes = 0.01, xpLevelShare = 0, podsPerHour = 0.05, luckMinutesPerHour = 0, live = true },
		-- Config.FirstSession.firstHatch (pass 11, live): one free Meadow Pod per account, ever, hatched on first entering
		-- Clover Steps (floored at Epic). No coins; one pod over the first 40 hours is 0.025 an hour. minutes is the
		-- validator's floor, not a payout.
		{ id = "FirstHatch", minutes = 0.01, perHour = 0.025, maxMinutes = 0.01, xpLevelShare = 0, podsPerHour = 0.025, luckMinutesPerHour = 0, live = true },
	} :: { Source },
}

return EconBudget
