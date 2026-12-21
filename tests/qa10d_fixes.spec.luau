--!strict
-- Pass 10, Studio v157: the phone More fan is replaced by the More sheet (Panels/More): every utility tile reachable
-- at the 7 phone frames, 44 pt or bigger, inside the sheet's band; More toggles it; no two panels open.
local fs = require("@lune/fs")
local t = require("./lib/t")
local T7 = require("../src/Client/UI/Theme7")
local Kit7 = require("../src/Client/UI/Kit7")
Kit7.use(T7)
local L = require("../src/Client/UI/Layout")
local MoreModel = require("../src/Client/UI/MoreModel")
local PanelNav = require("../src/Client/UI/PanelNav")

local function apart(a: any, b: any): boolean
	return a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y
end

t.test("the More sheet: every tile reachable, 44 pt or more, inside the band, at 7 phone frames", function()
	local frames = { { 667, 317 }, { 750, 330 }, { 844, 332 }, { 838, 372 }, { 667, 375 }, { 844, 390 }, { 932, 430 } }
	for _, v in frames do
		for n = 5, 8 do
			local info = L.compute(v[1], v[2], true, nil)
			local sh = Kit7.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, nil)
			local b = Kit7.bands(sh, false, false, 0)
			local cw = b.contentW - 12 -- the list's side padding
			local g = MoreModel.grid(cw, b.contentH, n, info.minTouch, Kit7.space("sibling"), Kit7.bleed("tile").side)
			local where = string.format("%dx%d, %d tiles", v[1], v[2], n)
			t.eq(#g.rects, n, where)
			t.ok(g.rows <= 2, where .. ": two rows at most, all on screen")
			for i, r in g.rects do
				t.ok(r.w * info.scale >= 44 - 1e-6 and r.h * info.scale >= 44 - 1e-6, where .. ": tile " .. i .. " under 44 pt")
				t.ok(r.x >= 0 and r.x + r.w <= cw + 1e-6 and r.y >= 0 and r.y + r.h <= b.contentH + 1e-6,
					string.format("%s: tile %d at %.0f,%.0f outside the %.0f x %.0f band", where, i, r.x, r.y, cw, b.contentH))
				for j = i + 1, n do
					t.ok(apart(r, g.rects[j]), where .. ": tiles " .. i .. " and " .. j .. " overlap")
				end
			end
		end
	end
end)

t.test("More opens the sheet, More again closes it, a tile swaps it for its panel: never two panels", function()
	local hud = fs.readFile("src/Client/UI/Hud.luau")
	t.ok(string.find(hud, 'P.open("more")', 1, true) ~= nil and string.find(hud, 'P.current() == "more"', 1, true) ~= nil, "More toggles the sheet")
	t.ok(not string.find(hud, "InputEnded:Connect", 1, true), "the screen-wide fan close is gone")
	t.ok(not string.find(hud, "FAN_DEBOUNCE", 1, true) and not string.find(hud, "fanToggledAt", 1, true), "the fan guard is gone")
	local panels = fs.readFile("src/Client/UI/Panels/init.luau")
	t.ok(string.find(panels, "more = require(script.More)", 1, true) ~= nil, "the sheet is a panel")
	local more = fs.readFile("src/Client/UI/Panels/More.luau")
	t.ok(string.find(more, "HudSlots.activate(sl.id)", 1, true) ~= nil, "a tile runs its own action")
	t.ok(string.find(more, "Ui.badge(face, n)", 1, true) ~= nil, "red dots kept")
	t.eq(PanelNav.simulate({ { "open", "more" }, { "open", "settings" } }), 1, "a tile's panel replaces the sheet")
	t.eq(PanelNav.simulate({ { "open", "more" }, { "open", "more" }, { "open", "more" } }), 1, "More again toggles it, never stacks")
	t.eq(PanelNav.openDecision("more", "more"), "toggle")
	t.eq(PanelNav.taps("more", true, 1, 1), 1)
	t.eq(PanelNav.taps("settings", true, 1, 1), 2, "More, then the tile")
end)

return t.finish()
