--!strict
local t = require("./lib/t")
local Gate = require("../src/Server/Data/SaveGate")

t.test("first save starts", function()
	local g = Gate.new()
	t.eq(Gate.decide(g, 100).action, "start")
end)

t.test("a save in flight coalesces", function()
	local g = Gate.new()
	Gate.begin(g, 100)
	t.eq(Gate.decide(g, 100.5).action, "coalesce")
	t.eq(Gate.decide(g, 200).action, "coalesce")
end)

t.test("second save inside 6 s is deferred with the remaining wait", function()
	local g = Gate.new()
	Gate.begin(g, 100)
	Gate.finish(g, true)
	local d = Gate.decide(g, 102)
	t.eq(d.action, "defer")
	t.near(d.wait, 4, 1e-9)
end)

t.test("allowed again at exactly 6 s", function()
	local g = Gate.new()
	Gate.begin(g, 100)
	Gate.finish(g, true)
	t.eq(Gate.decide(g, 105.99).action, "defer")
	t.eq(Gate.decide(g, 106).action, "start")
end)

t.test("a failed save still counts against the budget", function()
	local g = Gate.new()
	Gate.begin(g, 10)
	Gate.finish(g, false)
	t.eq(g.lastOk, false)
	t.eq(Gate.decide(g, 12).action, "defer")
end)

t.test("clock going backwards never grants a free save", function()
	local g = Gate.new()
	Gate.begin(g, 100)
	Gate.finish(g, true)
	local d = Gate.decide(g, 90)
	t.eq(d.action, "defer")
	t.near(d.wait, 6, 1e-9)
end)

t.test("a burst of 50 purchases starts at most one save per window", function()
	local g = Gate.new()
	local starts = 0
	for i = 0, 49 do
		local now = 100 + i * 0.1 -- 5 s of purchases
		if Gate.decide(g, now).action == "start" then
			starts += 1
			Gate.begin(g, now)
			Gate.finish(g, true)
		end
	end
	t.eq(starts, 1)
end)

t.test("only one trailing save is claimed", function()
	local g = Gate.new()
	t.eq(Gate.claimTrailing(g), true)
	t.eq(Gate.claimTrailing(g), false)
	Gate.clearTrailing(g)
	t.eq(Gate.claimTrailing(g), true)
end)

t.test("custom interval is honoured", function()
	local g = Gate.new()
	Gate.begin(g, 0)
	Gate.finish(g, true)
	t.eq(Gate.decide(g, 2, 2).action, "start")
end)

t.test("validRobux accepts positive finite numbers only", function()
	t.eq(Gate.validRobux(25), true)
	t.eq(Gate.validRobux(0.5), true)
	t.eq(Gate.validRobux(0), false)
	t.eq(Gate.validRobux(-5), false)
	t.eq(Gate.validRobux(0 / 0), false)
	t.eq(Gate.validRobux(math.huge), false)
	t.eq(Gate.validRobux(-math.huge), false)
	t.eq(Gate.validRobux("10"), false)
	t.eq(Gate.validRobux(nil), false)
end)

return t.finish()
