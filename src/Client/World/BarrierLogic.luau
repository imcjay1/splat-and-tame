--!strict
-- Pure: which gates are blocked for this player, and when one has just opened. The client's
-- ClientState.stages is only a mirror of the server (the server enforces), so this decides visuals.

local BarrierLogic = {}

BarrierLogic.DEFAULT_SIZE = { x = 16, y = 20, z = 1 } -- G_GateBarrier, world spec 3.6
BarrierLogic.THIN = 4 -- an anchor part thinner than this on some axis is used as the barrier as-is
BarrierLogic.OPEN_SECONDS = 1.0 -- the splat-burst length

export type Vec = { x: number, y: number, z: number }

-- Meadow_01 is always open; every other stage is open once ClientState.stages[stageId] is true.
function BarrierLogic.isOpen(stages: { [string]: boolean }?, stageId: string): boolean
	if stageId == "Meadow_01" then
		return true
	end
	return stages ~= nil and stages[stageId] == true
end

-- Size of the local barrier: the anchor Part's own size when it is a thin slab (the builder drew the
-- opening), otherwise the standard 16 x 20 x 1 at the anchor's position.
function BarrierLogic.size(anchor: Vec?): Vec
	if anchor == nil then
		return BarrierLogic.DEFAULT_SIZE
	end
	local smallest = math.min(anchor.x, anchor.y, anchor.z)
	if smallest <= BarrierLogic.THIN and smallest > 0 then
		return { x = anchor.x, y = anchor.y, z = anchor.z }
	end
	return BarrierLogic.DEFAULT_SIZE
end

-- Gate ids that were closed in `wasOpen` and are open now. Updates `wasOpen` in place.
function BarrierLogic.newlyOpen(wasOpen: { [string]: boolean }, stages: { [string]: boolean }?, ids: { string }): { string }
	local out: { string } = {}
	for _, id in ids do
		local now = BarrierLogic.isOpen(stages, id)
		if now and wasOpen[id] == false then
			table.insert(out, id)
		end
		wasOpen[id] = now
	end
	return out
end

return BarrierLogic
