--!strict
-- Owner, 15 Dec (Studio screenshots): no title screen, and a guide arrow that looks like an arrow.
local fs = require("@lune/fs")
local t = require("./lib/t")
local M = require("../src/Client/UI/WorldArrowModel")
local Fade = require("../src/Client/Intro/FadeModel")

------------------------------------------------------------------------ the guide arrow (ui9/arrow2)
-- Owner, v140: the 3D crossed-prism arrow read as an "M" and clipped behind the bridge beam. Now one image arrow
-- (ui7 "guide_arrow") on a billboard over the world, and the same image in the HUD and at the screen edge.
t.test("the arrow is sized in pixels: readable at 60 studs on a phone, never huge up close", function()
	-- iPhone 14 landscape: 390 pt tall, a 70 degree vertical field of view
	local far = M.px(60, 70, 390)
	t.ok(far >= 40, string.format("%d px at 60 studs", far))
	t.eq(M.px(500, 70, 390), M.MIN_PX, "a floor far away")
	t.eq(M.px(1, 70, 1080), M.MAX_PX, "a ceiling right next to it, even on a big screen")
	t.ok(M.px(8, 70, 390) >= M.px(30, 70, 390), "grows as the player walks up")
	t.ok(M.px(60, 70, 390, 0.65) < far, "a dim extra marker is a size down")
	t.eq(M.needsResize(60, 61), false); t.eq(M.needsResize(60, 64), true)
	local lay = M.layout(60, 0)
	t.eq(lay.w, 60); t.eq(lay.h, 60 + lay.room); t.ok(lay.room >= 8, "headroom for the bob")
	local withBadge = M.layout(44, 60)
	t.eq(withBadge.w, 60, "a badge wider than the arrow widens the billboard"); t.eq(withBadge.h, 44 + 60 + withBadge.room)
end)

t.test("it bobs, and not with reduce motion", function()
	t.eq(M.bob(0, false), 0, "starts at rest")
	local top = M.bob(M.BOB_SECONDS / 2, false)
	t.ok(math.abs(top - 1) < 1e-9, "the top of the bob half a period later")
	for _, s in { 0.3, 1.1, 2.9 } do
		local b = M.bob(s, false)
		t.ok(b >= 0 and b <= 1, "within the headroom")
		t.eq(M.bob(s, true), 0, "reduce motion: still")
	end
end)

t.test("one arrow language: every world target, the HUD pointer and the edge arrow use the guide_arrow image", function()
	for _, path in { "src/Client/Onboarding/GuidePath.luau", "src/Client/UI/Guide.luau", "src/Client/UI/Stands.luau", "src/Client/UI/ChestHint.luau" } do
		local src = fs.readFile(path)
		t.ok(string.find(src, "WorldArrow.new(", 1, true) ~= nil, path .. " uses WorldArrow")
	end
	local wa = fs.readFile("src/Client/UI/WorldArrow.luau")
	t.ok(string.find(wa, "BillboardGui", 1, true) ~= nil, "a billboard, not parts")
	t.ok(string.find(wa, "WedgePart", 1, true) == nil and string.find(wa, ":ScaleTo(", 1, true) == nil, "no 3D parts left")
	t.ok(string.find(wa, "gui.AlwaysOnTop = true", 1, true) ~= nil, "drawn over beams and trees")
	t.ok(string.find(wa, "Motion.isReduced()", 1, true) ~= nil, "respects reduce motion")
	t.ok(string.find(wa, "Paint.arrow(", 1, true) ~= nil, "the world arrow is Paint.arrow")
	t.ok(string.find(fs.readFile("src/Client/UI/Guide.luau"), "{ ring = true }", 1, true) ~= nil, "a soft ground ring under the goal")
	-- the chest disc rides in the arrow's own billboard, not a second one adorned to arrow parts
	local chest = fs.readFile("src/Client/UI/ChestHint.luau")
	t.ok(string.find(chest, "wa.badge(", 1, true) ~= nil and string.find(chest, "BillboardGui", 1, true) == nil, "chest disc in the badge")
	-- the HUD pointer and the screen-edge arrow draw the same image
	t.ok(string.find(fs.readFile("src/Client/Onboarding/HudPointer.luau"), "Paint.arrow(", 1, true) ~= nil, "HUD pointer")
	local _, n = string.gsub(fs.readFile("src/Client/Onboarding/GuidePath.luau"), "Paint%.arrow%(", "")
	t.eq(n, 1, "the edge arrow")
	local paint = fs.readFile("src/Client/Onboarding/Paint.luau")
	t.ok(string.find(paint, 'Paint.ARROW_ICON = "guide_arrow"', 1, true) ~= nil, "Paint.arrow is the guide_arrow image")
	t.ok(string.find(paint, "function Paint.drawnArrow", 1, true) ~= nil, "with the drawn arrow as its fallback")
end)

t.test("guide_arrow is a real, uploaded Icons7 key in the manifest", function()
	local Icons7 = require("../src/Shared/Ui/Icons7")
	local id = Icons7.ids.guide_arrow
	t.ok(type(id) == "string" and string.match(id, "^rbxassetid://%d+$") ~= nil, "uploaded id")
	t.ok(fs.isFile("assets/ui7/icons/guide_arrow.png"), "the art is in the repo")
	local Assets = require("../src/Client/UI/Assets")
	t.ok(Assets.ui7.guide_arrow ~= nil, "Ui.icon knows the key")
end)

------------------------------------------------------------------------ no title screen
t.test("the join cover lifts on data, character and plot, never after 8 s", function()
	t.eq(Fade.ready({ dataReady = true, character = true, plot = true, elapsed = 0.5 }), true)
	t.eq(Fade.ready({ dataReady = true, character = true, plot = false, elapsed = 3 }), false)
	t.eq(Fade.ready({ dataReady = false, character = false, plot = false, elapsed = Fade.MAX_WAIT }), true, "never holds anyone")
	t.ok(Fade.MAX_WAIT <= 8, "Cameron, 22 Dec: no longer than 8 seconds")
	t.eq(Fade.ready({ dataReady = true, character = true, plot = true, art = false, elapsed = 3 }), false, "waits for the art round the player")
	t.eq(Fade.progress({ dataReady = true, character = true, plot = true, art = true, elapsed = 1 }, 1), 1)
	t.eq(Fade.progress({ dataReady = false, character = false, plot = false, art = false, elapsed = 4 }, 0), 0.5, "the bar never stands still")
	t.ok(Fade.fadeSeconds(false) <= 0.5 and Fade.fadeSeconds(true) < Fade.fadeSeconds(false))
end)

t.test("no title screen, no Click to play (the short splash is tested in ui_splash); everything that waited still hands over", function()
	local list = {}
	for _, n in fs.readDir("src/Client/Intro") do
		table.insert(list, n)
	end
	table.sort(list)
	t.eq(table.concat(list, ","), "FadeModel.luau,Hush.luau,Intro.client.luau,IntroSignal.luau,NearArt.luau,SplashModel.luau,StudioLoader.luau")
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
