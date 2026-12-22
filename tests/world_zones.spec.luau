--!strict
-- World systems: stage lookup from a position for all 80 cells, shared edges, pushback targets.
local t = require("./lib/t")
local Zones = require("../src/Server/World/StageZoneLogic")
local GateLogic = require("../src/Server/World/GateLogic")
local Bridge = require("../src/Server/World/BridgeLogic")
local Stages = require("../src/Shared/Config/Stages") :: { any }
local Islands = require("../src/Shared/Config/Islands") :: { any }

local map = Zones.build(Islands, Stages)
local islandById: { [string]: any } = {}
for _, i in Islands do
	islandById[i.id] = i
end

local function centre(st: any): (number, number)
	local isl = islandById[st.island]
	local cs = isl.cellSize
	local col, row = Zones.turnCell(st.cell.col, st.cell.row, isl.turn)
	return isl.origin.x + (col + 0.5) * cs, isl.origin.z + (row + 0.5) * cs
end

t.test("80 stage zones are built, in order", function()
	t.eq(#map.zones, 80)
	for o = 1, 80 do
		t.ok(map.byOrder[o] ~= nil, "order " .. o)
	end
	t.ok(map.hub ~= nil)
end)

t.test("every stage's cell centre locates to that stage (all 80)", function()
	for _, st in Stages do
		local x, z = centre(st)
		local zone = Zones.locate(map, x, z)
		t.ok(zone ~= nil, st.id .. " not found")
		t.eq((zone :: any).id, st.id)
	end
end)

t.test("cell corners just inside locate to the same stage, just outside to a neighbour or nothing", function()
	for _, st in Stages do
		local isl = islandById[st.island]
		local cs = isl.cellSize
		local col, row = Zones.turnCell(st.cell.col, st.cell.row, isl.turn)
		local x0 = isl.origin.x + col * cs
		local z0 = isl.origin.z + row * cs
		local a = Zones.locate(map, x0 + 0.01, z0 + 0.01)
		t.ok(a ~= nil and a.id == st.id, st.id .. " north-west corner")
		local b = Zones.locate(map, x0 + cs - 0.01, z0 + 0.01)
		t.ok(b ~= nil and b.id == st.id, st.id .. " north-east corner")
		local c = Zones.locate(map, x0 + cs - 0.01, z0 + cs - 0.01)
		t.ok(c ~= nil and c.id == st.id, st.id .. " south-east corner")
		local d = Zones.locate(map, x0 + 0.01, z0 + cs - 0.01)
		t.ok(d ~= nil and d.id == st.id, st.id .. " south-west corner")
	end
end)

t.test("the Summit covers the centre cell too, on every island", function()
	for _, st in Stages do
		if st.index == 20 then
			local isl = islandById[st.island]
			local cs = isl.cellSize
			t.eq(st.cell.col, 2)
			t.eq(st.cell.row, 1)
			local x = isl.origin.x + 2.5 * cs
			local z = isl.origin.z + 2.5 * cs -- centre cell (2,2)
			local zone = Zones.locate(map, x, z)
			t.ok(zone ~= nil and zone.id == st.id, st.id .. " centre cell")
		end
	end
end)

t.test("massif cells are not any stage", function()
	for _, isl in Islands do
		if isl.id ~= "Home" then
			local cs = isl.cellSize
			for _, cell in { { 1, 1 }, { 1, 2 }, { 1, 3 }, { 2, 3 } } do
				local col, row = Zones.turnCell(cell[1], cell[2], isl.turn)
				local x = isl.origin.x + (col + 0.5) * cs
				local z = isl.origin.z + (row + 0.5) * cs
				t.eq(Zones.locate(map, x, z), nil, isl.id .. " cell " .. cell[1] .. "," .. cell[2])
			end
		end
	end
end)

t.test("hub, bridge gap and the void", function()
	local home = Zones.locate(map, 0, 0)
	t.ok(home ~= nil and home.id == "Home")
	t.eq((Zones.locate(map, 143.9, -143.9) :: any).id, "Home")
	t.eq(Zones.locate(map, 0, -200), nil, "the Puff Bridge gap is neither")
	t.eq(Zones.locate(map, 5000, 5000), nil)
	-- ring12: straight out along each arm of the hub's cross, the first stage of that arm's island
	t.eq((Zones.locate(map, 0, -404) :: any).id, "Meadow_01")
	t.eq((Zones.locate(map, 404, 22) :: any).id, "Candy_01")
	t.eq((Zones.locate(map, 0, 404) :: any).id, "Crystal_01")
	t.eq((Zones.locate(map, -404, 22) :: any).id, "Storm_01")
end)

t.test("ring12: one island off each arm, level with the hub, the same distance off, its bridge on the arm's middle line", function()
	local arm = { Meadow = { 0, -1 }, Candy = { 1, 0 }, Crystal = { 0, 1 }, Storm = { -1, 0 } }
	for _, isl in Islands do
		local d = arm[isl.id]
		if d then
			t.eq(isl.origin.y, 0, isl.id)
			local b = isl.bridge
			local far = b.to.x * d[1] + b.to.z * d[2]
			t.eq(far, 400, isl.id .. " stands 400 from the middle")
			t.ok((b.from.x == b.to.x) ~= (b.from.z == b.to.z), "straight")
			t.eq(if d[1] ~= 0 then b.to.z else b.to.x, if d[1] ~= 0 then 22 else 0, "on the arm")
			local e = Zones.entryPoint(map, isl.id .. "_01", nil) :: any
			t.eq(e.x * d[1] + e.z * d[2], 400 + Zones.ENTRY_INSET, "you arrive on the side the bridge lands on")
		end
	end
end)

t.test("ring12: on a bridge or not", function()
	local list = Bridge.list(Islands)
	t.eq(#list, 4)
	for _, p in { { 0, 3, -250 }, { 300, 3, 22 }, { 5, 3, 390 }, { -210, 3, 30 } } do
		t.eq(Bridge.on(list, p[1], p[2], p[3]), true, p[1] .. "," .. p[3])
	end
	for _, p in { { 0, 3, 22 }, { 40, 3, -250 }, { 0, -30, -250 }, { 0, 3, -420 }, { 300, 3, 60 } } do
		t.eq(Bridge.on(list, p[1], p[2], p[3]), false, p[1] .. "," .. p[3])
	end
end)

t.test("depth is 0 on an edge and grows inward", function()
	local z = map.byId.Meadow_01
	t.near(Zones.depth(z, z.rect.minX, (z.rect.minZ + z.rect.maxZ) / 2), 0, 1e-9)
	t.near(Zones.depth(z, z.rect.minX + 10, z.rect.minZ + 30), 10, 1e-9)
	t.ok(Zones.depth(z, z.rect.minX - 1, z.rect.minZ + 30) < 0)
end)

t.test("consecutive stages on an island share an edge (the gate edge)", function()
	for o = 2, 80 do
		local a, b = map.byOrder[o - 1], map.byOrder[o]
		if a.islandId == b.islandId then
			t.ok(Zones.sharedEdge(a.rect, b.rect) ~= nil, a.id .. " to " .. b.id)
		end
	end
end)

t.test("pushback from a locked stage lands inside the previous stage, never in a locked one", function()
	for o = 2, 80 do
		local locked = map.byOrder[o]
		-- everything below `o` unlocked
		local function unlocked(id: string): boolean
			local z = map.byId[id]
			return z ~= nil and z.order < o
		end
		local tg = Zones.pushbackTarget(map, locked.id, unlocked, nil)
		if locked.index == 1 then
			-- first stage of an island: back over its bridge, to the hub (ring12)
			t.eq(tg.kind, "Home", locked.id)
		end
		if tg.kind == "Stage" then
			local z = Zones.locate(map, tg.x, tg.z)
			t.ok(z ~= nil, locked.id .. " target is not on any stage")
			t.ok(unlocked((z :: any).id), locked.id .. " pushed into locked " .. (z :: any).id)
			t.eq((z :: any).id, tg.stageId)
			t.near(tg.y, (z :: any).floorY, 1e-9)
			if locked.index > 1 then
				t.eq(tg.stageId, map.byOrder[o - 1].id, locked.id .. " goes back one stage")
				t.ok(Zones.depth(z :: any, tg.x, tg.z) >= Zones.PUSH_INSET - 1e-6, "well inside the pad")
			end
		end
	end
end)

t.test("pushback target sits on the gate edge side, near the shared edge", function()
	-- Meadow_02 (col 1,row 4) back to Meadow_01 (col 2,row 4): shared edge is x = -112
	local tg = Zones.pushbackTarget(map, "Meadow_02", function(id) return id == "Meadow_01" end, nil)
	t.eq(tg.stageId, "Meadow_01")
	t.near(tg.x, -112 + Zones.PUSH_INSET, 1e-9)
	t.near(tg.z, -1040 + 4.5 * 128, 1e-9)
end)

t.test("a gate hint moves the lateral coordinate, but only within 40 studs of the middle", function()
	local mid = -1040 + 4.5 * 128
	local near = Zones.pushbackTarget(map, "Meadow_02", function(id) return id == "Meadow_01" end, { x = 0, z = mid + 10 })
	t.near(near.z, mid + 10, 1e-9)
	local far = Zones.pushbackTarget(map, "Meadow_02", function(id) return id == "Meadow_01" end, { x = 0, z = mid + 900 })
	t.near(far.z, mid + 40, 1e-9)
	local nan = Zones.pushbackTarget(map, "Meadow_02", function(id) return id == "Meadow_01" end, { x = 0, z = 0 / 0 })
	t.near(nan.z, mid, 1e-9)
end)

t.test("previous stage not unlocked: falls back to the highest unlocked stage, then Home", function()
	local tg = Zones.pushbackTarget(map, "Meadow_09", function(id) return id == "Meadow_03" or id == "Meadow_01" end, nil)
	t.eq(tg.kind, "Stage")
	t.eq(tg.stageId, "Meadow_03")
	local z = Zones.locate(map, tg.x, tg.z)
	t.eq((z :: any).id, "Meadow_03")
	local none = Zones.pushbackTarget(map, "Meadow_09", function() return false end, nil)
	t.eq(none.kind, "Home")
	local unknown = Zones.pushbackTarget(map, "Nope_99", function() return true end, nil)
	t.eq(unknown.kind, "Home")
end)

t.test("first stage of a later island: back to the hub, where its bridge starts (ring12)", function()
	local tg = Zones.pushbackTarget(map, "Candy_01", function(id)
		local z = map.byId[id]
		return z ~= nil and z.order <= 20
	end, nil)
	t.eq(tg.kind, "Home")
end)

t.test("entry points land on the stage they are for (all 80)", function()
	for _, st in Stages do
		local p = Zones.entryPoint(map, st.id, nil)
		t.ok(p ~= nil, st.id)
		local z = Zones.locate(map, (p :: any).x, (p :: any).z)
		t.ok(z ~= nil and z.id == st.id, st.id .. " entry is on its own stage")
	end
	t.eq(Zones.entryPoint(map, "Home", nil), nil)
end)

t.test("rescue target: unlocked stage entry, else pushback", function()
	local all = function(_: string) return true end
	local r = Zones.rescueTarget(map, "Meadow_05", all)
	t.eq(r.stageId, "Meadow_05")
	local r2 = Zones.rescueTarget(map, "Meadow_05", function(id) return id == "Meadow_04" end)
	t.eq(r2.stageId, "Meadow_04")
end)

t.test("fall check is relative to the stage floor", function()
	t.eq(Zones.hasFallen(100, 71, 30), false)
	t.eq(Zones.hasFallen(100, 69.9, 30), true)
	t.eq(Zones.hasFallen(100, 100, 30), false)
end)

t.test("violation needs a locked stage and real penetration", function()
	t.eq(GateLogic.violates(true, 50), false)
	t.eq(GateLogic.violates(false, 1), false, "pressed against the barrier")
	t.eq(GateLogic.violates(false, GateLogic.MARGIN + 0.1), true)
end)

t.test("strikes expire and the push escalates to the hub", function()
	local tr = GateLogic.newTracker()
	t.eq(GateLogic.strike(tr, 7, 0), 1)
	t.eq(GateLogic.strike(tr, 7, 1), 2)
	t.eq(GateLogic.strike(tr, 7, 2), 3)
	t.eq(GateLogic.strike(tr, 7, 3), 4)
	t.eq(GateLogic.escalation(1), "Edge")
	t.eq(GateLogic.escalation(2), "Edge")
	t.eq(GateLogic.escalation(3), "Entry")
	t.eq(GateLogic.escalation(4), "Home")
	t.eq(GateLogic.escalation(9), "Home")
	t.eq(GateLogic.strike(tr, 7, 100), 1, "old strikes aged out")
	t.eq(GateLogic.strike(tr, 8, 100), 1, "other player independent")
	GateLogic.clear(tr, 7)
	t.eq(GateLogic.strike(tr, 7, 101), 1)
end)

return t.finish()
