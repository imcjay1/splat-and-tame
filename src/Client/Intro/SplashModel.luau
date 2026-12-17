--!strict
-- Timing and layout for the Kaizen Games studio splash (owner, 17 Dec: "bring back the Kaizen Games splash").
-- Pure: no requires, no Roblox globals, so Lune loads it by path. Intro.client is the wiring.
-- It is the old 5 s studio intro cut right down: the finished logo pops in over white while data, character and plot
-- load, fades into the sky cover, and the cover then lifts as before. No title screen and no play prompt.

local S = {}

S.MIN_SHOW = 1.6 -- shortest a normal splash stays, even if everything has loaded, so the logo registers
S.MAX_END = 2.3 -- hard cap: the splash is fully gone by here (fade included)
S.FADE = 0.25 -- the quick fade into the sky cover
S.SKIP_AFTER = 0.5 -- a tap or click skips from here
S.REDUCED_HOLD = 1.5 -- reduced motion: a static splash, no pop-in, held this long
S.REDUCED_FADE = 0.12
S.POP = 0.35 -- logo pop-in (not with reduced motion)

-- The logo content bounds inside the 4000 x 2200 lockup (stem top to "games" line, K to N), from KaizenModel.
S.BOUNDS = { x = 1122, y = 87, w = 1757, h = 1834 }

S.pieces = {
	{ id = "rbxassetid://84050188656475", x = 1609, y = 263, w = 239, h = 783, z = 5 }, -- stem
	{ id = "rbxassetid://127415778207387", x = 1819, y = 513, w = 520, h = 597, z = 5 }, -- leg
	{ id = "rbxassetid://89823640445518", x = 1806, y = 455, w = 239, h = 267, z = 6 }, -- step1
	{ id = "rbxassetid://102301124432308", x = 1972, y = 324, w = 239, h = 267, z = 7 }, -- step2
	{ id = "rbxassetid://140385532201976", x = 2139, y = 193, w = 239, h = 267, z = 8 }, -- step3
	{ id = "rbxassetid://72340833422831", x = 2349, y = 87, w = 160, h = 189, z = 8 }, -- spark
	{ id = "rbxassetid://77353034735861", x = 1122, y = 1339, w = 300, h = 354, z = 5 }, -- K
	{ id = "rbxassetid://97841077962086", x = 1444, y = 1339, w = 347, h = 355, z = 5 }, -- A
	{ id = "rbxassetid://126477924823851", x = 1820, y = 1339, w = 116, h = 354, z = 5 }, -- I
	{ id = "rbxassetid://96841243893675", x = 1975, y = 1343, w = 280, h = 346, z = 5 }, -- Z
	{ id = "rbxassetid://95718308172953", x = 2283, y = 1343, w = 250, h = 346, z = 5 }, -- E
	{ id = "rbxassetid://81727819951021", x = 2576, y = 1339, w = 303, h = 354, z = 5 }, -- N
	{ id = "rbxassetid://76753945463204", x = 1646, y = 1797, w = 710, h = 124, z = 5 }, -- games
} :: { { id: string, x: number, y: number, w: number, h: number, z: number } }

function S.assetIds(): { string }
	local out = {}
	for _, p in S.pieces do
		table.insert(out, p.id)
	end
	return out
end

function S.canSkip(elapsed: number): boolean
	return elapsed >= S.SKIP_AFTER
end

-- When the fade should start, given when loading finished (nil: not yet) and when the player skipped (nil: no).
function S.fadeStart(loadedAt: number?, skippedAt: number?, reduced: boolean): number
	if reduced then
		return S.REDUCED_HOLD -- fixed: a static splash, loading or not
	end
	local start = S.MAX_END - S.FADE
	if loadedAt then
		start = math.min(start, math.max(S.MIN_SHOW, loadedAt))
	end
	if skippedAt then
		start = math.min(start, math.max(S.SKIP_AFTER, skippedAt))
	end
	return start
end

function S.fadeSeconds(reduced: boolean): number
	return if reduced then S.REDUCED_FADE else S.FADE
end

export type Timeline = { splashEnd: number, reveal: number, done: number }

-- The order of a join: splash (until splashEnd), then the sky cover (until the data is in and the splash is gone),
-- then the reveal, when IntroSignal says "revealing" and the arrival drop plays. `revealFade` is the cover's fade.
function S.timeline(loadedAt: number?, skippedAt: number?, reduced: boolean, revealFade: number, maxWait: number): Timeline
	local splashEnd = S.fadeStart(loadedAt, skippedAt, reduced) + S.fadeSeconds(reduced)
	local ready = math.min(loadedAt or maxWait, maxWait)
	local reveal = math.max(splashEnd, ready)
	return { splashEnd = splashEnd, reveal = reveal, done = reveal + revealFade }
end

-- Logo size and position for a viewport: fitted inside 56% width and 62% height, centred a touch above the middle.
export type Layout = { scale: number, w: number, h: number, x: number, y: number }

function S.layout(vpX: number, vpY: number): Layout
	local b = S.BOUNDS
	local scale = math.min(vpX * 0.56 / b.w, vpY * 0.62 / b.h)
	local w, h = b.w * scale, b.h * scale
	return { scale = scale, w = w, h = h, x = (vpX - w) / 2, y = (vpY - h) / 2 - vpY * 0.02 }
end

-- A piece's rect inside the logo box.
function S.pieceRect(p: { x: number, y: number, w: number, h: number }, scale: number): { x: number, y: number, w: number, h: number }
	return { x = (p.x - S.BOUNDS.x) * scale, y = (p.y - S.BOUNDS.y) * scale, w = p.w * scale, h = p.h * scale }
end

return S
