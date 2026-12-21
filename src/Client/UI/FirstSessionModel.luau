--!strict
-- The first-session pop-up budget (docs/retention9.md R1, "Quiet first minute"). Pure: no requires, no Roblox globals.
-- FirstSession.luau is the runtime that Present asks before an item may take the centre of the screen.
--
-- In a player's first session, for its first `windowSeconds` of play:
--   * nothing that interrupts shows before the first tame;
--   * at most `maxCards` cards show; those are the onboarding cards the flow keeps (core): PenIntro, FirstUpgrade,
--     SkillsIntro, PetsIntro;
--   * every other interrupting card (optional: unlock cards outside a gate, level-up, stamp earned, the favourite
--     prompt, offers, the end-of-flow banner) is downgraded to its toast, or waits until the window has passed;
--   * in the first `gapWindowSeconds`, two cards are never closer than `minGapSeconds`.
-- Exempt: what the player caused and is waiting to see: the gate moment, tame reveals, the hatch sequence, panels.
-- After the window, or in any later session, everything shows as before.
-- Pass 11 (docs/ftue11.md): before any of that, the wordless tutorial. Until it is over (Logic/FeatureGate.tutorialDone:
-- the second stage is open, or the flow was skipped) NOTHING queued for the centre shows, exempt items included, and
-- nothing is downgraded to a toast: it all waits and is released, one at a time, the moment the tutorial ends. The
-- reward moments the tutorial is built on are not queue items: tame reveals, the jackpot and the hatch run as reveals
-- (Present.hold), which this budget never sees.

local FirstSessionModel = {}

FirstSessionModel.config = { windowSeconds = 600, maxCards = 4, minGapSeconds = 20, gapWindowSeconds = 180 }

export type Class = "core" | "optional" | "exempt"

-- Present item ids by class. Onboarding cards are "onboard_<StepId>"; its end-of-flow banner is "onboard_ready".
local OPTIONAL_PREFIXES = { "unlock_", "levelUp", "stamp:", "boosts:", "offer:", "rush" }
function FirstSessionModel.classify(id: string): Class
	if id == "onboard_ready" then
		return "optional"
	end
	if string.sub(id, 1, 8) == "onboard_" then
		return "core"
	end
	for _, p in OPTIONAL_PREFIXES do
		if string.sub(id, 1, #p) == p then
			return "optional"
		end
	end
	return "exempt"
end

export type State = { firstSession: boolean, start: number, tamed: boolean, shown: { number }, tutorialDone: boolean, tutorialEndedAt: number? }

-- tutorialDone defaults to true so an older caller (and every later session) keeps the pass 9 rules.
function FirstSessionModel.new(firstSession: boolean, start: number, tutorialDone: boolean?): State
	return { firstSession = firstSession, start = start, tamed = false, shown = {}, tutorialDone = tutorialDone ~= false, tutorialEndedAt = nil }
end

-- The runtime reports the tutorial's end once (FeatureGate.tutorialDone turned true).
function FirstSessionModel.endTutorial(st: State, now: number)
	if not st.tutorialDone then
		st.tutorialDone = true
		st.tutorialEndedAt = now
	end
end

-- "show" (record it with `shown`), "wait" (and the seconds to wait before asking again; math.huge = until the first
-- tame), or "downgrade" (show the toast form instead; only offered when the item has one).
function FirstSessionModel.decide(st: State, class: Class, now: number, hasDowngrade: boolean?): (string, number)
	local cfg = FirstSessionModel.config
	if not st.tutorialDone then
		return "wait", math.huge
	end
	if class == "exempt" or not st.firstSession then
		return "show", 0
	end
	local elapsed = now - st.start
	if elapsed >= cfg.windowSeconds then
		return "show", 0
	end
	if not st.tamed then
		return "wait", math.huge
	end
	if class == "optional" then
		if hasDowngrade then
			return "downgrade", 0
		end
		return "wait", cfg.windowSeconds - elapsed
	end
	if #st.shown >= cfg.maxCards then
		return if hasDowngrade then "downgrade" else "wait", cfg.windowSeconds - elapsed
	end
	local last = st.shown[#st.shown]
	if last and elapsed < cfg.gapWindowSeconds and now - last < cfg.minGapSeconds then
		return "wait", cfg.minGapSeconds - (now - last)
	end
	return "show", 0
end

function FirstSessionModel.shown(st: State, now: number)
	table.insert(st.shown, now)
end

-- Cards that have shown inside the window (the acceptance count: at most maxCards).
function FirstSessionModel.count(st: State): number
	return #st.shown
end

return FirstSessionModel
