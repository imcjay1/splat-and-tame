--!strict
-- Pass 11 QA3 (Studio p11d): sentences were still on screen in the first ten minutes, after the tutorial ended:
-- "Caught one before? You keep a copy. Copies power up pets later.", "Stamp earned: Burrow Green", "Claim your
-- milestone / Paint Power unlocks at C...", "Continue / Cross the bridge", "Gives 191 coins", "Pet slot: 2 stages".
-- The first-session phase (FeatureGate.earlyPhase: tutorial through stage 3) is icons and numbers, at most two
-- words, no sentence punctuation (UI/EarlyCopy). These tests scan every string the early producers can reach.
local t = require("./lib/t")
local fs = require("@lune/fs")
local EC = require("../src/Client/UI/EarlyCopy") :: any
local TT = require("../src/Client/UI/TutorialText") :: any
local FG = require("../src/Shared/Logic/FeatureGate") :: any
local SM = require("../src/Client/UI/UnlockSummaryModel") :: any
local Copy = require("../src/Client/UI/Copy") :: any
local RC = require("../src/Client/Retention/RetentionCopy") :: any

local P = {
	capacity = 8, window = 3, island = "Puffmeadow", stage = "Burrow Green", count = 4, total = 4, points = 2, coins = 191,
	cost = "640", what = "191 coins", n = 2, feature = "Paint Power", time = "3:12", pod = "Meadow Pod", level = 3,
	species = "Fluffbun", reward = "120", name = "Fluffbun", amount = 120, rarity = "Rare", minutes = 5, where = "home",
}
local function render(s: string): string
	return (string.gsub(s, "{(%w+)[^}]*}", function(k)
		return tostring(P[k] or 12)
	end))
end

t.test("the rule: icons and numbers pass; the reported sentences fail", function()
	for _, ok in { "+1", "640", "1.2K", "x2.5", "3:12", "3/5", "Lv 2", "Burrow Green", "", "+191" } do
		t.ok(EC.ok(ok), ok)
	end
	for _, bad in {
		"Caught one before? You keep a copy. Copies power up pets later.", "Stamp earned: Burrow Green",
		"Claim your milestone reward", "Paint Power unlocks at Clover Steps", "Cross the bridge to Puffmeadow", "Gives: 191 coins",
		"Pet slot: 2 stages", "Shoot faster now",
	} do
		t.ok(not EC.ok(bad), bad)
	end
end)

t.test("the phase: tutorial through stage 3, never after a rebirth", function()
	t.ok(FG.earlyPhase({ highestStage = 1 }))
	t.ok(FG.earlyPhase({ highestStage = 3, onboarding = { done = true } }), "stage 3 is still early")
	t.ok(not FG.earlyPhase({ highestStage = 4 }))
	t.ok(not FG.earlyPhase({ highestStage = 2, rebirths = 1 }))
end)

t.test("every toast in Copy.toasts reads wordless in the first-session phase (or waits)", function()
	local n, shown = 0, 0
	for key, entry in Copy.toasts do
		if type(entry) == "table" and type(entry.text) == "string" then
			n += 1
			local text = render(entry.text)
			local line, icon = EC.toast(key, text, P)
			if line ~= nil then
				shown += 1
				t.ok(EC.ok(line), key .. ": '" .. text .. "' -> '" .. line .. "'")
			end
			if icon ~= nil then
				t.ok(type(icon) == "string" and icon ~= "", key .. " icon")
			end
		end
	end
	t.ok(n > 50, "scanned the toast table (" .. n .. ")")
	t.ok(shown > 0)
	-- the reported ones, exactly
	t.eq((EC.toast("onboardTip", "Caught one before? You keep a copy. Copies power up pets later.")), nil)
	local line, icon = EC.toast("StageStamp|Stamp earned: Burrow Green", "Stamp earned: Burrow Green", { stage = "Burrow Green" })
	t.eq(line, "+1")
	t.eq(icon, "medal")
end)

t.test("goal card, milestones, gate chip, strip and coach lines render numbers only in the phase", function()
	local lines: { string } = {}
	local function addAll(tbl: any)
		if type(tbl) ~= "table" then
			return
		end
		for _, v in tbl do
			if type(v) == "string" then
				table.insert(lines, v)
			elseif type(v) == "table" then
				for _, w in v do
					if type(w) == "string" then
						table.insert(lines, w)
					end
				end
			end
		end
	end
	addAll(Copy.goals)
	addAll(RC.nextUnlock)
	addAll(RC)
	addAll(Copy.stage)
	addAll(Copy.rewards)
	for _, s in lines do
		local shown = TT.forTutorial(true, render(s))
		t.ok(EC.ok(shown), s .. " -> " .. shown)
	end
	t.ok(#lines > 40, "scanned " .. #lines .. " lines")
end)

t.test("summary tiles and reveal words: at most two words, no punctuation", function()
	for _, f in FG.list() do
		local w = SM.label(f.reveal.words)
		t.ok(EC.ok(w), f.id .. ": " .. tostring(w))
	end
end)

t.test("every early producer routes through the phase rule (source scan)", function()
	local toasts = fs.readFile("src/Client/UI/Toasts.luau")
	local _, uses = string.gsub(toasts, "EarlyCopy%.toast%(", "")
	t.ok(uses >= 2, "Toasts.show and Toasts.showText both filter (" .. uses .. ")")
	local hud = fs.readFile("src/Client/UI/Hud.luau")
	t.ok(not string.find(hud, "FeatureGateClient.tutorialDone()", 1, true), "the goal card text follows the phase, not the tutorial")
	local strip = fs.readFile("src/Client/UI/StageStrip.luau")
	t.ok(not string.find(strip, "FeatureGateClient.tutorialDone()", 1, true), "the strip and gate chip follow the phase")
	local prompt = fs.readFile("src/Client/UI/PromptUi.luau")
	t.ok(string.find(prompt, "FeatureGateClient.wordless()", 1, true) ~= nil, "gate cards follow the phase")
	local dir = fs.readFile("src/Client/Onboarding/Director.luau")
	t.ok(not string.find(dir, "tipCopies", 1, true), "the copies sentence is gone")
end)

return t.finish()
