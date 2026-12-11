--!strict
-- QA 11 Dec fixes: no UIGradient straight on a CanvasGroup face that holds text, toast pause owners, Skip placement,
-- Daily label fit, glow ring scale, side-button hit test, rich banner faces.
local fs = require("@lune/fs")
local t = require("./lib/t")
local SkipPlace = require("../src/Client/UI/SkipPlace")
local ToastQueue = require("../src/Client/UI/ToastQueue")
local PanelModels = require("../src/Client/UI/PanelModels")
local TierStyle = require("../src/Client/UI/TierStyle")
local Theme = require("../src/Client/UI/Theme")

local function files(dir: string, out: { string }): { string }
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			files(path, out)
		elseif string.match(name, "%.luau$") then
			table.insert(out, path)
		end
	end
	return out
end

t.test("no UIGradient is created directly on a CanvasGroup face", function()
	local bad: { string } = {}
	for _, path in files("src/Client/UI", {}) do
		local src = fs.readFile(path)
		local canvas: { [string]: boolean } = {}
		for name in string.gmatch(src, "local ([%w_]+) = Ui%.make%(\"CanvasGroup\"") do
			canvas[name] = true
		end
		-- Ui.surface({ ... canvas = true ... }) returns holder, face
		for a, b, call in string.gmatch(src, "([%w_]+), ([%w_]+) = Ui%.surface%((.-)%}, ") do
			if string.find(call, "canvas = true", 1, true) then
				canvas[b] = true
				canvas[a] = nil
			end
		end
		for _, b in { string.match(src, "[%w_]+, ([%w_]+) = [%w_]+, [%w_]+ :: CanvasGroup") } do
			canvas[b] = true
		end
		for _, f in { string.match(src, "[%w_]+, [%w_]+ = [%w_]+, ([%w_]+) :: CanvasGroup") } do
			canvas[f] = true
		end
		local n = 0
		for line in string.gmatch(src .. "\n", "(.-)\n") do
			n += 1
			for name in canvas do
				if string.find(line, "Ui.gradient(" .. name .. ",", 1, true) or string.find(line, "Ui.gradientFor(" .. name .. ",", 1, true)
					or string.find(line, "Ui.textGradient(" .. name .. ",", 1, true)
					or (string.find(line, "\"UIGradient\"", 1, true) and string.find(line, "}, " .. name .. ")", 1, true)) then
					table.insert(bad, path .. ":" .. n .. " (" .. name .. ")")
				end
			end
		end
	end
	t.eq(#bad, 0, table.concat(bad, "; "))
end)

t.test("UiKit puts a canvas face gradient on the FillBg frame", function()
	local src = fs.readFile("src/Client/UI/UiKit.luau")
	t.ok(string.find(src, "Ui.gradientFor(gradHost,", 1, true) ~= nil)
	t.ok(string.find(src, "Ui.gradientFor(face, fill.key)", 1, true) == nil)
end)

t.test("toasts stay paused until every owner lets go", function()
	local p = ToastQueue.newPause()
	t.eq(ToastQueue.setPause(p, "cinematic", true), true)
	t.eq(ToastQueue.setPause(p, "rebirth", true), false)
	t.eq(ToastQueue.setPause(p, "cinematic", false), false)
	t.ok(ToastQueue.isPaused(p))
	t.eq(ToastQueue.setPause(p, "rebirth", false), true)
	t.ok(not ToastQueue.isPaused(p))
end)

t.test("rows kept through a pause keep their remaining time", function()
	local q = ToastQueue.new(3)
	local it = ToastQueue.push(q, "k", "x", "good", 10, 3)
	ToastQueue.shift(q, 5)
	t.eq(it.expires, 18)
	t.eq(#ToastQueue.update(q, 17), 0)
	t.eq(#ToastQueue.update(q, 18), 1)
end)

t.test("Skip never overlaps the card, on phone, tablet and desktop sizes", function()
	local sizes = { { 390, 844, 330, 328 }, { 844, 390, 330, 328 }, { 1024, 768, 379, 328 }, { 1482, 655, 379, 328 } }
	for _, s in sizes do
		local view = { w = s[1], h = s[2] }
		local card = { x = view.w / 2 - s[3] / 2, y = 0.70 * view.h - s[4] / 2, w = s[3], h = s[4] }
		local safe = { top = 60, bottom = 40, left = 8, right = 8 }
		local _, r = SkipPlace.pick(view, { w = 150, h = 56 }, safe, card, nil)
		local overlapX = math.min(r.x + r.w, card.x + card.w) > math.max(r.x, card.x)
		local overlapY = math.min(r.y + r.h, card.y + card.h) > math.max(r.y, card.y)
		t.ok(not (overlapX and overlapY), "overlap at " .. s[1] .. "x" .. s[2])
		t.ok(r.x >= safe.left and r.x + r.w <= view.w - safe.right and r.y >= safe.top - 1 and r.y + r.h <= view.h - safe.bottom + 1, "inside safe area")
	end
end)

t.test("Skip keeps its corner while it stays clear", function()
	local view, safe = { w = 1482, h = 655 }, { top = 60, bottom = 40, left = 8, right = 8 }
	local spot = SkipPlace.pick(view, { w = 150, h = 56 }, safe, nil, "bottomLeft")
	t.eq(spot, "bottomLeft")
end)

t.test("Daily reward text fits on one line or reflows, never below 9", function()
	for _, txt in { "10m", "30m", "Candy", "Meadow", "Prism", "1.2K", "10 min", "Golden Pod" } do
		local f = PanelModels.dailyAmountFit(txt, 52, 20, 11)
		t.ok(f.size >= 9 and f.size <= 20, txt)
		t.ok(#f.lines >= 1 and #f.lines <= 2, txt)
		if #f.lines == 1 and f.size >= 11 then
			t.ok(#txt * PanelModels.DAILY_GLYPH * f.size <= 52, txt .. " one line")
		end
	end
	t.eq(#PanelModels.dailyAmountFit("Golden Pod", 52, 20, 14).lines, 2)
end)

t.test("glow ring stays inside the gap", function()
	local k = PanelModels.ringScale(68, 10, 6, 1.06)
	t.ok(k >= 1.02 and k <= 1.4)
	t.ok(68 * k * 1.06 + 12 <= 68 + 2 * 10 + 4, "ring plus stroke inside the list gap")
end)

t.test("side button hit test", function()
	local rects = { { id = "daily", x = 100, y = 100, w = 60, h = 60 }, { id = "shop", x = 100, y = 170, w = 60, h = 60 } }
	t.eq(PanelModels.hitButton({ { x = 120, y = 120 } }, rects), "daily")
	t.eq(PanelModels.hitButton({ { x = 0, y = 0 }, { x = 120, y = 190 } }, rects), "shop")
	t.eq(PanelModels.hitButton({ { x = 0, y = 0 } }, rects), nil)
end)

t.test("tap points are in the rect space: mouse location loses the 58 px inset (QA retest 2 issue 1)", function()
	-- Index centre in rect space is (35,106); the mouse location reports 35,164; buttons are 64.7 px apart
	local rects = { { id = "index", x = 5, y = 80, w = 60, h = 60 }, { id = "shop", x = 5, y = 145, w = 60, h = 60 } }
	local inset = { x = 0, y = 58 }
	local viaMouse = PanelModels.tapPoints(nil, { x = 35, y = 164 }, inset)
	t.eq(PanelModels.hitButton(viaMouse, rects), "index")
	local viaInput = PanelModels.tapPoints({ x = 35, y = 106 }, { x = 35, y = 164 }, inset)
	t.eq(#viaInput, 1)
	t.eq(PanelModels.hitButton(viaInput, rects), "index")
	-- the raw mouse point (the old bug) would have landed on shop
	t.eq(PanelModels.hitButton({ { x = 35, y = 164 } }, rects), "shop")
end)

t.test("tier title stays readable even under a 30 percent aurora wash (QA retest 2 issue 3)", function()
	for _, id in { "Mythic", "Secret", "Legendary" } do
		local row = (Theme.rarity :: any)[id]
		local plate = TierStyle.washedPlate(row, 0x6331CE, 0.3)
		for _, stop in TierStyle.textStops(row) do
			t.ok(TierStyle.contrast(stop[2], plate) >= 4.5, id .. " stop " .. string.format("%06X", stop[2]))
		end
	end
	local src = fs.readFile("src/Client/UI/Cinematics.luau")
	t.ok(string.find(src, "TITLE_Z = FLASH_Z + 1", 1, true) ~= nil, "title is drawn above the flash")
end)

t.test("toast rows hide their shadow with the face", function()
	local src = fs.readFile("src/Client/UI/Toasts.luau")
	t.ok(string.find(src, "shadows", 1, true) ~= nil and string.find(src, "BackgroundTransparency", 1, true) ~= nil)
end)

t.test("rarity banner faces carry white text at 4.5:1 and are rich, not near black", function()
	for _, id in { "Rare", "Epic", "Legendary", "Mythic", "Secret" } do
		local top, bottom = TierStyle.bannerFace((Theme.rarity :: any)[id])
		t.ok(TierStyle.contrast(0xFFFFFF, top) >= 4.5, id .. " top")
		t.ok(TierStyle.contrast(0xFFFFFF, bottom) >= 4.5, id .. " bottom")
		t.ok(TierStyle.contrast(0xFFFFFF, top) >= 5, id .. " top margin for pixel measurement")
	end
	local _, mb = TierStyle.bannerFace((Theme.rarity :: any).Mythic)
	t.ok(TierStyle.luminance(mb) > 0.1, "Mythic stays pink")
	local st = TierStyle.bannerFace((Theme.rarity :: any).Secret)
	t.ok(TierStyle.luminance(st) > 0.03, "Secret is violet, not black")
end)

return t.finish()
