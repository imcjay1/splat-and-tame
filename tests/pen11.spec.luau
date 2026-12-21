--!strict
-- Pass 11 (pen11): no hard pen block in the first 10 minutes. FirstSession.penOverflow lets the first tames overflow
-- the pen with resting creatures (no extra income, nothing lost); the real full signal still fires at the capacity.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local E, NOW = Env.E, Env.NOW
local FS = (Env.Config :: any).FirstSession
local newSession, ctxAt = Env.newSession, Env.ctxAt

t.test("a new player can tame past the 8-slot pen: nothing is released, extras rest", function()
	local s, ctx = newSession(), ctxAt(NOW)
	local cap = E.penCapacity(s)
	local ov = FS.penOverflow
	t.ok(ov ~= nil and ov.slots >= 4, "overflow is configured")
	for i = 1, cap + ov.slots do
		local r = Env.tame(s, ctx, "PuffBun", nil, { source = "Tag" })
		t.eq(r.penFull, false, "tame " .. i .. " is kept")
	end
	t.eq(#s.data.pen, cap + ov.slots)
	t.eq(#E.restingUids(s), ov.slots, "the extras rest, so pacing income is unchanged")
	t.eq(#E.earningPen(s), cap)
end)

t.test("the full signal fires once at the true capacity, not at the overflow", function()
	local s, ctx = newSession(), ctxAt(NOW)
	local cap = E.penCapacity(s)
	for _ = 1, cap + 3 do
		Env.tame(s, ctx, "PuffBun", nil, { source = "Tag" })
	end
	local n = 0
	for _, x in s.queue.notifies do
		if x.key == "PenFull" then
			n += 1
		end
	end
	t.eq(n, 1, "one PenFull notify, at capacity")
end)

t.test("a veteran (past the overflow window) gets the normal hard rule, and still gets a result", function()
	local s, ctx = newSession(), ctxAt(NOW)
	s.data.stats.tames = FS.penOverflow.tames + 1
	local cap = E.penCapacity(s)
	for _ = 1, cap do
		Env.tame(s, ctx, "PuffBun", nil, { source = "Tag" })
	end
	local r = Env.tame(s, ctx, "PuffBun", nil, { source = "Tag" })
	t.eq(r.penFull, true)
	t.eq(#s.data.pen, cap)
	t.ok(r ~= nil and r.creatureId == "PuffBun", "never silent: a result still comes back")
end)

t.test("DevHooks forcetier is not the jackpot beat", function()
	local LuckTier = require("../src/Server/Data/LuckTier") :: any
	local E2: any = { luck = function() return 1 end }
	LuckTier.install(E2, { Config = { LuckTiers = require("../src/Shared/Config/LuckTiers") }, Logic = { Luck = require("../src/Shared/Logic/Luck") },
		touch = function() end, spend = function() end, tree = function() return 0 end })
	local s: any = { data = { stats = { tames = 50 }, luck = { stand = 0, jackpot = true, upgrades = 0 }, boosts = {} } }
	local ctx: any = { rng = function() return 0.999 end }
	s.devForceTier = "Gold"
	local r = E2.rollLuckTier(s, ctx, {})
	t.eq(r.tier, "Gold")
	t.ok(r.forced ~= true, "forced tiers show the normal tier popup (forced = jackpot only)")
	local j = E2.rollLuckTier(s, ctx, { forceTier = "Rainbow" })
	t.eq(j.forced, true, "a real forced jackpot stays forced")
end)


return t.finish()
