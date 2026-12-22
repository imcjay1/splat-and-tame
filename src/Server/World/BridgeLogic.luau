--!strict
-- Pure: is this position on one of the island bridges (Config.Islands.bridge)? ring12: the islands stand 256 studs off
-- the hub, so the crossing is a run (Movement.bridgeMultiplier), not a slog. No requires and no Roblox globals (Lune).

local BridgeLogic = {}

BridgeLogic.BELOW, BridgeLogic.ABOVE = 6, 40 -- studs from the hub's level: not someone falling past it

export type Bridge = { from: { x: number, z: number }, to: { x: number, z: number }, half: number }

function BridgeLogic.list(islands: { any }): { Bridge }
	local out: { Bridge } = {}
	for _, isl in islands do
		if isl.bridge then
			table.insert(out, isl.bridge)
		end
	end
	return out
end

-- Bridges run straight north, south, east or west.
function BridgeLogic.on(bridges: { Bridge }, x: number, y: number, z: number): boolean
	if y < -BridgeLogic.BELOW or y > BridgeLogic.ABOVE then
		return false
	end
	for _, b in bridges do
		local alongX = b.from.z == b.to.z
		local lo = if alongX then math.min(b.from.x, b.to.x) else math.min(b.from.z, b.to.z)
		local hi = if alongX then math.max(b.from.x, b.to.x) else math.max(b.from.z, b.to.z)
		local a, side = if alongX then x else z, if alongX then z - b.from.z else x - b.from.x
		if a >= lo and a <= hi and math.abs(side) <= b.half then
			return true
		end
	end
	return false
end

return BridgeLogic
