--!strict
-- Kaizen Games studio loader: shape, timing and layout (23 Dec redesign: "needs to look 100x better"). Pure: no requires,
-- no Roblox globals. StudioLoader draws it. To use it in another game copy this file and StudioLoader.luau; neither knows
-- what game it is in, and neither needs a single download: it is made of parts, frames and a font that ships with Roblox.
--
-- The idea: a kinetic sculpture. The K is cut into thin level blades. They hang twisted round their upright like a
-- spiral stair, then unwind from the foot up until, all at once, there is a letter. While the game is still loading a slow
-- ripple runs up it, so it is never a still picture; when it is time to go it winds up again and is gone.

local S = {}

S.COLOURS = {
	back = 0x15151B, backLow = 0x050506, glow = 0xFF5A36,
	blade = 0xF3EFE8, -- the upright and the lower arm
	hot = 0xFF4A2E, amber = 0xFFA94D, -- the upper arm, joint to tip
	word = 0xF4F2EE, quiet = 0x8E9099, line = 0x2B2C33,
}

-- seconds from the first frame
S.TURN = { at = 0.05, each = 0.60, len = 1.30 } -- the blades unwind: the last starts `each` after the first
S.WORD = { at = 1.15, step = 0.045, len = 0.55 }
S.SUB = { at = 1.60, len = 0.50 } -- the bar and the number
S.SWEEP = { at = 1.65, len = 0.90 } -- a light passes across the finished letter
S.MIN_SHOW = 2.8 -- the letter always lands before the screen may lift
S.REDUCED_MIN = 1.2 -- reduced motion: everything is simply there
S.OUT = 0.42 -- it winds up and goes, then the backdrop fades (FadeModel.FADE)

-- The K in units of its own height: x to the right from the upright's left side, y up from the foot.
S.BLADES = 27
S.WIDTH = 0.84
S.STEM = 0.21
S.ARM = 0.27 -- how wide a cut through an arm is
S.LEAN = 0.72 -- how far an arm moves out for each step away from the middle
S.DEPTH = 0.21
S.FILL = 0.74 -- a blade's thickness, as a share of the space it has

export type Piece = { row: number, x: number, y: number, w: number, up: boolean, arm: boolean } -- x, y: the middle

function S.pieces(): { Piece }
	local out: { Piece } = {}
	for i = 1, S.BLADES do
		local y = (i - 0.5) / S.BLADES
		local d = math.abs(y - 0.5)
		local left = S.STEM + S.LEAN * d
		if left - S.STEM < 0.03 then
			-- at the waist the arm grows out of the upright
			table.insert(out, { row = i, x = S.STEM / 2, y = y, w = S.STEM, up = y > 0.5, arm = false })
			table.insert(out, { row = i, x = (S.STEM + left + S.ARM) / 2, y = y, w = left + S.ARM - S.STEM, up = y > 0.5, arm = true })
		else
			table.insert(out, { row = i, x = S.STEM / 2, y = y, w = S.STEM, up = y > 0.5, arm = false })
			table.insert(out, { row = i, x = left + S.ARM / 2, y = y, w = S.ARM, up = y > 0.5, arm = true })
		end
	end
	return out
end

local function smooth(x: number): number
	local k = math.clamp(x, 0, 1)
	return k * k * (3 - 2 * k)
end

-- How far blade `row` has come home at time t, 0 to 1 (quint out: fast, then a long settle).
function S.home(row: number, t: number): number
	local at = S.TURN.at + S.TURN.each * (row - 1) / (S.BLADES - 1)
	local x = math.clamp((t - at) / S.TURN.len, 0, 1)
	return 1 - (1 - x) ^ 5
end

-- The blade's turn about the upright (radians) and how much of it shows (0 to 1). out: 0 while it stands, to 1 as it leaves.
function S.blade(row: number, t: number, out: number): (number, number)
	local k = S.home(row, t)
	local turn = (1 - k) * (math.pi * 2.3 + row * 0.11)
	-- the ripple that waits with you
	turn += 0.13 * smooth((t - 2.3) / 1.2) * math.sin(t * 1.9 - row * 0.30)
	-- winding up to leave, top first
	local go = smooth(out * 1.5 - 0.5 * (1 - row / S.BLADES))
	turn += go * go * math.pi * 1.2
	return turn, smooth(k * 5) * (1 - smooth((out - 0.45) / 0.55))
end

-- The whole letter's angle to the viewer: it comes round to three quarters and sways.
function S.yaw(t: number): number
	return -0.44 - 0.9 * (1 - smooth(t / 1.9)) + 0.07 * math.sin(t * 0.55)
end

-- Where the light comes from across the sweep, -1 to 1 (0 outside it).
function S.sweep(t: number): number
	local x = (t - S.SWEEP.at) / S.SWEEP.len
	if x <= 0 or x >= 1 then
		return 0
	end
	return math.sin(x * math.pi)
end

function S.minShow(reduced: boolean): number
	return if reduced then S.REDUCED_MIN else S.MIN_SHOW
end

-- May the screen lift: the game is ready (or out of time) and the animation has had its moment. `shown` is how long the
-- player has been able to see it (an advert in front of the game does not count).
function S.canLift(ready: boolean, shown: number, reduced: boolean): boolean
	return ready and shown >= S.minShow(reduced)
end

-- Sizes in screen px for a viewport, the whole lockup centred: the letter's square, the name, the bar.
export type Layout = { mark: number, word: number, track: number, bar: number, num: number, markY: number, wordY: number, barY: number, numY: number, h: number }
function S.layout(vw: number, vh: number): Layout
	local side = math.min(vw, vh)
	local mark = math.floor(math.clamp(side * 0.50, 150, 430))
	local word = math.floor(math.clamp(math.min(side * 0.05, vw * 0.045), 15, 34))
	local wordY = mark + math.floor(word * 0.4)
	local barY = wordY + word + math.floor(word * 1.5)
	local num = math.max(11, math.floor(word * 0.5))
	return {
		mark = mark, word = word, track = math.floor(word * 0.46), bar = math.floor(math.min(mark * 0.9, vw * 0.6)), num = num,
		markY = 0, wordY = wordY, barY = barY, numY = barY + math.floor(num * 0.8), h = barY + math.floor(num * 2),
	}
end

return S
