--!strict
-- Client aim assist and fire timing. Pure: screen positions arrive as plain numbers.

local AimAssist = {}

export type Candidate = { uid: string, sx: number, sy: number, dist: number }

-- Soft lock: the candidate whose screen position is nearest the aim point, inside `radius` pixels.
-- Closer creatures win near-ties, and the current target is sticky (it keeps the lock out to
-- radius * stickiness and gets a score discount), so the lock does not flicker between two creatures.
-- Range with the Reach pet buff; the same formula as the server's ShotMath.effectiveRange (a test pins
-- them together) so the client never aims at something the server will refuse.
function AimAssist.reachRange(baseRange: number, reach: number, cap: number): number
	local r = if reach ~= reach then 0 else math.clamp(reach, 0, math.max(0, cap))
	return baseRange * (1 + r)
end

function AimAssist.pick(cands: { Candidate }, ax: number, ay: number, radius: number, currentUid: string?, stickiness: number): Candidate?
	local best: Candidate? = nil
	local bestScore = math.huge
	for _, c in cands do
		local dx, dy = c.sx - ax, c.sy - ay
		local sd = math.sqrt(dx * dx + dy * dy)
		local isCurrent = currentUid ~= nil and c.uid == currentUid
		local limit = if isCurrent then radius * stickiness else radius
		if sd <= limit then
			local score = sd + c.dist * 0.15
			if isCurrent then
				score *= 0.5
			end
			if score < bestScore then
				best, bestScore = c, score
			end
		end
	end
	return best
end

-- Pixel radius for a given input device. Touch is the most forgiving.
function AimAssist.radiusFor(kind: string, viewportMinSide: number): number
	local f = 0.07
	if kind == "Touch" then
		f = 0.14
	elseif kind == "Gamepad" then
		f = 0.16
	end
	return math.max(36, viewportMinSide * f)
end

-- Same formula as Config.Upgrades: value(level) = base + perLevel * (level - 1)
function AimAssist.upgradeValue(base: number, perLevel: number, level: number): number
	return base + perLevel * (math.max(1, level) - 1)
end

-- Slightly slower than the server's cooldown so an honest client is never rejected.
function AimAssist.fireInterval(fireRate: number): number
	return 1 / math.max(0.1, fireRate) * 1.04
end

function AimAssist.particleCount(base: number, lowEffects: boolean): number
	return if lowEffects then math.max(1, math.ceil(base / 2)) else base
end

-- Paint tint (the painter-coloured Highlight) only belongs on creatures still being painted. A revealed
-- Mythic or Secret, or any model flagged Revealed, must show its real colours.
function AimAssist.shouldTint(paint: number?, fxTier: string?, revealed: boolean?): boolean
	if revealed == true or fxTier == "Mythic" or fxTier == "Secret" then
		return false
	end
	return paint ~= nil and paint > 0
end

return AimAssist
