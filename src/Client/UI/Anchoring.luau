--!strict
-- Pure checks for world anchors (stand boards, walk-up prompts). With StreamingEnabled a model can be tagged
-- before its parts arrive; GetBoundingBox() then returns a zero-size box at the origin, which used to put every
-- anchor at (0, 0, 0). Anchors are only placed once the box is real.

local Anchoring = {}

Anchoring.MIN_EXTENT = 0.05 -- studs; any real part is bigger than this on at least one axis

-- boundingSize: anything with X, Y, Z (a Vector3 in game, a table in tests).
function Anchoring.anchorReady(boundingSize: { X: number, Y: number, Z: number }?): boolean
	if boundingSize == nil then
		return false
	end
	local x, y, z = boundingSize.X, boundingSize.Y, boundingSize.Z
	if x ~= x or y ~= y or z ~= z then
		return false -- NaN
	end
	return math.max(x, y, z) > Anchoring.MIN_EXTENT
end

-- Our own anchor parts must not count towards the model's bounds (they sit inside it and would drag a
-- re-anchor back to the old position).
function Anchoring.isAnchorName(name: string): boolean
	return name == "StandAnchor" or name == "InteractAnchor"
end

-- True once every required part name is present (names = {} means any part will do).
function Anchoring.hasParts(have: { [string]: boolean }, required: { string }): boolean
	for _, n in required do
		if not have[n] then
			return false
		end
	end
	return true
end

return Anchoring
