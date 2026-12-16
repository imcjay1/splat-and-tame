--!strict
-- Damage-number merging (creatures/big1). Steady fire at an Alpha spawned a number per shot, a stack of
-- overlapping digits nobody could read. Hits on one creature inside WINDOW seconds of its open number add into
-- it (the total grows, a crit turns it gold); after the window a new number starts. Pure (Lune-tested).

local NumberMerge = {}

NumberMerge.WINDOW = 0.2

export type Slot = { openedAt: number, total: number, crit: boolean, id: number }
export type State = { slots: { [any]: Slot }, nextId: number }

function NumberMerge.new(): State
	return { slots = {}, nextId = 1 }
end

-- Returns the slot to show and whether it is a new number (false: update the open one).
function NumberMerge.offer(st: State, key: any, now: number, amount: number, crit: boolean, window: number?): (Slot, boolean)
	local w = window or NumberMerge.WINDOW
	local s = st.slots[key]
	if s and now - s.openedAt < w then
		s.total += amount
		s.crit = s.crit or crit
		return s, false
	end
	local fresh: Slot = { openedAt = now, total = amount, crit = crit, id = st.nextId }
	st.nextId += 1
	st.slots[key] = fresh
	return fresh, true
end

-- Drops slots whose window closed long ago (call now and then; keys are models).
function NumberMerge.prune(st: State, now: number, window: number?)
	local w = window or NumberMerge.WINDOW
	for k, s in st.slots do
		if now - s.openedAt >= w * 4 then
			st.slots[k] = nil
		end
	end
end

return NumberMerge
