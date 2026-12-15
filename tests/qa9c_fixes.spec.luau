--!strict
-- Pass 9 phone re-test (v143): the Pets fuse count and Release on phone, the Daily tab's Claim button and today's
-- icon, and the gate direction arrow kept off the fire button.
local fs = require("@lune/fs")
local t = require("./lib/t")
local T7 = require("../src/Client/UI/Theme7")
local Kit7 = require("../src/Client/UI/Kit7")
Kit7.use(T7)
local L = require("../src/Client/UI/Layout")
local PanelModels = require("../src/Client/UI/PanelModels")
local PL = require("../src/Client/UI/PetsUi/PageLayout")
local G = require("../src/Client/Onboarding/GuideMath")

local PHONES = { { 844, 390 }, { 667, 375 }, { 932, 430 } }
local INSET = { top = 58, left = 0, bottom = 0, right = 0 }

t.test("Daily on phone: the day row and Claim fit the band (the streak card gives way)", function()
	for _, v in PHONES do
		local info = L.compute(v[1], v[2], true, INSET)
		local sh = Kit7.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, nil)
		local b = Kit7.bands(sh, true, false, 0)
		local btnH = math.max(T7.pick(T7.component.button.height.large, info.form), info.minTouch)
		local rowB, cardB = Kit7.bleed("row"), Kit7.bleed("card")
		local buttonRowH = btnH + T7.edge.button + rowB.top + rowB.bottom
		local listGap = Kit7.space("card")
		local cardSlot = 64 + cardB.top + cardB.bottom + listGap
		local fixed = 8 + T7.edge.button + 4 + 12
		local room, card = PanelModels.dailyBudget(b.contentH, buttonRowH, listGap, cardSlot, fixed, true)
		local _, rowH = Kit7.dailyPrizeRow(b.contentW - 6, room, PanelModels.DAILY7_GAP)
		local bottom = 4 + 8 + rowH + T7.edge.button + 4 + listGap + (if card then cardSlot else 0) + buttonRowH
		t.ok(bottom <= b.contentH + 1e-6, string.format("%dx%d: Claim ends at %d of %d (card %s)", v[1], v[2], bottom, b.contentH, tostring(card)))
	end
	-- a tall band keeps the card
	local _, card = PanelModels.dailyBudget(400, 68, 12, 87, 30, true)
	t.ok(card, "room for both: the card stays")
	local d = fs.readFile("src/Client/UI/Panels/Daily.luau")
	t.ok(string.find(d, "PanelModels.dailyBudget(", 1, true) ~= nil and string.find(d, "lab.Visible = false", 1, true) ~= nil)
end)

t.test("Pets on phone: the fuse count has room, and Release never peeks at the fold", function()
	for _, v in PHONES do
		local info = L.compute(v[1], v[2], true, INSET)
		local s = Kit7.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, false, nil, true)
		local b = Kit7.bands(s, false, false, 0)
		local p = PL.page(b.contentW, b.contentH, info.form, info.minTouch, 4, 4, T7.edge.button, T7.edge.card)
		local d = p.detail
		if d.compact and d.ladder then
			local fw = (d.ladder :: any).button.w
			-- Ui.stateButton: padlock at least 16, sides 6 + 4 + 6, the count at least 40
			t.ok(fw - 16 - 16 >= 40, string.format("%dx%d: fuse button %d wide", v[1], v[2], fw))
			t.ok(d.release.y >= p.detailCol.h + PL.RELEASE_CLEAR, string.format("%dx%d: Release starts a scroll below the fold", v[1], v[2]))
		end
	end
	local ui = fs.readFile("src/Client/UI/UiKit.luau")
	t.ok(string.find(ui, "local LABEL_MIN = 40", 1, true) ~= nil, "the state button keeps its count readable")
end)

t.test("the gate direction arrow keeps off the fire button and the touch zones", function()
	local hr = fs.readFile("src/Client/Onboarding/HudRects.luau")
	t.ok(string.find(hr, "rects.keepOuts", 1, true) ~= nil and string.find(hr, "rects.fire", 1, true) ~= nil, "HudRects lists the keep-outs")
	for _, v in { { 750, 330 }, { 844, 332 }, { 838, 372 } } do
		local info = L.compute(v[1], v[2], true, nil)
		local hud = L.hud(info, 6, { quest = true, utility = 5, players = true })
		t.ok(hud.fire ~= nil, "the compact HUD names the fire button")
		local avoid = {}
		for _, z in hud.keepOuts do
			table.insert(avoid, z)
		end
		table.insert(avoid, hud.fire :: any)
		local W, H = info.viewW, info.viewH
		-- targets off every edge, the bottom right (as in sync9_gate_arrow_over_fire) above all
		for _, tgt in { { W + 200, H + 100 }, { W * 0.9, H + 300 }, { W + 300, H * 0.7 }, { -200, H + 100 }, { W * 0.5, H + 400 } } do
			local shown, x, y = G.edgeArrow(tgt[1], tgt[2], true, W, H, 40, { left = 0, top = 0, right = 0, bottom = 40 })
			t.ok(shown)
			local size = 56
			x, y = G.clearAlongEdge(x, y, size, avoid, W, H)
			for _, z in avoid do
				local clear = x + size / 2 <= z.x or x - size / 2 >= z.x + z.w or y + size / 2 <= z.y or y - size / 2 >= z.y + z.h
				t.ok(clear, string.format("%dx%d: arrow at %d,%d on a keep-out", v[1], v[2], x, y))
			end
		end
	end
end)

return t.finish()
