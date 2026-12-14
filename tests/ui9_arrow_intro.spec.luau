--!strict
-- Owner, 15 Dec (Studio screenshots): no title screen, and a guide arrow that looks like an arrow.
local fs = require("@lune/fs")
local t = require("./lib/t")
local M = require("../src/Client/UI/WorldArrowModel")
local Fade = require("../src/Client/Intro/FadeModel")

------------------------------------------------------------------------ the 3D arrow
t.test("the arrow reads at 60 studs on a phone, and grows no further than its cap", function()
	t.eq(M.scaleFor(5), 1, "life size up close")
	t.ok(M.scaleFor(60) > 2, "about twice the size at 60 studs")
	t.eq(M.scaleFor(500), M.MAX_SCALE)
	-- iPhone 14 landscape: 390 pt tall, a 70 degree vertical field of view
	local px = M.screenPx(60, 70, 390)
	t.ok(px >= 40, string.format("%.0f px tall at 60 studs", px))
	t.ok(M.screenPx(20, 70, 390) >= 40, "and up close")
	t.ok(M.height() >= 4, "a chunky arrow: head and shaft")
	t.eq(#M.headWedges(), 4, "two crossed prisms, so the point reads from every side as it turns")
	t.ok(M.HEAD_W > M.SHAFT_W * 2, "the head is clearly wider than the shaft: an arrow, not a bar")
end)

t.test("bob and spin, and none of either with reduce motion", function()
	local lift0, spin0 = M.motion(0, false)
	local lift1, spin1 = M.motion(1, false)
	t.ok(lift0 >= 0 and lift0 <= M.BOB_STUDS + 1e-9 and lift1 >= 0 and lift1 <= M.BOB_STUDS + 1e-9, "a gentle bob")
	t.ok(math.abs((spin1 - spin0) - M.SPIN_DEG_PER_S) < 1e-6, "a slow turn")
	t.ok(M.SPIN_DEG_PER_S <= 90, "slow")
	local l, s = M.motion(3.3, true)
	t.eq(l, 0); t.eq(s, 0)
	t.eq(M.needsRescale(1, 1.02), false); t.eq(M.needsRescale(1, 1.2), true)
end)

t.test("every world target uses the same 3D arrow; no 2D billboard arrow is left in the world", function()
	for _, path in { "src/Client/Onboarding/GuidePath.luau", "src/Client/UI/Guide.luau", "src/Client/UI/Stands.luau", "src/Client/UI/ChestHint.luau" } do
		local src = fs.readFile(path)
		t.ok(string.find(src, "WorldArrow.new(", 1, true) ~= nil, path .. " uses WorldArrow")
		t.ok(string.find(src, "Paint.arrow(", 1, true) == nil or path == "src/Client/Onboarding/GuidePath.luau", path .. " has no 2D billboard arrow")
	end
	-- GuidePath keeps Paint.arrow only for the screen-edge arrow (a HUD element, not a world marker)
	local gp = fs.readFile("src/Client/Onboarding/GuidePath.luau")
	local _, n = string.gsub(gp, "Paint%.arrow%(", "")
	t.eq(n, 1, "only the edge arrow")
	local wa = fs.readFile("src/Client/UI/WorldArrow.luau")
	t.ok(string.find(wa, "WedgePart", 1, true) ~= nil, "built from wedges")
	t.ok(string.find(wa, "Motion.isReduced()", 1, true) ~= nil, "respects reduce motion")
	t.ok(string.find(wa, "OutlineColor = rgb(Theme7.colours.ink)", 1, true) ~= nil, "ink outline")
	t.ok(string.find(wa, "Theme7.ramp(\"gold\")", 1, true) ~= nil, "brand gold")
	-- the 2D arrow's head is a triangle now, not a diamond
	local paint = fs.readFile("src/Client/Onboarding/Paint.luau")
	t.ok(string.find(paint, "CanvasGroup", 1, true) ~= nil and string.find(paint, "TopLine", 1, true) ~= nil, "Paint.arrow: a clipped triangle head")
end)

------------------------------------------------------------------------ no title screen
t.test("the join cover lifts on data, character and plot, never after 10 s", function()
	t.eq(Fade.ready({ dataReady = true, character = true, plot = true, elapsed = 0.5 }), true)
	t.eq(Fade.ready({ dataReady = true, character = true, plot = false, elapsed = 3 }), false)
	t.eq(Fade.ready({ dataReady = false, character = false, plot = false, elapsed = Fade.MAX_WAIT }), true, "never holds anyone")
	t.ok(Fade.MAX_WAIT <= 10)
	t.ok(Fade.fadeSeconds(false) <= 0.5 and Fade.fadeSeconds(true) < Fade.fadeSeconds(false))
end)

t.test("no title screen, no Click to play, no studio intro; everything that waited still hands over", function()
	local list = {}
	for _, n in fs.readDir("src/Client/Intro") do
		table.insert(list, n)
	end
	table.sort(list)
	t.eq(table.concat(list, ","), "FadeModel.luau,Intro.client.luau,IntroSignal.luau")
	local function walk(dir: string, out: { string })
		for _, n in fs.readDir(dir) do
			local path = dir .. "/" .. n
			if fs.isDir(path) then
				walk(path, out)
			elseif string.sub(n, -5) == ".luau" then
				table.insert(out, path)
			end
		end
	end
	local files: { string } = {}
	walk("src", files)
	for _, path in files do
		local src = fs.readFile(path)
		for _, gone in { "Click to play", "Tap to play", "IntroCopy", "IntroView", "IntroRun", "KaizenIntro", "TitleDismissed" } do
			if string.find(src, gone, 1, true) and not (path == "src/Client/Intro/Intro.client.luau" or path == "src/Client/Intro/FadeModel.luau") then
				t.ok(false, path .. " still mentions " .. gone)
			end
		end
	end
	local cover = fs.readFile("src/Client/Intro/Intro.client.luau")
	t.ok(string.find(cover, 'IntroSignal.set("revealing")', 1, true) ~= nil and string.find(cover, 'IntroSignal.set("done")', 1, true) ~= nil, "the hand-off")
	t.ok(string.find(cover, "RemoveDefaultLoadingScreen", 1, true) ~= nil)
	-- the HUD entrance and music, Welcome back, and the onboarding Director all still wait on the hand-off
	t.ok(string.find(fs.readFile("src/Client/UI/UI.client.luau"), "IntroSignal).waitDone(30)", 1, true) ~= nil, "HUD, music")
	t.ok(string.find(fs.readFile("src/Client/Retention/Retention.client.luau"), "waitDone(30)", 1, true) ~= nil, "Welcome back")
	t.ok(string.find(fs.readFile("src/Client/Onboarding/Director.luau"), "waitDone(30)", 1, true) ~= nil, "onboarding")
end)

return t.finish()
