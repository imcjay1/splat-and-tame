--!strict
-- Pet auto-attack scheduling (Server/Pets/PetAttack): never faster than Config.Combat.pets allows, never
-- out of range, never for an idle player.
local t = require("./lib/t")
local PetAttack = require("../src/Server/Pets/PetAttack")
local Formation = require("../src/Client/Pets/FormationMath")
local Combat = require("../src/Shared/Config/Combat") :: any
local PetPower = require("../src/Shared/Config/PetPower") :: any
local Pets = require("../src/Shared/Config/Pets") :: any
local Design4 = require("../src/Shared/Logic/Design4") :: any

local GAP = Combat.pets.minIntervalPerOwner
local MEMORY = PetPower.attack.targetMemorySeconds

-- Runs the loop as PetService does at `tick` seconds per step. ownerShoots(now) says whether the owner's
-- blaster lands at that moment. Returns the times of every pet attack.
local function simulate(team: { string }, seconds: number, tick: number, interval: number, ownerShoots: (number) -> boolean): ({ number }, { [string]: number })
	local state = PetAttack.newState()
	local hits: { number } = {}
	local perPet: { [string]: number } = {}
	local now = 0
	while now <= seconds do
		if ownerShoots(now) then
			PetAttack.noteOwnerHit(state, "target", now, false)
		end
		if PetAttack.active(state, now, MEMORY) then
			PetAttack.sync(state, team, now, interval)
			local uid = PetAttack.pick(state, team, now, GAP)
			if uid then
				PetAttack.fired(state, uid, now, interval)
				table.insert(hits, now)
				perPet[uid] = (perPet[uid] or 0) + 1
			end
		end
		now += tick
	end
	return hits, perPet
end

local function teamOf(n: number): { string }
	local out = {}
	for i = 1, n do
		out[i] = "pet" .. i
	end
	return out
end

t.test("pets do nothing until the owner lands a hit, and stop 6 s after the last one", function()
	local hits = simulate(teamOf(7), 30, 0.1, 3.1, function()
		return false
	end)
	t.eq(#hits, 0, "an idle player's pets never attack")
	local some = simulate(teamOf(7), 60, 0.1, 3.1, function(now)
		return now >= 10 and now < 10.15
	end)
	t.ok(#some > 0)
	for _, at in some do
		t.ok(at >= 10 and at <= 10.15 + MEMORY + 1e-6, "attack at " .. at .. " is outside the 6 s after the owner's hit")
	end
end)

t.test("no team size, tick rate or attack speed lands pet hits faster than Combat's per-owner limit", function()
	for _, n in { 1, 3, 7 } do
		for _, tick in { 1 / 60, 0.1, 0.5 } do
			for _, speed in { 0, 0.25, 99 } do
				local interval = Design4.petAttackSeconds(PetPower.attack, speed)
				local hits = simulate(teamOf(n), 60, tick, interval, function()
					return true
				end)
				t.ok(#hits > 0)
				for i = 2, #hits do
					t.ok(hits[i] - hits[i - 1] >= GAP - 1e-9, string.format("%d pets, tick %.3f: hits %.3f s apart", n, tick, hits[i] - hits[i - 1]))
				end
				t.ok(#hits <= 60 / GAP + 1)
			end
		end
	end
end)

t.test("each pet attacks once per interval: slower than the blaster, about 0.44 s between hits with 7 pets", function()
	local hits, perPet = simulate(teamOf(7), 62, 1 / 60, 3.1, function()
		return true
	end)
	for uid, n in perPet do
		t.ok(n <= 62 / 3.1 + 1, uid .. " attacked " .. n .. " times")
		t.ok(n >= 18, uid .. " only attacked " .. n .. " times")
	end
	local gap = (hits[#hits] - hits[1]) / (#hits - 1)
	t.near(gap, 3.1 / 7, 0.03)
	local solo = simulate(teamOf(1), 62, 1 / 60, 3.1, function()
		return true
	end)
	t.ok(#solo <= 21 and #solo >= 19)
	t.ok(1 / 3.1 < 2.5, "one pet attacks slower than the starting blaster (2.5 shots a second)")
end)

t.test("a pet never banks attacks while its owner is idle, and re-equipping cannot skip the wait", function()
	local state = PetAttack.newState()
	local team = teamOf(3)
	PetAttack.sync(state, team, 0, 3.1)
	t.eq(PetAttack.pick(state, team, 0, GAP), nil, "a fresh team waits before its first attack")
	-- 100 s later every pet is due, but only one attack per gate opening
	local fired = 0
	local now = 100
	for _ = 1, 10 do
		local uid = PetAttack.pick(state, team, now, GAP)
		if uid then
			PetAttack.fired(state, uid, now, 3.1)
			fired += 1
		end
		now += 0.01
	end
	t.eq(fired, 1)
	-- swap a pet out and back in: it gets a new wait, not an instant attack
	PetAttack.sync(state, { "pet1", "pet2" }, now, 3.1)
	t.eq(state.nextAt.pet3, nil)
	PetAttack.sync(state, team, now, 3.1)
	t.ok(state.nextAt.pet3 > now, "re-equipped pet must wait")
	t.near(state.nextAt.pet3, now + 3.1, 1e-9)
end)

t.test("a missed attempt closes the gate too, so a bad target is retried at most once per gap", function()
	local state = PetAttack.newState()
	local team = teamOf(2)
	PetAttack.sync(state, team, 0, 3.1)
	t.ok(PetAttack.pick(state, team, 50, GAP) ~= nil)
	PetAttack.missed(state, 50)
	t.eq(PetAttack.pick(state, team, 50 + GAP / 2, GAP), nil)
	t.ok(PetAttack.pick(state, team, 50 + GAP + 1e-6, GAP) ~= nil, "the pet kept its turn")
end)

t.test("target: the owner's last hit; a tame clears it; nearest picks inside the range only", function()
	local state = PetAttack.newState()
	t.ok(not PetAttack.active(state, 0, MEMORY))
	PetAttack.noteOwnerHit(state, "a", 5, false)
	t.eq(state.targetUid, "a"); t.ok(PetAttack.active(state, 5 + MEMORY, MEMORY)); t.ok(not PetAttack.active(state, 5.01 + MEMORY, MEMORY))
	PetAttack.noteOwnerHit(state, "b", 6, true)
	t.eq(state.targetUid, nil, "the creature was tamed")
	PetAttack.noteOwnerHit(state, "c", 7, false)
	PetAttack.clearTarget(state, "other"); t.eq(state.targetUid, "c")
	PetAttack.clearTarget(state, "c"); t.eq(state.targetUid, nil)
	local cands = { { uid = "far", x = 41, y = 0, z = 0 }, { uid = "near", x = 10, y = 0, z = 0 }, { uid = "mid", x = 0, y = 0, z = 25 }, { uid = "also", x = -10, y = 0, z = 0 } }
	t.eq(PetAttack.nearest(cands, 0, 0, 0, 40), "also", "ties go to the lower uid")
	t.eq(PetAttack.nearest({ cands[1] }, 0, 0, 0, 40), nil, "41 studs is out of range")
	t.eq(PetAttack.nearest({}, 0, 0, 0, 40), nil)
end)

t.test("one scan, bucketed by stage: targets come from the owner's stage, reserved and tamed are skipped", function()
	local function c(uid: string, stageId: string?, x: number, fields: any?): any
		local row: any = { uid = uid, stageId = stageId, x = x, y = 0, z = 0, reservedFor = 0, paint = 0, ref = uid }
		for k, v in fields or {} do
			row[k] = v
		end
		return row
	end
	local index = PetAttack.index({
		c("m1", "Meadow_01", 30), c("m2", "Meadow_01", 12), c("other", "Meadow_02", 2), c("mine", "Meadow_01", 5, { reservedFor = 7 }),
		c("theirs", "Meadow_01", 4, { reservedFor = 9 }), c("done", "Meadow_01", 3, { paint = 1 }), c("loose", nil, 20),
	})
	t.eq(index.count, 7); t.eq(#index.byStage.Meadow_01, 5); t.eq(#index.byStage[""], 1)
	local state = PetAttack.newState()
	t.eq((PetAttack.target(state, index, 7, "Meadow_01", 0, 0, 0, 40) :: any).uid, "mine", "own reserved creature counts")
	t.eq(state.targetUid, "mine")
	state.targetUid = nil
	t.eq((PetAttack.target(state, index, 1, "Meadow_01", 0, 0, 0, 40) :: any).uid, "m2", "another stage, reserved and tamed are skipped")
	state.targetUid = "m1"
	t.eq((PetAttack.target(state, index, 1, "Meadow_01", 0, 0, 0, 40) :: any).uid, "m1", "the remembered target wins while in range")
	t.eq((PetAttack.target(state, index, 1, "Meadow_01", 0, 0, 0, 25) :: any).uid, "m2", "out of range: nearest instead")
	state.targetUid = "done"
	t.eq((PetAttack.target(state, index, 1, "Meadow_01", 0, 0, 0, 40) :: any).uid, "m2", "a tamed target is dropped")
	state.targetUid = nil
	t.eq((PetAttack.target(state, index, 1, "Meadow_03", 0, 0, 0, 40) :: any).uid, "loose", "only stage-less creatures from elsewhere")
	state.targetUid = nil
	t.eq((PetAttack.target(state, index, 1, nil, 0, 0, 0, 40) :: any).uid, "other", "no known stage: every bucket")
	state.targetUid = nil
	t.eq(PetAttack.target(state, index, 1, "Meadow_01", 500, 0, 0, 40), nil); t.eq(state.targetUid, nil)
end)

t.test("at the 5 Hz loop rate hits still keep Combat's spacing and every pet still gets its turn", function()
	local hits, perPet = simulate(teamOf(7), 62, 0.2, 3.1, function()
		return true
	end)
	for i = 2, #hits do
		t.ok(hits[i] - hits[i - 1] >= GAP - 1e-9)
	end
	for uid, n in perPet do
		t.ok(n >= 17, uid .. " only attacked " .. n .. " times")
	end
end)

t.test("range: Combat's limit from the owner, in 3D, and no tree stat takes it past Combat's limit", function()
	local hard = Combat.pets.range
	t.eq(hard, 220)
	t.ok(PetAttack.inRange(0, 0, 0, 220, 0, 0, hard)); t.ok(not PetAttack.inRange(0, 0, 0, 220.01, 0, 0, hard))
	t.ok(not PetAttack.inRange(0, 0, 0, 160, 160, 0, hard), "height counts")
	t.eq(PetAttack.range(hard, 0, hard), 220); t.eq(PetAttack.range(hard, 0.5, hard), 220); t.eq(PetAttack.range(hard, 1e9, hard), 220)
	t.eq(PetAttack.range(20, 0.5, hard), 30); t.eq(PetAttack.range(20, 0 / 0, hard), 20); t.eq(PetAttack.range(20, -1, hard), 20)
end)

t.test("damage asked for is never more than a quarter of the creature's bar", function()
	local f = Combat.pets.maxDamageFraction
	t.eq(PetAttack.clampDamage(1000, 40, f), 10); t.eq(PetAttack.clampDamage(3, 40, f), 3)
	t.eq(PetAttack.clampDamage(5, nil, f), 5); t.eq(PetAttack.clampDamage(-5, 40, f), 0)
	t.eq(PetAttack.clampDamage(0 / 0, 40, f), 0); t.eq(PetAttack.clampDamage(math.huge, 40, f), 0)
end)

t.test("the shot leaves from where the client draws that follower", function()
	for count = 1, 7 do
		local offsets = Formation.offsets(count, Pets.followRadius, Pets.followSpacing)
		for slot = 1, count do
			local x, z = PetAttack.slotOffset(slot, count, Pets.followRadius, Pets.followSpacing)
			t.near(x, offsets[slot].x, 1e-9); t.near(z, offsets[slot].z, 1e-9)
		end
	end
end)

return t.finish()
