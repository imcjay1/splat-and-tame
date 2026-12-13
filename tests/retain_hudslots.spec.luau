--!strict
local t = require("./lib/t")
local HM = require("../src/Client/UI/HudModel")

t.test("hud slots: design orders (Quests 10, Pets 20, Skills 30, Index 40, Map 50) and Rebirth last", function()
	t.eq(HM.slotOrder.quests, 10)
	t.eq(HM.slotOrder.pets, 20)
	t.eq(HM.slotOrder.skills, 30)
	t.eq(HM.slotOrder.index, 40)
	t.eq(HM.slotOrder.map, 50)
	local maxId, maxOrder = "", -1
	for id, o in HM.slotOrder do
		if o > maxOrder then
			maxId, maxOrder = id, o
		end
	end
	t.eq(maxId, "rebirth")
end)

t.test("hud slots: sorted by order, ties keep registration order", function()
	local out = HM.sortSlots({
		{ id = "rebirth", order = 90, seq = 1 },
		{ id = "skills", order = 30, seq = 9 },
		{ id = "quests", order = 10, seq = 2 },
		{ id = "b", order = 30, seq = 12 },
		{ id = "a", order = 30, seq = 11 },
	})
	local ids = {}
	for _, e in out do
		table.insert(ids, e.id)
	end
	t.eq(table.concat(ids, ","), "quests,skills,a,b,rebirth")
end)

return t.finish()
