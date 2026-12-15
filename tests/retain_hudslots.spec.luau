--!strict
local t = require("./lib/t")
local HM = require("../src/Client/UI/HudModel")

t.test("hud slots: design orders (Quests 10, Pets 20, Skills 30, Index 40, Map 50) and Rebirth last", function()
	t.eq(HM.slotOrder.quests, 10)
	t.eq(HM.slotOrder.pets, 20)
	t.eq(HM.slotOrder.skills, 30)
	t.eq(HM.slotOrder.index, 40)
	t.eq(HM.slotOrder.map, 65) -- pass 10: Map fans out of More, after the main rail
	local maxId, maxOrder = "", -1
	for id, o in HM.slotOrder do
		if o > maxOrder then
			maxId, maxOrder = id, o
		end
	end
	t.eq(maxId, "players") -- pass 7: the touch Players tile ends the utility row
	t.eq(HM.slotOrder.shop, 60)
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

t.test("xp bar: desktop bottom centre; touch clear of the thumbstick and fire zone; narrow falls back to the top", function()
	local m = { left = 12, right = 12, bottom = 12 }
	local d = HM.xpRect({ viewW = 1920, viewH = 1080, margin = m, touch = false })
	t.eq(d.w, 380)
	t.eq(d.x, (1920 - 380) / 2)
	t.eq(d.y, 1080 - 12 - HM.XP_H)
	local land = HM.xpRect({ viewW = 844, viewH = 390, margin = m, touch = true, side = { x = 12, y = 100, w = 130, h = 270 }, fireX = 844 * 0.62 })
	t.ok(land.x >= 844 * HM.XP_THUMB_FRACTION, "clear of the thumbstick")
	t.ok(land.x + land.w <= 844 * 0.62 - 8, "clear of the fire zone")
	t.eq(land.y, 390 - 12 - HM.XP_H)
	local port = HM.xpRect({ viewW = 390, viewH = 844, margin = m, touch = true, side = { x = 12, y = 400, w = 60, h = 400 }, fireX = 390 * 0.62, coins = { x = 80, y = 12, w = 230, h = 70 } })
	t.eq(port.y, 12 + 70 + 6)
	t.ok(port.x >= 0 and port.x + port.w <= 390)
end)

t.test("pass 7: every HUD button uses its ui7 3D icon (Skills included, whatever its registrar passes)", function()
	local Icons7 = require("../src/Shared/Ui/Icons7")
	for _, id in { "quests", "pets", "skills", "index", "map", "shop", "daily", "goals", "rebirth", "settings" } do
		t.eq(HM.slotIcon[id], id, id)
		t.ok(Icons7.ids[HM.slotIcon[id]] ~= nil, id .. " has uploaded ui7 art")
	end
end)

t.test("pass 7 slot groups (pass 10: five on the main rail, Map in the More fan), the rest in the utility row, unknown ids default to utility", function()
	local main = 0
	for id, g in HM.slotGroup do
		if g == "main" then
			main += 1
		end
	end
	t.eq(main, 5)
	t.eq(HM.groupOf("skills", nil), "main")
	t.eq(HM.groupOf("goals", "main"), "utility") -- the design wins for known ids
	t.eq(HM.groupOf("newThing", nil), "utility")
	t.eq(HM.groupOf("newThing", "main"), "main")
	t.eq(HM.captioned("main"), true)
	t.eq(HM.captioned("utility"), false)
	-- every main rail slot sorts before every utility slot
	for id, g in HM.slotGroup do
		for id2, g2 in HM.slotGroup do
			if g == "main" and g2 == "utility" then
				t.ok(HM.slotOrder[id] < HM.slotOrder[id2], id .. " before " .. id2)
			end
		end
	end
end)

return t.finish()
