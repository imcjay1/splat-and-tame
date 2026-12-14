--!strict
-- ui7 brief 5: Paintbox placement and colour rules for the onboarding coach, cards, unlock cards and world plates
-- (src/Client/Onboarding/PaintLayout) against Theme7 and the HUD zone mock (ui7_mock_hud_zones_*).
local t = require("./lib/t")
local L = require("../src/Client/Onboarding/PaintLayout")
local T = require("../src/Client/UI/Theme7") :: any
local Onboarding = require("../src/Shared/Config/Onboarding") :: any
local Unlocks = require("../src/Shared/Config/Unlocks") :: any
local OCopy = require("../src/Client/Onboarding/OnboardingCopy") :: any

local function readManifest(): { [string]: any }
	local fs = require("@lune/fs")
	local serde = require("@lune/serde")
	return serde.decode("json", fs.readFile("assets/ui7/icons/manifest.json")).icons
end

local PHONE: L.View = { w = 844, h = 390, form = "phone", touch = true, topClear = 14, xpTop = 344 }
local PC: L.View = { w = 1280, h = 720, form = "desktop", touch = false, topClear = 14, xpTop = 668 }

local function inside(r: L.Rect, v: L.View): boolean
	return r.x >= 0 and r.y >= 0 and r.x + r.w <= v.w and r.y + r.h <= v.h
end

t.test("tip bubble: bottom centre, above the XP bar, clear of the touch zones and the top bar", function()
	for _, v in { PHONE, PC } do
		local r = L.tip(v, 900, 52, T.keepOut, 1)
		t.ok(inside(r, v), "on screen")
		t.ok(r.y + r.h <= (v.xpTop :: number) - L.look.gap, "above the XP bar")
		t.ok(r.y >= v.topClear, "under the top bar row")
		t.near(r.x + r.w / 2, v.w / 2, 1, "centred")
		for _, z in L.keepOuts(v, T.keepOut, 1) do
			t.ok(not L.overlap(r, z), "clear of a keep-out")
		end
	end
	-- the width is capped on a phone so the bubble never reaches the stick or jump columns
	local r = L.tip(PHONE, 2000, 52, T.keepOut, 1)
	t.ok(r.x >= T.keepOut.touchStick.w and r.x + r.w <= PHONE.w - T.keepOut.touchJump.w)
end)

t.test("tip bubble never climbs into the top bar on a very short screen", function()
	local short: L.View = { w = 600, h = 120, form = "phone", touch = false, topClear = 14, xpTop = 60 }
	local r = L.tip(short, 300, 52, T.keepOut, 1)
	t.ok(r.y >= short.topClear + L.look.gap)
end)

t.test("callout points at a HUD button from beside it, out of the top bar row", function()
	-- the Skills tile on the phone rail (mock: top-left 3 x 2)
	local skills: L.Rect = { x = 132, y = 66, w = 54, h = 54 }
	local co = L.callout(PHONE, skills, 248, 56, T.keepOut, 1)
	t.eq(co.tail, "left", "to its right, tail pointing back at it")
	t.ok(co.rect.x >= skills.x + skills.w, "beside it, not on it")
	t.ok(co.rect.y >= PHONE.topClear + L.look.gap, "under the top bar row")
	t.ok(not L.overlap(co.rect, skills))
	t.ok(co.tailAt >= 16 and co.tailAt <= co.rect.h - 16)
	-- a button on the right edge: the bubble goes to its left
	local right: L.Rect = { x = 790, y = 100, w = 46, h = 46 } -- the utility row (mock: right, under the gate chip)
	local co2 = L.callout(PHONE, right, 248, 56, T.keepOut, 1)
	t.eq(co2.tail, "right")
	t.ok(inside(co2.rect, PHONE))
	-- a button in the top bar band still gets a bubble under the band
	local high: L.Rect = { x = 400, y = 2, w = 40, h = 10 }
	local co3 = L.callout(PHONE, high, 248, 56, T.keepOut, 1)
	t.ok(co3.rect.y >= PHONE.topClear + L.look.gap)
end)

t.test("cards: popup coverage, grown to fit, never past a panel, under the top bar", function()
	for _, v in { PHONE, PC } do
		local small = L.card(v, 10, T.popupCoverage, T.coverage)
		local pc = T.popupCoverage[v.form]
		t.near(small.w, math.floor(v.w * pc.w), 1)
		t.ok(small.y >= v.topClear)
		local huge = L.card(v, 5000, T.popupCoverage, T.coverage)
		t.ok(huge.h <= v.h * T.coverage[v.form].h + 1, "never larger than a panel")
		t.ok(inside(huge, v))
	end
end)

t.test("every card wears a real feature colour and a real ui7 icon", function()
	local icons = readManifest()
	for id, look in L.stepCards do
		t.ok(T.accent[look.accent] ~= nil, id .. " accent")
		t.ok(icons[look.icon] ~= nil, id .. " icon " .. look.icon)
	end
	for _, s in Onboarding.steps do
		if s.popup then
			t.ok(L.stepCards[s.id] ~= nil, "look for " .. s.id)
		end
	end
	local features = {}
	for _, f in Unlocks do
		features[f.id] = true
	end
	for id, look in L.unlockCards do
		t.ok(features[id], id)
		t.ok(T.accent[look.accent] ~= nil and look.accent ~= "grey", id .. " accent (grey is locked only)")
		t.ok(icons[look.icon] ~= nil, id .. " icon")
		t.ok(OCopy.unlockCards[id] ~= nil, id .. " copy")
	end
	for _, s in Onboarding.steps do
		t.ok(icons[L.hintIcon(s.guide)] ~= nil, "hint icon for " .. s.guide)
	end
	t.ok(icons[L.hintIcon("Hud:Quests", true)] ~= nil)
end)

t.test("world plates: ink plate, gold price, red when short, grey only when locked", function()
	t.eq(L.plate("ready").chip, "gold"); t.eq(L.plate("ready").chipText, "ink")
	t.eq(L.plate("short").chipText, "redOnDark")
	t.eq(L.plate("locked").chip, "grey"); t.eq(L.plate("locked").icon, "lock")
	for _, st in { "ready", "short", "locked", "maxed", "info" } do
		t.eq(L.plate(st :: any).fill, "plate")
		t.ok(L.plate(st :: any).chip ~= "grey" or st == "locked", "grey means locked")
	end
	-- red text on the ink plate passes body contrast
	t.ok(T.passes(L.RED_ON_DARK, T.colours.plate), "red on plate")
	t.ok(T.passes(T.accent.grey.top, T.colours.plate), "object text on plate")
	t.ok(T.passes(T.accent.gold.top, T.colours.plate), "gold line on plate")
	t.ok(T.passes(T.accent.green.top, T.colours.plate), "tick line on plate")
	-- labels on the card colours
	t.eq(L.labelOn(T.accent, "gold"), "ink")
	t.eq(L.labelOn(T.accent, "pink"), "white")
end)

t.test("every unlock has a gate beat: ui7 icon, a line, the feature's colour (QA ui7b N5)", function()
	local icons = readManifest()
	local Model = require("../src/Client/Onboarding/OnboardingModel") :: any
	for _, f in Unlocks do
		local look = L.featureLooks[f.id]
		t.ok(look ~= nil, "look for " .. f.id)
		t.ok(icons[look.icon] ~= nil, f.id .. " icon " .. tostring(look.icon))
		t.ok(T.accent[look.accent] ~= nil and look.accent ~= "grey" and look.accent ~= "blue" or f.id == "Index", f.id .. " has its own colour")
		local c = Model.beatCopy(OCopy, f.id)
		t.ok(c ~= nil and #c.title > 0 and #c.body > 0, f.id .. " line")
	end
	t.eq(L.featureLooks.Pets.accent, "pink"); t.eq(L.featureLooks.OfflineEarnings.accent, "teal")
	-- the later features keep their own card; the rest only ever get the beat
	t.eq(Model.unlockCard(OCopy, "Pets"), nil)
end)

t.test("the tip bubble keeps clear of every HUD button (QA ui7b N7), read at runtime", function()
	-- a PC rail on the left and a bottom utility row: HUD rects as HudRects would report them
	local rail = { { x = 16, y = 420, w = 68, h = 68 }, { x = 92, y = 420, w = 68, h = 68 } }
	local free = L.tip(PC, 420, 52, T.keepOut, 1, rail)
	for _, r in rail do
		t.ok(not L.overlap(free, r), "not on a rail tile")
	end
	-- a button right where the tip would sit: the bubble climbs above it
	local blocker = { { x = 500, y = 600, w = 280, h = 50 } }
	local moved = L.tip(PC, 420, 52, T.keepOut, 1, blocker)
	t.ok(not L.overlap(moved, blocker[1]))
	t.ok(moved.y + moved.h <= 600, "above it")
	t.ok(moved.y >= PC.topClear, "still under the top bar row")
	-- the callout skips HUD rects too, except the button it points at
	local skills = { x = 132, y = 66, w = 54, h = 54 }
	local neighbour = { x = 200, y = 60, w = 54, h = 54 }
	local co = L.callout(PHONE, skills, 248, 56, T.keepOut, 1, { skills, neighbour })
	t.ok(not L.overlap(co.rect, neighbour), "not over the next tile")
	t.ok(not L.overlap(co.rect, skills), "not over its own button")
end)

t.test("a pointing bubble never lies on another rail tile (QA ui7c B1)", function()
	-- the PC rail: 2 x 3 tiles of 68 at the left, under the quest tracker
	local tiles = {}
	for row = 0, 2 do
		for col = 0, 1 do
			table.insert(tiles, { x = 16 + col * 76, y = 300 + row * 76, w = 68, h = 68 })
		end
	end
	for _, target in tiles do
		local co = L.callout(PC, target, 300, 56, T.keepOut, 1, tiles)
		for _, other in tiles do
			t.ok(not L.overlap(co.rect, other), "bubble clear of every tile")
		end
	end
end)

t.test("the gate prompt hangs about 4 studs above the barrier base (QA ui7c B2)", function()
	t.eq(L.promptLift(20), 4 - 10, "20-stud barrier: 6 studs below its centre")
	t.eq(L.promptLift(6), 0, "a short barrier: its centre")
	t.ok(L.promptLift(20) + 10 <= 5, "below eye height at the gate")
end)

t.test("unlock and coach copy", function()
	t.eq(OCopy.showMe, "Show me")
	t.eq(OCopy.unlockButton, "Got it")
end)

return t.finish()
