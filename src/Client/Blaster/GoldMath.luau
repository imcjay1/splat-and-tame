--!strict
-- Gold tint maths for the Golden Flock. Pure.
-- SurfaceAppearance.Color multiplies the ColorMap, so a warm value darkens the texture but keeps its detail;
-- the soft gold Highlight over the top does the "gold" read. Components are 0..1.

local GoldMath = {}

GoldMath.MULTIPLY = { 1.0, 0.86, 0.42 } -- warm multiplier for SurfaceAppearance.Color / MeshPart.Color
GoldMath.HIGHLIGHT_FILL = 0xFFD54A
GoldMath.HIGHLIGHT_OUTLINE = 0xFFF3B0
GoldMath.FILL_TRANSPARENCY = 0.45
GoldMath.MAX_HIGHLIGHTS = 10 -- Roblox renders only 31 Highlights at once; leave room for paint and aura rims

-- Original colour lerped towards the warm multiplier by `strength` (0 = untouched, 1 = full gold).
function GoldMath.tint(r: number, g: number, b: number, strength: number): (number, number, number)
	local s = math.clamp(strength, 0, 1)
	local m = GoldMath.MULTIPLY
	-- multiply first so a texture tint stays a tint, then blend by strength
	return r + (r * m[1] - r) * s, g + (g * m[2] - g) * s, b + (b * m[3] - b) * s
end

export type Cand = { id: string, dist: number }

-- Which flock creatures get a Highlight: nearest first, at most maxCount.
function GoldMath.pickHighlights(cands: { Cand }, maxCount: number): { [string]: boolean }
	local list = table.clone(cands)
	table.sort(list, function(a, b)
		if a.dist ~= b.dist then
			return a.dist < b.dist
		end
		return a.id < b.id
	end)
	local out: { [string]: boolean } = {}
	for i = 1, math.min(maxCount, #list) do
		out[list[i].id] = true
	end
	return out
end

-- Sparkle emitter rate and trail width for a body of the given height (studs).
function GoldMath.sparkleRate(height: number, lowEffects: boolean): number
	local r = math.clamp(6 + height * 1.5, 6, 20)
	return if lowEffects then math.ceil(r * 0.4) else r
end

-- Eased weight for the flock sky tint: moves `w` towards `target` (0 or 1) at 1/dur per second.
function GoldMath.stepWeight(w: number, target: number, dt: number, dur: number): number
	local step = dt / math.max(0.05, dur)
	if w < target then
		return math.min(target, w + step)
	end
	return math.max(target, w - step)
end

-- Sine in-out of a 0..1 weight.
function GoldMath.sine(w: number): number
	return 0.5 - 0.5 * math.cos(math.pi * math.clamp(w, 0, 1))
end

return GoldMath
