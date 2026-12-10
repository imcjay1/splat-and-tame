--!strict
-- Placement maths for the in-world paint meter above a targeted creature. Pure.
-- The bar must sit above the creature's head (bounding-box top plus a margin that grows with size) so it
-- reads for a tiny creature and a 13-stud one, and never lands on the player's torso.

local MeterMath = {}

-- Margin above the bounding-box top, in studs: 0.5 for a tiny creature, growing with height, capped.
function MeterMath.margin(height: number): number
	return math.clamp(0.45 + math.max(0, height) * 0.12, 0.5, 2.2)
end

-- World-space Y offset from the adornee (root part) to the bar's centre.
-- bboxCentreY and extentY come from Model:GetBoundingBox; rootY is the root part's Y.
function MeterMath.worldOffsetY(bboxCentreY: number, extentY: number, rootY: number): number
	local top = bboxCentreY + math.max(0, extentY) * 0.5
	return (top - rootY) + MeterMath.margin(extentY)
end

-- Bar size in pixels: a little wider for big creatures so it still reads at range.
function MeterMath.pixelSize(extentMax: number): (number, number)
	local w = math.clamp(72 + math.max(0, extentMax) * 5, 72, 140)
	return math.floor(w + 0.5), math.floor(w * 0.13 + 0.5)
end

return MeterMath
