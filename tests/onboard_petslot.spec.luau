--!strict
-- ui7 QA N4: a stage's pet slot is granted when its gate opens (Engine.unlockStage), not on first entry, so the
-- gate moment and the "Pets unlocked" card never promise a slot that does not exist yet.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local Config, E, NOW = Env.Config, Env.E, Env.NOW
local newSession, ctxAt = Env.newSession, Env.ctxAt

local function openTo(s: any, ctx: any, stageId: string)
	local target = Config.StageById[stageId]
	for _, st in Config.Stages do
		if st.order <= target.order and s.data.stages[st.id] ~= true then
			s.data.coins = math.max(s.data.coins, 1e15)
			s.data.stats.tames = math.max(s.data.stats.tames, 1e6)
			s.data.level = math.max(s.data.level or 1, 100)
			local r = E.unlockStage(s, ctx, st.id)
			assert(r.ok, "could not open " .. st.id .. ": " .. tostring(r.code))
		end
	end
end

local function notified(s: any, key: string): boolean
	for _, n in s.queue.notifies do
		if n.key == key then
			return true
		end
	end
	return false
end

t.test("opening Meadow_03 grants the first pet slot at once, before any visit", function()
	local s, ctx = newSession(), ctxAt(NOW)
	openTo(s, ctx, "Meadow_02")
	t.eq(s.data.pets.slots, 0, "no slot before the slot stage")
	openTo(s, ctx, "Meadow_03")
	t.eq(s.data.stageVisited.Meadow_03 == true, false, "not visited yet")
	t.eq(s.data.pets.slots, 1, "the slot exists as soon as the gate opens")
	t.ok(notified(s, "PetSlotGained"))
end)

t.test("first entry afterwards never double counts", function()
	local s, ctx = newSession(), ctxAt(NOW)
	openTo(s, ctx, "Meadow_03")
	local v = E.markStageVisited(s, ctx, "Meadow_03")
	t.eq(v.firstVisit, true)
	t.eq(s.data.pets.slots, 1)
	E.devUnlock(s, "Meadow_08")
	t.eq(s.data.pets.slots, 2)
	E.markStageVisited(s, ctx, "Meadow_08")
	t.eq(s.data.pets.slots, 2)
end)

t.test("an old save that opened a slot stage but never walked in is repaired on load", function()
	local s = newSession()
	Env.openStages(s, 8)
	s.data.pets.slots = 0 -- as saved before pass 7
	E.syncPetSlots(s, false)
	t.eq(s.data.pets.slots, 2)
	t.eq(E.syncPetSlots(s, false), false, "nothing to do the second time")
end)

return t.finish()
