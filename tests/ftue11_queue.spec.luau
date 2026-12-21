--!strict
-- Pass 11 W1: nothing takes the centre of the screen during the wordless tutorial. Every Present item waits (exempt
-- ones too, and nothing is downgraded to a toast), then they are released once the tutorial ends; the pass 9 rules
-- apply after that. The tutorial and the onboarding flow carry no words and no cards.
local t = require("./lib/t")
local FSM = require("../src/Client/UI/FirstSessionModel")
local FG = require("../src/Shared/Logic/FeatureGate")
local Onboarding = require("../src/Shared/Config/Onboarding") :: any
local fs = require("@lune/fs")

t.test("during the tutorial every item waits, with no toast downgrade", function()
	local st = FSM.new(true, 0, false)
	st.tamed = true
	for _, id in { "onboard_PenIntro", "unlock_Quests", "levelUp", "gate:Meadow_02", "reveal:Index", "panel:offline", "offer:x" } do
		local cls = FSM.classify(id)
		local v, w = FSM.decide(st, cls, 30, true)
		t.eq(v, "wait", id .. " waits during the tutorial")
		t.eq(w, math.huge, id .. " waits until the tutorial ends")
	end
	FSM.endTutorial(st, 150)
	t.eq(st.tutorialEndedAt, 150)
	t.eq((FSM.decide(st, FSM.classify("reveal:Index"), 151, false)), "show", "released after the tutorial")
	t.eq((FSM.decide(st, FSM.classify("gate:Meadow_02"), 151, false)), "show")
end)

t.test("an older caller and later sessions keep the pass 9 rules", function()
	local st = FSM.new(false, 0)
	t.eq(st.tutorialDone, true)
	t.eq((FSM.decide(st, "optional", 5, true)), "show")
end)

t.test("the tutorial ends on the configured step, the one that opens stage 2", function()
	local endStep
	for _, s in Onboarding.steps do
		if s.id == Onboarding.tutorialEnd then
			endStep = s
		end
	end
	t.ok(endStep ~= nil, "tutorialEnd is a real step")
	t.eq(endStep.done, "StageUnlocked:Meadow_02")
	t.eq(FG.TUTORIAL_END_STAGE, 2)
	t.ok(endStep.targetMinute <= 3, "about two and a half minutes in")
end)

t.test("no onboarding cards; the done flash and every tutorial bubble are wordless", function()
	for _, s in Onboarding.steps do
		t.eq(s.popup, false, s.id .. " has no card")
	end
	local model = fs.readFile("src/Client/Onboarding/OnboardingModel.luau")
	t.ok(string.find(model, "Model.wordless = true", 1, true) ~= nil, "the model is wordless")
end)

t.test("every Present path is held: the budget hook is installed and toasts pause for the tutorial", function()
	local src = fs.readFile("src/Client/UI/FirstSession.luau")
	t.ok(string.find(src, "Toasts.setPaused(true, \"tutorial\")", 1, true) ~= nil, "toasts pause")
	t.ok(string.find(src, "Toasts.setPaused(false, \"tutorial\")", 1, true) ~= nil, "and resume")
	t.ok(string.find(src, "FirstSessionModel.endTutorial", 1, true) ~= nil, "the queue is released")
	local present = fs.readFile("src/Client/UI/Present.luau")
	t.ok(string.find(present, "budget", 1, true) ~= nil, "Present asks the budget")
end)

return t.finish()
