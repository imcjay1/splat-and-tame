--!strict
-- approach11 (Cameron 21 Dec, iPad screenshot tablet_1847):
--   1 one compact LandmarkLabel per landmark: fades in from 30 studs, full at 12, nearest 3 only, small on phone, iPad
--     and PC, never over a HUD plate; the big "Pod Shop" pill and the 260-stud altar signs are gone
--   2 walk-up panels (pod shop, altars, stands) never flicker: WalkUp opens once per approach with jittering distances
local t = require("./lib/t")
local fs = require("@lune/fs")
local Mock = require("./lib/rbxmock") :: any

local WalkUp = require("../src/Client/UI/WalkUp") :: any
local LM = require("../src/Client/UI/LandmarkModel") :: any

local function has(src: string, needle: string): boolean
	return string.find(src, needle, 1, true) ~= nil
end

------------------------------------------------------------------------ WalkUp: the flicker
-- Simulate a walk: a list of distances, one per 0.1 s tick. Returns the actions.
local function walk(dists: { number }, r: number, opts: { closeAt: number?, touchAt: { number }? }?): { any }
	local s = WalkUp.new()
	local out = {}
	local showing = false
	for i, d in dists do
		local now = i * 0.1
		if opts and opts.touchAt and table.find(opts.touchAt, i) then
			WalkUp.touch(s, now)
		end
		if opts and opts.closeAt == i then
			showing = false -- the player pressed X
		end
		local a = WalkUp.step(s, now, { shop = { d = d, r = r } }, showing or s.current == nil, false)
		if a then
			table.insert(out, a.kind)
			showing = a.kind ~= "close"
		end
	end
	return out
end

local function count(list: { any }, kind: string): number
	local n = 0
	for _, k in list do
		if k == kind then
			n += 1
		end
	end
	return n
end

t.test("WalkUp: standing on the edge of the reach with jitter opens once and never closes", function()
	local d = {}
	for i = 1, 30 do
		d[i] = 20 - i * 0.5 -- walk in from 20 to 5
	end
	local seed = 7
	for i = 31, 200 do
		seed = (seed * 1103515245 + 12345) % 2147483648
		d[i] = 12 + (seed / 2147483648 - 0.5) * 3 -- jitter around the 12-stud reach, +-1.5
	end
	local acts = walk(d, 12)
	t.eq(count(acts, "open"), 1, "one open per approach")
	t.eq(count(acts, "close"), 0, "no close while within R + 6")
end)

t.test("WalkUp: a brief step out past R + 6 (under 0.4 s) does not close", function()
	local d = { 8, 8, 8, 19, 19, 19, 8, 8 } -- 0.3 s out
	local acts = walk(d, 12)
	t.eq(#acts, 1, "only the open")
end)

t.test("WalkUp: walking away closes after 0.4 s beyond R + 6, and coming back opens again (one open per approach)", function()
	local d = {}
	for i = 1, 10 do d[i] = 8 end
	for i = 11, 20 do d[i] = 25 end
	for i = 21, 30 do d[i] = 8 end
	local acts = walk(d, 12)
	t.eq(acts[1], "open")
	t.eq(acts[2], "close")
	t.eq(acts[3], "open")
	t.eq(#acts, 3)
end)

t.test("WalkUp: the player's own close is respected until they leave (no re-open, 0.5 s lock)", function()
	local d = {}
	for i = 1, 60 do d[i] = 6 end
	local acts = walk(d, 12, { closeAt = 10 })
	t.eq(count(acts, "open"), 1, "closed with X: stays closed while still standing there")
	-- leave beyond R + 6 and come back: opens again
	for i = 61, 70 do d[i] = 30 end
	for i = 71, 80 do d[i] = 6 end
	acts = walk(d, 12, { closeAt = 10 })
	t.eq(count(acts, "open"), 2, "re-armed after leaving")
end)

t.test("WalkUp: no re-open within 0.5 s of an explicit close, even at another target", function()
	local s = WalkUp.new()
	t.eq(WalkUp.step(s, 0, { a = { d = 5, r = 12 } }, true, false).kind, "open")
	WalkUp.closedByPlayer(s, 1)
	t.eq(WalkUp.step(s, 1.2, { a = { d = 5, r = 12 }, b = { d = 4, r = 12 } }, true, false), nil, "locked for 0.5 s")
	local a = WalkUp.step(s, 1.6, { a = { d = 5, r = 12 }, b = { d = 4, r = 12 } }, true, false)
	t.ok(a and a.kind == "open" and a.key == "b", "b may open after the lock, a stays disarmed")
end)

t.test("WalkUp: tapping the panel keeps it open while drifting out", function()
	local d = {}
	for i = 1, 5 do d[i] = 8 end
	for i = 6, 14 do d[i] = 22 end -- out for 0.9 s, but tapped at tick 5
	local acts = walk(d, 12, { touchAt = { 5 } })
	t.eq(count(acts, "close"), 0, "busy hold")
	for i = 15, 40 do d[i] = 22 end
	acts = walk(d, 12, { touchAt = { 5 } })
	t.eq(count(acts, "close"), 1, "closes once the hold is over")
end)

t.test("WalkUp: walking along a row of stands switches, never blinks closed", function()
	local s = WalkUp.new()
	local acts = {}
	for i = 0, 40 do
		local x = i * 0.5 -- walk 20 studs along a row of stands 8 studs apart, each reach 5
		local targets = {}
		for k = 0, 3 do
			targets["s" .. k] = { d = math.abs(x - k * 8) + 1, r = 5 }
		end
		local a = WalkUp.step(s, i * 0.1, targets, true, false)
		if a then
			table.insert(acts, a.kind)
		end
	end
	t.eq(count(acts, "close"), 0, "no close between neighbours")
	t.ok(count(acts, "switch") >= 2, "switched along the row")
end)

t.test("WalkUp: blocked (another panel or a centre moment) never opens", function()
	local s = WalkUp.new()
	t.eq(WalkUp.step(s, 0, { a = { d = 2, r = 12 } }, true, true), nil)
end)

t.test("source: the PromptShown/PromptHidden loop is gone; stands and altars use WalkUp", function()
	local inter = fs.readFile("src/Client/UI/Interact.luau")
	t.ok(not has(inter, "PromptShown:Connect") and not has(inter, "PromptHidden:Connect"), "no prompt-event auto open")
	t.ok(has(inter, "WalkUp.step"), "Interact runs WalkUp")
	local stands = fs.readFile("src/Client/UI/Stands.luau")
	t.ok(has(stands, "WalkUp.step") and has(stands, "WalkUp.touch"), "Stands runs WalkUp")
	t.ok(not has(stands, "if d <= e.reach and d < nearD"), "no bare edge check")
end)

------------------------------------------------------------------------ LandmarkModel
t.test("LandmarkModel: fades in from 30 studs, full at 12, grows as it comes", function()
	t.eq(LM.alpha(31), 0)
	t.eq(LM.alpha(30), 0)
	t.eq(LM.alpha(12), 1)
	t.eq(LM.alpha(3), 1)
	t.near(LM.alpha(21), 0.5, 1e-9)
	t.ok(LM.scale(0) < LM.scale(1) and LM.scale(1) == 1, "grows to full size")
	t.eq(LM.alpha(0 / 0), 0, "NaN is absent")
end)

t.test("LandmarkModel: at most 2 words", function()
	t.eq(LM.words("Pod Shop"), "Pod Shop")
	t.eq(LM.words("Walk to the Pod Shop"), "Walk to")
	t.eq(LM.words("1.2K"), "1.2K")
end)

local SIZES = { { "phone", 844, 390 }, { "iPad", 1194, 834 }, { "PC", 1920, 1080 } }

t.test("LandmarkModel: small on every screen (<= 17% wide, <= 8.5% tall)", function()
	for _, sz in SIZES do
		local _, vw, vh = sz[1], sz[2], sz[3]
		for _, text in { "Pod Shop", "Top Players", "Free Gift", "12.5M", "" } do
			local s = LM.size(text, vw, vh)
			t.ok(s.w <= vw * 0.17 + 1, sz[1] .. " " .. text .. " width " .. s.w)
			t.ok(s.h <= vh * 0.085 + 1, sz[1] .. " " .. text .. " height " .. s.h)
			t.ok(s.text >= 11, "readable text")
		end
	end
	-- the old pill was 210 x 96 on every screen: on the iPad the new one is less than a third of its area
	local ipad = LM.size("Pod Shop", 1194, 834)
	t.ok(ipad.w * ipad.h < 210 * 96 / 3, "iPad label area " .. ipad.w * ipad.h)
end)

t.test("LandmarkModel: nearest 3 only, hidden and suppressed never show", function()
	local items = {
		{ key = "a", d = 5 }, { key = "b", d = 8 }, { key = "c", d = 11 }, { key = "d", d = 14 },
		{ key = "e", d = 2, hidden = true }, { key = "f", d = 40 },
	}
	local p = LM.pick(items)
	t.ok(p.a and p.b and p.c and not p.d and not p.e and not p.f, "a, b, c")
	local q = LM.pick(items, "a")
	t.ok(q.b and q.c and q.d and not q.a, "suppressed a")
end)

t.test("LandmarkModel: pieces of one landmark share a label", function()
	-- four pod stands 6 studs apart, a leaderboard 60 studs away
	local of, centres = LM.group({
		{ x = 0, y = 2, z = 0 }, { x = 6, y = 3, z = 0 }, { x = 12, y = 2, z = 0 }, { x = 18, y = 2, z = 0 }, { x = 80, y = 2, z = 0 },
	})
	t.eq(#centres, 2, "two labels")
	t.eq(of[1], of[4])
	t.ok(of[5] ~= of[1])
	t.eq(centres[1].y, 3, "sits over the tallest piece")
end)

t.test("LandmarkModel: never over a HUD plate", function()
	t.ok(LM.clearOf({ x = 500, y = 300, w = 100, h = 30 }, { { x = 0, y = 0, w = 400, h = 100 } }, 8))
	t.ok(not LM.clearOf({ x = 390, y = 90, w = 100, h = 30 }, { { x = 0, y = 0, w = 400, h = 100 } }, 8))
end)

------------------------------------------------------------------------ headless render
t.test("LandmarkLabels renders a compact pill whose parts fit inside it (phone, iPad, PC)", function()
	for _, sz in SIZES do
		local env = Mock.new()
		local Labels = env.require("src/Client/UI/LandmarkLabels.luau")
		for _, case in { { "shop", "Pod Shop" }, { "leaderboard", "Top Players" }, { "altar", "1.2K" } } do
			local gui = Labels.renderForTest(case[1], case[2], sz[2], sz[3])
			local w, h = gui.Size.X.Offset, gui.Size.Y.Offset
			local tag = sz[1] .. " " .. case[1]
			t.ok(w <= sz[2] * 0.17 + 1 and h <= sz[3] * 0.085 + 1, tag .. " capped " .. w .. "x" .. h)
			local icon = env.find(gui, "Icon")
			local words = env.find(gui, "Words")
			t.ok(icon ~= nil and words ~= nil, tag .. " icon and words")
			local iw = icon.Size.X.Offset
			t.ok(icon.Position.X.Offset + iw <= words.Position.X.Offset, tag .. " icon left of the words")
			t.ok(iw <= h, tag .. " icon fits the pill height")
			t.eq(words.Text, case[2], tag .. " text")
			t.ok(words.TextSize >= 11, tag .. " text size")
			t.eq(gui.AlwaysOnTop, true)
			t.ok(gui.MaxDistance <= 40, tag .. " only near (was 160 and 260)")
		end
	end
end)

t.test("source: the big Pod Shop pill and the far altar signs are gone", function()
	local shop = fs.readFile("src/Client/UI/PodShopMarker.luau")
	t.ok(not has(shop, "BillboardGui"), "PodShopMarker draws no sign")
	local find = fs.readFile("src/Client/UI/FindThings.luau")
	t.ok(not has(find, "BillboardGui"), "FindThings draws no altar sign")
	t.ok(has(find, "LandmarkLabels.set"), "altar price goes on the landmark label")
	local ui = fs.readFile("src/Client/UI/UI.client.luau")
	t.ok(has(ui, "LandmarkLabels.init()") and has(ui, "LandmarkLabels.setAvoid"), "wired with HUD avoidance")
end)

t.test("every landmark kind has an icon and at most 2 words of copy", function()
	local env = Mock.new()
	local Labels = env.require("src/Client/UI/LandmarkLabels.luau")
	local Copy = env.require("src/Client/UI/Copy.luau")
	local Icons7 = require("../src/Shared/Ui/Icons7") :: any
	for kind, k in Labels.KINDS do
		t.ok(Icons7.ids[k.icon] ~= nil, kind .. " icon " .. k.icon)
		if k.text then
			local s = Copy.landmarks[k.text]
			t.ok(type(s) == "string" and LM.words(s) == s, kind .. " copy <= 2 words")
		end
	end
end)

return t.finish()
