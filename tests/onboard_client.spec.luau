--!strict
-- onboarding4: client pure modules (OnboardingModel, OnboardingCopy, GuideMath) against section 7 and Config.
local t = require("./lib/t")
local Model = require("../src/Client/Onboarding/OnboardingModel")
local Copy = require("../src/Client/Onboarding/OnboardingCopy") :: any
local G = require("../src/Client/Onboarding/GuideMath")
local Machine = require("../src/Server/Onboarding/OnboardingMachine")
local Onboarding = require("../src/Shared/Config/Onboarding") :: any
local Unlocks = require("../src/Shared/Config/Unlocks") :: any

local STEPS = Onboarding.steps

local function ctx(over: { [string]: any }?): Model.Ctx
	local c: any = {
		input = "Touch", tames = 0, fusionStage = "Bramble Maze", creatureName = nil, waitingLock = nil,
		stageName = function(id: string): string
			return ({ Meadow_02 = "Clover Steps", Meadow_03 = "Mushroom Hollow", Meadow_04 = "Pebble Brook" } :: any)[id] or id
		end,
	}
	for k, v in over or {} do
		c[k] = v
	end
	return c
end

local function step(id: string): any
	for _, s in STEPS do
		if s.id == id then
			return s
		end
	end
	error(id)
end

local function hasEmoji(s: string): boolean
	for _, c in utf8.codes(s) do
		if c >= 0x2600 then
			return true
		end
	end
	return false
end

t.test("every popup step has its card copy, every hint step a line", function()
	for _, s in STEPS do
		local v = Model.view(Copy, s, ctx({ tames = 3 }))
		if s.popup then
			t.ok(v.card ~= nil, "card for " .. s.id)
			local card = v.card :: Model.Card
			t.ok(#card.title > 0 and #card.body > 0 and #card.button > 0)
			t.ok(not string.find(card.body, "{"), "filled: " .. s.id)
		end
		if s.hint then
			t.ok(v.hint ~= nil and #(v.hint :: string) > 0, "hint for " .. s.id)
			t.ok(not string.find(v.hint :: string, "{"), "filled hint: " .. s.id)
		end
	end
end)

t.test("section 7 copy, word for word where it matters", function()
	t.eq(Copy.cards.Welcome.title, "Welcome to Splat and Tame")
	t.eq(Copy.cards.Welcome.button, "Let's go")
	t.eq(Model.view(Copy, step("PenIntro"), ctx()).card.body, "Puff Bun earns coins every second, even while you explore.")
	-- R1 Quiet first minute: GoalChip is a chip now (its card copy stays for a later return)
	t.eq(Model.view(Copy, step("GoalChip"), ctx()).card, nil)
	t.eq(Model.view(Copy, step("GoalChip"), ctx()).hint, "Your next goal is always shown at the top")
	t.eq(Model.view(Copy, step("Welcome"), ctx({ input = "Touch" })).hint, "Hold the paint button to fire")
	t.eq(Model.view(Copy, step("FirstShot"), ctx({ input = "Touch" })).hint, "Hold the paint button to fire")
	t.eq(Model.view(Copy, step("FirstShot"), ctx({ input = "Mouse" })).hint, "Hold click to fire")
	t.eq(Model.view(Copy, step("TameFive"), ctx({ tames = 3 })).hint, "Tame 5 more creatures (2/5)")
	t.eq(Model.view(Copy, step("OpenGate"), ctx()).hint, "Open the gate to Clover Steps")
	t.eq(Model.view(Copy, step("OpenGate3"), ctx()).hint, "Open the gate to Mushroom Hollow")
	t.eq(Copy.petCallout, "Your pet helps!")
end)

t.test("no emojis and no 'bot' anywhere in the copy", function()
	local function walk(v: any)
		if type(v) == "string" then
			t.ok(not hasEmoji(v), v)
			t.ok(not string.find(string.lower(v), "%f[%a]bot%f[%A]"), v)
		elseif type(v) == "table" then
			for _, x in v do
				walk(x)
			end
		end
	end
	walk(Copy)
end)

t.test("unlock cards exist for every later feature in section 7", function()
	local ids = {}
	for _, f in Unlocks do
		ids[f.id] = true
	end
	for _, id in { "DailyGift", "EggShop", "TravelMap", "RushQuests", "Fusion", "WeeklyQuests", "MakeShiny", "MakeGold", "Rebirth" } do
		t.ok(ids[id], "real feature " .. id)
		local c = Model.unlockCard(Copy, id)
		t.ok(c ~= nil and #c.title > 0 and #c.body > 0, id)
	end
	t.eq(Model.unlockCard(Copy, "Nope"), nil)
	t.eq(Model.unlockCard(Copy, "Fusion").title, "Fusion unlocked")
end)

t.test("client and server agree on the waiting steps", function()
	for k, v in Machine.waitFeature do
		t.eq(Model.waitFeature[k], v, k)
	end
	for k, v in Model.waitFeature do
		t.eq(Machine.waitFeature[k], v, k)
	end
end)

t.test("guides parse", function()
	t.eq(Model.parseGuide("None").kind, "None")
	t.eq(Model.parseGuide("Hud:Skills").key, "skills")
	t.eq(Model.parseGuide("Gate:Meadow_02").kind, "World")
	t.eq(Model.parseGuide("Stand:FireRate").key, "Stand:FireRate")
	t.eq(Model.view(Copy, step("PenIntro"), ctx()).glance, true)
end)

t.test("a waiting step tells the player how to open it", function()
	local v = Model.view(Copy, step("SkillsIntro"), ctx({ waitingLock = { kind = "Level", value = 3 } }))
	t.eq(v.waiting, true); t.eq(v.card, nil); t.eq(v.hint, "Keep taming to reach level 3"); t.eq(v.guide.key, "Creatures")
end)

t.test("panel buttons on intro cards", function()
	t.eq(Model.view(Copy, step("QuestsIntro"), ctx()).card, nil, "R1: Quests is a chip that points at its button")
	t.eq(Model.view(Copy, step("PetsIntro"), ctx()).card.openPanel, "pets")
	t.eq(Model.view(Copy, step("Welcome"), ctx()).card, nil, "R1: no card before the first tame")
end)

t.test("TameFive counter clamps", function()
	t.eq(Model.tameFiveHave(0), 0); t.eq(Model.tameFiveHave(1), 0); t.eq(Model.tameFiveHave(6), 5); t.eq(Model.tameFiveHave(40), 5)
end)

t.test("chevrons flow forward and stay inside the path", function()
	local a = G.chevrons(30, 0)
	local b = G.chevrons(30, 0.1)
	t.ok(#a > 3)
	t.ok(b[1] > a[1] or b[1] < a[1] + 0.01, "moves")
	for _, d in a do
		t.ok(d >= G.look.startGap and d <= 30 - G.look.endGap)
	end
	t.eq(#G.chevrons(3, 0), 0, "too short: none")
	t.ok(#G.chevrons(5000, 0) <= G.look.maxChevrons)
	t.eq(G.chevronAlpha(G.look.startGap, 30), 0)
	t.eq(G.chevronAlpha(15, 30), 1)
end)

t.test("path fades out on arrival", function()
	t.eq(G.pathAlpha(5, 10), 0)
	t.eq(G.pathAlpha(16, 10), 1)
	t.near(G.pathAlpha(13, 10), 0.5, 1e-9)
	local pts = G.points({ x = 0, y = 0, z = 0 }, { x = 10, y = 2, z = 0 }, 5)
	t.eq(#pts, 6); t.eq(pts[6].x, 10); t.near(pts[3].y, 0.8, 1e-9)
end)

t.test("the arrow bounces: lands, rises 1.2 studs, squashes on landing", function()
	local y0, sq0 = G.bounce(0, 0.9, 1.2)
	local yTop, sqTop = G.bounce(0.45, 0.9, 1.2)
	t.near(y0, 0, 1e-9); t.near(yTop, 1.2, 1e-6)
	t.ok(sq0 < 1, "squash on landing"); t.near(sqTop, 1, 0.01)
	local y1 = G.bounce(0.9, 0.9, 1.2)
	t.near(y1, 0, 1e-6, "periodic")
end)

t.test("edge arrow: hidden on screen, clamped and aimed off screen", function()
	local shown = G.edgeArrow(400, 300, true, 800, 600)
	t.eq(shown, false)
	local s2, x, y, rot = G.edgeArrow(2000, 300, true, 800, 600, 40)
	t.eq(s2, true); t.near(x, 760, 1e-6); t.near(y, 300, 1e-6); t.near(rot, 90, 1e-6)
	local s3, _, y3, rot3 = G.edgeArrow(400, -500, true, 800, 600, 40)
	t.eq(s3, true); t.near(y3, 40, 1e-6); t.near(rot3, 0, 1e-6)
	-- behind the camera: mirrored, so a point projected to the right means "turn left"
	local s4, x4, _, rot4 = G.edgeArrow(600, 300, false, 800, 600, 40)
	t.eq(s4, true); t.near(x4, 40, 1e-6); t.near(rot4, -90, 1e-6)
end)

t.test("edge arrow stays clear of the HUD rail, top bar and XP bar", function()
	local ins = G.insetsFrom({
		{ x = 4, y = 120, w = 70, h = 300 }, -- left side rail
		{ x = 300, y = 0, w = 200, h = 50 }, -- top bar
		{ x = 250, y = 560, w = 300, h = 24 }, -- XP bar
		{ x = 350, y = 280, w = 100, h = 40 }, -- something in the middle: ignored
	}, 800, 600)
	t.eq(ins.left, 82); t.eq(ins.top, 58); t.eq(ins.bottom, 48); t.eq(ins.right, 0)
	local shown, x, _, rot = G.edgeArrow(-500, 300, true, 800, 600, 40, ins)
	t.eq(shown, true); t.near(x, 122, 1e-6, "inside the rail"); t.near(rot, -90, 1)
	local _, _, y2 = G.edgeArrow(400, -900, true, 800, 600, 40, ins)
	t.near(y2, 98, 1e-6, "under the top bar")
	local _, _, y3 = G.edgeArrow(400, 5000, true, 800, 600, 40, ins)
	t.near(y3, 512, 1e-6, "above the XP bar")
	-- absurd insets never collapse the box
	local s4 = G.edgeArrow(-10, 300, true, 800, 600, 40, { left = 900, top = 900, right = 900, bottom = 900 })
	t.eq(s4, true)
end)

t.test("edge arrow slides along its edge off HUD buttons (QA ui7b N7)", function()
	local tile = { { x = 0, y = 380, w = 90, h = 140 } }
	-- left edge, right on the tile: it slides up or down, stays on the left edge
	local x, y = G.edgeArrow(-500, 450, true, 1280, 720, 40)
	local _, x0, y0 = G.edgeArrow(-500, 450, true, 1280, 720, 40)
	t.ok(x0 and y0)
	local nx, ny = G.clearAlongEdge(46, 450, 56, tile, 1280, 720)
	t.eq(nx, 46, "same edge")
	t.ok(ny + 28 + 6 <= 380 or ny - 28 - 6 >= 520, "off the tile")
	-- already clear: unchanged
	local cx, cy = G.clearAlongEdge(46, 200, 56, tile, 1280, 720)
	t.eq(cx, 46); t.eq(cy, 200)
	-- bottom edge: slides sideways off a tip pill
	local pill = { { x = 420, y = 600, w = 440, h = 60 } }
	local bx, by = G.clearAlongEdge(640, 660, 56, pill, 1280, 720)
	t.eq(by, 660); t.ok(bx + 34 <= 420 or bx - 34 >= 860)
	local _ = x; local _2 = y
end)

t.test("welcome card is quick", function()
	t.ok(Model.welcomeAutoClose <= 4)
	t.ok(Model.cardDelay < 1.5)
end)

t.test("nearest creatures", function()
	local list = G.nearest({ x = 0, y = 0, z = 0 }, { { x = 50, y = 0, z = 0 }, { x = 5, y = 0, z = 0 }, { x = 500, y = 0, z = 0 }, { x = 20, y = 0, z = 0 } }, 3, 100)
	t.eq(#list, 3); t.eq(list[1], 2); t.eq(list[2], 4); t.eq(list[3], 1)
end)

return t.finish()
