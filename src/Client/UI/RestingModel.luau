--!strict
-- Resting creatures (Economy, 12 Dec): when the pen holds more creatures than its capacity (an old save, a lost pass),
-- only the best `capacity` earn and the rest rest: they stay in the pen, earn nothing and can still be released. The
-- server decides with Shared/Logic/Pen.earningSet; the UI asks the same function (passed in, so this stays pure) to
-- show which ones those are. No requires.

local RestingModel = {}

export type Owned = { uid: string, creatureId: string, finish: string, [string]: any }
export type Result = { count: number, set: { [string]: boolean } } -- set: uid -> true for each resting creature

local EMPTY_COUNT = 0

-- pen: ClientState.pen. capacity: ClientState.penCapacity. earningSet: Logic/Pen.earningSet. incomeOf: base income of one
-- owned creature (Logic/Income.ownedIncome). A pen within capacity (or an unknown capacity of 0) has nobody resting.
function RestingModel.compute(
	pen: { Owned },
	capacity: number,
	earningSet: ({ any }, number, (any) -> number) -> { [string]: boolean },
	incomeOf: (any) -> number
): Result
	local out: Result = { count = EMPTY_COUNT, set = {} }
	if capacity <= 0 or #pen <= capacity then
		return out
	end
	local earning = earningSet(pen, capacity, incomeOf)
	for _, o in pen do
		if not earning[o.uid] then
			out.set[o.uid] = true
			out.count += 1
		end
	end
	return out
end

-- The server's own list (DataService.getProgress().resting, uids) as the same shape, for callers that have it.
function RestingModel.fromUids(uids: { string }?): Result
	local out: Result = { count = 0, set = {} }
	for _, uid in uids or {} do
		if not out.set[uid] then
			out.set[uid] = true
			out.count += 1
		end
	end
	return out
end

return RestingModel
