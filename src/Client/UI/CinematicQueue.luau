--!strict
-- Queue for tame cinematics: one at a time, de-duplicated by creature uid, big reveals jump ahead of small
-- ones, and a backlog of small ones collapses to quick cards. Pure.

local CinematicQueue = {}

export type Item = { uid: string, rank: number, quick: boolean, payload: any }
export type Queue = { items: { Item }, seen: { [string]: boolean }, seenOrder: { string }, quickAbove: number }

local SEEN_LIMIT = 64
local BIG_RANK = 5 -- Legendary and above jump the queue

function CinematicQueue.new(quickAbove: number?): Queue
	return { items = {}, seen = {}, seenOrder = {}, quickAbove = quickAbove or 2 }
end

-- Returns false when this uid was already queued or played (the Blaster and the UI may both forward a TameResult).
function CinematicQueue.push(q: Queue, uid: string, rank: number, payload: any): boolean
	if q.seen[uid] then
		return false
	end
	q.seen[uid] = true
	table.insert(q.seenOrder, uid)
	if #q.seenOrder > SEEN_LIMIT then
		q.seen[table.remove(q.seenOrder, 1) :: string] = nil
	end
	local item: Item = { uid = uid, rank = rank, quick = false, payload = payload }
	if rank >= BIG_RANK then
		local at = #q.items + 1
		for i, other in q.items do
			if other.rank < rank then
				at = i
				break
			end
		end
		table.insert(q.items, at, item)
	else
		item.quick = #q.items >= q.quickAbove
		table.insert(q.items, item)
	end
	return true
end

function CinematicQueue.pop(q: Queue): Item?
	return table.remove(q.items, 1)
end

function CinematicQueue.size(q: Queue): number
	return #q.items
end

return CinematicQueue
