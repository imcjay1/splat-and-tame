--!strict
-- onboarding4: the server step machine (src/Server/Onboarding/OnboardingMachine) against Config.Onboarding.
local t = require("./lib/t")
local M = require("../src/Server/Onboarding/OnboardingMachine")
local Onboarding = require("../src/Shared/Config/Onboarding") :: any
local Unlocks = require("../src/Shared/Config/Unlocks") :: any

local STEPS = Onboarding.steps
local N = #STEPS

local function idx(id: string): number
	for i, s in STEPS do
		if s.id == id then
			return i
		end
	end
	error("no step " .. id)
end

local function fresh(over: { [string]: any }?): M.Progress
	local p: any = { tames = 0, stage = 1, level = 1, nodes = 0, equipped = 0, upgrades = { FireRate = 1 } }
	for k, v in over or {} do
		p[k] = v
	end
	return p
end

local function allOpen(_: string): boolean
	return true
end

local function run(p: M.Progress, saved: number?, seen: any?, completed: any?, unlocked: ((string) -> boolean)?)
	return M.resolve(STEPS, saved or 1, false, p, seen or {}, completed or {}, unlocked or allOpen)
end

t.test("18 steps, section 7 order", function()
	t.eq(N, 18)
	local want = { "Welcome", "FirstShot", "FirstTame", "PenIntro", "FirstUpgrade", "CrossBridge", "TameFive", "OpenGate", "EnterGate", "AwayEarnings", "QuestsIntro", "SkillsIntro", "OpenGate3", "PetsIntro", "PetHelps", "OpenGate4", "PetUpgradeIntro", "GoalChip" }
	for i, id in want do
		t.eq(STEPS[i].id, id)
	end
end)

t.test("every skipIf and done text is understood", function()
	for _, s in STEPS do
		if s.skipIf then
			-- a condition we can parse holds for a big enough progress
			local big = fresh({ tames = 1e9, stage = 5, level = 99, nodes = 99, equipped = 7, upgrades = { FireRate = 99 } })
			t.ok(M.conditionHolds(s.skipIf, big), "skipIf parses: " .. s.skipIf)
			t.ok(not M.conditionHolds(s.skipIf, fresh()) or s.skipIf == "stage>=1", "skipIf false at start: " .. s.skipIf)
		end
		local head = string.match(s.done, "^(%w+)")
		t.ok(head ~= nil)
	end
end)

t.test("wait features are real Config.Unlocks ids and real steps", function()
	local ids = {}
	for _, f in Unlocks do
		ids[f.id] = true
	end
	for stepId, feature in M.waitFeature do
		t.ok(ids[feature], feature)
		idx(stepId)
	end
end)

t.test("a new player starts on Welcome", function()
	local r = run(fresh())
	t.eq(r.saved, 1); t.eq(r.active, 1); t.eq(r.done, false)
end)

t.test("PopupClosed only completes the active popup step, and only from the client", function()
	-- R1: Welcome is a chip that ends on the first paint; PenIntro (after the first tame) is the first card
	local seen, completed = {}, {}
	t.eq(M.apply(STEPS, 1, "PopupClosed", true, seen, completed), false, "Welcome no longer ends on a card")
	local pen = idx("PenIntro")
	t.eq(M.apply(STEPS, pen, "PopupClosed", false, seen, completed), false, "server cannot fake it")
	t.eq(M.apply(STEPS, pen, "PanelOpened:Quests", true, seen, completed), false, "wrong event for PenIntro")
	t.eq(M.apply(STEPS, pen, "Nonsense", true, seen, completed), false)
	t.eq(M.apply(STEPS, pen, "PopupClosed", true, seen, completed), true)
end)

t.test("R1: the first paint completes Welcome and FirstShot together", function()
	local seen, completed = {}, {}
	t.eq(M.apply(STEPS, 1, "CreaturePainted", false, seen, completed), true)
	t.eq(seen.CreaturePainted, true)
	local r = run(fresh(), 1, seen, completed)
	t.eq(STEPS[r.active :: number].id, "FirstTame")
end)

t.test("the first tame skips straight to PenIntro", function()
	local r = run(fresh({ tames = 1 }))
	t.eq(STEPS[r.active :: number].id, "PenIntro")
	t.eq(r.saved, idx("PenIntro"))
end)

t.test("upgrade at the pad, over the bridge, five tames, gate in order", function()
	local seen, completed = {}, {}
	completed.PenIntro = true
	local r = run(fresh({ tames = 1 }), idx("PenIntro"), seen, completed)
	-- 22 Dec: the first upgrade while still at the pad, then the arrow leads to the island, where the animals are
	t.eq(STEPS[r.active :: number].id, "FirstUpgrade")
	M.apply(STEPS, r.active, "UpgradeBought", false, seen, completed)
	r = run(fresh({ tames = 2, upgrades = { FireRate = 2 } }), r.saved, seen, completed)
	t.eq(STEPS[r.active :: number].id, "CrossBridge")
	M.apply(STEPS, r.active, "StageEntered:Meadow_01", false, seen, completed)
	r = run(fresh({ tames = 5, upgrades = { FireRate = 2 } }), r.saved, seen, completed)
	t.eq(STEPS[r.active :: number].id, "TameFive")
	r = run(fresh({ tames = 6, upgrades = { FireRate = 2 } }), r.saved, seen, completed)
	t.eq(STEPS[r.active :: number].id, "OpenGate")
	r = run(fresh({ tames = 7, stage = 2, upgrades = { FireRate = 2 } }), r.saved, seen, completed)
	t.eq(STEPS[r.active :: number].id, "EnterGate", "the bought gate is walked through before Quests is pointed at")
	M.apply(STEPS, r.active, "StageEntered:Meadow_02", false, seen, completed)
	r = run(fresh({ tames = 7, stage = 2, upgrades = { FireRate = 2 } }), r.saved, seen, completed)
	t.eq(STEPS[r.active :: number].id, "AwayEarnings")
end)

t.test("SkillsIntro waits for level 3 while the gate step runs, then comes back", function()
	local completed = { AwayEarnings = true, QuestsIntro = true }
	local function unlocked(level: number): (string) -> boolean
		return function(feature: string): boolean
			if feature == "StatTree" then
				return level >= 3
			end
			return true
		end
	end
	local p = fresh({ tames = 9, stage = 2, level = 2, upgrades = { FireRate = 2 } })
	local r = run(p, idx("AwayEarnings"), {}, completed, unlocked(2))
	t.eq(STEPS[r.active :: number].id, "OpenGate3")
	t.eq(STEPS[r.waiting :: number].id, "SkillsIntro")
	t.eq(r.saved, idx("SkillsIntro"), "the saved step never passes a waiting one")
	p.level = 3
	r = run(p, r.saved, {}, completed, unlocked(3))
	t.eq(STEPS[r.active :: number].id, "SkillsIntro")
	t.eq(r.waiting, nil)
end)

t.test("only a waiting step left: not done, nothing active", function()
	local completed = {}
	for i = 1, N do
		if STEPS[i].id ~= "SkillsIntro" then
			completed[STEPS[i].id] = true
		end
	end
	local r = run(fresh({ stage = 5, tames = 30 }), idx("SkillsIntro"), {}, completed, function(f)
		return f ~= "StatTree"
	end)
	t.eq(r.done, false); t.eq(r.active, nil); t.eq(STEPS[r.waiting :: number].id, "SkillsIntro")
end)

t.test("client panel completions are exact", function()
	local seen, completed = {}, {}
	local q = idx("QuestsIntro")
	t.eq(M.apply(STEPS, q, "PanelOpened:Pets", true, seen, completed), false)
	t.eq(M.apply(STEPS, q, "PanelOpened:Quests", true, seen, completed), true)
	t.eq(completed.QuestsIntro, true)
end)

t.test("veterans and the migration skip everything", function()
	t.eq(run(fresh({ stage = 6, tames = 200 })).done, true)
	t.eq(M.resolve(STEPS, 1, true, fresh(), {}, {}, allOpen).done, true)
	local r = run(fresh({ tames = 40, stage = 5, nodes = 1, equipped = 1, level = 6, upgrades = { FireRate = 4 } }))
	t.eq(r.done, true); t.eq(r.saved, N + 1)
end)

t.test("a returning player resumes where they were", function()
	local r = run(fresh({ tames = 7, stage = 2, upgrades = { FireRate = 2 } }), idx("AwayEarnings"))
	t.eq(STEPS[r.active :: number].id, "AwayEarnings")
	-- a mid-flow save index behind real progress jumps forward, never back
	r = run(fresh({ tames = 7, stage = 2, upgrades = { FireRate = 2 } }), 2)
	t.eq(STEPS[r.active :: number].id, "EnterGate")
end)

t.test("pet steps: equip, hit, upgrade, final card", function()
	local seen, completed = {}, {}
	local p = fresh({ tames = 20, stage = 3, level = 4, nodes = 1, upgrades = { FireRate = 3 } })
	local r = run(p, idx("PetsIntro"), seen, completed)
	t.eq(STEPS[r.active :: number].id, "PetsIntro")
	p.equipped = 1
	r = run(p, r.saved, seen, completed)
	t.eq(STEPS[r.active :: number].id, "PetHelps")
	M.apply(STEPS, r.active, "PetHit", false, seen, completed)
	r = run(p, r.saved, seen, completed)
	t.eq(STEPS[r.active :: number].id, "OpenGate4")
	p.stage = 4
	r = run(p, r.saved, seen, completed)
	t.eq(STEPS[r.active :: number].id, "PetUpgradeIntro")
	M.apply(STEPS, r.active, "PetUpgraded", false, seen, completed)
	r = run(p, r.saved, seen, completed)
	t.eq(STEPS[r.active :: number].id, "GoalChip")
	M.apply(STEPS, r.active, "PopupClosed", true, seen, completed)
	r = run(p, r.saved, seen, completed)
	t.eq(r.done, true); t.eq(r.saved, N + 1)
end)

t.test("conditions and keys", function()
	t.eq(M.conditionHolds("upgrade:FireRate>=2", fresh({ upgrades = { FireRate = 2 } })), true)
	t.eq(M.conditionHolds("upgrade:Range>=2", fresh()), false)
	t.eq(M.conditionHolds("bogus", fresh()), false)
	t.eq(M.conditionHolds(nil, fresh()), false)
	t.eq(M.eventKey("StageEntered", "Meadow_01"), "StageEntered:Meadow_01")
	t.eq(M.eventKey("PetHit", nil), "PetHit")
	t.eq(M.countNodes({ HeavyPaint = 2, CoinSense = 1 }), 3)
	t.eq(M.countNodes(nil), 0)
	t.eq(M.doneHolds("Tames:6", fresh({ tames = 6 }), {}), true)
	t.eq(M.doneHolds("PopupClosed", fresh(), { PopupClosed = true }), false)
end)

return t.finish()
