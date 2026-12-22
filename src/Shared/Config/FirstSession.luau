--!strict
-- Pass 10 first session (docs/first_session10.md). Pure data, validated by Schema.validateFirstSession. The drop-off
-- model (tests/lib/session_model.luau) reads it, so a change here shows up in tests/session_model.spec.luau.
--
-- arrival: a new player's first seconds. Once the join cover lifts and the player has never tamed, the camera
--   drops from above the plot onto the player (never holding input) and a paint splash rings their feet, with the
--   reserved first creature right there. reducedMotion or skipCinematics: the splash only.
-- firstTameFinish: the player's very first tame lands as this variant (WetPaint is shown as Shiny), so the first
--   reveal sparkles. One creature per account; Shiny pays x2 a tiny starter income.
-- starterNest: once per account, at `minute` of the first session, a free pod of `eggId` is nested on the `tier`
--   timer in the first free nest slot (a timer to watch, then a hatch reveal). Once it has been collected,
--   `thenTier` nests one more free pod (Overnight: Rare or better, ready tomorrow): the reason to come back.
--   Two free pods per account in all (Config.EconBudget StarterNest).
-- tomorrow: minutes of the first session at which a toast previews tomorrow (the next daily gift, the streak, the
--   egg still warming). Toasts only, never a card.

export type FirstSession = {
	arrival: { enabled: boolean, seconds: number, dropStuds: number, splashStuds: number },
	firstTameFinish: string?,
	starterNest: { enabled: boolean, minute: number, tier: string, eggId: string, poolIsland: string, thenTier: string? },
	tomorrow: { minutes: { number } },
	penOverflow: { tames: number, slots: number }?,
	jackpot: { enabled: boolean, tame: number, tier: string, milestone: string }?,
	firstHatch: { enabled: boolean, stageId: string, eggId: string, minRarity: string?, poolStage: number?, milestone: string }?,
	home: { enabled: boolean, creatures: number, untilStage: number, untilTames: number, nearStuds: number, minStuds: number, maxStuds: number, gateStuds: number }?,
}

local FirstSession: FirstSession = {
	arrival = { enabled = true, seconds = 1.4, dropStuds = 46, splashStuds = 12 },
	firstTameFinish = "WetPaint",
	starterNest = { enabled = true, minute = 3, tier = "Quick", eggId = "MeadowPod", poolIsland = "Meadow", thenTier = "Overnight" },
	tomorrow = { minutes = { 11.5, 21.5 } },
	-- pass 11 (docs/ftue11.md): the account's 6th wild tame (about a minute in, the TameFive step) lands a Rainbow luck tier once, with
	-- the jackpot reveal; entering Meadow_02 (the end of the wordless tutorial) hatches a free pod floored at Epic (rolled from Meadow_06, the first band that has Epic).
	jackpot = { enabled = true, tame = 6, tier = "Rainbow", milestone = "ftue:jackpot" },
	firstHatch = { enabled = true, stageId = "Meadow_02", eggId = "MeadowPod", minRarity = "Epic", poolStage = 6, milestone = "ftue:firstHatch" },
	-- 22 Dec (Cameron: "they keep spawning right next to my plot"): the pad gets the reserved first creature and then
	-- `creatures` more until the account has `untilTames` tames (2 animals in all). After that every animal is on the
	-- islands and the CrossBridge step leads there. Still from pass 11 QA2: a starter appears in the plot's start zone,
	-- minStuds..maxStuds from the spawn pad, while the player is within nearStuds of it; and the tutorial gate (the
	-- stage with order untilStage) can be opened from within gateStuds of the player's own spawn pad (the HUD goal
	-- card), so no tutorial step sends a new player further than ~40 studs (Logic/HomeStart, tests/qa11b_fixes).
	-- pass 11 (pen11): the first `tames` tames may overflow the pen by `slots` resting creatures (no pen block in the first 10 min).
	penOverflow = { tames = 30, slots = 8 },
	home = { enabled = true, creatures = 1, untilStage = 2, untilTames = 2, nearStuds = 60, minStuds = 8, maxStuds = 16, gateStuds = 5000 },
}

return FirstSession
