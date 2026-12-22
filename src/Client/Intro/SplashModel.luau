--!strict
-- Kaizen Games studio loader: timing and layout (22 Dec: one loading screen, premium, nothing of any one game in it, so
-- every Kaizen game can use it). Pure: no requires, no Roblox globals. StudioLoader draws it.
-- To use it in another game copy this file and StudioLoader.luau; neither knows what game it is in.

local S = {}

S.COLOURS = { back = 0x0C0C0D, backLow = 0x050505, mark = 0xF4F2EE, accent = 0xFF4A2E, quiet = 0x8B8D96, line = 0x26282F }

-- seconds from the first frame
S.STEM = { at = 0.10, len = 0.55 } -- the upright draws from its middle
S.LOWER = { at = 0.35, len = 0.50 } -- then the two arms, out from where they meet
S.UPPER = { at = 0.47, len = 0.60 }
S.WORD = { at = 0.70, step = 0.05, len = 0.45 } -- KAIZEN, a letter at a time
S.SUB = { at = 1.10, len = 0.45 } -- GAMES and the bar
S.MIN_SHOW = 2.2 -- the animation always finishes, and is never held for longer than that on its own account
S.REDUCED_MIN = 1.2 -- reduced motion: everything is simply there
S.OUT = 0.25 -- the mark leaves, then the backdrop fades (FadeModel.FADE)
S.PUSH = 1.035 -- a slow push in over the longest wait

-- The mark: a K as an upright and a chevron, on a square one mark-height a side. Arms are bars at 45 degrees that meet
-- at V; `t` is every bar's thickness.
S.T = 0.17
S.V = { x = 0.37, y = 0.5 }
S.ARM = 0.622
S.WIDTH = 0.87

export type Bar = { cx: number, cy: number, w: number, h: number, rot: number }

function S.stem(k: number): Bar
	return { cx = S.T / 2, cy = 0.5, w = S.T, h = math.clamp(k, 0, 1), rot = 0 }
end

-- An arm grown to `k` of its length. up: the upper arm. The lower one runs half a thickness past V to close the corner.
function S.arm(k: number, up: boolean): Bar
	local c = math.sqrt(0.5)
	local dy = if up then -c else c
	local from = if up then S.T / 2 - 0.02 else -S.T / 2 -- the upper arm starts just under the lower one: no seam
	local len = math.max(0, (S.ARM - from) * math.clamp(k, 0, 1))
	local mid = from + len / 2
	return { cx = S.V.x + c * mid, cy = S.V.y + dy * mid, w = len, h = S.T, rot = if up then -45 else 45 }
end

function S.minShow(reduced: boolean): number
	return if reduced then S.REDUCED_MIN else S.MIN_SHOW
end

-- May the screen lift: the game is ready (or out of time) and the animation has had its moment.
function S.canLift(ready: boolean, elapsed: number, reduced: boolean): boolean
	return ready and elapsed >= S.minShow(reduced)
end

-- Sizes in screen px for a viewport, the whole lockup centred: mark, word, sub, bar.
export type Layout = { mark: number, word: number, sub: number, track: number, bar: number, markY: number, wordY: number, subY: number, barY: number, h: number }
function S.layout(vw: number, vh: number): Layout
	local side = math.min(vw, vh)
	local mark = math.floor(math.clamp(side * 0.23, 64, 168))
	local word = math.floor(mark * 0.36)
	local sub = math.max(10, math.floor(mark * 0.135))
	local wordY = mark + math.floor(mark * 0.42)
	local subY = wordY + word + math.floor(mark * 0.12)
	local barY = subY + sub + math.floor(mark * 0.5)
	return {
		mark = mark, word = word, sub = sub, track = math.floor(word * 0.34), bar = math.floor(math.min(mark * 2.1, vw * 0.6)),
		markY = 0, wordY = wordY, subY = subY, barY = barY, h = barY + 2,
	}
end

return S
