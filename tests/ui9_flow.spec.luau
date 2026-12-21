--!strict
-- Pass 9 flow: R1 Quiet first minute (the first-session pop-up budget and the onboarding cards), R3 "Guaranteed!", and
-- the gate card's stamp route.
local fs = require("@lune/fs")
local t = require("./lib/t")
local FS = require("../src/Client/UI/FirstSessionModel")
local Onboarding = require("../src/Shared/Config/Onboarding")
local Env = require("./lib/econ_env")

------------------------------------------------------------------------ R1: the onboarding flow's cards
t.test("R1: no onboarding card before the first tame, and four in the first ten minutes", function()
	local cards: { string } = {}
	local before = 0
	for _, s in Onboarding.steps do
		if s.popup then
			table.insert(cards, s.id)
			if s.id == "Welcome" or s.id == "FirstShot" or s.id == "FirstTame" then
				before += 1
			end
		end
		t.ok(s.popup or s.hint, s.id .. " still says something (a card or a chip)")
	end
	t.eq(before, 0, "nothing modal before the first tame")
	t.eq(table.concat(cards, ","), "", "pass 11: no onboarding cards at all (FeatureGate reveal cards after the tutorial)")
	local welcome = Onboarding.steps[1]
	t.eq(welcome.id, "Welcome"); t.eq(welcome.done, "CreaturePainted"); t.eq(welcome.hint, true)
end)

------------------------------------------------------------------------ R1: the budget
local C = FS.config

t.test("classify: onboarding cards are core; unlock, level-up, stamp, favourite, offers and the end banner optional", function()
	t.eq(FS.classify("onboard_PenIntro"), "core")
	t.eq(FS.classify("onboard_ready"), "optional")
	for _, id in { "unlock_DailyGift", "levelUp", "stamp:Meadow_01", "boosts:favourite", "offer:GateStuck", "rush", "rushDone" } do
		t.eq(FS.classify(id), "optional", id)
	end
	for _, id in { "gate:Meadow_02", "stage:Meadow_01", "island:Sugar Shelf", "rebirth", "panel:offline" } do
		t.eq(FS.classify(id), "exempt", id .. " (the player caused it)")
	end
end)

t.test("a fresh session: everything waits for the first tame, then four cards at most, 20 s apart early on", function()
	local st = FS.new(true, 0)
	local v, w = FS.decide(st, "core", 5, false)
	t.eq(v, "wait"); t.eq(w, math.huge, "until the first tame")
	t.eq((FS.decide(st, "optional", 5, true)), "wait", "even with a toast form")
	t.eq((FS.decide(st, "exempt", 5)), "show", "the gate moment and reveals are never held")
	st.tamed = true
	t.eq((FS.decide(st, "core", 30)), "show")
	FS.shown(st, 30)
	local v2, w2 = FS.decide(st, "core", 40)
	t.eq(v2, "wait"); t.ok(math.abs(w2 - 10) < 1e-6, "20 s after the last card")
	t.eq((FS.decide(st, "core", 50)), "show")
	FS.shown(st, 50)
	t.eq((FS.decide(st, "optional", 60, true)), "downgrade", "an unlock card is its toast")
	local v3, w3 = FS.decide(st, "optional", 60, false)
	t.eq(v3, "wait"); t.ok(math.abs(w3 - (C.windowSeconds - 60)) < 1e-6, "no toast form: until the window ends")
	FS.shown(st, 200); FS.shown(st, 400)
	t.eq(FS.count(st), 4)
	t.eq((FS.decide(st, "core", 450, true)), "downgrade", "a fifth card never shows in the window")
	t.eq((FS.decide(st, "core", 450, false)), "wait")
	-- after three minutes the 20 s gap no longer applies
	local st2 = FS.new(true, 0)
	st2.tamed = true
	FS.shown(st2, 300)
	t.eq((FS.decide(st2, "core", 305)), "show")
	-- after the window, and in any later session, everything shows
	t.eq((FS.decide(st, "optional", C.windowSeconds + 1, false)), "show")
	local later = FS.new(false, 0)
	t.eq((FS.decide(later, "core", 1)), "show")
	t.eq((FS.decide(later, "optional", 1, true)), "show")
end)

-- A replay of a fresh first ten minutes through the budget: every pop-up the game raises in that time, in order.
t.test("a first ten minutes replay shows at most 4 cards, none before the first tame", function()
	local st = FS.new(true, 0)
	local shown, toasts, waited = {}, {}, {}
	local function raise(id: string, at: number, hasToast: boolean?)
		local v = FS.decide(st, FS.classify(id), at, hasToast)
		if v == "show" then
			if FS.classify(id) ~= "exempt" then
				FS.shown(st, at)
			end
			table.insert(shown, id)
		elseif v == "downgrade" then
			table.insert(toasts, id)
		else
			table.insert(waited, id)
		end
	end
	st.tamed = true -- first tame at 15 s (nothing modal was raised before it: Welcome is a chip now)
	raise("onboard_PenIntro", 18)
	raise("levelUp", 40, true)
	raise("onboard_FirstUpgrade", 120)
	raise("gate:Meadow_02", 150)
	raise("unlock_OfflineEarnings", 152, true)
	raise("stamp:Meadow_01", 200, true)
	raise("onboard_SkillsIntro", 270)
	raise("levelUp", 280, true)
	raise("gate:Meadow_03", 300)
	raise("onboard_PetsIntro", 320)
	raise("boosts:favourite", 330, false)
	raise("gate:Meadow_04", 480)
	raise("onboard_ready", 570, false)
	t.eq(FS.count(st), 4, "four cards")
	local cards = 0
	for _, id in shown do
		if FS.classify(id) ~= "exempt" then
			cards += 1
		end
	end
	t.eq(cards, 4)
	t.eq(#toasts, 4, "level-ups, the unlock and the stamp as toasts")
	t.eq(table.concat(waited, ","), "boosts:favourite,onboard_ready", "the favourite prompt and the end banner wait for minute ten")
end)

-- The same replay built from the retuned pacing (econ pass 9: gates 2 to 5 inside the first ten minutes): every gate
-- moment at its Stage.reachMinutes, every feature those gates and levels open (as a card when it lands outside a gate's
-- window, the worst case), a level-up every 90 s, a stamp every stage, the four onboarding cards at their target minutes,
-- and the favourite prompt after the first gate. The 4-card cap must hold, and nothing modal before the first tame.
t.test("R1 with the retuned gate times: still at most 4 cards in the first ten minutes", function()
	local Stages = require("../src/Shared/Config/Stages")
	local Unlocks = require("../src/Shared/Config/Unlocks")
	local events: { { at: number, id: string, toast: boolean } } = {}
	local function add(at: number, id: string, toast: boolean)
		table.insert(events, { at = at, id = id, toast = toast })
	end
	local window = FS.config.windowSeconds
	for _, st in Stages do
		local at = st.reachMinutes * 60
		if at > 0 and at < window then
			add(at, "gate:" .. st.id, false)
			for _, f in Unlocks do
				if f.lock == "Stage" and f.stage == st.order then
					add(at + 30, "unlock_" .. f.id, true) -- worst case: outside the gate's collection window
				end
			end
			add(at + 45, "stamp:" .. st.id, true)
		end
	end
	for _, f in Unlocks do
		if f.lock == "Level" and f.level then
			add(60 + f.level * 90, "unlock_" .. f.id, true)
		end
	end
	for lvl = 2, 7 do
		add(lvl * 90, "levelUp", true)
	end
	for _, s in Onboarding.steps do
		if s.popup then
			add(s.targetMinute * 60, "onboard_" .. s.id, false)
		end
	end
	add(Stages[2].reachMinutes * 60 + 20, "boosts:favourite", false)
	add(570, "onboard_ready", false)
	table.sort(events, function(x, y)
		return x.at < y.at
	end)
	local firstTame = 18
	local st = FS.new(true, 0)
	local cards, beforeTame, held = 0, 0, {}
	local pending: { { at: number, id: string, toast: boolean } } = {}
	local function try(e: any, now: number): boolean
		local class = FS.classify(e.id)
		local v = FS.decide(st, class, now, e.toast)
		if v == "show" then
			if class ~= "exempt" then
				FS.shown(st, now)
				cards += 1
				if now < firstTame then
					beforeTame += 1
				end
			end
			return true
		elseif v == "downgrade" then
			return true
		end
		return false
	end
	-- a second-by-second run: waiting items are asked again, as FirstSession does
	local i = 1
	for now = 0, window - 1 do
		if now >= firstTame then
			st.tamed = true
		end
		while events[i] and events[i].at <= now do
			table.insert(pending, events[i])
			i += 1
		end
		local keep = {}
		for _, e in pending do
			if not try(e, now) then
				table.insert(keep, e)
			end
		end
		pending = keep
	end
	for _, e in pending do
		table.insert(held, e.id)
	end
	t.eq(beforeTame, 0, "nothing modal before the first tame")
	t.ok(cards <= FS.config.maxCards, "cards in the first ten minutes: " .. cards)
	t.eq(cards, 0, "pass 11: no onboarding cards")
	t.ok(#events >= 20, "the replay raised " .. #events .. " pop-ups")
	t.eq(table.concat(held, ","), "boosts:favourite,onboard_ready", "only these wait for minute ten")
end)

t.test("the budget is wired: Present asks it, every optional card has its toast form", function()
	local present = fs.readFile("src/Client/UI/Present.luau")
	t.ok(string.find(present, "function Present.setBudget", 1, true) ~= nil and string.find(present, "pcall(budget :: any, item, push)", 1, true) ~= nil)
	t.ok(string.find(fs.readFile("src/Client/UI/UI.client.luau"), "require(UI.FirstSession).start()", 1, true) ~= nil)
	t.ok(string.find(fs.readFile("src/Client/Onboarding/UnlockCards.luau"), "downgrade = function()", 1, true) ~= nil, "unlock cards")
	local notify = fs.readFile("src/Client/UI/Notify.luau")
	local _, n = string.gsub(notify, "downgrade = function%(%)", "")
	t.ok(n >= 1, "pet level-ups (a player level up is a RewardCard row, whose card has its chip form)")
	t.ok(string.find(notify, "downgrade = spec.downgrade", 1, true) ~= nil, "Notify.popup passes it on")
	t.ok(string.find(fs.readFile("src/Client/UI/RewardCard.luau"), "downgrade = showChips", 1, true) ~= nil, "the combined rewards card (stamps, level ups)")
	t.ok(string.find(fs.readFile("src/Client/Onboarding/Director.luau"), "Model.chipReadSeconds", 1, true) ~= nil, "chips that replaced cards close themselves")
	-- the friends coach tip waits for the tutorial (which runs past the ten minutes)
	t.ok(string.find(fs.readFile("src/Client/Retention/Boosts.client.luau"), "OnboardingState.isActive()", 1, true) ~= nil)
end)

------------------------------------------------------------------------ R3: Guaranteed!
local Config, E, NOW = Env.Config, Env.E, Env.NOW

t.test("R3: a pity Legendary is flagged guaranteed; an ordinary one is not", function()
	local s, ctx = Env.newSession(), Env.ctxAt(NOW)
	local legendary: string? = nil
	local common: string? = nil
	for _, c in Config.Creatures do
		if c.rarity == "Legendary" and legendary == nil then
			legendary = c.id
		elseif c.rarity == "Common" and common == nil then
			common = c.id
		end
	end
	local pity = Env.tame(s, ctx, legendary :: string, nil, { source = "Pity" })
	t.eq(pity.guaranteed, true)
	t.eq(Env.tame(s, ctx, legendary :: string, nil, { source = "Tag" }).guaranteed, nil)
	t.eq(Env.tame(s, ctx, common :: string, nil, { source = "Pity" }).guaranteed, nil, "only Legendary or better")
	local _ = E
	t.ok(string.find(fs.readFile("src/Shared/Contracts/Types.luau"), "guaranteed: boolean?", 1, true) ~= nil, "TameResult.guaranteed")
	local cin = fs.readFile("src/Client/UI/Cinematics.luau") .. fs.readFile("src/Client/UI/CinematicCard.luau")
	t.ok(string.find(cin, "result.guaranteed == true", 1, true) ~= nil and string.find(cin, "Copy.cinematic.guaranteed", 1, true) ~= nil, "the reveal stamps it")
end)

------------------------------------------------------------------------ the stamp route on the gate card
t.test("the gate card's next step offers the stamp route", function()
	local pu = fs.readFile("src/Client/UI/PromptUi.luau")
	t.ok(string.find(pu, "gateAlternative = function(_stageId: string): string?", 1, true) ~= nil, "wired by default")
	t.ok(string.find(pu, "nextHint(nil, nil)", 1, true) ~= nil and string.find(pu, "hintText(hint)", 1, true) ~= nil, "from UI/StageStamps")
end)

return t.finish()
