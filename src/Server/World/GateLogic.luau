--!strict
-- Pure: when the server treats a player as inside a locked stage, and how hard it pushes back.
-- The escalation exists so nobody can ever be stuck: if the gentle push (to the gate edge) does
-- not hold, the next ones go further back until the hub, which is always safe.

local GateLogic = {}

GateLogic.MARGIN = 3 -- studs past the locked cell's edge before it counts (physics jitter at the barrier)
GateLogic.WINDOW = 12 -- seconds in which strikes accumulate

export type Tracker = { [number]: { number } } -- userId -> timestamps of recent strikes

function GateLogic.newTracker(): Tracker
	return {}
end

function GateLogic.violates(unlocked: boolean, depth: number): boolean
	return (not unlocked) and depth > GateLogic.MARGIN
end

-- Records a strike and returns how many fall inside the window (including this one).
function GateLogic.strike(tr: Tracker, userId: number, now: number): number
	local list = tr[userId]
	if not list then
		list = {}
		tr[userId] = list
	end
	local kept: { number } = {}
	for _, ts in list do
		if now - ts <= GateLogic.WINDOW then
			table.insert(kept, ts)
		end
	end
	table.insert(kept, now)
	tr[userId] = kept
	return #kept
end

function GateLogic.clear(tr: Tracker, userId: number)
	tr[userId] = nil
end

-- 1 and 2 strikes: back to the gate edge. 3: the highest unlocked stage's entry. 4 or more: the hub.
function GateLogic.escalation(count: number): string
	if count <= 2 then
		return "Edge"
	elseif count == 3 then
		return "Entry"
	end
	return "Home"
end

return GateLogic
