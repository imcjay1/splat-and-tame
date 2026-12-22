--!strict
-- hub13: the main island's plan (Config.HubLayout). One place for each kind of thing, clear plots, open bridges, short
-- walks for a new player, and nothing standing in anything else.
local fs = require("@lune/fs")
local t = require("./lib/t")
local L = require("../src/Shared/Config/HubLayout")
local PetStage = require("../src/Shared/Logic/PetStage")
local IslandPortal = require("../src/Shared/Logic/IslandPortal")

type Box = { name: string, x0: number, z0: number, x1: number, z1: number }
local function box(name: string, x: number, z: number, w: number, d: number): Box
	return { name = name, x0 = x - w / 2, z0 = z - d / 2, x1 = x + w / 2, z1 = z + d / 2 }
end
local function hit(a: Box, b: Box): boolean
	return a.x0 < b.x1 - 1e-6 and b.x0 < a.x1 - 1e-6 and a.z0 < b.z1 - 1e-6 and b.z0 < a.z1 - 1e-6
end
local function dist(ax: number, az: number, bx: number, bz: number): number
	return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

local function pens(): { Box }
	local out = {}
	for i, p in L.plots do
		table.insert(out, box("pen " .. i, p.side * (L.penX + PetStage.DEPTH / 2), p.z, PetStage.DEPTH, PetStage.WIDTH))
	end
	return out
end

-- every machine, stand, portal and board, by the ground it takes
local function things(): { Box }
	local out = {}
	for _, s in L.upgrades do
		table.insert(out, box(s.id, s.x, s.z, 12, 6))
	end
	for _, s in L.portals do
		-- 24 wide, 6 deep, turned to its face: the box round it
		local n = math.sqrt(s.face[1] ^ 2 + s.face[2] ^ 2)
		local c, k = math.abs(s.face[2] / n), math.abs(s.face[1] / n)
		table.insert(out, box("portal " .. s.id, s.x, s.z, (24 * c + 6 * k) * s.scale, (24 * k + 6 * c) * s.scale))
	end
	for _, s in L.machines do
		table.insert(out, box(s.id, s.x, s.z, 13, 12))
	end
	local size = { Pods = { 26, 22 }, Nest = { 6, 6 }, Gift = { 7, 7 }, Store = { 33, 17 } } :: { [string]: { number } }
	for _, s in L.shop do
		table.insert(out, box(s.id, s.x, s.z, size[s.id][1], size[s.id][2]))
	end
	table.insert(out, box("boards", L.top.boards.x, L.top.boards.z, 4, 60))
	table.insert(out, box("podium", L.top.podium.x, L.top.podium.z, 8, 30))
	table.insert(out, box("group", L.top.group.x, L.top.group.z, 3, 12))
	return out
end

t.test("a plot is a pen and nothing else: no machine, portal or board stands on one", function()
	for _, p in pens() do
		for _, m in things() do
			t.ok(not hit(p, m), m.name .. " on " .. p.name)
		end
	end
	local list = pens()
	for i = 1, #list do
		for k = i + 1, #list do
			t.ok(not hit(list[i], list[k]), list[i].name .. " into " .. list[k].name)
		end
		t.ok(math.max(math.abs(list[i].x0), math.abs(list[i].x1)) <= 136, "the biggest pen stays on the island")
	end
end)

t.test("nothing stands in anything else", function()
	local list = things()
	for i = 1, #list do
		for k = i + 1, #list do
			t.ok(not hit(list[i], list[k]), list[i].name .. " into " .. list[k].name)
		end
	end
end)

t.test("the way to all four bridges is open", function()
	-- north, south: the middle 32 studs of the street and its landings. east, west: a lane through the avenue
	local lanes = { box("north", 0, -110, 32, 200), box("south", 0, 125, 32, 170), box("east", 84, 22, 104, 22), box("west", -84, 22, 104, 22) }
	for _, lane in lanes do
		for _, m in things() do
			t.ok(not hit(lane, m), m.name .. " in the " .. lane.name .. " lane")
		end
		for _, p in pens() do
			t.ok(not hit(lane, p), p.name .. " in the " .. lane.name .. " lane")
		end
	end
	for _, s in L.signs do
		if s.face[1] ~= 0 then -- a gate over the avenue
			t.ok(s.wide >= 28 and s.y >= 12, s.id .. " is walked under")
		end
	end
end)

t.test("each kind of thing is in its own area, on its own ground", function()
	local function inside(area: string, list: { any })
		local f = L.floors[area]
		for _, s in list do
			t.ok(s.x >= f[1] and s.x <= f[3] and s.z >= f[2] and s.z <= f[4], s.id .. " in " .. area)
		end
	end
	inside("Upgrades", L.upgrades)
	inside("Portals", L.portals)
	inside("Shop", L.shop)
	inside("Machines", L.machines)
	t.eq(#L.signs, 4, "one sign an area")
	for _, s in L.signs do
		t.ok(#s.text <= 8, s.text .. " is one short word")
	end
	t.eq(#L.upgrades, 7)
	t.eq(#L.portals, 4)
end)

t.test("the first ten minutes are short walks, shortest for the plots given out first", function()
	local worst = { 0, 0 }
	for i, p in L.plots do
		local x, z = L.pad(i)
		local rate, meadow = L.upgrades[1], L.portals[1]
		t.eq(rate.id, "FireRate")
		t.eq(meadow.id, "Meadow")
		-- animals between the pad and the pen, the pen right behind them
		t.ok(math.abs(p.side * L.zoneX - x) <= 18, "the first animals are in front of the player")
		t.ok(L.penX - L.padX <= 32, "and the pen is behind those")
		local walk = dist(x, z, rate.x, rate.z) + dist(rate.x, rate.z, meadow.x, meadow.z)
		local k = if i <= 4 then 1 else 2
		worst[k] = math.max(worst[k], walk)
	end
	-- 22 Dec: about 105 studs (5 seconds) longer than when the portals stood face to face in the avenue, too close to read
	t.ok(worst[1] <= 295, string.format("pad to stats to portal %.0f studs", worst[1]))
	t.ok(worst[2] <= 340, string.format("from the far plots %.0f studs", worst[2]))
	local prev = 0
	for i in L.plots do
		local x, z = L.pad(i)
		local d = dist(x, z, 0, L.fountain.z)
		if i % 2 == 1 then
			t.ok(d >= prev - 1, "plot " .. i .. " is no nearer than the pair before")
			prev = d
		end
	end
end)

t.test("every portal can be read from the avenue: its face to you, nothing in front of it, island order left to right", function()
	for _, x in { 90, 110, 130 } do -- walking up the middle
		local z = L.fountain.z
		local last = -math.huge
		for _, s in L.portals do
			local d = dist(x, z, s.x, s.z)
			local n = math.sqrt(s.face[1] ^ 2 + s.face[2] ^ 2)
			local facing = ((x - s.x) * s.face[1] + (z - s.z) * s.face[2]) / (d * n)
			t.ok(facing >= 0.7, string.format("%s is turned %.0f degrees away from x %d", s.id, math.deg(math.acos(facing)), x))
			local angle = math.atan2(s.z - z, s.x - x)
			t.ok(angle > last, s.id .. " comes after the one before it")
			last = angle
			for _, o in L.portals do -- the sight line passes clear of the arches in front, and of half the name too once you are close
				if o ~= s then
					local along = ((o.x - x) * (s.x - x) + (o.z - z) * (s.z - z)) / d
					local off = math.abs((o.x - x) * (s.z - z) - (o.z - z) * (s.x - x)) / d
					t.ok(along <= 0 or along >= d or off >= 12 * o.scale + (if x >= 110 then 6 else 0), o.id .. " hides the middle of " .. s.id .. " from x " .. x)
				end
			end
		end
	end
	for i = 1, #L.portals do
		for k = i + 1, #L.portals do
			local a, b = L.portals[i], L.portals[k]
			t.ok(dist(a.x, a.z, b.x, b.z) >= 36, a.id .. " and " .. b.id .. " have room between them")
		end
	end
end)

t.test("coming home you walk out of the island's own portal, onto clear ground, never into another one", function()
	local E, f, w = IslandPortal.EXIT, L.floors.Portals, L.paths.Portals
	local function on(r: { number }, x: number, z: number): boolean
		return x >= r[1] and x <= r[3] and z >= r[2] and z <= r[4]
	end
	t.ok(E.from >= 4 and E.to > E.from, "clear of the doorway you came out of, then out")
	for _, s in L.portals do
		local n = math.sqrt(s.face[1] ^ 2 + s.face[2] ^ 2)
		for d = E.from, E.to do
			local x, z = s.x + s.face[1] / n * d, s.z + s.face[2] / n * d
			t.ok(on(f, x, z) or on(w, x, z), s.id .. " walks on the portal ground")
			for _, o in L.portals do
				t.ok(o == s or dist(x, z, o.x, o.z) >= 15, s.id .. " walks you towards " .. o.id)
			end
		end
	end
end)

t.test("shared machines answer to every player", function()
	local function has(p: string, needle: string): boolean
		return string.find(fs.readFile(p), needle, 1, true) ~= nil
	end
	t.ok(has("src/Client/World/Machines/Machines.luau", "return rig.plot == nil or"), "a machine off the plots is mine too")
	t.ok(has("src/Client/UI/FindThings.luau", 'else kind == "stand"'), "the map finds the shared stands")
	t.ok(has("src/Client/Onboarding/Targets.luau", "HubRoute.via("), "the arrow goes through the portal")
end)

return t.finish()
