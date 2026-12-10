--!strict
-- Pure logic for the loading screen and title intro: skip rules, progress smoothing, tip rotation, responsive layout
-- and the seeded scatter for clouds, hills and the paint-splat fallback. No requires and no Roblox globals, so Lune
-- can load it by path (IntroView and IntroRun are the Roblox wiring).

local Model = {}

Model.TIMEOUT = 8 -- seconds before the prompt shows even if the data has not loaded
Model.MIN_SHOW = 1.4 -- the logo pop-in has to read before the prompt can appear
Model.TIP_SECONDS = 3.4
Model.PRELOAD_WEIGHT = 0.8 -- the rest of the bar is "your data has arrived"
Model.FAST_FADE = 0.25
Model.REDUCED_FADE = 0.35

------------------------------------------------------------------------ skip rules
export type Flags = {
	skipCinematics: boolean?, -- settings.skipCinematics
	reducedMotion: boolean?, -- settings.reducedMotion
	systemReduced: boolean?, -- GuiService.ReducedMotionEnabled
	rejoin: boolean?, -- same player coming back to the same server
}

-- "full": the whole intro. "reduced": same flow, crossfades only. "fast": no prompt, a quick fade.
-- Skipping beats reduced motion because a skip already has no motion worth reducing.
function Model.mode(f: Flags): string
	if f.skipCinematics == true or f.rejoin == true then
		return "fast"
	end
	if f.reducedMotion == true or f.systemReduced == true then
		return "reduced"
	end
	return "full"
end

function Model.needsTap(mode: string): boolean
	return mode ~= "fast"
end

-- The prompt shows once the bar has had time to read AND (everything is loaded or the timeout has passed).
export type Ready = { elapsed: number, shown: number, dataReady: boolean }
function Model.ready(r: Ready): boolean
	if r.elapsed < Model.MIN_SHOW then
		return false
	end
	if r.elapsed >= Model.TIMEOUT then
		return true
	end
	return r.shown >= 0.999 and r.dataReady
end

------------------------------------------------------------------------ progress
export type Progress = { shown: number }

function Model.newProgress(): Progress
	return { shown = 0 }
end

-- What is really loaded: assets count for most of the bar, the player's data for the rest.
function Model.target(preloadFraction: number, dataReady: boolean): number
	local p = math.clamp(preloadFraction, 0, 1) * Model.PRELOAD_WEIGHT
	if dataReady then
		p += 1 - Model.PRELOAD_WEIGHT
	end
	return math.clamp(p, 0, 1)
end

-- Eases the shown value toward the real one: never backwards, never faster than 1.6 per second, never crawling
-- (0.18 per second at least while there is a gap) and always full once the timeout hits.
function Model.stepProgress(p: Progress, dt: number, target: number, elapsed: number): number
	local goal = if elapsed >= Model.TIMEOUT then 1 else math.clamp(target, 0, 1)
	local gap = goal - p.shown
	if gap > 0 then
		local step = math.clamp(gap * math.min(1, dt * 6), math.min(gap, 0.18 * dt), 1.6 * dt)
		p.shown = math.min(goal, p.shown + step)
	end
	return p.shown
end

------------------------------------------------------------------------ seeded random (LCG; exact in doubles)
local function nextSeed(s: number): number
	return (s * 1664525 + 1013904223) % 4294967296
end

local function rnd(state: { number }): number
	state[1] = nextSeed(state[1])
	return state[1] / 4294967296
end

------------------------------------------------------------------------ tips
export type TipState = { order: { number }, i: number, t: number }

-- Tip 1 always leads; the rest are shuffled so a returning player does not see the same order every time.
function Model.newTips(count: number, seed: number): TipState
	local order = {}
	for i = 1, count do
		order[i] = i
	end
	local st = { math.floor(math.abs(seed)) % 4294967296 }
	for i = count, 3, -1 do
		local j = 2 + math.floor(rnd(st) * (i - 1)) -- j in 2..i
		order[i], order[j] = order[j], order[i]
	end
	return { order = order, i = 1, t = 0 }
end

function Model.currentTip(ts: TipState): number
	return ts.order[ts.i]
end

-- Returns true when the tip changed this step.
function Model.stepTips(ts: TipState, dt: number, interval: number?): boolean
	local every = interval or Model.TIP_SECONDS
	ts.t += dt
	if ts.t >= every then
		ts.t = 0
		ts.i = ts.i % #ts.order + 1
		return true
	end
	return false
end

------------------------------------------------------------------------ responsive layout (screen px)
export type Layout = {
	form: string,
	portrait: boolean,
	logoK: number, -- UIScale of the 360 x 180 design-px wordmark box
	logoW: number,
	logoH: number,
	logoY: number, -- 0..1, centre of the wordmark
	barW: number,
	barH: number,
	tipSize: number,
	smallSize: number,
	promptW: number,
	promptH: number,
	promptSize: number,
	cloudUnit: number, -- px of one cloud voxel
	cloudCount: number,
	hillCols: number,
	burst: number, -- diameter of the splat burst
	diag: number, -- iris diameter that covers the whole screen
}

Model.LOGO_BOX_W = 360
Model.LOGO_BOX_H = 180

function Model.layout(w: number, h: number, touch: boolean): Layout
	local m = math.min(w, h)
	local portrait = h > w
	local form = if not touch then "desktop" elseif m < 600 then "phone" else "tablet"
	local k = math.clamp(math.min(w * 0.82 / Model.LOGO_BOX_W, h * (if portrait then 0.30 else 0.38) / Model.LOGO_BOX_H), 0.6, 2.2)
	local logoW, logoH = Model.LOGO_BOX_W * k, Model.LOGO_BOX_H * k
	local logoY = if portrait then 0.36 else 0.40
	local promptH = math.clamp(m * 0.11, 56, 84) -- never below the 56 px touch minimum
	return {
		form = form,
		portrait = portrait,
		logoK = k,
		logoW = logoW,
		logoH = logoH,
		logoY = logoY,
		barW = math.clamp(w * (if portrait then 0.72 else 0.5), 200, 480),
		barH = math.clamp(m * 0.04, 14, 24),
		tipSize = math.clamp(math.floor(m * 0.04), 15, 22),
		smallSize = math.clamp(math.floor(m * 0.032), 13, 18),
		promptW = math.clamp(w * (if portrait then 0.6 else 0.34), 190, 360),
		promptH = promptH,
		promptSize = math.clamp(math.floor(promptH * 0.42), 22, 34),
		cloudUnit = math.clamp(math.floor(m * 0.045), 12, 36),
		cloudCount = if form == "phone" then 5 elseif form == "tablet" then 7 else 9,
		hillCols = if portrait then 9 else 16,
		burst = math.min(logoW * 1.35, h * 0.62, w * 0.95),
		diag = math.sqrt(w * w + h * h) + 4,
	}
end

------------------------------------------------------------------------ scatter
-- Cloud shapes in voxel cells: { col, row, cellsWide }. Every row is one cell tall.
Model.cloudShapes = {
	{ w = 7, h = 2, cells = { { 0, 1, 7 }, { 1, 0, 3 }, { 4, 0, 2 } } },
	{ w = 5, h = 3, cells = { { 0, 2, 5 }, { 1, 1, 4 }, { 2, 0, 2 } } },
	{ w = 4, h = 2, cells = { { 0, 1, 4 }, { 1, 0, 2 } } },
} :: { { w: number, h: number, cells: { { number } } } }

export type Cloud = { shape: number, y: number, scale: number, seconds: number, phase: number, alpha: number }

-- y is 0..1 of the screen height; bigger clouds are nearer: faster and more opaque.
function Model.clouds(count: number, seed: number): { Cloud }
	local st = { math.floor(math.abs(seed)) % 4294967296 }
	local out: { Cloud } = {}
	for i = 1, count do
		local scale = 0.7 + rnd(st) * 0.9
		out[i] = {
			shape = 1 + math.floor(rnd(st) * #Model.cloudShapes),
			y = 0.05 + ((i - 1 + rnd(st) * 0.7) / math.max(count, 1)) * 0.55,
			scale = scale,
			seconds = (150 / scale) * (0.8 + rnd(st) * 0.4),
			phase = rnd(st),
			alpha = 0.55 + (scale - 0.7) / 0.9 * 0.4,
		}
	end
	return out
end

-- Stepped voxel hills along the bottom: column heights as a fraction of screen height (a clamped random walk).
function Model.hills(cols: number, seed: number): { number }
	local st = { math.floor(math.abs(seed)) % 4294967296 }
	local out = {}
	local h = 0.07
	for i = 1, cols do
		h = math.clamp(h + (rnd(st) - 0.5) * 0.05, 0.035, 0.13)
		out[i] = h
	end
	return out
end

export type Blob = { angle: number, dist: number, size: number }

-- Paint-splat fallback: blobs around a centre disc. dist is a fraction of the burst radius, size a fraction of its diameter.
function Model.splatBlobs(count: number, seed: number): { Blob }
	local st = { math.floor(math.abs(seed)) % 4294967296 }
	local out: { Blob } = {}
	for i = 1, count do
		out[i] = {
			angle = (i - 1) / count * 360 + (rnd(st) - 0.5) * 18,
			dist = 0.52 + rnd(st) * 0.3,
			size = 0.12 + rnd(st) * 0.12,
		}
	end
	return out
end

-- Cell rectangle in the 2 x 2 splat atlas (Assets.splat): index 1..4 -> x, y, w, h.
function Model.atlasCell(index: number, cell: number, cols: number): { number }
	local i = index - 1
	return { (i % cols) * cell, (i // cols) * cell, cell, cell }
end

return Model
