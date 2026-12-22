--!strict
-- Pass 11 QA1: sentences were still on screen during the wordless tutorial (goal card next-unlock line and reward
-- tail, the gate chip "Next gate: 640", the nest sign "Paint Nest: put a pod here to hatch it" / "Hatching...").
-- Every tutorial-phase surface passes its copy through TutorialText or hides it; these tests render that copy.
local t = require("./lib/t")
local fs = require("@lune/fs")
local TT = require("../src/Client/UI/TutorialText")
local NestModel = require("../src/Client/UI/NestModel")
local Copy = require("../src/Client/UI/Copy") :: any
local RC = require("../src/Client/Retention/RetentionCopy") :: any

local function render(s: string, p: { [string]: any }): string
	return (string.gsub(s, "{(%w+)[^}]*}", function(k)
		return tostring(p[k] or "")
	end))
end

t.test("wordless: numbers and icons pass, words fail", function()
	for _, ok in { "640", "3/5", "1.2K", "x2.5", "3:12", "1:05:00", "120/250", "" } do
		t.ok(TT.wordless(ok), ok)
	end
	for _, bad in { "Next gate: 640", "Gives 191 coins", "Pet slot: 2 stages", "Hatching... 3:12 left", "Paint Nest: put a pod here to hatch it" } do
		t.ok(not TT.wordless(bad), bad)
	end
end)

t.test("every tutorial-phase copy line renders wordless through TutorialText", function()
	local p = { cost = "640", what = "191 coins", n = 2, feature = "Fire Rate", stage = "Clover Steps", time = "3:12", pod = "Meadow Pod" }
	local lines = {
		Copy.stage.nextGate, Copy.stage.gateNeeds, Copy.stage.gateReady, Copy.stage.givesTail, Copy.stage.slotIn,
		RC.nextUnlock.Tames1, RC.nextUnlock.Stage,
		Copy.goals.FirstTame, Copy.goals.Tame3,
		"Clover Steps", "Sunny Meadow",
	}
	for _, s in lines do
		if type(s) == "string" then
			local shown = TT.forTutorial(true, render(s, p))
			t.ok(TT.wordless(shown), "tutorial shows only numbers for: " .. s .. " -> " .. shown)
		end
	end
	t.eq(TT.forTutorial(true, "Next gate: 640"), "640")
	t.eq(TT.forTutorial(false, "Next gate: 640"), "Next gate: 640", "words come back after the tutorial")
end)

t.test("the nest sign is wordless in every state", function()
	local empty = NestModel.glyph({ { index = 1, status = "empty" } :: any })
	t.eq(empty.mode, "empty")
	local g = NestModel.glyph({ { index = 1, status = "growing", eggId = "e", left = 192, progress = 0.68 } :: any })
	t.eq(g.mode, "growing")
	t.eq(g.time, "3:12")
	t.ok(TT.wordless(g.time :: string))
	t.eq(NestModel.clockText(3900), "1:05:00")
	t.eq(NestModel.litDots(0.68, 12), 8)
	t.eq(NestModel.litDots(1, 12), 12)
	t.eq(NestModel.glyph({ { index = 1, status = "ready", eggId = "e" } :: any }).mode, "ready")
	local src = fs.readFile("src/Client/UI/NestSpot.luau")
	t.ok(string.find(src, "NestModel.bubble", 1, true) == nil, "the sign no longer draws the sentence bubble")
	t.ok(string.find(src, "spot.line.Text = glyph.time or \"\"", 1, true) ~= nil, "the line is the clock or nothing")
end)

t.test("the HUD surfaces route through the first-session wordless check (QA3: tutorial through stage 3)", function()
	local hud = fs.readFile("src/Client/UI/Hud.luau")
	t.ok(string.find(hud, 'nextUnlockLine == "" or FeatureGateClient.wordless()', 1, true) ~= nil, "next-unlock line hidden")
	t.ok(string.find(hud, 'goal.id ~= "AllStages" and not FeatureGateClient.wordless()', 1, true) ~= nil, "goal reward tail hidden")
	t.ok(string.find(hud, "local n = numbersOnly(text)", 1, true) ~= nil and string.find(hud, "Copy.goals.GateOpenShort", 1, true) ~= nil, "goal text numbers only, but the gate says what its price is for (22 Dec)")
	local strip = fs.readFile("src/Client/UI/StageStrip.luau")
	t.ok(string.find(strip, "chipText = TutorialText.forTutorial(tutorialNow, chipText)", 1, true) ~= nil, "gate chip numbers only")
	t.ok(string.find(strip, "TutorialText.forTutorial(FeatureGateClient.wordless(), name)", 1, true) ~= nil, "stage title")
	t.ok(string.find(strip, "els.contArrow.Visible = tut", 1, true) ~= nil, "continue is an arrow")
end)

return t.finish()
