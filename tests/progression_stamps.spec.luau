--!strict
-- Pass 9 Stage Stamps (docs/retention9.md R5): the stamp sets, the claim on a tame, skill points every 5, the backfill
-- on load, the save field and the hint the gate approach card reads.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Schema = require("../src/Shared/Config/Schema")
local SS = require("../src/Shared/Logic/StageStamps")
local Analytics = require("../src/Shared/Contracts/Analytics")
local Events = require("../src/Shared/Contracts/Events")

local Config, E, NOW = Env.Config, Env.E, Env.NOW
local newSession, ctxAt = Env.newSession, Env.ctxAt
local cfg = Config.Retention.stamps
local lk = { creatureById = Config.CreatureById, rarityById = Config.RarityById, maxRank = SS.maxRank(Config.RarityById, cfg.maxRarity) }

local function named(list: { any }, name: string, field: string?): { any }
	local out = {}
	for _, e in list do
		if (e[field or "name"]) == name then
			table.insert(out, e.payload or e.params or e)
		end
	end
	return out
end

local function setOf(stageId: string): { string }
	return SS.set(Config.StageById[stageId], lk)
end

t.test("config: Epic is the rarest that counts, a point every 5, and Schema refuses a Legendary set", function()
	t.eq(cfg.maxRarity, "Epic")
	t.eq(cfg.pointEvery, 5)
	t.eq(lk.maxRank, Config.RarityById.Epic.rank)
	local errs: { string } = {}
	local bad = table.clone(Config.Retention)
	bad.stamps = table.clone(cfg)
	bad.stamps.maxRarity = "Legendary"
	local c2 = table.clone(Config)
	c2.Retention = bad
	c2.Onboarding = require("../src/Shared/Config/Onboarding")
	c2.Rebalance = require("../src/Shared/Config/Rebalance")
	Schema.validatePass4(c2, function(fmt: string, ...)
		table.insert(errs, string.format(fmt, ...))
	end)
	local found = false
	for _, e in errs do
		if string.find(e, "Retention.stamps.maxRarity", 1, true) then
			found = true
		end
	end
	t.ok(found, "Schema flags maxRarity = Legendary")
end)

t.test("sets: every stage has one, no Legendary or rarer, nothing that cannot spawn there", function()
	t.eq(SS.total(Config.Stages, lk), #Config.Stages, "80 stamps")
	for _, st in Config.Stages do
		local set = SS.set(st, lk)
		t.ok(#set >= 1, st.id .. " has a stamp set")
		for _, id in set do
			local c = Config.CreatureById[id]
			t.ok(Config.RarityById[c.rarity].rank <= 4, st.id .. ": " .. id .. " is Epic or commoner")
			t.ok((st.rarityWeights[c.rarity] or 0) > 0, st.id .. ": " .. id .. " can spawn there")
		end
	end
	-- Meadow_03 lists an Epic its band (ceiling Rare) never spawns: it is not in the set
	for _, id in Config.StageById.Meadow_03.species do
		local c = Config.CreatureById[id]
		if (Config.StageById.Meadow_03.rarityWeights[c.rarity] or 0) == 0 then
			t.ok(table.find(setOf("Meadow_03"), id) == nil, id .. " left out of Meadow_03")
		end
	end
	-- a stage with a Legendary in its species list keeps it out
	local withLegend = 0
	for _, st in Config.Stages do
		for _, id in st.species do
			if Config.CreatureById[id].rarity == "Legendary" then
				withLegend += 1
				t.ok(table.find(SS.set(st, lk), id) == nil, st.id .. " leaves its Legendary " .. id .. " out")
			end
		end
	end
	t.ok(withLegend > 0, "the rule was exercised")
end)

t.test("a fresh player sees 0 of n on Meadow_01, and the hint names what is missing", function()
	local s = newSession()
	local h = E.stampHint(s, "Meadow_01") :: any
	t.ok(h ~= nil)
	t.eq(h.have, 0); t.eq(h.total, #setOf("Meadow_01")); t.eq(h.need, h.total); t.eq(h.stamped, false)
	t.eq(h.missing[1], "PuffBun")
	t.eq(E.stampHint(s, "Nowhere_99"), nil)
end)

t.test("the two starters stamp Meadow_01 with coins, XP, a StageStamp notify and one event", function()
	local s, ctx = newSession(), ctxAt(NOW)
	Env.tame(s, ctx, "Acornip", nil, { stageOrder = 1 })
	t.eq(s.data.stamps.Meadow_01, nil, "one of two")
	local coins0 = s.data.coins
	Env.tame(s, ctx, "PuffBun", nil, { stageOrder = 1 })
	t.eq(s.data.stamps.Meadow_01, true)
	t.ok(s.queue.dirty.stamps, "stamps patched")
	local n = named(s.queue.notifies, "StageStamp", "key")
	t.eq(#n, 1)
	t.eq(n[1].stageId, "Meadow_01"); t.eq(n[1].total, 1); t.eq(n[1].points, 0); t.eq(n[1].untilPoint, 4)
	t.ok(n[1].coins > 0 and s.data.coins >= coins0 + n[1].coins - 1, "stamp coins paid")
	t.ok(n[1].xp > 0, "stamp XP")
	local ev = named(s.queue.events, "StageStampEarned")
	t.eq(#ev, 1); t.eq(ev[1].source, "Tame"); t.eq(ev[1].count, 1)
	t.ok(Events.Names.StageStampEarned ~= nil and Analytics.Custom.StampEarned ~= nil and Analytics.Custom.StampsBackfilled ~= nil)
	-- a second PuffBun is not new to the Index: nothing more
	s.queue.notifies = {}
	Env.tame(s, ctx, "PuffBun", nil, { stageOrder = 1 })
	t.eq(#named(s.queue.notifies, "StageStamp", "key"), 0)
end)

t.test("catching the last missing species of Meadow_04 grants exactly one stamp, once", function()
	local s, ctx = newSession(), ctxAt(NOW)
	Env.openStages(s, 4)
	local set = setOf("Meadow_04")
	for i = 1, #set - 1 do
		Env.tame(s, ctx, set[i], nil, { stageOrder = 4 })
	end
	t.ok(s.data.stamps.Meadow_04 ~= true, "not yet")
	local before = SS.count(s.data.stamps)
	s.queue.notifies = {}
	Env.tame(s, ctx, set[#set], nil, { stageOrder = 4 })
	t.eq(s.data.stamps.Meadow_04, true)
	local landed = named(s.queue.notifies, "StageStamp", "key")
	local forM4 = 0
	for _, p in landed do
		if p.stageId == "Meadow_04" then
			forM4 += 1
		end
	end
	t.eq(forM4, 1, "one Meadow_04 stamp")
	t.ok(SS.count(s.data.stamps) > before)
	s.queue.notifies = {}
	Env.tame(s, ctx, set[#set], nil, { stageOrder = 4 })
	t.eq(#named(s.queue.notifies, "StageStamp", "key"), 0, "never twice")
	t.eq(E.stampHint(s, "Meadow_04").stamped, true)
end)

t.test("every 5th stamp gives one skill point (bonusPoints), and the notify says so", function()
	local s, ctx = newSession(), ctxAt(NOW)
	Env.openStages(s, 20)
	local p0 = s.data.bonusPoints
	local points = 0
	-- catch Meadow stage sets in order until 5 stamps are in
	for _, st in Config.Stages do
		if SS.count(s.data.stamps) >= 5 then
			break
		end
		for _, id in SS.set(st, lk) do
			if s.data.index[id] == nil then
				Env.tame(s, ctx, id, nil, { stageOrder = st.order })
				for _, n in named(s.queue.notifies, "StageStamp", "key") do
					points += n.points
				end
				s.queue.notifies = {}
			end
		end
	end
	local count = SS.count(s.data.stamps)
	t.ok(count >= 5)
	t.eq(s.data.bonusPoints - p0, math.floor(count / 5), "one point per 5 stamps")
	t.eq(points, math.floor(count / 5), "the notifies carry the points")
	t.eq(SS.pointsBetween(4, 5, 5), 1); t.eq(SS.pointsBetween(5, 9, 5), 0); t.eq(SS.pointsBetween(3, 11, 5), 2)
	t.eq(SS.untilNextPoint(0, 5), 5); t.eq(SS.untilNextPoint(4, 5), 1); t.eq(SS.untilNextPoint(5, 5), 5)
end)

t.test("an old save without stamps gains the field, and the backfill on load claims what it already earned", function()
	-- a save from before pass 9: index with Meadow_01..02 caught, no stamps field at all
	local old = PlayerData.default(NOW) :: any
	old.stamps = nil
	old.index = {
		PuffBun = { count = 9, firstAt = NOW, finishes = { None = true } },
		Clovertoe = { count = 3, firstAt = NOW, finishes = { None = true } },
		Mudlet = { count = 2, firstAt = NOW, finishes = { None = true } },
		Acornip = { count = 2, firstAt = NOW, finishes = { None = true } },
	}
	old.bonusPoints = 2
	local m = PlayerData.migrate(old, NOW) :: any
	t.eq(type(m.stamps), "table", "fillMissing adds stamps")
	t.eq(next(m.stamps), nil, "empty until the load claims")
	t.eq(m.version, PlayerData.VERSION, "no version bump needed")
	local cs = PlayerData.toClientState(m, 0, 10, {}) :: any
	t.eq(type(cs.stamps), "table", "client state carries stamps")

	local s = Env.Engine.newSession(m, 77)
	local ctx = ctxAt(NOW)
	local coins0 = s.data.coins
	E.onLoad(s, ctx)
	t.eq(s.data.stamps.Meadow_01, true)
	t.eq(s.data.stamps.Meadow_02, true)
	t.eq(s.data.coins, coins0, "backfill pays no coins")
	t.eq(#named(s.queue.notifies, "StageStamp", "key"), 0, "no stamp cards for old stamps")
	local bf = named(s.queue.notifies, "StageStampBackfill", "key")
	t.eq(#bf, 1); t.eq(bf[1].count, 2); t.eq(bf[1].points, 0)
	local ev = named(s.queue.events, "StageStampEarned")
	t.eq(#ev, 1, "one analytics event for the lot"); t.eq(ev[1].source, "Backfill"); t.eq(ev[1].count, 2)
	-- idempotent: a second load claims nothing
	s.queue.notifies, s.queue.events = {}, {}
	E.onLoad(s, ctx)
	t.eq(#named(s.queue.notifies, "StageStampBackfill", "key"), 0)
	t.eq(s.data.bonusPoints, 2)
end)

t.test("backfill gives the skill points of the stamps it claims", function()
	local s = newSession()
	-- catch every species of the first 10 Meadow stage sets straight into the Index
	for i = 1, 10 do
		for _, id in SS.set(Config.Stages[i], lk) do
			s.data.index[id] = { count = 1, firstAt = NOW, finishes = { None = true } }
		end
	end
	local p0 = s.data.bonusPoints
	E.onLoad(s, ctxAt(NOW))
	local n = SS.count(s.data.stamps)
	t.ok(n >= 10)
	t.eq(s.data.bonusPoints - p0, math.floor(n / 5))
	t.ok(s.queue.dirty.bonusPoints)
end)

t.test("a species with no model in the place yet never blocks a stamp (Cherrynip, Meadow_08)", function()
	local st = Config.StageById.Meadow_08
	t.ok(table.find(SS.set(st, lk), "Cherrynip") ~= nil)
	local real = table.clone(lk) :: any
	real.isReady = function(c: any): boolean
		return c.id ~= "Cherrynip"
	end
	local set = SS.set(st, real)
	t.eq(table.find(set, "Cherrynip"), nil)
	t.eq(#set, #SS.set(st, lk) - 1)
end)

t.test("rebirth keeps stamps; a dev reset clears them and patches the path", function()
	local s, ctx = newSession(), ctxAt(NOW)
	Env.tame(s, ctx, "Acornip", nil, { stageOrder = 1 })
	Env.tame(s, ctx, "PuffBun", nil, { stageOrder = 1 })
	PlayerData.resetForRebirth(s.data, 0)
	t.eq(s.data.stamps.Meadow_01, true)
	s.queue.dirty = {}
	E.devReset(s, NOW)
	t.eq(next(s.data.stamps), nil)
	t.ok(s.queue.dirty.stamps)
end)

t.test("hint and progress: missing in set order, old index entries without a count still count", function()
	local st = Config.StageById.Meadow_02
	local p = SS.progress(st, lk, { PuffBun = { firstAt = 1 } }, {})
	t.eq(p.have, 1); t.eq(p.total, 4); t.eq(p.need, 3); t.eq(p.missing[1], "Clovertoe"); t.eq(p.complete, false)
	local h = SS.hint(st, lk, nil, { Meadow_02 = true }) :: any
	t.eq(h.stamped, true, "a claimed stamp reads as stamped")
	t.eq(SS.hint(nil, lk, nil, nil), nil)
	t.eq(SS.count({ Meadow_01 = true, Bogus = true }, Config.StageById), 1, "unknown ids do not count")
end)

return t.finish()
