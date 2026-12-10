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

-- Rotation-safe footprint. A pen creature turns to face where it walks, so its world-axis box changes
-- with yaw: for an oriented box sx by sz the width along a world axis is |sx cos| + |sz sin|, which peaks
-- at the diagonal sqrt(sx^2 + sz^2). The tester saw a whale with a 7 stud longest side measure 7.6 in
-- the pen because only max(sx, sz) was capped. Sizes come from Model:GetBoundingBox (oriented to the
-- model), so they do not depend on the yaw the model happens to be placed at.
function PenFootprint.diagonal(sx: number, sz: number): number
	return math.sqrt(sx * sx + sz * sz)
end

-- Largest horizontal extent over every yaw, same value as diagonal. Named for what callers cap.
function PenFootprint.worstExtent(sx: number, sz: number): number
	return PenFootprint.diagonal(sx, sz)
end

-- World-axis width and depth of the oriented box when the model is turned to yaw (radians).
function PenFootprint.extentAtYaw(sx: number, sz: number, yaw: number): (number, number)
	local c, s = math.abs(math.cos(yaw)), math.abs(math.sin(yaw))
	return sx * c + sz * s, sx * s + sz * c
end

-- Multiplier (0..1] so that the extent is at most maxExtent at any yaw. Never grows a creature.
-- A hair under the limit so float rounding after ScaleTo cannot land on 7.0000001.
function PenFootprint.orientedFactor(sx: number, sz: number, maxExtent: number): number
	local worst = PenFootprint.worstExtent(sx, sz)
	if worst <= maxExtent or worst <= 0 then
		return 1
	end
	return (maxExtent / worst) * 0.9995
end

-- Radius of the circle that holds the footprint at any yaw. The wander margin uses this so a turning
-- creature never pokes through the fence: Secrets stay inside.
function PenFootprint.safeRadius(sx: number, sz: number): number
	return PenFootprint.diagonal(sx, sz) * 0.5
end

return PenFootprint
