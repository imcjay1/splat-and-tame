--!strict
-- Which pets this client draws, pure (Lune-tested). Spec 5.1: phone 12 pets in total, tablet 20,
-- desktop 32, lowEffects halves it; the local player's pets come first, then the nearest others
-- within the render radius, never more than perOther from one player (so a crowded hub of 8 players
-- cannot spend the whole budget on one person's zoo).

local RenderBudget = {}

export type Cand = {
	key: string, -- stable id, "<userId>:<slot>"
	owner: number, -- userId
	mine: boolean,
	dist: number, -- studs from the camera
	rank: number, -- rarity rank, so a player's best three are the ones others see
	order: number, -- slot order
}

RenderBudget.PER_OTHER = 3
-- Others' pets within this many studs get full-rate animation; further out they update at 10 Hz.
RenderBudget.FULL_RADIUS = 35
-- A pet already drawn stays drawn until this much past the render radius, so the edge never flickers.
RenderBudget.LEAVE_MARGIN = 10

function RenderBudget.cap(form: string, low: boolean, caps: { phone: number, tablet: number, desktop: number }): number
	local base = (caps :: any)[form] or caps.phone
	return if low then math.max(1, math.floor(base / 2)) else base
end

function RenderBudget.select(cands: { Cand }, cap: number, perOther: number, radius: number, previous: { [string]: boolean }): { [string]: boolean }
	local chosen: { [string]: boolean } = {}
	local used = 0

	local mine: { Cand } = {}
	local byOwner: { [number]: { Cand } } = {}
	for _, c in cands do
		if c.mine then
			table.insert(mine, c)
		elseif c.dist <= (if previous[c.key] then radius + RenderBudget.LEAVE_MARGIN else radius) then
			local list = byOwner[c.owner]
			if not list then
				list = {}
				byOwner[c.owner] = list
			end
			table.insert(list, c)
		end
	end

	table.sort(mine, function(a, b)
		return a.order < b.order
	end)
	for _, c in mine do
		if used >= cap then
			break
		end
		chosen[c.key] = true
		used += 1
	end

	local pool: { Cand } = {}
	for _, list in byOwner do
		table.sort(list, function(a, b)
			if a.rank ~= b.rank then
				return a.rank > b.rank
			end
			return a.order < b.order
		end)
		for i = 1, math.min(perOther, #list) do
			table.insert(pool, list[i])
		end
	end
	table.sort(pool, function(a, b)
		if a.dist ~= b.dist then
			return a.dist < b.dist
		end
		return a.key < b.key
	end)
	for _, c in pool do
		if used >= cap then
			break
		end
		chosen[c.key] = true
		used += 1
	end
	return chosen
end

-- "full": updated every frame. "slow": 10 Hz (PoseSmoother eases the gaps, as it does for pen creatures).
function RenderBudget.lod(dist: number, mine: boolean): string
	if mine or dist <= RenderBudget.FULL_RADIUS then
		return "full"
	end
	return "slow"
end

return RenderBudget
