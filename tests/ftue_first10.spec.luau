--!strict
-- Pass 10 first session (docs/first_session10.md): Config.FirstSession is valid, the very first tame sparkles and
-- only that one, the starter nest gives two free pods per account in the right order, and the retimed gift ladder
-- pays the same coins as before.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local Schema = require("../src/Shared/Config/Schema")
local FS = require("../src/Shared/Config/FirstSession") :: any
local Sessions = require("../src/Shared/Config/Sessions") :: any
local Retention = require("../src/Shared/Config/Retention") :: any
local Eggs = require("../src/Shared/Config/Eggs") :: any
local Finishes = require("../src/Shared/Config/Finishes") :: any
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local SN = require("../src/Server/Retention/StarterNestLogic")

t.test("Config.FirstSession is valid", function()
	local errs: { string } = {}
	Schema.validateFirstSession(FS, Finishes, Retention.nest.tiers, Eggs.Eggs, function(fmt: string, ...)
		table.insert(errs, string.format(fmt, ...))
	end)
	t.eq(#errs, 0, table.concat(errs, "; "))
	local bad = table.clone(FS)
	bad.starterNest = table.clone(FS.starterNest)
	bad.starterNest.tier = "Forever"
	local n = 0
	Schema.validateFirstSession(bad, Finishes, Retention.nest.tiers, Eggs.Eggs, function()
		n += 1
	end)
	t.ok(n > 0, "an unknown nest tier is refused")
end)

t.test("the very first tame lands Shiny; the second rolls as normal", function()
	local s = Env.newSession()
	local ctx = Env.ctxAt(Env.NOW)
	local r1 = Env.tame(s, ctx, "PuffBun", "None", { firstEver = true, stageOrder = 1 })
	t.eq(r1.finish, FS.firstTameFinish, "first tame variant")
	local r2 = Env.tame(s, ctx, "PuffBun", "None", { firstEver = true, stageOrder = 1 })
	t.eq(r2.finish, "None", "a second reserved-looking tame is not forced")
	local s2 = Env.newSession()
	local r3 = Env.tame(s2, ctx, "PuffBun", "None", { stageOrder = 1 })
	t.eq(r3.finish, "None", "without the flag nothing changes")
end)

t.test("starter nest: Quick at minute 3 of the first session, Overnight once collected, never twice", function()
	local d: any = PlayerData.default(Env.NOW)
	local cfg = FS.starterNest
	t.eq(SN.due(d, cfg, cfg.minute - 0.1, true), nil, "not before its minute")
	t.eq(SN.due(d, cfg, cfg.minute + 5, false), nil, "never outside the first session")
	t.eq(SN.due(d, cfg, cfg.minute, true), "Starter")
	t.eq(SN.place(d, cfg, "Starter", Env.NOW), cfg.tier)
	t.eq(d.nest.slots["1"].tierId, cfg.tier)
	t.eq(d.nest.slots["1"].eggId, cfg.eggId)
	t.eq(SN.due(d, cfg, 20, true), nil, "the slot is busy")
	d.nest.slots["1"] = nil -- collected
	t.eq(SN.due(d, cfg, 20, false), "Overnight", "the overnight egg follows, in any session")
	t.eq(SN.place(d, cfg, "Overnight", Env.NOW), cfg.thenTier)
	d.nest.slots["1"] = nil
	t.eq(SN.due(d, cfg, 40, true), nil, "two pods per account, ever")
	t.eq(SN.place(d, cfg, "Starter", Env.NOW), nil, "a repeat place is refused")
	-- a player who nested their own pod first: the starter waits for the slot
	local d2: any = PlayerData.default(Env.NOW)
	d2.nest.slots["1"] = { eggId = "MeadowPod", poolIsland = "Meadow", stageOrder = 1, luckBonus = 1, tierId = "Nap", startedAt = Env.NOW }
	t.eq(SN.due(d2, cfg, 10, true), nil)
end)

t.test("the nested starter pod hatches through the real CollectNest", function()
	local s = Env.newSession()
	local ctx = Env.ctxAt(Env.NOW)
	t.eq(SN.place(s.data, FS.starterNest, "Starter", Env.NOW), FS.starterNest.tier)
	local tierMinutes = 0
	for _, tier in Retention.nest.tiers do
		if tier.id == FS.starterNest.tier then
			tierMinutes = tier.minutes
		end
	end
	t.eq(Env.E.collectNest(s, ctx, 1).code, "NotReady")
	local later = Env.ctxAt(Env.NOW + tierMinutes * 60 + 1)
	local res = Env.E.collectNest(s, later, 1)
	t.ok(res.ok, "collected: " .. tostring(res.code))
	t.eq(SN.due(s.data, FS.starterNest, 15, true), "Overnight")
end)

t.test("the pass 10 gift ladder pays the same pods, points, luck and spin as pass 9, with 10 to 16% of a gate in coins", function()
	local coins, pods, points, luck, spins = 0, 0, 0, 0, 0
	for _, g in Sessions.gifts do
		coins += g.reward.gateFraction or 0
		pods += if g.reward.pod == "CurrentIsland" then 1 else 0
		points += g.reward.points or 0
		luck += g.reward.luckMinutes or 0
		spins += g.reward.spins or 0
	end
	t.ok(coins >= 0.10 and coins <= 0.16, string.format("coins: %.3f of a gate a session", coins))
	t.eq(pods, 1)
	t.eq(points, 1)
	t.eq(luck, 10)
	t.eq(spins, 1)
	t.ok(Sessions.gifts[#Sessions.gifts].minute <= 30, "the ladder still stops by 30 minutes")
end)

return t.finish()
