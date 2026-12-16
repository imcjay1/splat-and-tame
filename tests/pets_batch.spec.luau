--!strict
-- Pass 10 multi-select, server side: BatchPets validation (PetBatch), the favourite list in the save, and the Engine
-- release rules (an equipped or favourite pet is never released, singly or in a batch).
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local PetBatch = require("../src/Server/Pets/PetBatch")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Remotes = require("../src/Shared/Contracts/Remotes") :: any
local Analytics = require("../src/Shared/Contracts/Analytics") :: any

local E, NOW = Env.E, Env.NOW
local newSession, ctxAt = Env.newSession, Env.ctxAt

local function set(list: { string }): { [string]: boolean }
	local s: { [string]: boolean } = {}
	for _, v in list do
		s[v] = true
	end
	return s
end

t.test("BatchPets contract: five args, a rate limit, owned by Pets; the analytics event is client reported", function()
	local r = Remotes.BatchPets
	t.ok(r ~= nil); t.eq(r.kind, "Function"); t.eq(r.dir, "C2S"); t.eq(r.owner, "Pets")
	t.eq(#r.args, 5); t.eq(r.args[2].type, "table"); t.eq(r.args[4].type, "integer")
	t.ok(r.limit.perSecond >= 1 and r.limit.burst >= 1)
	t.ok(string.find(r.notes, "Release", 1, true) ~= nil and string.find(r.notes, "Favourite", 1, true) ~= nil)
	t.ok(Analytics.Custom.PetMultiSelect ~= nil and Analytics.Custom.PetMultiSelect.clientReported == true)
end)

t.test("clean: a list of distinct strings, 1 to 50; anything else is Invalid", function()
	local list = PetBatch.clean({ "a", "b", "a" })
	t.ok(list ~= nil); t.eq(#(list :: any), 2, "duplicates dropped")
	t.eq(select(2, PetBatch.clean({})), "Invalid")
	t.eq(select(2, PetBatch.clean("a")), "Invalid")
	t.eq(select(2, PetBatch.clean({ "a", 3 })), "Invalid")
	t.eq(select(2, PetBatch.clean({ "" })), "Invalid")
	t.eq(select(2, PetBatch.clean({ string.rep("x", 65) })), "Invalid")
	t.eq(select(2, PetBatch.clean({ a = "x" })), "Invalid", "a map is not a list")
	local many: { string } = {}
	for i = 1, PetBatch.MAX do
		table.insert(many, "u" .. i)
	end
	t.ok(PetBatch.clean(many) ~= nil)
	table.insert(many, "one-more")
	t.eq(select(2, PetBatch.clean(many)), "Invalid", "more than the cap")
end)

t.test("classify: not owned and equipped pets are rejected for Release; favourites too", function()
	local owned, equipped, fav = set({ "a", "b", "c", "d" }), set({ "b" }), set({ "c" })
	local ids, skipped = PetBatch.classify("Release", { "a", "b", "c", "d", "ghost" }, owned, equipped, fav)
	t.eq(#ids, 2); t.eq(ids[1], "a"); t.eq(ids[2], "d")
	t.eq(skipped.b, "Equipped"); t.eq(skipped.c, "Favourite"); t.eq(skipped.ghost, "Invalid")
	-- other ops: ownership still matters, equipped / favourite do not
	local up = PetBatch.classify("Upgrade", { "b", "c", "ghost" }, owned, equipped, fav)
	t.eq(#up, 2)
	local ids2, sk2 = PetBatch.classify("Fuse", { "ghost" }, owned, equipped, fav)
	t.eq(#ids2, 0); t.eq(sk2.ghost, "Invalid")
	local eq, skEq = PetBatch.classify("Equip", { "a", "b" }, owned, equipped, fav)
	t.eq(#eq, 1); t.eq(skEq.b, "Equipped")
	local un, skUn = PetBatch.classify("Unequip", { "a", "b" }, owned, equipped, fav)
	t.eq(#un, 1); t.eq(un[1], "b"); t.eq(skUn.a, "NotEquipped")
	t.eq(#PetBatch.classify("Favourite", { "a", "ghost" }, owned, equipped, fav), 1)
	t.ok(PetBatch.OPS.Release and not PetBatch.OPS.Sell)
	t.ok(PetBatch.FUSE_ACTIONS.Star and not PetBatch.FUSE_ACTIONS.Mega)
	local without = PetBatch.without({ "x", "y", "z" }, { "y" })
	t.eq(#without, 2); t.eq(without[2], "z")
end)

t.test("old saves gain an empty favourite list; stale uids are dropped; the client sees the list", function()
	local old: any = PlayerData.default(NOW)
	old.pets = { equipped = {}, slots = 1 } -- a save from before pass 10
	local m = PlayerData.migrate(old, NOW)
	t.eq(type(m.pets.locked), "table"); t.eq(#m.pets.locked, 0)
	local d: any = PlayerData.default(NOW)
	table.insert(d.pen, { uid = "u1", creatureId = "PuffBun", rarity = "Common", finish = "None", tamedAt = NOW, islandId = "Meadow", stageOrder = 1, petXp = 0, petLevel = 1, star = 0 })
	d.pets.locked = { "u1", "gone", "u1" }
	local m2 = PlayerData.migrate(d, NOW)
	t.eq(#m2.pets.locked, 1); t.eq(m2.pets.locked[1], "u1")
	local cs = PlayerData.toClientState(m2, 0, 8, {}, {}) :: any
	t.eq(cs.pets.locked[1], "u1")
end)

t.test("Engine: a favourite or equipped pet is never released; releaseMany frees only the rest and pays once", function()
	local s, ctx = newSession(), ctxAt(NOW)
	local a = Env.tame(s, ctx, "PuffBun", nil, { source = "Tag" })
	local b = Env.tame(s, ctx, "PuffBun", nil, { source = "Tag" })
	local c = Env.tame(s, ctx, "PuffBun", nil, { source = "Tag" })
	local d = Env.tame(s, ctx, "PuffBun", nil, { source = "Tag" })
	s.data.pets.equipped = { b.uid }
	t.ok(E.setPetLocked(s, ctx, c.uid, true).ok)
	t.eq(E.setPetLocked(s, ctx, "ghost", true).code, "Invalid")
	t.eq(E.release(s, ctx, c.uid).code, "Favourite", "single release of a favourite")
	t.eq(E.release(s, ctx, b.uid).code, "Locked", "single release of an equipped pet")
	s.data.coins = 0
	local r = E.releaseMany(s, ctx, { a.uid, b.uid, c.uid, d.uid, "ghost" })
	t.ok(r.ok)
	t.eq(#r.data.released, 2)
	t.eq(r.data.skipped[b.uid], "Locked"); t.eq(r.data.skipped[c.uid], "Favourite"); t.eq(r.data.skipped.ghost, "Invalid")
	t.eq(s.data.coins, r.data.coinsGained); t.ok(r.data.coinsGained > 0)
	t.eq(#s.data.pen, 2)
	-- unlocking makes it releasable again
	t.ok(E.setPetLocked(s, ctx, c.uid, false).ok)
	t.eq(#s.data.pets.locked, 0)
	t.ok(E.release(s, ctx, c.uid).ok)
end)

return t.finish()
