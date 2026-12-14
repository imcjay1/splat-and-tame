--!strict
-- Rebirth, UI polish 8 (mock ui8_mock_rebirth.png): the deal is the hero, one progress button, a 2 x 2 perk grid,
-- keep and reset tile rows, nothing closer than 8 pt.
local fs = require("@lune/fs")
local t = require("./lib/t")
local T = require("../src/Client/UI/Theme7")
local K = require("../src/Client/UI/Kit7")
local L = require("../src/Client/UI/Layout")
local RF = require("../src/Client/UI/RebirthFit")
local PL = require("../src/Client/UI/PetsUi/PageLayout")
local Spacing = require("./lib/spacing") -- the shared drawn-edge walker: one rule for every panel
K.use(T)

-- every group of siblings through the shared walker: 8 pt on drawn edges, cards 12, two lines of copy 4
local function walk(where: string, node: any)
	local kids = node.children or {}
	local items = {}
	for _, k in kids do
		local line = k.line or PL.LINE[k.kind] or 0
		table.insert(items, { name = k.name, rect = k.rect, bleed = K.bleedOf(line, 0),
			group = if k.kind == "card" then "card" elseif k.kind == "text" then "text" else nil })
	end
	if #items > 1 then
		Spacing.check(t, where .. " / " .. node.name, items, 8, { card = 12, text = 4 })
	end
	for _, k in kids do
		walk(where, k)
	end
end

local DEVICES = {
	{ name = "phone landscape", w = 844, h = 390, touch = true },
	{ name = "iPhone SE landscape", w = 667, h = 375, touch = true },
	{ name = "phone portrait", w = 390, h = 844, touch = true },
	{ name = "tablet landscape", w = 1180, h = 820, touch = true },
	{ name = "desktop 720p", w = 1280, h = 720, touch = false },
	{ name = "desktop 1080p", w = 1920, h = 1080, touch = false },
}
local INSET = { top = 58, left = 0, bottom = 0, right = 0 }

local function layoutFor(v: any): (any, number, number, any)
	local info = L.compute(v.w, v.h, v.touch, INSET)
	local s = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
	local b = K.bands(s, false, false, 0)
	return RF.layout(b.contentW, b.contentH, info.form, info.minTouch, T.component.button.edge, T.edge.card), b.contentW, b.contentH, info
end

t.test("nothing closer than 8 pt at every size", function()
	for _, v in DEVICES do
		local lay = layoutFor(v)
		walk(v.name, RF.tree(lay))
		local bad = PL.violations(RF.tree(lay) :: any, PL.GAP) -- the same rule, plus containment
		t.eq(#bad, 0, v.name .. ": " .. table.concat(bad, "; "))
	end
end)

t.test("the deal is the hero and the decision is on the first screen", function()
	for _, v in DEVICES do
		local lay, w, h, info = layoutFor(v)
		local d = lay.deal
		-- the multiplier is the largest text on the panel: bigger than the title token and every other line
		t.ok(d.dealSize >= T.type("title", info.form), v.name .. ": the deal " .. d.dealSize .. " outranks the titles")
		t.ok(d.dealSize >= T.type("hero", info.form) or info.form == "phone", v.name .. ": at least the hero size on tablet and PC")
		-- one progress button: a large button, never a runaway bar (A4 width, A6)
		local b = lay.button
		t.ok(b.h >= RF.LARGE[info.form] and b.h >= info.minTouch, v.name .. ": a large button")
		t.ok(b.w <= (if info.form == "phone" then 280 else 360), v.name .. ": button width " .. b.w)
		-- the button is on screen without scrolling; the perks too
		t.ok(lay.left.y + b.y + b.h <= h, v.name .. ": the hold button above the fold")
		local p4 = lay.perks[4].card
		t.ok(lay.right.y + p4.y + p4.h <= h or lay.stacked, v.name .. ": the four perks on the first screen")
		t.ok(lay.left.w <= w and lay.right.x + lay.right.w <= w, v.name .. ": inside")
	end
end)

t.test("perks are a 2 x 2 grid with A7 icon tiles; keep and reset tiles are equal with 40 pt icons", function()
	for _, v in DEVICES do
		local lay, _w, _h, info = layoutFor(v)
		local p = lay.perks
		t.eq(#p, 4)
		t.eq(p[1].card.y, p[2].card.y, v.name .. ": a row of two")
		t.ok(p[3].card.y > p[1].card.y and p[3].card.x == p[1].card.x, v.name .. ": a second row")
		t.eq(p[1].tile.w, RF.ICON_TILE[info.form], v.name .. ": icon tile")
		local size = lay.keep.tiles[1].w
		for _, wl in { lay.keep, lay.resets } do
			for _, tile in wl.tiles do
				t.eq(tile.w, size, v.name .. ": equal tiles")
			end
		end
		t.ok(size >= RF.KEEP_ICON + 8, v.name .. ": a 40 pt icon fits its tile")
		t.eq(#lay.keep.tiles, 4)
		t.eq(#lay.resets.tiles, 2)
	end
end)

t.test("the panel: one progress button, no Need slab, perk effects fit one line, the hold and the server call kept", function()
	local src = fs.readFile("src/Client/UI/Panels/Rebirth.luau")
	t.ok(string.find(src, 'state = "progress"', 1, true) ~= nil and string.find(src, "Ui.stateButton(", 1, true) ~= nil, "the kit's progress button")
	t.ok(string.find(src, "rebirthNeed", 1, true) == nil, "no grey 'Need X more' button")
	t.ok(string.find(src, "Kit.bar(", 1, true) == nil and string.find(src, "progressBar(", 1, true) == nil, "no separate bar")
	t.ok(string.find(src, 'api.net.invoke("Rebirth", chosen)', 1, true) ~= nil and string.find(src, "holdProgress", 1, true) ~= nil, "hold to rebirth")
	t.ok(string.find(src, "T.accent.blue.base", 1, true) ~= nil and string.find(src, '"check"', 1, true) ~= nil, "blue selection with the check badge")
	t.ok(string.find(src, "fixed = true", 1, true) ~= nil)
	local Copy = require("../src/Client/UI/Copy") :: any
	for id, tmpl in Copy.panels.rebirthPerkEffect do
		local line = string.gsub(tmpl, "{amount}", "25")
		t.ok(#line <= 18, id .. ": one short line (" .. line .. ")")
		t.ok(string.find(line, "per hit", 1, true) == nil, id)
	end
	t.eq(#Copy.panels.rebirthKeepShort, 4)
	t.eq(#Copy.panels.rebirthLoseShort, 2)
	-- the HUD coin plate docks in the Rebirth header (one coin count on screen)
	local ui = fs.readFile("src/Client/UI/UI.client.luau")
	t.ok(string.find(ui, "rebirth = true", 1, true) ~= nil, "Rebirth docks the coin plate")
	local Icons7 = require("../src/Shared/Ui/Icons7") :: any
	for _, k in { "stat_coins", "stat_luck", "stat_paint", "pen", "pets", "index", "map", "coin", "upgrade", "arrow_right", "check", "close" } do
		t.ok(string.find(src, '"' .. k .. '"', 1, true) ~= nil, "icon " .. k)
		t.ok(string.find(Icons7.get(k), "^rbxassetid://%d+$") ~= nil, k .. " is ui7 art")
	end
end)

return t.finish()
