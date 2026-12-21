--!strict
-- Pass 11 W1: a new player lands within 15 studs of the first action (the reserved first creature) on every hub plot.
-- Uses the hub layout (assets/world/layouts/Hub/hub.json) and the same maths the server uses (Zones.firstTamePoint,
-- CreatureService.spawnReservedNear: 10 studs out, 2 to 3 studs to the side).
local t = require("./lib/t")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Zones = require("../src/Server/Creatures/Zones")

local hub = serde.decode("json", fs.readFile("assets/world/layouts/Hub/hub.json")) :: any
local MAX = 15

t.test("the first creature is within 15 studs of the spawn pad on all eight plots", function()
	local n = 0
	local worst = 0
	for id, pl in hub.functional.plots do
		local sp, z = pl.spawn.p, pl.startSpawnZone
		local zone = Zones.make(z.p[1], z.p[2], z.p[3], z.size[1], z.size[2], z.size[3], math.rad(z.yaw or 0))
		for _, side in { 2, 3, -2, -3 } do
			local x, w = Zones.firstTamePoint(zone, sp[1], sp[3], 10, side)
			local d = math.sqrt((x - sp[1]) ^ 2 + (w - sp[3]) ^ 2)
			worst = math.max(worst, d)
			t.ok(d <= MAX, string.format("%s side %d: first creature %.1f studs from spawn", id, side, d))
		end
		n += 1
	end
	t.eq(n, 8, "eight plots")
	print(string.format("  [spawn] worst first-action distance %.1f studs", worst))
end)

return t.finish()
