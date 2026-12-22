--!strict
-- Pure time-keeping for the bought server boosts (Paint Storm, Coin Rush). Times are os.time() seconds.
-- Bought time runs one after another up to a cap; what does not fit stays with the buyer. When the server closes, the
-- time that never ran goes back to whoever bought it, the latest buyer first.

local ServerBoostLogic = {}

export type Part = { userId: number, name: string, seconds: number }
export type Boost = { endsAt: number, parts: { Part } }

function ServerBoostLogic.new(): Boost
	return { endsAt = 0, parts = {} }
end

function ServerBoostLogic.remaining(b: Boost, now: number): number
	return math.max(0, b.endsAt - now)
end

-- Whole minutes that still fit under the cap.
function ServerBoostLogic.room(b: Boost, now: number, maxMinutes: number): number
	return math.max(0, math.floor((maxMinutes * 60 - ServerBoostLogic.remaining(b, now)) / 60))
end

-- Adds `minutes` after whatever is running. freeUntil: the same effect is already on for nothing until then (the free
-- Coin Rush), so bought time starts when that ends instead of running underneath it.
function ServerBoostLogic.add(b: Boost, now: number, minutes: number, userId: number, name: string, freeUntil: number?)
	if ServerBoostLogic.remaining(b, now) <= 0 then
		b.parts = {}
	end
	b.endsAt = math.max(b.endsAt, now, freeUntil or 0) + minutes * 60
	table.insert(b.parts, { userId = userId, name = name, seconds = minutes * 60 })
end

-- The free version of the effect starts while bought time is running: the overlap is added to the end.
function ServerBoostLogic.overlap(b: Boost, now: number, freeUntil: number)
	if ServerBoostLogic.remaining(b, now) > 0 and freeUntil > now then
		b.endsAt += math.min(b.endsAt, freeUntil) - now
	end
end

-- Who to thank: the buyer of the time that is running last.
function ServerBoostLogic.buyer(b: Boost): string
	local last = b.parts[#b.parts]
	return if last then last.name else ""
end

-- Unused whole minutes per user, latest purchase first (it would have run last).
function ServerBoostLogic.unused(b: Boost, now: number): { [number]: number }
	local left = ServerBoostLogic.remaining(b, now)
	local out: { [number]: number } = {}
	for i = #b.parts, 1, -1 do
		if left <= 0 then
			break
		end
		local part = b.parts[i]
		local seconds = math.min(left, part.seconds)
		left -= seconds
		local minutes = math.floor(seconds / 60)
		if minutes > 0 then
			out[part.userId] = (out[part.userId] or 0) + minutes
		end
	end
	return out
end

return ServerBoostLogic
