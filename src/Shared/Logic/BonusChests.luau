--!strict
-- The extra chests that stand about some stages (23 Dec): which models count as a chest, and the number each one saves
-- under. Pure: no requires, no Roblox globals. Server/World/Chests gives each a prompt; Engine.claimBonusChest pays.

local BonusChests = {}

BonusChests.REACH = 10 -- studs: the button shows this close, like a stage chest

export type Spot = { x: number, z: number, ref: any }

-- Every chest model in the world kit. The hub's gift chest (P_GiftChest) is the daily gift and has its own prompt.
function BonusChests.isChest(kitId: any): boolean
	return type(kitId) == "string" and string.find(kitId, "^O_PaintChest") ~= nil
end

-- A steady order (west to east, then north to south), so a chest keeps its number from one server to the next.
function BonusChests.order(spots: { Spot }): { Spot }
	local out = table.clone(spots)
	table.sort(out, function(a, b)
		local ax, bx = math.floor(a.x + 0.5), math.floor(b.x + 0.5)
		if ax ~= bx then
			return ax < bx
		end
		return a.z < b.z
	end)
	return out
end

function BonusChests.key(stageId: string, n: number): string
	return stageId .. ":" .. n
end

return BonusChests
