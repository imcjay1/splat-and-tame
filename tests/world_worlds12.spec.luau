--!strict
-- worlds12: the centrepiece shows and the living props (pure rules).
local t = require("./lib/t")
local Spec = require("../src/Client/World/CentrepieceSpec")
local Life = require("../src/Client/World/WorldLifeLogic")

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

return t.finish()
