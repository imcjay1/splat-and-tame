--!strict
-- Pass 9 session retention (Retention role): playtime gifts, the daily spin wheel and server events. Pure data,
-- validated by Schema.validateSessions. Economy owns the tuning.
--
-- Reward amounts: coins are a share of the next gate the player faces (gateFraction), like Retention's milestones,
-- so a gift is worth the same effort at every stage.
-- Pass 9 economy (docs/economy9.md): the numbers below are sized against Config.EconBudget (PlaytimeGift, DailySpin,
-- ServerEvent, all live). The coin gifts of one session add up to about a tenth of a gate (about a minute of
-- progress); the things (a pod, a skill point, luck) are the bigger part of the ladder.
--
-- Reward kinds (Data's grantReward bundle): coins (gateFraction), luckMinutes, points (skill points), pod
-- ("CurrentIsland" a free pod now, "Shiny" the next pod tames a Shiny, "GoldChance" the next pod may roll Gold),
-- spins (extra spin-wheel spins, Retention's own).
--
-- Design review (docs/retention9.md 3.2): the gifts and the spin are ONE Gift entry with one red dot; gifts pay
-- themselves when they come due (nothing to choose, so nothing to tap) and stop at 30 minutes (no long idle ladder);
-- the spin is free only, never sold.

export type Reward = { gateFraction: number?, luckMinutes: number?, points: number?, pod: string?, spins: number? }
export type Gift = { id: string, minute: number, reward: Reward, icon: string }
export type Segment = { id: string, weight: number, reward: Reward, icon: string, colour: string }
export type EventDef = { id: string, luck: number, coins: number, minutes: number, icon: string, colour: string }

local Sessions = {
	-- Gifts come due at these minutes of the current session (the server's clock, from join) and are paid at once.
	-- They reset every session; a rejoin starts the ladder again. The last is at 30 minutes.
	-- Pass 10b (docs/first_session10.md): twenty-three steps. A first coin at 30 s (6.5% of Clover Steps, enough for the
	-- first stand) and a tiny coin gift every 75 s from minute 12 to 30, so the first-day model finds no dead air over
	-- 90 s (the 15 and 25 minute gifts are at 15.75 and 25.75). Pass 10: eleven steps instead of nine, timed into the
	-- quiet stretches the first-session model (tests/lib/session_model.luau) finds. The coins add up to about 14% of a
	-- gate a session (was 10%, the 4% is mostly the first coin, paid once in Meadow); the pod, the point, the luck
	-- boosts and the spin are unchanged.
	gifts = {
		{ id = "G1", minute = 0.5, reward = { gateFraction = 0.065 }, icon = "stat_coins" }, -- the first coin (51 coins): buys the first stand at once
		{ id = "G2", minute = 1.5, reward = { gateFraction = 0.005 }, icon = "stat_coins" },
		{ id = "G3", minute = 3.5, reward = { gateFraction = 0.01 }, icon = "stat_coins" },
		{ id = "G4", minute = 5, reward = { luckMinutes = 5 }, icon = "stat_luck" },
		{ id = "G5", minute = 6.5, reward = { gateFraction = 0.01 }, icon = "stat_coins" },
		{ id = "G6", minute = 8, reward = { gateFraction = 0.005 }, icon = "stat_coins" },
		{ id = "G7", minute = 10.4, reward = { gateFraction = 0.002 }, icon = "stat_coins" },
		{ id = "G8", minute = 12, reward = { pod = "CurrentIsland" }, icon = "egg" },
		{ id = "G9", minute = 13.25, reward = { gateFraction = 0.002 }, icon = "stat_coins" },
		{ id = "G10", minute = 14.5, reward = { gateFraction = 0.002 }, icon = "stat_coins" },
		{ id = "G11", minute = 15.75, reward = { points = 1 }, icon = "skillpoint" },
		{ id = "G12", minute = 17, reward = { gateFraction = 0.002 }, icon = "stat_coins" },
		{ id = "G13", minute = 18.25, reward = { gateFraction = 0.002 }, icon = "stat_coins" },
		{ id = "G14", minute = 19.5, reward = { gateFraction = 0.01 }, icon = "stat_coins" },
		{ id = "G15", minute = 20.75, reward = { gateFraction = 0.002 }, icon = "stat_coins" },
		{ id = "G16", minute = 22, reward = { gateFraction = 0.002 }, icon = "stat_coins" },
		{ id = "G17", minute = 23.25, reward = { gateFraction = 0.002 }, icon = "stat_coins" },
		{ id = "G18", minute = 24.5, reward = { gateFraction = 0.002 }, icon = "stat_coins" },
		{ id = "G19", minute = 25.75, reward = { luckMinutes = 5 }, icon = "stat_luck" },
		{ id = "G20", minute = 27, reward = { gateFraction = 0.002 }, icon = "stat_coins" },
		{ id = "G21", minute = 28.25, reward = { gateFraction = 0.002 }, icon = "stat_coins" },
		{ id = "G22", minute = 29.5, reward = { gateFraction = 0.002 }, icon = "stat_coins" },
		{ id = "G23", minute = 30, reward = { spins = 1, pod = "GoldChance" }, icon = "golden" },
	} :: { Gift },

	-- The daily spin wheel: one free spin per UTC day, and one more from the 30-minute gift. Never sold. Every
	-- segment wins something (kid-safe: no "nothing" slice), and the odds are shown in the panel from these weights.
	spin = {
		segments = {
			{ id = "CoinsSmall", weight = 28, reward = { gateFraction = 0.04 }, icon = "stat_coins", colour = "gold" },
			{ id = "Luck", weight = 15, reward = { luckMinutes = 10 }, icon = "stat_luck", colour = "green" },
			{ id = "CoinsMid", weight = 20, reward = { gateFraction = 0.065 }, icon = "stat_coins", colour = "orange" },
			{ id = "Pod", weight = 12, reward = { pod = "CurrentIsland" }, icon = "egg", colour = "pink" },
			{ id = "CoinsBig", weight = 10, reward = { gateFraction = 0.20 }, icon = "coin", colour = "gold" },
			{ id = "Point", weight = 8, reward = { points = 1 }, icon = "skillpoint", colour = "violet" },
			{ id = "ShinyPod", weight = 5, reward = { pod = "Shiny" }, icon = "shiny", colour = "blue" },
			{ id = "Jackpot", weight = 2, reward = { gateFraction = 0.25 }, icon = "crown", colour = "red" },
		} :: { Segment },
		maxExtra = 3, -- banked extra spins never pass this
	},

	-- Server events. Global: a fixed UTC schedule, so every server agrees (Logic/Sessions9.globalAt). Mini: one-off
	-- events a server rolls for itself in the quiet gaps. The Golden Flock keeps its own clock (Creatures).
	-- luck and coins multiply the player's luck and live pen income while the event runs (DataService).
	events = {
		defs = {
			{ id = "LuckyHour", luck = 2, coins = 1, minutes = 10, icon = "stat_luck", colour = "green" },
			{ id = "CoinRush", luck = 1, coins = 1.5, minutes = 5, icon = "stat_coins", colour = "gold" },
			{ id = "RareRain", luck = 1.5, coins = 1, minutes = 4, icon = "rare", colour = "violet" },
		} :: { EventDef },
		-- Global schedule, per UTC hour: { id, startMinute, everyHours (1 = every hour), hourOffset }.
		global = {
			{ id = "LuckyHour", startMinute = 0, everyHours = 2, hourOffset = 0 }, -- even UTC hours, :00 to :10
			{ id = "CoinRush", startMinute = 30, everyHours = 1, hourOffset = 0 }, -- every hour, :30 to :35
		},
		-- Mini events: a server rolls one every minGap..maxGap minutes, only when no global event is due within
		-- its length plus `clearMinutes`.
		mini = { ids = { "RareRain" }, minGapMinutes = 18, maxGapMinutes = 32, clearMinutes = 3 },
		bannerSeconds = 4,
		-- the HUD's "next event" countdown (design review 3.3: "Golden Flock in 2:10", a stay-a-little-longer hook)
		-- shows from this many seconds before an event; on compact phones only then (coverage)
		soonSeconds = 180,
	},
}

return Sessions
