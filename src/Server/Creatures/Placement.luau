--!strict
-- Placement and sizing maths for creature models. Pure.
--
-- Two rules the runtime follows:
--  1. A model is positioned by its PIVOT (pack templates put the pivot at the feet, the PrimaryPart
--     "Root" is somewhere else), never by writing the Root's CFrame at the ground point. The runtime
--     keeps pivotToRoot, the fixed Root pose in pivot space, and writes
--     Root.CFrame = pivotCF * pivotToRoot, which is exactly what Model:PivotTo(pivotCF) does but
--     moves one part (the rest follow through their joints).
--  2. In-world size: final scale = templateScale (the template's authored GetScale(), e.g. 2.0 Bunny)
--     x Rarities.scale x any override, applied with Model:ScaleTo. RestHeight is the height in studs at
--     scale 1, so height = RestHeight x templateScale x Rarities.scale. RestHover scales the same way.

local Placement = {}

function Placement.modelScale(rarityScale: number, creatureDefault: number): number
	return rarityScale * creatureDefault
end

-- Height in studs of the finished model.
function Placement.finalHeight(restHeight: number, rarityScale: number, creatureDefault: number): number
	return restHeight * Placement.modelScale(rarityScale, creatureDefault)
end

-- RestHover is stored at scale 1, like RestHeight.
function Placement.hoverLift(restHover: number, scale: number): number
	return restHover * scale
end

-- World Y of the pivot: ground, plus the pivot's height above the model's lowest point, plus any lift.
function Placement.pivotY(groundY: number, footOffset: number, lift: number): number
	return groundY + footOffset + lift
end

-- World position of the Root given where the pivot goes. offset is the Root's position in pivot
-- space (pivotToRoot.Position), yaw is the heading about Y (CFrame.Angles(0, yaw, 0) convention).
function Placement.rootPosition(px: number, py: number, pz: number, yaw: number, ox: number, oy: number, oz: number): (number, number, number)
	local c, s = math.cos(yaw), math.sin(yaw)
	return px + ox * c + oz * s, py + oy, pz - ox * s + oz * c
end

return Placement
