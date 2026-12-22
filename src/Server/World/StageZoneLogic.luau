--!strict
-- Pure: which stage a world position is in, and where to put a player who is somewhere they must
-- not be. No requires and no Roblox globals so Lune can test it; callers pass Config.Islands and
-- Config.Stages in.
--
-- Why cell bounds and not touch events: a Touched handler misses fast players, fires per limb and
-- needs the geometry to exist. A position test against the 5 x 5 grid in Config works the same with
-- no geometry at all, which is what the server enforcement needs while layouts are still landing.
-- Only x and z pick the cell: islands never overlap in x or z (160 stud gaps), so height adds nothing
-- to the lookup. Height is used separately for the fall check.

local StageZoneLogic = {}

export type Vec = { x: number, y: number, z: number }
export type Rect = { minX: number, maxX: number, minZ: number, maxZ: number }

export type Zone = {
	id: string, -- StageId, or "Home" for the hub
	kind: string, -- "Stage" | "Home"
	islandId: string,
	order: number, -- Stage.order, 0 at the hub
	index: number, -- 1..20 within the island, 0 at the hub
	floorY: number, -- world Y of the pad floor
	cell: { col: number, row: number }, -- as in Config.Stages, before the island's turn
	rect: Rect, -- world x/z bounds; the Summit covers two cells
}

export type IslandGrid = {
	id: string,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	cellSize: number,
	turn: number, -- quarter turns clockwise (Config.Islands.turn)
	grid: { [number]: Zone }, -- row * GRID + col + 1 of the WORLD cell; massif cells are absent
}

export type Map = {
	zones: { Zone }, -- the 80 stages (not the hub)
	byId: { [string]: Zone }, -- includes "Home"
	byOrder: { [number]: Zone },
	islands: { IslandGrid },
	hub: Zone?,
}

export type Target = {
	kind: string, -- "Stage" | "Home"
	stageId: string?,
	x: number,
	y: number,
	z: number,
}

StageZoneLogic.GRID = 5
StageZoneLogic.SUMMIT_INDEX = 20 -- the Summit also covers the cell one row south of its own
StageZoneLogic.PUSH_INSET = 16 -- studs inside the previous stage: past the 8 stud border band, on the pad
StageZoneLogic.ENTRY_INSET = 16
StageZoneLogic.HOME = "Home"

local GRID = StageZoneLogic.GRID

local function inRect(r: Rect, x: number, z: number): boolean
	return x >= r.minX and x < r.maxX and z >= r.minZ and z < r.maxZ
end

-- A config cell on an island laid down `turn` quarter turns clockwise -> its cell in the world (columns +x, rows +z).
-- Same as CFrame.Angles(0, -turn * 90 degrees, 0) about the island's middle: 0 puts the south side south, 1 west,
-- 2 north, 3 east.
function StageZoneLogic.turnCell(col: number, row: number, turn: number?): (number, number)
	local k = (turn or 0) % 4
	if k == 1 then
		return GRID - 1 - row, col
	elseif k == 2 then
		return GRID - 1 - col, GRID - 1 - row
	elseif k == 3 then
		return row, GRID - 1 - col
	end
	return col, row
end

function StageZoneLogic.build(islands: { any }, stages: { any }): Map
	local map: Map = { zones = {}, byId = {}, byOrder = {}, islands = {}, hub = nil }
	local gridById: { [string]: IslandGrid } = {}
	local islandById: { [string]: any } = {}
	for _, isl in islands do
		islandById[isl.id] = isl
		if isl.id == StageZoneLogic.HOME then
			local hub: Zone = {
				id = "Home", kind = "Home", islandId = "Home", order = 0, index = 0,
				floorY = isl.origin.y, cell = { col = 0, row = 0 },
				rect = { minX = isl.bounds.min.x, maxX = isl.bounds.max.x, minZ = isl.bounds.min.z, maxZ = isl.bounds.max.z },
			}
			map.hub = hub
			map.byId.Home = hub
		else
			local g: IslandGrid = {
				id = isl.id,
				minX = isl.origin.x, minZ = isl.origin.z,
				maxX = isl.origin.x + GRID * isl.cellSize, maxZ = isl.origin.z + GRID * isl.cellSize,
				cellSize = isl.cellSize, turn = (isl.turn or 0) % 4, grid = {},
			}
			table.insert(map.islands, g)
			gridById[isl.id] = g
		end
	end

	for _, st in stages do
		local isl = islandById[st.island]
		local g = gridById[st.island]
		if isl and g then
			local cs = isl.cellSize
			local summit = st.index == StageZoneLogic.SUMMIT_INDEX
			local col, row = StageZoneLogic.turnCell(st.cell.col, st.cell.row, g.turn)
			local col2, row2 = col, row
			if summit then -- the cell one row south of its own, before the turn
				col2, row2 = StageZoneLogic.turnCell(st.cell.col, st.cell.row + 1, g.turn)
			end
			local rect: Rect = {
				minX = isl.origin.x + math.min(col, col2) * cs, maxX = isl.origin.x + (math.max(col, col2) + 1) * cs,
				minZ = isl.origin.z + math.min(row, row2) * cs, maxZ = isl.origin.z + (math.max(row, row2) + 1) * cs,
			}
			local zone: Zone = {
				id = st.id, kind = "Stage", islandId = st.island, order = st.order, index = st.index,
				floorY = isl.origin.y + st.floorY, cell = { col = st.cell.col, row = st.cell.row }, rect = rect,
			}
			g.grid[row * GRID + col + 1] = zone
			g.grid[row2 * GRID + col2 + 1] = zone
			table.insert(map.zones, zone)
			map.byId[st.id] = zone
			map.byOrder[st.order] = zone
		end
	end
	return map
end

-- The zone holding x, z, or nil on the bridge, in the gaps between islands and over the massif.
function StageZoneLogic.locate(map: Map, x: number, z: number): Zone?
	local hub = map.hub
	if hub and inRect(hub.rect, x, z) then
		return hub
	end
	for _, g in map.islands do
		if x >= g.minX and x < g.maxX and z >= g.minZ and z < g.maxZ then
			local col = math.floor((x - g.minX) / g.cellSize)
			local row = math.floor((z - g.minZ) / g.cellSize)
			return g.grid[row * GRID + col + 1]
		end
	end
	return nil
end

-- How far inside the zone's outline the point is (0 on an edge, negative outside).
function StageZoneLogic.depth(zone: Zone, x: number, z: number): number
	local r = zone.rect
	return math.min(x - r.minX, r.maxX - x, z - r.minZ, r.maxZ - z)
end

-- Below the floor by more than `fallBelow` studs (World.FallBelowFloor): off the pad and falling.
function StageZoneLogic.hasFallen(floorY: number, y: number, fallBelow: number): boolean
	return y < floorY - fallBelow
end

-- The edge two touching rects share: constant x (axis "x") or constant z (axis "z"), the segment
-- [lo, hi] along the other axis. nil when they only touch at a corner or not at all.
function StageZoneLogic.sharedEdge(a: Rect, b: Rect): { axis: string, at: number, lo: number, hi: number }?
	local loZ, hiZ = math.max(a.minZ, b.minZ), math.min(a.maxZ, b.maxZ)
	local loX, hiX = math.max(a.minX, b.minX), math.min(a.maxX, b.maxX)
	if hiZ > loZ then
		if a.maxX == b.minX then
			return { axis = "x", at = a.maxX, lo = loZ, hi = hiZ }
		elseif b.maxX == a.minX then
			return { axis = "x", at = a.minX, lo = loZ, hi = hiZ }
		end
	end
	if hiX > loX then
		if a.maxZ == b.minZ then
			return { axis = "z", at = a.maxZ, lo = loX, hi = hiX }
		elseif b.maxZ == a.minZ then
			return { axis = "z", at = a.minZ, lo = loX, hi = hiX }
		end
	end
	return nil
end

-- A point `inset` studs inside `inside`, on the edge it shares with `other`. `hint` is the lateral
-- coordinate of the real gate when it exists; it is kept within 40 studs of the edge middle so a bad
-- placement cannot push a player into a wall.
function StageZoneLogic.edgePoint(inside: Zone, other: Zone, inset: number, hint: number?): Vec?
	local e = StageZoneLogic.sharedEdge(inside.rect, other.rect)
	if not e then
		return nil
	end
	local mid = (e.lo + e.hi) / 2
	local lat = mid
	if hint and hint == hint then
		lat = math.clamp(hint, mid - 40, mid + 40)
	end
	if e.axis == "x" then
		local dir = if inside.rect.maxX == e.at then -1 else 1
		return { x = e.at + dir * inset, y = inside.floorY, z = lat }
	end
	local dir = if inside.rect.maxZ == e.at then -1 else 1
	return { x = lat, y = inside.floorY, z = e.at + dir * inset }
end

-- Where a player arrives on a stage when there is no Waypoint part: just inside the gate they came
-- through (the edge shared with the previous stage), or the side the bridge lands on for an island's first stage.
function StageZoneLogic.entryPoint(map: Map, stageId: string, gateHint: number?): Vec?
	local zone = map.byId[stageId]
	if not zone or zone.kind ~= "Stage" then
		return nil
	end
	local prev = map.byOrder[zone.order - 1]
	if prev and prev.islandId == zone.islandId then
		local p = StageZoneLogic.edgePoint(zone, prev, StageZoneLogic.ENTRY_INSET, gateHint)
		if p then
			return p
		end
	end
	local r = zone.rect
	local turn = 0
	for _, g in map.islands do
		if g.id == zone.islandId then
			turn = g.turn
		end
	end
	local midX, midZ, inset = (r.minX + r.maxX) / 2, (r.minZ + r.maxZ) / 2, StageZoneLogic.ENTRY_INSET
	if turn == 1 then
		return { x = r.minX + inset, y = zone.floorY, z = midZ }
	elseif turn == 2 then
		return { x = midX, y = zone.floorY, z = r.minZ + inset }
	elseif turn == 3 then
		return { x = r.maxX - inset, y = zone.floorY, z = midZ }
	end
	return { x = midX, y = zone.floorY, z = r.maxZ - inset }
end

function StageZoneLogic.hubCentre(map: Map): Vec
	local hub = map.hub
	if not hub then
		return { x = 0, y = 0, z = 0 }
	end
	return { x = (hub.rect.minX + hub.rect.maxX) / 2, y = hub.floorY, z = (hub.rect.minZ + hub.rect.maxZ) / 2 }
end

-- Where to put a player found inside a locked stage. First choice: the edge of the previous stage
-- (the side of the gate they should be on). If that stage is not unlocked or not adjacent: the entry
-- of the highest unlocked stage below. An island's first stage, and the last resort: the hub (the runtime swaps in the
-- plot Spawn).
-- Never returns a point inside a locked stage.
function StageZoneLogic.pushbackTarget(map: Map, fromStageId: string, isUnlocked: (string) -> boolean, gate: { x: number, z: number }?): Target
	local zone = map.byId[fromStageId]
	-- ring12: an island's first stage is reached over its bridge from the hub, so that is the side to go back to (the
	-- stage before it is on another island)
	if zone and zone.kind == "Stage" and zone.index > 1 then
		for o = zone.order - 1, 1, -1 do
			local prev = map.byOrder[o]
			if prev and isUnlocked(prev.id) then
				if o == zone.order - 1 and prev.islandId == zone.islandId then
					local hint = nil
					if gate then
						local e = StageZoneLogic.sharedEdge(prev.rect, zone.rect)
						hint = if e and e.axis == "x" then gate.z elseif e then gate.x else nil
					end
					local p = StageZoneLogic.edgePoint(prev, zone, StageZoneLogic.PUSH_INSET, hint)
					if p then
						return { kind = "Stage", stageId = prev.id, x = p.x, y = p.y, z = p.z }
					end
				end
				local e = StageZoneLogic.entryPoint(map, prev.id, nil)
				if e then
					return { kind = "Stage", stageId = prev.id, x = e.x, y = e.y, z = e.z }
				end
			end
		end
	end
	local h = StageZoneLogic.hubCentre(map)
	return { kind = "Home", stageId = nil, x = h.x, y = h.y, z = h.z }
end

-- Where a fallen player goes: their stage's entry if unlocked, else the pushback rule.
function StageZoneLogic.rescueTarget(map: Map, stageId: string, isUnlocked: (string) -> boolean): Target
	local zone = map.byId[stageId]
	if zone and zone.kind == "Stage" and isUnlocked(zone.id) then
		local e = StageZoneLogic.entryPoint(map, zone.id, nil)
		if e then
			return { kind = "Stage", stageId = zone.id, x = e.x, y = e.y, z = e.z }
		end
	end
	return StageZoneLogic.pushbackTarget(map, stageId, isUnlocked, nil)
end

return StageZoneLogic
