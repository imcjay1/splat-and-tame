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

-- gate11 (Cameron: "door gate doesn't fill"): the arches are 26 to 28 studs tall and their curved opening rises past
-- the 20-stud slab, which left a strip of sky over it. The drawn wall grows up and out into the stone (6 deep, the
-- wall is 1), so the arch itself trims the edge. The base stays put. Returns the size and how far the centre lifts.
BarrierLogic.GROW_UP = 4
BarrierLogic.GROW_WIDE = 2
function BarrierLogic.fill(size: Vec): (Vec, number)
	return { x = size.x + BarrierLogic.GROW_WIDE, y = size.y + BarrierLogic.GROW_UP, z = size.z }, BarrierLogic.GROW_UP / 2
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
