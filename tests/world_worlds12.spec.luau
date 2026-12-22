--!strict
-- worlds12: the skyways, the centrepiece shows and the living props (pure rules).
local t = require("./lib/t")
local Skyways = require("../src/Shared/Logic/Skyways")
local Spec = require("../src/Client/World/CentrepieceSpec")
local Life = require("../src/Client/World/WorldLifeLogic")
local Islands = require("../src/Shared/Config/Islands")

t.test("every road starts on the hub and ends on its island's front edge at floor height", function()
	for _, id in Skyways.ORDER do
		local p = Skyways.path(id)
		local isl
		for _, i in Islands do
			if i.id == id then
				isl = i
			end
		end
		local a, b = p[1], p[#p]
		t.ok(math.abs(a.x) < 144 and math.abs(a.z) < 144 and a.y < 0.5, id .. " starts on the hub lawn")
		t.ok(math.abs(b.y - isl.origin.y) < 0.5, id .. " ends at the floor")
		t.ok(math.abs(b.z - (isl.origin.z + 640)) < 3, id .. " ends at the south edge")
		t.ok(math.abs(b.x - (isl.origin.x + 320)) < 1, id .. " ends in the middle of stage 1")
	end
end)

t.test("roads never climb too steeply or turn too sharply to ride", function()
	for _, id in Skyways.ORDER do
		local p = Skyways.path(id)
		for i = 2, #p - 1 do
			local a, b, c = p[i - 1], p[i], p[i + 1]
			local run = math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
			t.ok(math.abs(b.y - a.y) / run < 0.3, id .. " slope at " .. i)
			local h1, h2 = math.atan2(b.x - a.x, b.z - a.z), math.atan2(c.x - b.x, c.z - b.z)
			local d = math.abs((h2 - h1 + math.pi) % (2 * math.pi) - math.pi)
			t.ok(d < math.rad(26), id .. " turn at " .. i .. ": " .. math.deg(d))
		end
	end
end)

t.test("roads stay out of every stage until their own island", function()
	for _, id in Skyways.ORDER do
		for _, q in Skyways.path(id) do
			for _, isl in Islands do
				if isl.id ~= "Home" and isl.id ~= id then
					local inside = q.x > isl.origin.x - 11 and q.x < isl.origin.x + 651 and q.z > isl.origin.z - 11 and q.z < isl.origin.z + 651
					t.ok(not inside, id .. " crosses " .. isl.id)
				end
			end
		end
	end
end)

t.test("onRoad knows a rider from a faller", function()
	local p = Skyways.path("Storm")
	local m = p[math.floor(#p / 2)]
	t.eq(Skyways.onRoad(m.x, m.y + 3, m.z), "Storm")
	t.eq(Skyways.onRoad(m.x, m.y - 30, m.z), nil)
	t.eq(Skyways.onRoad(m.x + 60, m.y + 3, m.z), nil)
	t.eq(Skyways.laneSpeed(1, 40), 0, "still landing")
	t.eq(Skyways.laneSpeed(20, 40), Skyways.SPEED)
end)

t.test("shows loop without a jump", function()
	local dt = 0.005
	local function smoothLoop(name: string, period: number, f: (number) -> number, most: number)
		for i = 0, math.floor(period / dt) - 1 do
			local a, b = f((i * dt) % period), f(((i + 1) * dt) % period)
			t.ok(math.abs(b - a) < most, string.format("%s jumps at %.2f", name, i * dt))
		end
	end
	smoothLoop("hammer", Spec.PERIOD.Storm, Spec.hammer, 0.05)
	smoothLoop("bloom", Spec.PERIOD.Meadow, Spec.bloom, 0.06)
	smoothLoop("shatter", Spec.PERIOD.Crystal, Spec.shatter, 0.08)
	smoothLoop("align", Spec.PERIOD.Crystal, Spec.align, 0.05)
	t.ok(math.abs(Spec.gallop(20, 3) - 6 * math.pi) < 1e-6 and Spec.gallop(0, 3) == 0, "whole turns only")
	t.ok(Spec.hammer(9.0) < 0.01, "on the anvil at the beat")
end)

t.test("living props: known kinds, capped, and barely moved", function()
	t.eq(Life.kindOf("N_Tree_Puff_M_A"), "tree")
	t.eq(Life.kindOf("N_Tree_Dead_A"), nil)
	t.eq(Life.kindOf("T_Ground_Flat_32_A"), nil)
	t.ok(Life.CAP.phone <= 40 and Life.CAP.low < Life.CAP.phone)
	for i = 0, 200 do
		local y, rx, _, rz = Life.pose("tree", i * 0.1, 1)
		t.ok(y == 0 and math.abs(rx) < 0.05 and math.abs(rz) < 0.05)
	end
end)
