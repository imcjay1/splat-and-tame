--!strict
-- Pure view-models for the stage UI: HUD strip, gate signs, travel map, Continue. Config and state are passed in so this
-- file requires nothing and Lune can test it. Stage ids look like "Meadow_07"; order runs 1..80 across all islands.

local StageModel = {}

export type Index = {
	list: { any },
	byId: { [string]: any },
	byOrder: { [number]: any },
	byIsland: { [string]: { any } }, -- island id -> its 20 stages in index order
}

function StageModel.index(stages: { any }): Index
	local idx: Index = { list = stages, byId = {}, byOrder = {}, byIsland = {} }
	for _, s in stages do
		idx.byId[s.id] = s
		idx.byOrder[s.order] = s
		local l = idx.byIsland[s.island]
		if not l then
			l = {}
			idx.byIsland[s.island] = l
		end
		table.insert(l, s)
	end
	for _, l in idx.byIsland do
		table.sort(l, function(a, b)
			return a.index < b.index
		end)
	end
	return idx
end

-- Sum of the Coins requirements: what the gate takes when it opens.
function StageModel.coinCost(stage: any): number
	local total = 0
	for _, r in stage.gate do
		if r.kind == "Coins" then
			total += r.amount or 0
		end
	end
	return total
end

local function isUnlocked(state: any, id: string): boolean
	return state.stages ~= nil and state.stages[id] == true
end
StageModel.isUnlocked = isUnlocked

-- The first stage (by order) the player has not unlocked, or nil when all are open.
function StageModel.nextLocked(state: any, idx: Index): any?
	for order = 1, #idx.list do
		local s = idx.byOrder[order]
		if s and not isUnlocked(state, s.id) then
			return s
		end
	end
	return nil
end

-- Distinct Common..Legendary species of `islandId` in the player's index.
function StageModel.indexSpeciesCount(state: any, islandId: string, creatures: { any }, rarityById: { [string]: any }): number
	local n = 0
	local index = state.index or {}
	for _, c in creatures do
		local r = rarityById[c.rarity]
		if c.island == islandId and r and r.rank <= 5 and index[c.id] ~= nil then
			n += 1
		end
	end
	return n
end

export type Req = {
	kind: string, ok: boolean, have: number, need: number,
	islandId: string?, upgradeId: string?,
}
export type GateView = {
	cost: number, coins: number, affordable: boolean, reqs: { Req }, othersOk: boolean, ready: boolean, missing: number,
}
export type GateCtx = { creatures: { any }, rarityById: { [string]: any } }

-- Every requirement of a stage's gate, checked against the state. `ready` means one tap on the gate opens it.
function StageModel.gateView(state: any, stage: any, coins: number, ctx: GateCtx): GateView
	local reqs: { Req } = {}
	local cost = 0
	local othersOk = true
	local missing = 0
	for _, r in stage.gate do
		local req: Req
		if r.kind == "Coins" then
			cost += r.amount or 0
			req = { kind = "Coins", ok = coins >= (r.amount or 0), have = coins, need = r.amount or 0 }
		elseif r.kind == "Tames" then
			local have = (state.stats and state.stats.tames) or 0
			req = { kind = "Tames", ok = have >= (r.count or 0), have = have, need = r.count or 0 }
		elseif r.kind == "IndexSpecies" then
			local have = StageModel.indexSpeciesCount(state, r.islandId or "", ctx.creatures, ctx.rarityById)
			req = { kind = "IndexSpecies", ok = have >= (r.count or 0), have = have, need = r.count or 0, islandId = r.islandId }
		elseif r.kind == "Rebirths" then
			local have = state.rebirths or 0
			req = { kind = "Rebirths", ok = have >= (r.count or 0), have = have, need = r.count or 0 }
		elseif r.kind == "Upgrade" then
			local have = (state.upgrades and state.upgrades[r.upgradeId or ""]) or 1
			req = { kind = "Upgrade", ok = have >= (r.level or 0), have = have, need = r.level or 0, upgradeId = r.upgradeId }
		elseif r.kind == "PlayerLevel" then
			-- QA4: a level requirement (the island portals: Candy_01 needs level 12) was read as met, so the goal card
			-- and the guide sent players to a portal they could not open
			local have = state.level or 1
			req = { kind = "PlayerLevel", ok = have >= (r.level or 0), have = have, need = r.level or 0 }
		else
			req = { kind = r.kind, ok = true, have = 0, need = 0 }
		end
		if not req.ok then
			missing += 1
			if req.kind ~= "Coins" then
				othersOk = false
			end
		end
		table.insert(reqs, req)
	end
	local affordable = coins >= cost
	return { cost = cost, coins = coins, affordable = affordable, reqs = reqs, othersOk = othersOk, ready = othersOk and affordable, missing = missing }
end

-- Fill 0..1 for the "Next gate" chip: how close the coins are to the cost.
function StageModel.coinRatio(coins: number, cost: number): number
	if cost <= 0 then
		return 1
	end
	return math.clamp(coins / cost, 0, 1)
end

export type Pip = { index: number, id: string, state: string } -- state: current | visited | open | next | locked

-- One pip per stage of an island. current = where the player stands, visited = reached on foot, open = unlocked but not
-- yet visited, next = the one gate to open now, locked = beyond it.
function StageModel.pips(state: any, idx: Index, islandId: string, currentId: string?): { Pip }
	local out: { Pip } = {}
	local nextId = (StageModel.nextLocked(state, idx) or {}).id
	for _, s in idx.byIsland[islandId] or {} do
		local st: string
		if s.id == currentId then
			st = "current"
		elseif state.stageVisited and state.stageVisited[s.id] then
			st = "visited"
		elseif isUnlocked(state, s.id) then
			st = "open"
		elseif s.id == nextId then
			st = "next"
		else
			st = "locked"
		end
		table.insert(out, { index = s.index, id = s.id, state = st })
	end
	return out
end

function StageModel.unlockedInIsland(state: any, idx: Index, islandId: string): number
	local n = 0
	for _, s in idx.byIsland[islandId] or {} do
		if isUnlocked(state, s.id) then
			n += 1
		end
	end
	return n
end

-- Where Continue goes. TravelToStage only accepts stages reached on foot, so this is the highest visited stage (by
-- order); a fresh player has none, so it falls back to the highest unlocked stage (Meadow_01) and the server decides.
-- `ahead` is true when a higher stage is unlocked but not visited yet (the player walks the last bit).
function StageModel.continueTarget(state: any, idx: Index): (any?, boolean)
	local best: any = nil
	local highestOpen: any = nil
	for order = 1, #idx.list do
		local s = idx.byOrder[order]
		if s then
			if state.stageVisited and state.stageVisited[s.id] then
				best = s
			end
			if isUnlocked(state, s.id) then
				highestOpen = s
			end
		end
	end
	local target = best or highestOpen or idx.byOrder[1]
	return target, highestOpen ~= nil and target ~= nil and highestOpen.order > target.order
end

-- Island of the player's current stage ("Home" or nil gives nil).
function StageModel.islandOf(idx: Index, stageId: string?): string?
	local s = if stageId then idx.byId[stageId] else nil
	return if s then s.island else nil
end

export type Preview = { id: string, rarity: string, rank: number }

-- What lives beyond a gate: the stage's species by rarity, best first, as silhouettes. `top` is the best rarity there.
function StageModel.preview(stage: any, creatureById: { [string]: any }, rarityById: { [string]: any }): ({ Preview }, string?)
	local out: { Preview } = {}
	for _, id in stage.species do
		local c = creatureById[id]
		local r = if c then rarityById[c.rarity] else nil
		if c and r then
			table.insert(out, { id = id, rarity = c.rarity, rank = r.rank })
		end
	end
	table.sort(out, function(a, b)
		if a.rank ~= b.rank then
			return a.rank > b.rank
		end
		return a.id < b.id
	end)
	return out, if out[1] then out[1].rarity else nil
end

-- What a first entry pays, as { kind, ... } lines for the banner.
function StageModel.rewards(stage: any): { any }
	local out = {}
	for _, r in stage.firstEntry do
		table.insert(out, r)
	end
	return out
end

------------------------------------------------------------------------ travel map layout
export type MapGrid = { cols: number, rows: number, node: number, gap: number, width: number, height: number }

-- Node grid for one island's 20 stages inside `innerW` design px. Prefers 5 columns, then 10 when the nodes still reach
-- the touch minimum, then 4; never smaller than `minTouch` unless even 4 columns cannot manage it (then it is the
-- widest that fits). `count` is 20 for every island.
function StageModel.mapGrid(innerW: number, minTouch: number, count: number): MapGrid
	local gap = 8
	local function size(cols: number): number
		return math.floor((innerW - (cols - 1) * gap) / cols)
	end
	local cols = 5
	if size(10) >= math.max(minTouch, 60) then
		cols = 10 -- wide windows: the whole island on two rows
	elseif size(5) >= minTouch then
		cols = 5
	else
		cols = 4
	end
	local node = math.min(size(cols), 84)
	local rows = math.ceil(count / cols)
	return { cols = cols, rows = rows, node = node, gap = gap, width = cols * node + (cols - 1) * gap, height = rows * node + (rows - 1) * gap }
end

-- Top-left of stage i (1-based) in a serpentine grid: row 1 runs left to right, row 2 right to left, so consecutive
-- stages are always neighbours and the path reads as one line.
function StageModel.nodePos(i: number, g: MapGrid): (number, number)
	local row = (i - 1) // g.cols
	local c = (i - 1) % g.cols
	local col = if row % 2 == 0 then c else g.cols - 1 - c
	return col * (g.node + g.gap), row * (g.node + g.gap)
end

-- Short caption for a node: its stage number within the island.
function StageModel.nodeNumber(stage: any): string
	return tostring(stage.index)
end

-- What a tap on a node does: "travel" | "here" | "walk" (unlocked, never visited) | "locked".
function StageModel.nodeAction(state: any, stageId: string, currentId: string?): string
	if stageId == currentId then
		return "here"
	end
	if state.stageVisited and state.stageVisited[stageId] then
		return "travel"
	end
	if isUnlocked(state, stageId) then
		-- island11: an island's first stage (bought at a portal, not walked to) is a straight trip from the map
		if string.match(stageId, "_01$") and stageId ~= "Meadow_01" then
			return "travel"
		end
		return "walk"
	end
	return "locked"
end

------------------------------------------------------------------------ cost text
-- "1.2K". `abbreviate` is Format.coins (passed in so this file stays pure).
function StageModel.costText(n: number, abbreviate: (number) -> string): string
	return abbreviate(n)
end

return StageModel
