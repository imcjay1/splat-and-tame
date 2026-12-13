--!strict
-- Fusion and upgrades are all-or-nothing (Server/Pets/PetOps over the plans in Logic/PetMath).
-- The fake store below can refuse, throw, half-apply or lie at every step. After any failed commit the
-- player's coins, copies and pet must be exactly as before (nothing lost); after any commit the pet may
-- have changed only if the full price was really taken (nothing gained for free, nothing duplicated).
local t = require("./lib/t")
local PetOps = require("../src/Server/Pets/PetOps")
local PetMath = require("../src/Shared/Logic/PetMath")
local Design4 = require("../src/Shared/Logic/Design4") :: any
local Prng = require("../src/Shared/Logic/Prng") :: any

local function byId(list: { any }): { [string]: any }
	local map = {}
	for _, item in list do
		map[item.id] = item
	end
	return map
end
local Creatures = require("../src/Shared/Config/Creatures") :: { any }
local PetPower = require("../src/Shared/Config/PetPower") :: any
local CTX = PetMath.context(Design4, {
	PetPower = PetPower,
	RarityTables = require("../src/Shared/Config/RarityTables"),
	Pets = require("../src/Shared/Config/Pets"),
	Stages = require("../src/Shared/Config/Stages"),
	CreatureById = byId(Creatures),
	RarityById = byId(require("../src/Shared/Config/Rarities") :: any),
	Progression = require("../src/Shared/Config/Progression"),
})

local otherCommon = ""
for _, c in Creatures do
	if c.rarity == "Common" and c.id ~= "PuffBun" then
		otherCommon = c.id
		break
	end
end

------------------------------------------------------------------------ fake profile and store
type World = { coins: number, copies: { [string]: number }, pen: { any }, lifetime: number }
type Faults = { [string]: string } -- step -> "refuse" | "throw" | "lie" | "half" | "throwAfter"

local function newWorld(): World
	return {
		coins = 1e9, lifetime = 0,
		copies = { PuffBun = 500, [otherCommon] = 500 },
		pen = {
			{ uid = "p1", creatureId = "PuffBun", rarity = "Common", finish = "None", islandId = "Meadow", stageOrder = 1, petXp = 1e6, petLevel = 1, star = 0 },
			{ uid = "p2", creatureId = "PuffBun", rarity = "Common", finish = "WetPaint", islandId = "Meadow", stageOrder = 8, petXp = 0, petLevel = 1, star = 2 },
		},
	}
end

-- Behaves like DataService (spendCopies all or nothing, setPetProgress never lowers anything) unless a
-- fault is set for that step.
local function storeFor(w: World, faults: Faults): PetOps.Store
	local function find(uid: string): any?
		for _, o in w.pen do
			if o.uid == uid then
				return o
			end
		end
		return nil
	end
	return {
		getCoins = function()
			return w.coins
		end,
		getCopies = function(id)
			return w.copies[id] or 0
		end,
		getPet = find,
		spendCopies = function(spend)
			local f = faults.spendCopies
			if f == "refuse" then
				return false
			elseif f == "throw" then
				error("store down")
			elseif f == "lie" then
				return true
			end
			for id, n in spend do
				if (w.copies[id] or 0) < n then
					return false
				end
			end
			local first = true
			for id, n in spend do
				if f == "half" and not first then
					error("crashed half way")
				end
				w.copies[id] -= n
				first = false
			end
			if f == "half" or f == "throwAfter" then
				error("crashed after taking copies")
			end
			return true
		end,
		addCopies = function(id, n)
			if faults.addCopies == "throw" then
				error("store down")
			end
			w.copies[id] = (w.copies[id] or 0) + n
		end,
		trySpend = function(coins, _reason)
			local f = faults.trySpend
			if f == "refuse" then
				return false
			elseif f == "throw" then
				error("store down")
			elseif f == "lie" then
				return true
			end
			if w.coins < coins then
				return false
			end
			if f == "half" then
				w.coins -= math.floor(coins / 2)
				error("crashed half way")
			end
			w.coins -= coins
			if f == "throwAfter" then
				error("crashed after taking coins")
			end
			return true
		end,
		refund = function(coins, _reason)
			w.coins += coins
			w.lifetime += coins
		end,
		setProgress = function(uid, patch)
			local f = faults.setProgress
			if f == "refuse" then
				return false
			elseif f == "throw" then
				error("store down")
			elseif f == "lie" then
				return true
			end
			local o = find(uid)
			if not o then
				return false
			end
			for k, v in patch do
				if type(v) == "number" and v < (o[k] or 0) then
					return false
				end
			end
			for k, v in patch do
				o[k] = v
			end
			if f == "throwAfter" or f == "half" then
				error("crashed after writing the pet")
			end
			return true
		end,
	}
end

local function snapshot(w: World): string
	local parts = { string.format("coins=%.0f", w.coins) }
	local ids = {}
	for id in w.copies do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		table.insert(parts, id .. "=" .. w.copies[id])
	end
	for _, o in w.pen do
		table.insert(parts, string.format("%s:%s:%d:%d", o.uid, o.finish, o.petLevel, o.star))
	end
	table.insert(parts, "pets=" .. #w.pen)
	return table.concat(parts, "|")
end

-- The whole server path for one fuse, as PetService runs it: plan from the profile, then commit.
local function fuse(w: World, faults: Faults, uid: string, action: string, substitute: boolean): (PetOps.Result, PetMath.FusePlan)
	local store = storeFor(w, faults)
	local owned = store.getPet(uid) :: any
	local plan = PetMath.planFuse(CTX, owned, action, substitute, w.copies, w.coins, 0)
	if not plan.ok then
		return { ok = false, code = plan.code }, plan
	end
	local patch: any = if action == "Star" then { star = plan.star } else { finish = plan.finish }
	return PetOps.commit(store, { uid = uid, coins = plan.cost, reason = "Fuse", spend = plan.spend, patch = patch }), plan
end

------------------------------------------------------------------------ the happy path
t.test("fuse Star: takes exactly the copies and coins and adds one star to that pet only", function()
	local w = newWorld()
	local r, plan = fuse(w, {}, "p1", "Star", false)
	t.ok(r.ok); t.eq(w.copies.PuffBun, 495); t.eq(w.coins, 1e9 - plan.cost); t.eq(w.pen[1].star, 1)
	t.eq(w.pen[2].star, 2, "the other pet is untouched"); t.eq(#w.pen, 2, "no pet appears or disappears")
	t.eq(w.copies[otherCommon], 500); t.eq(w.lifetime, 0, "no refund ran")
end)

t.test("Make Shiny then Make Gold: finish changes, stars kept, each paid once", function()
	local w = newWorld()
	t.ok(fuse(w, {}, "p1", "Shiny", false).ok)
	t.eq(w.pen[1].finish, "WetPaint"); t.eq(w.copies.PuffBun, 480)
	t.eq(fuse(w, {}, "p1", "Gold", false).code, "Invalid", "needs 2 stars first")
	t.ok(fuse(w, {}, "p1", "Star", false).ok); t.ok(fuse(w, {}, "p1", "Star", false).ok)
	local before = w.coins
	local r, plan = fuse(w, {}, "p1", "Gold", false)
	t.ok(r.ok); t.eq(w.pen[1].finish, "Prism"); t.eq(w.pen[1].star, 2); t.eq(w.copies.PuffBun, 480 - 5 - 10 - 60)
	t.eq(w.coins, before - plan.cost)
	t.eq(fuse(w, {}, "p1", "Gold", false).code, "Invalid", "a Gold pet cannot be made Gold again")
	t.eq(fuse(w, {}, "p1", "Shiny", false).code, "Invalid")
end)

t.test("substitute spends the other species at 3 for 1 in the same commit", function()
	local w = newWorld()
	w.copies.PuffBun = 2
	local r = fuse(w, {}, "p1", "Star", true)
	t.ok(r.ok); t.eq(w.copies.PuffBun, 0); t.eq(w.copies[otherCommon], 500 - 9); t.eq(w.pen[1].star, 1)
end)

------------------------------------------------------------------------ nothing lost on failure
local STEPS = { "spendCopies", "trySpend", "setProgress" }
local KINDS = { "refuse", "throw", "lie", "half", "throwAfter" }

-- A pet write that landed before the call crashed is a real, fully paid upgrade; every other fault must
-- leave the profile untouched.
local function landed(step: string, kind: string): boolean
	return step == "setProgress" and (kind == "half" or kind == "throwAfter")
end

for _, step in STEPS do
	for _, kind in KINDS do
		t.test(string.format("%s fault '%s': nothing is lost and nothing is free", step, kind), function()
			for _, case in { { "p1", "Star", true }, { "p1", "Shiny", false }, { "p2", "Gold", false }, { "p2", "Star", true } } do
				local w = newWorld()
				w.copies.PuffBun = if case[3] then 3 else 500 -- with substitute on, two species are spent
				local before = snapshot(w)
				local coins, a, b = w.coins, w.copies.PuffBun, w.copies[otherCommon]
				local r, plan = fuse(w, { [step] = kind }, case[1] :: string, case[2] :: string, case[3] :: boolean)
				if landed(step, kind) then
					t.ok(r.ok, "the pet was written, so the fuse stands")
					t.eq(w.coins, coins - plan.cost); t.eq(w.copies.PuffBun, a - (plan.spend.PuffBun or 0))
					t.eq(w.copies[otherCommon], b - (plan.spend[otherCommon] or 0))
				else
					t.ok(not r.ok, case[2] .. " reported success")
					t.eq(snapshot(w), before, case[2] .. " on " .. case[1])
					t.ok(r.step == nil or not string.find(r.step, "refund"), "the undo itself was clean")
				end
			end
		end)
	end
end

t.test("a store that reports success without spending never gives a free star (no duplication)", function()
	for _, step in { "spendCopies", "trySpend" } do
		local w = newWorld()
		local before = snapshot(w)
		t.ok(not fuse(w, { [step] = "lie" }, "p1", "Star", false).ok)
		t.eq(w.pen[1].star, 0); t.eq(snapshot(w), before)
	end
end)

t.test("pre-checks refuse before anything is touched: unknown pet, short copies, short coins, bad transaction", function()
	local w = newWorld()
	local before = snapshot(w)
	local store = storeFor(w, {})
	t.eq(PetOps.commit(store, { uid = "nope", coins = 5, reason = "Fuse", spend = { PuffBun = 1 }, patch = { star = 1 } }).code, "Invalid")
	t.eq(PetOps.commit(store, { uid = "p1", coins = 5, reason = "Fuse", spend = { PuffBun = 501 }, patch = { star = 1 } }).code, "NotEnoughCopies")
	t.eq(PetOps.commit(store, { uid = "p1", coins = 2e9, reason = "Fuse", spend = { PuffBun = 5 }, patch = { star = 1 } }).code, "NotEnoughCoins")
	for _, bad in {
		{ uid = "p1", coins = -1, reason = "Fuse", patch = { star = 1 } },
		{ uid = "p1", coins = 0 / 0, reason = "Fuse", patch = { star = 1 } },
		{ uid = "p1", coins = 1, reason = "Fuse", patch = {} },
		{ uid = "p1", coins = 1, reason = "Fuse", patch = { coins = 5 } },
		{ uid = "p1", coins = 1, reason = "Fuse", spend = { PuffBun = -3 }, patch = { star = 1 } },
		{ uid = "p1", coins = 1, reason = "Fuse", spend = { PuffBun = 1.5 }, patch = { star = 1 } },
		{ uid = "", coins = 1, reason = "Fuse", patch = { star = 1 } },
		{ uid = "p1", coins = 1, reason = "Fuse", patch = { star = 1, finish = "WetPaint" } }, -- one field only
	} do
		t.eq(PetOps.commit(store, bad :: any).code, "Invalid")
	end
	t.eq(snapshot(w), before)
end)

t.test("a refused write that lowered nothing: the pet write cannot roll a star back", function()
	local w = newWorld()
	local before = snapshot(w)
	local r = PetOps.commit(storeFor(w, {}), { uid = "p2", coins = 10, reason = "Fuse", spend = { PuffBun = 5 }, patch = { star = 1 } })
	t.ok(not r.ok); t.eq(snapshot(w), before)
end)

t.test("when even the undo fails the commit still reports failure and says so", function()
	local w = newWorld()
	local r = fuse(w, { setProgress = "refuse", addCopies = "throw" }, "p1", "Star", false)
	t.ok(not r.ok); t.ok(string.find(r.step :: string, "refund") ~= nil); t.eq(w.pen[1].star, 0, "never a free star")
	t.eq(w.coins, 1e9, "coins still came back")
end)

t.test("the pet is written last and never rolled back: no undo ever asks the store to lower it", function()
	for _, step in STEPS do
		for _, kind in KINDS do
			local w = newWorld()
			local store = storeFor(w, { [step] = kind })
			local order: { string } = {}
			local writes = 0
			local spend, pay, set = store.spendCopies, store.trySpend, store.setProgress
			store.spendCopies = function(m)
				table.insert(order, "copies")
				return spend(m)
			end
			store.trySpend = function(c, r)
				table.insert(order, "coins")
				return pay(c, r)
			end
			store.setProgress = function(uid, patch)
				table.insert(order, "pet")
				writes += 1
				return set(uid, patch)
			end
			PetOps.commit(store, { uid = "p1", coins = 100, reason = "Fuse", spend = { PuffBun = 5 }, patch = { star = 1 } })
			t.ok(writes <= 1, step .. "/" .. kind .. ": the pet was written more than once")
			if writes == 1 then
				t.eq(table.concat(order, ","), "copies,coins,pet", "the pet write is the last step")
			end
		end
	end
end)

------------------------------------------------------------------------ random faults
t.test("2,000 random fuses and upgrades with random faults: conserved or cleanly spent, every time", function()
	local rng = Prng.new(20261213)
	local function pick(list: { any }): any
		return list[1 + math.floor(rng() * #list) % #list]
	end
	local w = newWorld()
	local okCount, failCount = 0, 0
	for i = 1, 2000 do
		if w.copies.PuffBun < 100 then
			w.copies.PuffBun = 500
			w.copies[otherCommon] = 500
		end
		if i % 20 == 0 then
			w.pen[1].star, w.pen[1].finish, w.pen[1].petLevel = 0, "None", 1
			w.pen[2].star, w.pen[2].finish = 2, "WetPaint"
		end
		local faults: Faults = {}
		if rng() < 0.5 then
			faults[pick(STEPS)] = pick(KINDS)
		end
		local uid = pick({ "p1", "p2" })
		local before = snapshot(w)
		local coins, copiesA, copiesB = w.coins, w.copies.PuffBun, w.copies[otherCommon]
		local ok, cost, spend = false, 0, {} :: { [string]: number }
		if rng() < 0.25 then
			local store = storeFor(w, faults)
			local plan = PetMath.planUpgrade(CTX, store.getPet(uid) :: any, 1 + math.floor(rng() * 10) % 10, w.coins, 0)
			if plan.ok then
				ok = PetOps.commit(store, { uid = uid, coins = plan.cost, reason = "PetUpgrade", patch = { petLevel = plan.toLevel } }).ok
				cost = plan.cost
			end
		else
			local r, plan = fuse(w, faults, uid, pick({ "Star", "Star", "Shiny", "Gold" }), rng() < 0.5)
			ok, cost, spend = r.ok, plan.cost, plan.spend
		end
		if ok then
			okCount += 1
			t.eq(w.coins, coins - cost, "coins at step " .. i)
			t.eq(w.copies.PuffBun, copiesA - (spend.PuffBun or 0), "copies at step " .. i)
			t.eq(w.copies[otherCommon], copiesB - (spend[otherCommon] or 0), "substitute copies at step " .. i)
			t.ok(snapshot(w) ~= before, "a paid action changed the pet")
		else
			failCount += 1
			t.eq(snapshot(w), before, "step " .. i)
		end
		t.eq(#w.pen, 2)
	end
	t.ok(okCount > 100 and failCount > 100, string.format("both paths ran (%d ok, %d failed)", okCount, failCount))
end)

------------------------------------------------------------------------ against the real Engine
-- The same commit over Economy's own writes (Server/Data/Pass4): the store PetService uses in the game.
local Env = require("./lib/econ_env") :: any
local function engineStore(sess: any, ctx: any, breakStep: string?): PetOps.Store
	local E = Env.E
	local function find(uid: string): any?
		for _, o in sess.data.pen do
			if o.uid == uid then
				return o
			end
		end
		return nil
	end
	return {
		getCoins = function()
			return sess.data.coins
		end,
		getCopies = function(id)
			return sess.data.copies[id] or 0
		end,
		getPet = find,
		spendCopies = function(spend)
			return breakStep ~= "spendCopies" and E.spendCopies(sess, spend) == true
		end,
		addCopies = function(id, n)
			E.addCopies(sess, id, n)
		end,
		trySpend = function(coins, reason)
			return breakStep ~= "trySpend" and E.trySpend(sess, coins, reason) == true
		end,
		refund = function(coins, reason)
			E.addCoins(sess, ctx, coins, reason)
		end,
		setProgress = function(uid, patch)
			return breakStep ~= "setProgress" and E.setPetProgress(sess, uid, patch)
		end,
	}
end

t.test("real Engine: a fuse spends copies and coins and stars the pet; any refused step leaves the save as it was", function()
	local sess, ctx = Env.newSession(), Env.ctxAt(Env.NOW)
	table.insert(sess.data.pen, { uid = "e1", creatureId = "PuffBun", rarity = "Common", finish = "None", tamedAt = 0, islandId = "Meadow", stageOrder = 1, petXp = 500, petLevel = 1, star = 0 })
	sess.data.coins = 100000
	sess.data.copies.PuffBun = 40
	local function state(): string
		local o = sess.data.pen[#sess.data.pen]
		return string.format("%d|%d|%s|%d|%d|%d", sess.data.coins, sess.data.copies.PuffBun, o.finish, o.star, o.petLevel, #sess.data.pen)
	end
	for _, step in { "spendCopies", "trySpend", "setProgress" } do
		local before = state()
		local owned = sess.data.pen[#sess.data.pen]
		local plan = PetMath.planFuse(CTX, owned, "Star", false, sess.data.copies, sess.data.coins, 0)
		local r = PetOps.commit(engineStore(sess, ctx, step), { uid = "e1", coins = plan.cost, reason = "Fuse", spend = plan.spend, patch = { star = plan.star } })
		t.ok(not r.ok, step); t.eq(state(), before, step)
	end
	local owned = sess.data.pen[#sess.data.pen]
	local star = PetMath.planFuse(CTX, owned, "Star", false, sess.data.copies, sess.data.coins, 0)
	t.ok(PetOps.commit(engineStore(sess, ctx), { uid = "e1", coins = star.cost, reason = "Fuse", spend = star.spend, patch = { star = star.star } }).ok)
	t.eq(state(), string.format("%d|35|None|1|1|%d", 100000 - star.cost, #sess.data.pen))
	local shiny = PetMath.planFuse(CTX, owned, "Shiny", false, sess.data.copies, sess.data.coins, 0)
	t.ok(PetOps.commit(engineStore(sess, ctx), { uid = "e1", coins = shiny.cost, reason = "Fuse", spend = shiny.spend, patch = { finish = shiny.finish } }).ok)
	t.eq(owned.finish, "WetPaint"); t.eq(sess.data.copies.PuffBun, 15)
	local up = PetMath.planUpgrade(CTX, owned, 10, sess.data.coins, 0)
	local coins = sess.data.coins
	t.ok(PetOps.commit(engineStore(sess, ctx), { uid = "e1", coins = up.cost, reason = "PetUpgrade", patch = { petLevel = up.toLevel } }).ok)
	t.eq(owned.petLevel, up.toLevel); t.eq(sess.data.coins, coins - up.cost)
	t.ok(up.toLevel > 1 and up.toLevel <= 15, "a 1-star Common caps at 15")
	-- copies short by one: Engine refuses, nothing moves
	sess.data.copies.PuffBun = 9
	local before = state()
	t.eq(PetMath.planFuse(CTX, owned, "Star", false, sess.data.copies, sess.data.coins, 0).code, "NotEnoughCopies")
	t.ok(not PetOps.commit(engineStore(sess, ctx), { uid = "e1", coins = 10, reason = "Fuse", spend = { PuffBun = 10 }, patch = { star = 2 } }).ok)
	t.eq(state(), before)
end)

------------------------------------------------------------------------ upgrades and the lock
t.test("upgrade: coins for exactly the levels bought, or nothing at all", function()
	local w = newWorld()
	local store = storeFor(w, {})
	local plan = PetMath.planUpgrade(CTX, w.pen[1], 3, w.coins, 0)
	t.ok(PetOps.commit(store, { uid = "p1", coins = plan.cost, reason = "PetUpgrade", patch = { petLevel = plan.toLevel } }).ok)
	t.eq(w.pen[1].petLevel, 4); t.eq(w.coins, 1e9 - plan.cost)
	for _, kind in { "refuse", "throw", "lie" } do
		local before = snapshot(w)
		local again = PetMath.planUpgrade(CTX, w.pen[1], 2, w.coins, 0)
		local r = PetOps.commit(storeFor(w, { setProgress = kind }), { uid = "p1", coins = again.cost, reason = "PetUpgrade", patch = { petLevel = again.toLevel } })
		t.ok(not r.ok); t.eq(snapshot(w), before, kind)
	end
end)

t.test("the per-player lock refuses a second request while one is running and frees itself on error", function()
	local locks = PetOps.newLocks()
	local inner: any = nil
	local outer = PetOps.withLock(locks, "player", function()
		inner = PetOps.withLock(locks, "player", function()
			return { ok = true, code = "Ok" }
		end)
		t.ok(PetOps.withLock(locks, "someone else", function()
			return { ok = true, code = "Ok" }
		end).ok, "other players are not blocked")
		return { ok = true, code = "Ok" }
	end)
	t.ok(outer.ok); t.eq(inner.ok, false); t.eq(inner.code, "Busy")
	local res, err = PetOps.withLock(locks, "player", function()
		error("boom")
	end)
	t.eq(res.code, "Busy"); t.eq(res.error, nil, "the error text never goes to the client"); t.ok(string.find(err, "boom") ~= nil)
	t.ok(PetOps.withLock(locks, "player", function()
		return { ok = true, code = "Ok" }
	end).ok, "the lock was released after the error")
end)

return t.finish()
