--!strict
-- Pen display sizing maths. Pure.
-- Secrets are scaled 4x in the wild (20 studs across) which swamps a 28-stud pen, so the pen copy
-- is shrunk until its largest horizontal extent fits. Wild creatures never go through this.

local PenFootprint = {}

PenFootprint.MAX_EXTENT = 7 -- studs
PenFootprint.AURA_STRENGTH = 0.25 -- fraction of the wild aura a pen rare keeps

-- Multiplier (0..1] to apply to a model whose horizontal extents are extentX x extentZ.
-- Never grows a creature: small ones keep their size.
function PenFootprint.factor(extentX: number, extentZ: number, maxExtent: number): number
	local largest = math.max(extentX, extentZ)
	if largest <= maxExtent or largest <= 0 then
		return 1
	end
	return maxExtent / largest
end

return PenFootprint
