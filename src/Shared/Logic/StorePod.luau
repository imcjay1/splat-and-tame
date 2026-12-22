--!strict
-- The premium pod's odds and pulls (docs/robux12.md B3). Pure: Config.Store.pod is passed in.
-- pulls = the animals already drawn, in order. A round is one of each animal; nothing repeats inside a round, so a set
-- of n animals is complete after n pods, whatever the luck. Later rounds bring the Gold versions.
--   status(cfg, pulls)            { size, round, inRound, left, complete, gold }
--   odds(cfg, pulls)              { { id, p, gold } } for the NEXT pull, summing to 1; empty when complete
--   draw(cfg, pulls, rng, fixed)  id, gold | nil when complete. fixed = the disclosed order instead of chance
--   next(cfg, pulls)              what the fixed order gives next (id, gold), nil when complete

export type PodConfig = { weights: { [string]: number }, fixedOrder: { string }, rounds: number }
export type Status = { size: number, round: number, inRound: number, left: number, complete: boolean, gold: boolean }
export type Row = { id: string, p: number, gold: boolean }

local StorePod = {}

function StorePod.status(cfg: PodConfig, pulls: { string }): Status
	local size = #cfg.fixedOrder
	local total = size * cfg.rounds
	local n = math.min(#pulls, total)
	local complete = n >= total
	local round = if complete then cfg.rounds else math.floor(n / size) + 1
	local inRound = if complete then size else n % size
	return { size = size, round = round, inRound = inRound, left = size - inRound, complete = complete, gold = round >= 2 }
end

-- Animals of the current round not drawn yet, in the disclosed order.
local function remaining(cfg: PodConfig, pulls: { string }): { string }
	local st = StorePod.status(cfg, pulls)
	if st.complete then
		return {}
	end
	local have: { [string]: boolean } = {}
	for i = (st.round - 1) * st.size + 1, #pulls do
		have[pulls[i]] = true
	end
	local out: { string } = {}
	for _, id in cfg.fixedOrder do
		if not have[id] then
			table.insert(out, id)
		end
	end
	return out
end
StorePod.remaining = remaining

function StorePod.odds(cfg: PodConfig, pulls: { string }): { Row }
	local left = remaining(cfg, pulls)
	local gold = StorePod.status(cfg, pulls).gold
	local total = 0
	for _, id in left do
		total += cfg.weights[id] or 0
	end
	local out: { Row } = {}
	for _, id in left do
		local p = if #left == 1 then 1 elseif total > 0 then (cfg.weights[id] or 0) / total else 1 / #left
		table.insert(out, { id = id, p = p, gold = gold })
	end
	return out
end

function StorePod.next(cfg: PodConfig, pulls: { string }): (string?, boolean)
	local left = remaining(cfg, pulls)
	return left[1], StorePod.status(cfg, pulls).gold
end

function StorePod.draw(cfg: PodConfig, pulls: { string }, rng: () -> number, fixed: boolean?): (string?, boolean)
	local rows = StorePod.odds(cfg, pulls)
	if #rows == 0 then
		return nil, false
	end
	if fixed == true then
		return rows[1].id, rows[1].gold
	end
	local r = rng()
	local acc = 0
	for _, row in rows do
		acc += row.p
		if r < acc then
			return row.id, row.gold
		end
	end
	return rows[#rows].id, rows[#rows].gold -- rounding: the last row
end

-- A saved list cleaned up: only known ids, no repeat inside a round, never past the last round.
function StorePod.clean(cfg: PodConfig, pulls: any): { string }
	local out: { string } = {}
	if type(pulls) ~= "table" then
		return out
	end
	for _, id in pulls do
		if type(id) == "string" and table.find(remaining(cfg, out), id) ~= nil then
			table.insert(out, id)
		end
	end
	return out
end

return StorePod
