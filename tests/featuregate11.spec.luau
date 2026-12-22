--!strict
-- Pass 11 W2: FeatureGate is the one list of what a player can see. Every HUD slot is registered, every Config.Unlocks
-- feature is mirrored with the same rule, reveals are icon + at most four words, and locked means absent.
local t = require("./lib/t")
local fs = require("@lune/fs")
local FG = require("../src/Shared/Logic/FeatureGate")
local Unlocks = require("../src/Shared/Config/Unlocks") :: { any }
local Design4 = require("../src/Shared/Logic/Design4") :: any
local Icons7 = require("../src/Shared/Ui/Icons7") :: any

local function data(stage: number, level: number, tames: number, done: boolean?): any
	return { highestStage = stage, level = level, stats = { tames = tames }, onboarding = { step = 1, done = done == true } }
end

-- every id passed to HudSlots.register anywhere in src, plus Hud.luau's own buttonDefs
local function hudIds(): { string }
	local out: { string } = {}
	local seen: { [string]: boolean } = {}
	local function add(id: string)
		if not seen[id] then
			seen[id] = true
			table.insert(out, id)
		end
	end
	local function walk(dir: string)
		for _, name in fs.readDir(dir) do
			local p = dir .. "/" .. name
			if fs.isDir(p) then
				walk(p)
			elseif string.match(name, "%.luau$") then
				local src = fs.readFile(p)
				for id in string.gmatch(src, "HudSlots%.register%(%{%s*id%s*=%s*\"([%w_]+)\"") do
					add(id)
				end
				if string.match(name, "^Hud%.luau$") then
					local defs = string.match(src, "local buttonDefs = (%b{})")
					for id in string.gmatch(defs or "", "id%s*=%s*\"([%w_]+)\"") do
						add(id)
					end
				end
			end
		end
	end
	walk("src/Client")
	add("players") -- the touch Players tile (Hud.luau registers it by a variable)
	add("skills") -- StatTree registers through TreeController.feature
	add("pets") -- PetsHud registers through SLOT_ID
	return out
end

t.test("every HUD slot is registered in FeatureGate.hud", function()
	local ids = hudIds()
	t.ok(#ids >= 10, "found the HUD slots (" .. #ids .. ")")
	for _, id in ids do
		local f = FG.hud[id]
		t.ok(f ~= nil, "HUD slot " .. id .. " is registered")
		if f and f ~= "always" then
			t.ok(FG.get(f) ~= nil, "HUD slot " .. id .. " points at a known feature " .. f)
		end
	end
end)

t.test("Config.Unlocks features are mirrored with the same rule", function()
	for _, u in Unlocks do
		local f = FG.get(u.id)
		t.ok(f ~= nil, u.id .. " is in FeatureGate")
		if f then
			t.eq(f.rule.stage, u.stage, u.id .. " stage")
			t.eq(f.rule.level, u.level, u.id .. " level")
			t.eq(f.rule.tames, u.tames, u.id .. " tames")
			for _, p in { { 1, 1, 0 }, { 2, 3, 5 }, { 5, 4, 30 }, { 40, 50, 999 } } do
				if not f.rule.tutorial then
					t.eq(FG.isUnlocked(data(p[1], p[2], p[3]), u.id), Design4.featureUnlocked(Unlocks, u.id, p[1], p[2], p[3]), u.id .. " agrees with Design4")
				end
			end
		end
	end
end)

t.test("reveals: an Icons7 icon, a known demo, at most four words, no sentence punctuation", function()
	for _, f in FG.list() do
		t.ok(Icons7.ids[f.reveal.icon] ~= nil, f.id .. " icon " .. f.reveal.icon)
		t.ok(FG.DEMOS[f.reveal.demo] == true, f.id .. " demo")
		t.ok(FG.wordCount(f.reveal.words) <= FG.MAX_WORDS, f.id .. " words <= 4: " .. f.reveal.words)
		t.ok(not string.find(f.reveal.words, "[%.%!%?:]"), f.id .. " no sentence punctuation")
	end
end)

t.test("contract ids for W3, W4, W5 exist and aliases share one reveal", function()
	for _, id in { "skilltree", "luck_odds", "map_pins" } do
		t.ok(FG.get(id) ~= nil, id)
	end
	t.eq(FG.canonical("skilltree"), "StatTree")
	t.eq(FG.isUnlocked(data(1, 3, 1), "skilltree"), FG.isUnlocked(data(1, 3, 1), "StatTree"))
	t.eq(FG.isUnlocked(data(5, 1, 1), "map_pins"), true)
end)

t.test("a brand-new player sees nothing but Settings and Players", function()
	local d = data(1, 1, 0)
	for slot, _ in FG.hud do
		local want = slot == "settings" or slot == "players"
		t.eq(FG.hudVisible(d, slot), want, "new player slot " .. slot)
	end
	t.eq(FG.hudVisible(d, "nonsense"), false, "an unlisted slot never shows")
	t.eq(FG.isUnlocked(d, "NoSuchFeature"), false)
end)

t.test("the tutorial holds tutorial features until stage 2 or a skip", function()
	t.eq(FG.tutorialDone(data(1, 2, 9)), false)
	t.eq(FG.isUnlocked(data(1, 2, 9), "Index"), false, "Index waits for the tutorial")
	t.eq(FG.isUnlocked(data(1, 2, 9), "StandFireRate"), true, "the first stand is part of the tutorial")
	t.eq(FG.tutorialDone(data(2, 2, 9)), true)
	t.eq(FG.tutorialDone(data(1, 1, 0, true)), true, "skipped")
	t.eq(FG.isUnlocked(data(2, 2, 9), "Index"), false, "Index comes with the second gate (first10)")
	t.eq(FG.isUnlocked(data(3, 2, 9), "Index"), true)
end)

t.test("newlyUnlocked and pendingReveals drive the reveal queue", function()
	local a, b = data(1, 2, 6), data(2, 2, 7)
	local fresh = FG.newlyUnlocked(a, b)
	t.ok(table.find(fresh, "Quests") ~= nil, "Quests opens with stage 2")
	t.ok(table.find(FG.newlyUnlocked(data(2, 2, 7), data(3, 2, 9)), "Index") ~= nil, "Index opens with stage 3")
	t.ok(table.find(fresh, "skilltree") == nil, "aliases never get a second card")
	t.eq(#FG.pendingReveals(a, {}), 0, "nothing is revealed during the tutorial")
	local p = FG.pendingReveals(b, { StandPaint = true })
	t.ok(table.find(p, "StandPaint") == nil, "seen reveals are not repeated")
	t.ok(table.find(p, "Quests") ~= nil)
end)

t.test("register refuses long words and unknown demos", function()
	t.eq((FG.register({ id = "x_test", rule = {}, reveal = { icon = "star", words = "one two three four five", demo = "tap" }, surfaces = {} })), false)
	t.eq((FG.register({ id = "x_test", rule = {}, reveal = { icon = "star", words = "ok", demo = "dance" }, surfaces = {} })), false)
	t.eq((FG.register({ id = "x_test", rule = { stage = 99 }, reveal = { icon = "star", words = "Test", demo = "tap" }, surfaces = {} })), true)
	t.eq(FG.isUnlocked(data(1, 1, 0), "x_test"), false)
end)

return t.finish()
