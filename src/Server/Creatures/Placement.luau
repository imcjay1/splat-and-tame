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

-- Body sizes in studs, before an Alpha's own x1.6 (23 Dec: Puffram, an ordinary Epic, stood 85 studs tall because its
-- model was made on another scale). A body over its rarity's `max` is brought to `usual`, whatever scale its model was
-- built at, so a new animal can never arrive the size of a boss. Bodies inside the limit are left as they were made.
Placement.BODY = {
	Common = { max = 5, wide = 9, usual = 3.5 },
	Uncommon = { max = 7.5, wide = 10, usual = 4 },
	Rare = { max = 10.5, wide = 12, usual = 5 },
	Epic = { max = 9, wide = 12, usual = 6.5 },
	Legendary = { max = 14, wide = 20, usual = 11 },
	Mythic = { max = 16, wide = 25, usual = 14 },
	Secret = { max = 38, wide = 53, usual = 30 },
} :: { [string]: { max: number, wide: number, usual: number } }

-- What to multiply a body by. height and width are its size once Rarities.scale is on.
function Placement.fit(rarityId: string, height: number, width: number): number
	local b = Placement.BODY[rarityId]
	if b == nil or height <= 0 or (height <= b.max and width <= b.wide) then
		return 1
	end
	return math.min(b.usual / height, b.wide / math.max(width, 1e-3))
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
