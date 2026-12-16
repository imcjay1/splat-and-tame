--!strict
-- Creature height rule (creatures/big1, 16 Dec). Cameron saw Golden Flock creatures and ordinary creatures
-- floating high over stages. Causes: the flock sweep was a flat path at the HIGHEST reference ground + 12 +/- 8
-- studs, so over lower ground it hung 20 to 40 studs up; fliers aimed at any height inside their spawn zone's
-- full height; and the ground ray filtered out the Hub and stopped on prop collision (tree tops), or missed and
-- fell back to the zone's floor. Now every height is relative to the stage floor straight below:
--   ground walkers sit on it, hover creatures float their usual few studs, fliers and the flock stay in a low
--   band FLY_MIN..FLY_MAX above it, and anything above CAP (plus its own lift) is out of bounds and respawns.
-- Pure: no requires, no Roblox globals (tests/creatures_big1.spec.luau).

local HeightRule = {}

HeightRule.FLY_MIN = 6
HeightRule.FLY_MAX = 14
HeightRule.CAP = 20 -- studs above the floor (on top of a model's own lift) before a creature is out of bounds
HeightRule.OUT_CHECKS = 3 -- consecutive out-of-bounds checks before a respawn (one bad ray never despawns)

-- Where a flier or flock member's pivot should be, for a wanted height `wantY` and the floor below.
function HeightRule.flyY(groundY: number, wantY: number): number
	return math.clamp(wantY, groundY + HeightRule.FLY_MIN, groundY + HeightRule.FLY_MAX)
end

-- A height inside the fly band from a 0..1 roll (spawn and wander targets).
function HeightRule.flyTarget(groundY: number, roll01: number): number
	return groundY + HeightRule.FLY_MIN + (HeightRule.FLY_MAX - HeightRule.FLY_MIN) * math.clamp(roll01, 0, 1)
end

-- True when a pivot at pivotY is above the cap over this floor. lift: the model's own rest hover and
-- hover height (pack RestHover x scale, +3 for Hover), which is allowed on top of the cap.
function HeightRule.outOfBounds(pivotY: number, groundY: number, lift: number): boolean
	if pivotY ~= pivotY or groundY ~= groundY then
		return true
	end
	return pivotY - groundY > HeightRule.CAP + math.max(0, lift)
end

-- Counts consecutive bad checks; returns the new count and whether to respawn now.
function HeightRule.strike(count: number, bad: boolean): (number, boolean)
	if not bad then
		return 0, false
	end
	local n = count + 1
	return n, n >= HeightRule.OUT_CHECKS
end

return HeightRule
