--!strict
-- ui7 QA N4: the Pets detail card's Equip is honest about slots (src/Client/UI/PetsUi/EquipGate).
local t = require("./lib/t")
local G = require("../src/Client/UI/PetsUi/EquipGate")
local PetsCopy = require("../src/Client/UI/PetsUi/PetsCopy") :: any

local copy = PetsCopy.detail

t.test("no open slot: not green, names the stage that opens one", function()
	local v = G.verdict(0, 0, false, "Mushroom Hollow", copy)
	t.eq(v.enabled, false); t.eq(v.kind, "noSlots")
	t.eq(v.reason, "Your first pet slot opens at Mushroom Hollow")
	t.ok(not string.find(v.reason :: string, "full"), "never says full when there are none")
	t.eq(G.verdict(0, 0, false, nil, copy).reason, copy.noSlotsNone)
end)

t.test("full team (iPad 16 Dec): Swap, not a bare padlock, and it says what Swap does", function()
	local v = G.verdict(3, 3, false, "Bramble Maze", copy)
	t.eq(v.enabled, true); t.eq(v.kind, "full"); t.eq(v.swap, true)
	t.eq(v.reason, "Team full: Swap sends your weakest pet back to the pen")
	t.eq(copy.swap, "Swap")
end)

t.test("one slot in use reads as one slot", function()
	local v = G.verdict(1, 1, false, nil, copy)
	t.eq(v.reason, "Team full: Swap sends your pet back to the pen")
	t.ok(not string.find(v.reason :: string, "All 1"))
end)

t.test("swapOut: the weakest member leaves, the first on a tie, nil for an empty team", function()
	t.eq(G.swapOut({ { uid = "a", power = 163 }, { uid = "b", power = 90 }, { uid = "c", power = 140 } }), "b")
	t.eq(G.swapOut({ { uid = "a", power = 50 }, { uid = "b", power = 50 } }), "a")
	t.eq(G.swapOut({}), nil)
end)

t.test("a free slot, or unequipping, works", function()
	t.eq(G.verdict(1, 0, false, nil, copy).enabled, true)
	t.eq(G.verdict(0, 0, true, nil, copy).enabled, true)
	t.eq(G.verdict(2, 2, true, nil, copy).enabled, true)
end)

t.test("the server's NoSlot line no longer claims every slot is full", function()
	t.ok(not string.find(PetsCopy.codes.NoSlot, "All pet slots are full"))
end)

return t.finish()
