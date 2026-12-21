--!strict
-- Pass 11 clean11: ONE guidance cue on screen at a time (Cameron, 21 Dec 18:14: "UI and arrows all over the place").
-- Every producer of a "go here / tap this" cue (WorldArrow and everything built on it: the onboarding GuidePath, the
-- goal beams in Guide, the goal stand, the chest hint; the Paint Nest's arrow; the HUD pointer) asks this arbiter
-- before it draws. The highest-priority wish wins; every other cue stays hidden until it is the winner. While the
-- wordless tutorial runs only tutorial cues may win, so a goal beam or a chest hint never shows beside the tutorial's
-- own arrow. Pure Luau (no Roblox services): Lune-tested in tests/clean11_hud.spec.luau.
--
--   local cue = CueArbiter.cue("arrow:Guide", CueArbiter.priorityOf("Guide"), function(on) gui.Enabled = on end)
--   cue.want(true)   -- I would like to show
--   cue.granted()    -- may I draw now?
--   cue.drop()       -- gone for good

local CueArbiter = {}

-- Higher wins. Tutorial cues sit above everything; the extra creature markers never beat a real cue.
CueArbiter.PRIORITY = {
	hud = 100, -- the tutorial's HUD pointer (tap this button)
	tutorial = 90, -- the tutorial's world arrow and path (GuidePath "Guide")
	podGuide = 80,
	goal = 60, -- the goal beams (Guide_*), the goal stand
	nest = 40, -- the Paint Nest's "ready" arrow
	chest = 20,
	extra = 5, -- small markers over the next nearest creatures
} :: { [string]: number }

-- Cues the tutorial owns (allowed while it runs).
CueArbiter.TUTORIAL = { hud = true, tutorial = true, extra = true } :: { [string]: boolean }

-- WorldArrow names -> priority kind.
local ARROW_KIND: { [string]: string } = {
	Guide = "tutorial", GuideExtra = "extra", Stand = "goal", Chest = "chest", Nest = "nest", PodShop = "podGuide",
}

export type Cue = {
	id: string,
	want: (on: boolean) -> (),
	granted: () -> boolean,
	drop: () -> (),
}

type Entry = { id: string, kind: string, prio: number, order: number, wanted: boolean, apply: ((boolean) -> ())?, shown: boolean }

local entries: { [string]: Entry } = {}
local orderSeq = 0
local tutorialRunning = false
local tutorialSources: { [string]: boolean } = {}
local winnerId: string? = nil

function CueArbiter.kindOfArrow(name: string): string
	if ARROW_KIND[name] then
		return ARROW_KIND[name]
	end
	if string.sub(name, 1, 6) == "Guide_" then
		return "goal"
	end
	return "goal"
end

function CueArbiter.priorityOf(kind: string): number
	return CueArbiter.PRIORITY[kind] or CueArbiter.PRIORITY.goal
end

-- The winner among the wishes (pure: exposed for tests).
function CueArbiter.pick(list: { { id: string, kind: string, prio: number, order: number, wanted: boolean } }, tutorial: boolean): string?
	local best: any = nil
	for _, e in list do
		if e.wanted and (not tutorial or CueArbiter.TUTORIAL[e.kind]) then
			if best == nil or e.prio > best.prio or (e.prio == best.prio and e.order > best.order) then
				best = e -- the newest of equal priority wins (the latest step is the current one)
			end
		end
	end
	return if best then best.id else nil
end

local function resolve()
	local list = {}
	for _, e in entries do
		table.insert(list, e)
	end
	local win = CueArbiter.pick(list, tutorialRunning)
	winnerId = win
	-- hide the losers first, then show the winner: never two drawn in the same frame
	for _, e in entries do
		local on = e.id == win
		if not on and e.shown then
			e.shown = false
			if e.apply then
				pcall(e.apply, false)
			end
		end
	end
	local w = win and entries[win]
	if w and not w.shown then
		w.shown = true
		if w.apply then
			pcall(w.apply, true)
		end
	end
end

function CueArbiter.cue(id: string, kind: string, apply: ((boolean) -> ())?): Cue
	local old = entries[id]
	if old then
		old.apply = apply
		old.kind = kind
		old.prio = CueArbiter.priorityOf(kind)
	else
		orderSeq += 1
		entries[id] = { id = id, kind = kind, prio = CueArbiter.priorityOf(kind), order = orderSeq, wanted = false, apply = apply, shown = false }
	end
	local api = {} :: any
	api.id = id
	function api.want(on: boolean)
		local e = entries[id]
		if not e or e.wanted == on then
			return
		end
		e.wanted = on
		if on then
			orderSeq += 1
			e.order = orderSeq
		end
		resolve()
	end
	function api.granted(): boolean
		return winnerId == id
	end
	function api.drop()
		local e = entries[id]
		if e then
			entries[id] = nil
			if e.shown and e.apply then
				pcall(e.apply, false)
			end
			resolve()
		end
	end
	return api :: Cue
end

-- The tutorial is running: only its own cues may show. Two sources say so: the onboarding flow ("flow", Director)
-- and the wordless-tutorial gate ("gate", FeatureGate.tutorialDone: the first gate not yet open). Either one is
-- enough, so a goal beam to the far gate never shows between the flow's last step and the gate opening.
function CueArbiter.setTutorial(on: boolean, source: string?)
	tutorialSources[source or "flow"] = on or nil
	local now = next(tutorialSources) ~= nil
	if tutorialRunning == now then
		return
	end
	tutorialRunning = now
	resolve()
end

function CueArbiter.winner(): string?
	return winnerId
end

-- How many cues are drawn right now (never more than 1).
function CueArbiter.shownCount(): number
	local n = 0
	for _, e in entries do
		if e.shown then
			n += 1
		end
	end
	return n
end

-- Tests only.
function CueArbiter._reset()
	entries = {}
	orderSeq = 0
	tutorialRunning = false
	tutorialSources = {}
	winnerId = nil
end

return CueArbiter
