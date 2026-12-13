--!strict
-- Particle ambience follows the island the camera is on (Studio review 3: weather leaked between islands).
local t = require("./lib/t")
local IR = require("../src/Client/Ambient/IslandResolve")
local Islands = require("../src/Shared/Config/Islands")
local Stages = require("../src/Shared/Config/Stages")

local islands = {}
local byId = {}
for _, i in Islands do
	table.insert(islands, { id = i.id, lightingPreset = i.lightingPreset, bounds = i.bounds })
	byId[i.id] = i
end
local stagesById = {}
for _, s in Stages do
	stagesById[s.id] = { id = s.id, island = s.island, index = s.index }
end
local function centre(id: string): (number, number, number)
	local b = byId[id].bounds
	return (b.min.x + b.max.x) / 2, byId[id].origin.y + 30, (b.min.z + b.max.z) / 2
end

t.test("the camera's island wins over a stale CurrentStage", function()
	for _, id in { "Meadow", "Candy", "Crystal", "Storm" } do
		local x, y, z = centre(id)
		for _, stale in { "Meadow_06", "Candy_05", "Crystal_04", "Storm_05", "Home" } do
			t.eq(IR.particleIsland(stale, x, y, z, islands, stagesById), id, id .. " with CurrentStage " .. stale)
		end
	end
end)

t.test("over the hub only hub ambience, whatever the stage says", function()
	t.eq(IR.particleIsland("Storm_05", 0, 20, 0, islands, stagesById), "Home")
	t.eq(IR.particleIsland("Meadow_01", 150, 20, 150, islands, stagesById), "Home", "just past the hub edge")
end)

t.test("open sky far from every island has no island ambience", function()
	t.eq(IR.particleIsland("Meadow_06", 5000, 300, 5000, islands, stagesById), nil)
	t.eq(IR.particleIsland(nil, 0, 2000, -3000, islands, stagesById), nil)
end)

t.test("just outside an island's bounds still counts as that island", function()
	local b = byId.Storm.bounds
	t.eq(IR.particleIsland("Home", b.max.x + 30, byId.Storm.origin.y + 20, (b.min.z + b.max.z) / 2, islands, stagesById), "Storm")
	t.eq(IR.particleIsland("Home", b.max.x + 500, byId.Storm.origin.y + 20, (b.min.z + b.max.z) / 2, islands, stagesById), nil)
end)

t.test("island bounds never overlap, so one camera point means one island", function()
	for i, a in islands do
		for j, b in islands do
			if i < j then
				local overlap = a.bounds.min.x < b.bounds.max.x and b.bounds.min.x < a.bounds.max.x
					and a.bounds.min.z < b.bounds.max.z and b.bounds.min.z < a.bounds.max.z
					and a.bounds.min.y < b.bounds.max.y and b.bounds.min.y < a.bounds.max.y
				t.ok(not overlap, a.id .. " overlaps " .. b.id)
			end
		end
	end
end)

return t.finish()
