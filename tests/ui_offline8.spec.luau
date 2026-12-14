--!strict
-- Welcome back card (polish pass 8): the card is as tall as its rows, the art tile is back on PC and tablet, the
-- amount fits with 12 px clear each side, and nothing is left under Collect.
local t = require("./lib/t")
local O = require("../src/Client/UI/OfflineModel")
local T7 = require("../src/Client/UI/Theme7")
local Kit7 = require("../src/Client/UI/Kit7")
local Layout = require("../src/Client/UI/Layout")
local Format = require("../src/Client/UI/Format")
Kit7.use(T7)

local SCREENS = {
	{ "iPhone 14 landscape", 844, 390, true }, { "iPad landscape", 1180, 820, true }, { "iPad portrait", 820, 1180, true },
	{ "PC 1280 x 720", 1280, 720, false }, { "PC 1199 x 655", 1199, 655, false }, { "PC 1920 x 1080", 1920, 1080, false },
}

local function body(s: any): (number, number, string, any)
	local info = Layout.compute(s[2], s[3], s[4], nil)
	local shell = Kit7.shell(info.form, info.viewW, info.viewH, info.scale, { top = T7.keepOut.topBar + 4, bottom = 8 }, nil, true, O.want(T7, info.form))
	local b = Kit7.bands(shell, false, false, 0)
	return b.contentW - 12, b.contentH, info.form, { shell = shell, info = info } -- the static list pads 6 px each side
end

t.test("the card is as tall as its rows: nothing left under Collect, and it stays on screen", function()
	for _, s in SCREENS do
		local _, h, form, ctx = body(s)
		local rows = O.layout(T7, form, h)
		t.ok(rows.total <= h, s[1] .. ": rows " .. rows.total .. " in a body of " .. h)
		t.ok(ctx.shell.y + ctx.shell.h + Kit7.shellUnder(form) <= ctx.info.viewH + 0.01, s[1] .. ": on screen")
		if form ~= "phone" then
			-- the window was sized for the rows: the slack under Collect is a grid step at most, so the paper under
			-- the button is the panel padding (20 on PC) and never a band of over 24 px
			t.ok(h - rows.total <= T7.grid, s[1] .. ": slack " .. (h - rows.total))
			t.ok(h - rows.total + ctx.shell.padding <= 24, s[1] .. ": paper under Collect " .. (h - rows.total + ctx.shell.padding))
			t.eq(rows.scene, T7.pick(O.scene, form), s[1] .. ": the art tile is back at full height")
			t.ok(rows.body > 0, s[1])
		else
			t.ok(rows.scene == 0 or rows.scene >= O.MIN_SCENE, "the scene is whole or absent")
		end
		t.ok(rows.btnH >= T7.touch.min and rows.amount >= T7.type("hero", form), s[1])
	end
end)

t.test("a short body drops the scene first, then the line, and keeps the amount, chips and Collect", function()
	local roomy = O.layout(T7, "desktop", O.want(T7, "desktop"))
	t.eq(roomy.scene, 132); t.ok(roomy.body > 0); t.eq(roomy.total, O.want(T7, "desktop"))
	local tight = O.layout(T7, "desktop", roomy.total - roomy.scene)
	t.eq(tight.scene, 0); t.ok(tight.body > 0)
	local tiny = O.layout(T7, "desktop", roomy.total - roomy.scene - roomy.body - 12)
	t.eq(tiny.scene, 0); t.eq(tiny.body, 0)
	t.ok(tiny.amount == roomy.amount and tiny.chips == roomy.chips and tiny.button == roomy.button)
end)

t.test("the amount fits with 12 px clear each side, up to billions", function()
	for _, s in SCREENS do
		local w, h, form = body(s)
		local rows = O.layout(T7, form, h)
		local coin = rows.amount - 12
		for _, coins in { 0, 480, 12480, 2192471, 987654321, 12345678901 } do
			local text = "+" .. Format.withCommas(coins)
			local size, pairW = O.amountFit(text, w, T7.type("hero", form), coin, 10)
			t.ok(pairW <= w - 2 * O.CLEAR + 0.5, s[1] .. ": " .. text .. " takes " .. pairW .. " of " .. w)
			t.ok(size <= T7.type("hero", form) and size >= 14, s[1] .. ": " .. text .. " at " .. size)
		end
		-- the figure from the QA capture keeps a real headline size
		local size = O.amountFit("+2,192,471", w, T7.type("hero", form), coin, 10)
		t.ok(size >= 32, s[1] .. ": 2,192,471 at " .. size .. " px")
	end
	t.eq(O.countSeconds(999), 0.6); t.eq(O.countSeconds(1000), 1.2); t.eq(O.countSeconds(2192471), 1.2)
end)

t.test("a popup that asks for its body gets it, and one that does not is unchanged", function()
	local info = Layout.compute(1280, 720, false, nil)
	local plain = Kit7.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, true)
	local asked = Kit7.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, true, 400)
	t.eq(plain.h, math.max(math.floor(info.viewH * T7.popupCoverage.desktop.h / T7.grid) * T7.grid, Kit7.POPUP_MIN.h))
	local got = Kit7.bands(asked, false, false, 0).contentH
	t.ok(got >= 400 and got < 400 + T7.grid, "body " .. got)
	t.eq(asked.w, plain.w)
	-- asking for more than the screen has is capped to the screen
	local huge = Kit7.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, true, 5000)
	t.ok(huge.y + huge.h + Kit7.shellUnder(info.form) <= info.viewH + 0.01)
end)

return t.finish()
