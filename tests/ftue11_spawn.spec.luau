--!strict
-- Pass 11 W1: a new player lands within 15 studs of the first action (the reserved first creature) on every hub plot.
-- Uses the hub layout (Config.HubLayout) and the same maths the server uses (Zones.firstTamePoint,
-- CreatureService.spawnReservedNear: 10 studs out, 2 to 3 studs to the side).
local t = require("./lib/t")
local Zones = require("../src/Server/Creatures/Zones")

local HubLayout = require("../src/Shared/Config/HubLayout")
local MAX = 15

t.test("the first creature is within 15 studs of the spawn pad on all eight plots", function()
	local n = 0
	local worst = 0
	for id, pl in HubLayout.plots do
		local px, pz = HubLayout.pad(id)
		local sp = { px, 0, pz }
		local zone = Zones.make(pl.side * HubLayout.zoneX, 3, pl.z + pl.side * HubLayout.zoneSide, HubLayout.zoneSize[1], 6, HubLayout.zoneSize[2], 0)
		for _, side in { 2, 3, -2, -3 } do
			local x, w = Zones.firstTamePoint(zone, sp[1], sp[3], 10, side)
			local d = math.sqrt((x - sp[1]) ^ 2 + (w - sp[3]) ^ 2)
			worst = math.max(worst, d)
			t.ok(d <= MAX, string.format("%d side %d: first creature %.1f studs from spawn", id, side, d))
		end
		n += 1
	end
	t.eq(n, 8, "eight plots")
	print(string.format("  [spawn] worst first-action distance %.1f studs", worst))
end)

return t.finish()
