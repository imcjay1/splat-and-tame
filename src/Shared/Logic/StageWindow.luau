--!strict
-- Which stages' working parts (gate, stands, chest, waypoint) a player keeps loaded wherever they stand. Pure
-- (tests/stage_window.spec.luau); Server/World/StagePersist is the wiring.
-- Cameron on an iPhone 13, 22 Dec: "loading was terrible". All 80 stages' Functional models were Persistent, about
-- 2,200 meshes sent to every phone before the ground under its feet. The rest now stream in with distance like the art.

local StageWindow = {}

StageWindow.BEHIND = 1
StageWindow.AHEAD = 2
StageWindow.ISLAND = 20 -- stages an island

-- highest: PlayerData.highestStage (Stage.order). Orders to keep, ascending: the stage before, the next two, and the
-- summit of the island they are on (its portal's beacon shows the way from anywhere on the island).
function StageWindow.orders(highest: number, total: number): { number }
	local h = math.clamp(math.floor(highest), 1, total)
	local set: { [number]: boolean } = {}
	for n = math.max(1, h - StageWindow.BEHIND), math.min(total, h + StageWindow.AHEAD) do
		set[n] = true
	end
	set[math.min(total, math.ceil(h / StageWindow.ISLAND) * StageWindow.ISLAND)] = true
	local out = {}
	for n in set do
		table.insert(out, n)
	end
	table.sort(out)
	return out
end

return StageWindow
