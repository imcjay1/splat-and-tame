--!strict
-- Pass 9: device support. Gamepad selection models (order, start on the primary, neighbours, LB / RB, HUD
-- shortcuts, the ring), layouts on upright phones and tablets and on large screens, the UI size option, the A2
-- type scale and PlayerData v5.
local fs = require("@lune/fs")
local t = require("./lib/t")
local Spacing = require("./lib/spacing")
local T = require("../src/Client/UI/Theme7")
local K = require("../src/Client/UI/Kit7")
K.use(T)
local L = require("../src/Client/UI/Layout")
local Pad = require("../src/Client/UI/PadNavModel")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local PetsModel = require("../src/Client/UI/PetsUi/PetsModel")

local function item(id: number, x: number, y: number, w: number, h: number, extra: any?): any
	local it = { id = id, x = x, y = y, w = w, h = h, visible = true, selectable = true }
	for k, v in extra or {} do
		(it :: any)[k] = v
	end
	return it
end

------------------------------------------------------------------------ gamepad
-- a panel as the pad sees it: close (top right), three tabs, two cards each with a button, a green primary
local function panel(): { any }
	return {
		item(1, 560, 10, 48, 48, { close = true }),
		item(2, 20, 80, 100, 44), item(3, 134, 80, 100, 44), item(4, 248, 80, 100, 44),
		item(5, 440, 150, 150, 48), item(6, 440, 250, 150, 48),
		item(7, 200, 340, 240, 56, { primary = true }),
		item(8, 0, 0, 10, 10, { visible = false }), item(9, 300, 150, 40, 40, { selectable = false }),
	}
end

t.test("pad: every usable button is in the reading order exactly once", function()
	local order = Pad.order(panel())
	t.eq(table.concat(order, ","), "1,2,3,4,5,6,7", "top to bottom, left to right; hidden and unselectable ones left out")
	local seen = {}
	for _, id in order do
		t.ok(not seen[id], "once")
		seen[id] = true
	end
end)

t.test("pad: selection starts on the primary action, else the first button that is not Close", function()
	t.eq(Pad.start(panel()), 7, "the green button")
	local noPrimary = panel()
	noPrimary[7].primary = false
	t.eq(Pad.start(noPrimary), 2, "the first tab, not the close button")
	t.eq(Pad.start({ item(1, 0, 0, 48, 48, { close = true }) }), 1, "only Close: Close")
	t.eq(Pad.start({}), nil)
	local hidden = panel()
	hidden[7].visible = false
	t.eq(Pad.start(hidden), 2, "a primary that is not on screen is not where it starts")
	t.ok(Pad.isPrimaryVariant("green") and Pad.isPrimaryVariant("primary") and not Pad.isPrimaryVariant("blue") and not Pad.isPrimaryVariant(nil))
end)

t.test("pad: the D-pad reaches every button from the start, and moves the way it points", function()
	local items = panel()
	t.eq(Pad.neighbour(items, 2, "right"), 3)
	t.eq(Pad.neighbour(items, 3, "left"), 2)
	t.eq(Pad.neighbour(items, 5, "down"), 6)
	local above = Pad.neighbour(items, 7, "up") :: number
	t.ok(above ~= nil and items[above].y < items[7].y, "up from the primary goes to something above it")
	t.eq(Pad.neighbour(items, 1, "right"), nil, "nothing to the right of Close: stay")
	-- flood from the start with the four directions: everything usable is reachable
	local reached, queue = { [Pad.start(items) :: number] = true }, { Pad.start(items) :: number }
	while #queue > 0 do
		local cur = table.remove(queue, 1) :: number
		for _, dir in { "left", "right", "up", "down" } do
			local n = Pad.neighbour(items, cur, dir)
			if n and not reached[n] then
				reached[n] = true
				table.insert(queue, n)
			end
		end
	end
	for _, id in Pad.order(items) do
		t.ok(reached[id], "button " .. id .. " can be reached with the D-pad")
	end
end)

t.test("pad: LB and RB step through tabs and wrap; shortcuts; the ring", function()
	t.eq(Pad.tabStep(1, 3, 1), 2)
	t.eq(Pad.tabStep(3, 3, 1), 1, "RB wraps")
	t.eq(Pad.tabStep(1, 3, -1), 3, "LB wraps")
	t.eq(Pad.tabStep(1, 1, 1), nil)
	t.eq(Pad.tabStep(1, 0, 1), nil, "no tabs: nothing")
	t.eq(Pad.action("ButtonL1", true, true), "tabPrev")
	t.eq(Pad.action("ButtonR1", true, false), "tabNext")
	t.eq(Pad.action("DPadLeft", true, true), nil, "in a panel the D-pad is Roblox's own selection")
	t.eq(Pad.action("DPadLeft", false, false), "rail")
	t.eq(Pad.action("ButtonY", false, false), "rail")
	t.eq(Pad.action("DPadRight", false, false), "utility")
	t.eq(Pad.action("DPadLeft", false, true), nil, "a HUD button is selected: the D-pad walks")
	t.eq(Pad.action("ButtonB", false, true), "clear")
	t.eq(Pad.action("ButtonB", false, false), nil)
	t.eq(Pad.action("ButtonL1", false, false), nil, "LB outside a panel is left for the game")
	local R = Pad.ring
	t.ok(R.thickness >= 4, "thick")
	for i = 0, 40 do
		local th = Pad.ringThickness(i * 0.07, false)
		t.ok(th >= R.min - 0.001 and th <= R.max + 0.001, "the ring breathes between " .. R.min .. " and " .. R.max)
	end
	t.eq(Pad.ringThickness(0.3, true), R.max, "reduced motion: still")
	local nav = fs.readFile("src/Client/UI/PadNav.luau")
	t.ok(string.find(nav, "Theme7.accent.blue.base", 1, true) ~= nil, "the brand blue")
	t.ok(string.find(nav, "Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1", 1, true) ~= nil)
	t.ok(string.find(nav, "PadNavModel.start(items)", 1, true) ~= nil)
end)

------------------------------------------------------------------------ portrait and large screens
t.test("upright phones and tablets: the panel fits the screen and its body is usable", function()
	for _, s in Spacing.MORE_SIZES do
		if s.touch then
			local info = L.compute(s.w, s.h, s.touch, nil)
			local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
			t.ok(shell.x >= 0 and shell.x + shell.w <= info.viewW + 0.01, s.name .. ": inside the width")
			t.ok(shell.y >= 0 and shell.y + shell.h + K.shellUnder(info.form) <= info.viewH + 0.01, s.name .. ": inside the height")
			t.ok(shell.w / info.viewW >= 0.9, s.name .. ": uses the width (" .. shell.w .. " of " .. info.viewW .. ")")
			local b = K.bands(shell, true, false, 0)
			t.ok(b.contentW >= 300 and b.contentH >= 200, s.name .. ": body " .. b.contentW .. " x " .. b.contentH)
			if info.form == "phone" then
				t.eq(K.columns(b.contentW, b.contentH), 1, s.name .. ": one stacked column")
			end
			-- Pets stacks its detail card under the grid rather than squeezing a side column in
			local lay = PetsModel.panelLayout(b.contentW, b.contentH, info.form, shell.gap, false)
			t.ok(lay.cols >= 3, s.name .. ": at least three pets across")
			t.ok(lay.cols * lay.cellW + (lay.cols - 1) * lay.cellGap <= lay.grid.w, s.name .. ": the row fits, nothing clipped")
		end
	end
	t.eq(K.columns(900, 500), 2, "a wide body has two columns")
	t.eq(K.columns(500, 500), 1, "a narrow one stacks")
end)

t.test("large screens: the HUD keeps its proportion, panels stop growing, lines stay short", function()
	local base = L.compute(1280, 720, false, nil)
	t.eq(base.scale, 1)
	for _, s in Spacing.MORE_SIZES do
		if not s.touch then
			local info = L.compute(s.w, s.h, s.touch, nil)
			t.ok(info.scale >= 1.75 and info.scale <= 1.8 + 0.001, s.name .. ": scale " .. info.scale .. " (the HUD grows with the screen, to a cap)")
			local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
			t.ok(shell.w <= T.panelMax.w and shell.h <= T.panelMax.h, s.name .. ": panel " .. shell.w .. " x " .. shell.h .. " within the cap")
			t.ok(math.abs((shell.x + shell.w / 2) - info.viewW / 2) <= 1, s.name .. ": centred")
			t.ok(shell.w * info.scale <= s.w * 0.72, s.name .. ": never more than its share of the screen")
			-- text does not balloon: a heading is never over 44 screen px
			t.ok(T.type("heading", info.form) * info.scale <= 44, s.name .. ": heading " .. T.type("heading", info.form) * info.scale .. " px")
		end
	end
	local lw, lx = K.lineWidth(1040)
	t.eq(lw, T.maxLine)
	t.eq(lx, (1040 - T.maxLine) / 2, "and centred")
	t.eq((K.lineWidth(400)), 400, "a narrow column is left alone")
	t.eq(L.compute(1920, 1080, false, nil).scale, 1.5, "1080p is proportional now")
end)

t.test("the HUD stays on screen upright and on large screens, at every UI size", function()
	for _, size in { "normal", "small", "large" } do
		L.setUiSize(size)
		for _, s in Spacing.MORE_SIZES do
			local info = L.compute(s.w, s.h, s.touch, nil)
			local rects = L.hud(info, 6, nil) :: any
			for name, r in rects do
				if type(r) == "table" and type(r.x) == "number" and type(r.w) == "number" and r.w > 0 and r.h > 0 then
					t.ok(r.x >= -0.5 and r.y >= -0.5 and r.x + r.w <= info.viewW + 0.5 and r.y + r.h <= info.viewH + 0.5,
						string.format("%s (%s): HUD %s is on screen", s.name, size, name))
				end
			end
		end
	end
	L.setUiSize("normal")
end)

------------------------------------------------------------------------ UI size
t.test("UI size: Small, Normal and Large scale type and touch targets together", function()
	t.eq(L.uiSizeOf(nil), "normal")
	t.eq(L.uiSizeOf({ uiSmall = true }), "small")
	t.eq(L.uiSizeOf({ uiLarge = true }), "large")
	t.eq(L.uiSizeOf({ uiSmall = true, uiLarge = true }), "large", "never both: large wins")
	local normal = L.compute(1280, 720, false, nil)
	t.eq(L.setUiSize("large"), true)
	local large = L.compute(1280, 720, false, nil)
	t.eq(L.setUiSize("small"), true)
	local small = L.compute(1280, 720, false, nil)
	local phoneSmall = L.compute(844, 390, true, nil)
	t.eq(L.setUiSize("normal"), true)
	t.eq(L.setUiSize("normal"), false, "no change, no relayout")
	t.near(large.scale / normal.scale, 1.15, 0.001)
	t.near(small.scale / normal.scale, 0.9, 0.001)
	-- a touch target is still at least the minimum on screen at every size
	for _, info in { normal, large, small, phoneSmall } do
		t.ok(info.minTouch * info.scale >= L.MIN_TOUCH_PX - 0.01, "touch target " .. info.minTouch * info.scale .. " screen px")
	end
	t.ok(T.type("label", "phone") * phoneSmall.scale >= 12, "Small on a phone: label text is still 12 px or more on screen")
	t.eq(L.compute(1280, 720, false, nil).scale, 1, "back to normal")
	local seg = K.segments(330, 44, 3)
	t.eq(#seg, 3)
	for i = 2, 3 do
		t.eq(seg[i].x - (seg[i - 1].x + seg[i - 1].w), 14, "segments 8 px apart on drawn edges")
	end
	t.ok(seg[3].x + seg[3].w + 3 <= 330, "inside the control")
	t.ok(seg[1].w >= 88, "each wide enough to tap")
end)

t.test("PlayerData: an old save gains the UI size flags (additive, no version bump)", function()
	t.ok(PlayerData.VERSION >= 4, "the UI size flags did not bump it (pass 9 audio's volume levels made it v5)")
	local d = PlayerData.default(1000) :: any
	t.eq(d.settings.uiSmall, false)
	t.eq(d.settings.uiLarge, false)
	-- a save from before the fields existed, at the current version and at an older one
	for _, version in { 4, 3 } do
		local old = PlayerData.default(1000) :: any
		old.version = version
		old.coins = 4321
		old.settings.uiSmall, old.settings.uiLarge = nil, nil
		old.settings.music = false
		local m = PlayerData.migrate(old, 2000) :: any
		t.eq(m.version, PlayerData.VERSION)
		t.eq(m.coins, 4321)
		t.eq(m.settings.music, false, "other settings kept")
		t.eq(m.settings.uiSmall, false, "v" .. version .. " save gains uiSmall")
		t.eq(m.settings.uiLarge, false, "v" .. version .. " save gains uiLarge")
		t.ok(string.find(fs.readFile("src/Shared/Contracts/PlayerData.luau"), "settings = table.clone(d.settings)", 1, true) ~= nil, "toClientState sends the whole settings table")
	end
	local kept = PlayerData.default(1000) :: any
	kept.settings.uiLarge = true
	t.eq((PlayerData.migrate(kept, 3000) :: any).settings.uiLarge, true, "a saved choice round-trips")
	local engine = fs.readFile("src/Server/Data/Engine.luau")
	t.ok(string.find(engine, "uiSmall = true, uiLarge = true", 1, true) ~= nil, "the server accepts the two keys")
	t.ok(string.find(engine, "s.data.settings.uiLarge = false", 1, true) ~= nil, "and keeps them exclusive")
end)

------------------------------------------------------------------------ A2 type scale and A7 icons
t.test("A2 type scale (docs/ui_polish8.md) and A7 icon sizes", function()
	local want = {
		mega = { 56, 72, 84 }, hero = { 40, 48, 56 }, title = { 28, 32, 36 }, heading = { 20, 22, 24 }, button = { 20, 22, 24 },
		value = { 20, 22, 24 }, bodyL = { 16, 17, 18 }, label = { 14, 15, 16 }, micro = { 12, 12, 13 },
	}
	for token, sizes in want do
		for i, form in { "phone", "tablet", "desktop" } do
			t.eq(T.type(token, form), sizes[i], token .. " on " .. form)
		end
	end
	t.ok(T.type("heading", "desktop") < T.type("title", "desktop"), "card titles sit below panel titles")
	t.eq(K.iconSize("tab", "phone"), 26)
	t.eq(K.iconSize("tab", "desktop"), 32)
	t.eq(K.iconSize("chip", "tablet"), 20)
	t.eq(K.iconSize("card", "desktop"), 48)
end)

return t.finish()
