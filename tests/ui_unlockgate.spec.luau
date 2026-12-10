--!strict
local t = require("./lib/t")
local G = require("../src/Client/UI/UnlockGate")

t.test("unlocks play normally with no rebirth", function()
	local g = G.new()
	t.ok(G.allows(g, 100))
end)

t.test("unlocks caused by the reset are silent while the request is out and while the celebration plays", function()
	local g = G.new()
	G.expectRebirth(g, 100)
	t.ok(not G.allows(g, 100.5), "request in flight")
	G.rebirthDone(g, 101)
	t.ok(not G.allows(g, 103), "celebration playing")
	t.ok(G.allows(g, 106.1), "later unlocks are ordinary")
end)

t.test("a failed rebirth releases the gate", function()
	local g = G.new()
	G.expectRebirth(g, 10)
	G.cancel(g)
	t.ok(G.allows(g, 10.1))
end)

return t.finish()
