--!strict
-- live1: on Cameron's phone the goal card and quest tracker sat under Roblox's top bar and ran off the left edge, and
-- the "0 / 1" counters clipped. Model the HUD gui inside CoreUISafeInsets (top bar about 58 px, plus the device's
-- left/right/bottom safe insets) and assert the left stack and the counters sit fully inside.
local t = require("./lib/t")
local Layout = require("../src/Client/UI/Layout")

-- { name, screenW, screenH, touch, top, left, right, bottom }
local devices = {
	{ "iPhone 14", 844, 390, true, 58, 47, 47, 21 },
	{ "iPad", 1366, 1024, true, 58, 0, 0, 20 },
	{ "PC 1080p", 1920, 1080, false, 58, 0, 0, 0 },
}

for _, d in devices do
	local name, sw, sh, touch, top, left, right, bottom = d[1], d[2], d[3], d[4], d[5], d[6], d[7], d[8]
	t.test(name .. ": left stack and quest counters inside the safe area", function()
		local gw, gh = sw - left - right, sh - top - bottom
		local info = Layout.compute(gw, gh, touch, nil)
		local hud = Layout.hud(info, 6, { quest = true, utility = 5, players = false })
		local s = info.scale
		local function inside(label: string, r: { x: number, y: number, w: number, h: number })
			if r.w <= 0 or r.h <= 0 then
				return
			end
			local x0, y0 = left + r.x * s, top + r.y * s
			local x1, y1 = x0 + r.w * s, y0 + r.h * s
			t.ok(x0 >= left + 12 - 0.01, string.format("%s %s left %.1f < safe+12 (%d)", name, label, x0, left + 12))
			t.ok(y0 >= top, string.format("%s %s top %.1f under the top bar (%d)", name, label, y0, top))
			t.ok(x1 <= sw - right, string.format("%s %s right %.1f past %d", name, label, x1, sw - right))
			t.ok(y1 <= sh - bottom, string.format("%s %s bottom %.1f past %d", name, label, y1, sh - bottom))
		end
		inside("goal", hud.goal)
		if hud.quest.h > 0 then
			-- widest case: a long quest line pushes the tracker to its cap
			local qw = Layout.questWidthFor(info, hud.quest.x, hud.quest.w, 2000)
			inside("quest", { x = hud.quest.x, y = hud.quest.y, w = qw, h = hud.quest.h })
			-- the counter column fits inside the row (24 padding, 24+ icon, 8 gap, 6 gap, at least 40 for text)
			for _, labelSize in { 12, 16, 20 } do
				local cw = Layout.questCounterW(labelSize)
				t.ok(cw >= labelSize * 0.62 * 7, name .. " counter column fits 7 glyphs")
				t.ok(hud.quest.w - 24 - 32 - 6 - cw >= 40, string.format("%s counter %d leaves room for text in %.0f", name, cw, hud.quest.w))
			end
		end
	end)
end

t.test("quest width fits content, never under its column, capped", function()
	local info = Layout.compute(1920 - 0, 1080 - 58, false, nil)
	t.eq(Layout.questWidthFor(info, 12, 250, 100), 250)
	t.eq(Layout.questWidthFor(info, 12, 250, 300), 300)
	t.eq(Layout.questWidthFor(info, 12, 250, 5000), 350)
end)

t.test("guard insets push a non-inset gui under the top bar", function()
	t.eq(Layout.guardInsets(0, 58, 58, 0), nil)
	local g = Layout.guardInsets(0, 0, 58, 0) :: any
	t.eq(g.top, 58)
	local info = Layout.compute(844, 390, true, g)
	t.ok(info.margin.top * info.scale >= 58)
end)

return t.finish()
