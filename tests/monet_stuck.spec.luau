--!strict
-- GateStuck detection timing and the GateStuck offer rules (world spec 4.5 item 9).
local t = require("./lib/t")
local S = require("../src/Server/Commerce/StuckLogic")
local Economy = require("../src/Shared/Config/Economy")
local Contract = require("../src/Shared/Contracts/Analytics")

local cfg = S.fromEconomy(Economy.offers.gateStuck)
local gate: S.Gate = { stageId = "Meadow_04", x = 0, y = 0, z = 0, coins = 1000 }

-- Samples every 2 s from t0 with the given coins; returns the time of the first Stuck result.
local function runFor(s: S.State, from: number, to: number, coins: number, g: S.Gate?): (number?, S.Stuck?)
	local now = from
	while now <= to do
		local r = S.sample(s, cfg, now, g, coins)
		if r then
			return now, r
		end
		now += 2
	end
	return nil, nil
end

t.test("config comes from Economy", function()
	t.eq(cfg.radius, 24)
	t.eq(cfg.seconds, 60)
	t.eq(cfg.shortFraction, 0.5)
end)

t.test("fires exactly when the streak reaches the configured seconds", function()
	local s = S.newState()
	local at, r = runFor(s, 100, 400, 100, gate)
	t.eq(at, 160, "first sample at 100 starts the streak, fires 60 s later")
	t.eq((r :: S.Stuck).stageId, "Meadow_04")
end)

t.test("value is the fraction of coins short", function()
	t.eq(S.shortOf(100, 1000), 0.9)
	t.eq(S.shortOf(0, 1000), 1)
	t.eq(S.shortOf(2000, 1000), 0, "never negative")
	t.eq(S.shortOf(5, 0), 0, "no cost")
	local s = S.newState()
	local _, r = runFor(s, 0, 100, 250, gate)
	t.eq((r :: S.Stuck).fraction, 0.75)
end)

t.test("not stuck at or above the short fraction", function()
	local s = S.newState()
	local at = runFor(s, 0, 600, 500, gate)
	t.eq(at, nil, "exactly 50 percent is not short")
	t.eq((runFor(S.newState(), 0, 600, 499, gate)), 60)
end)

t.test("walking away or earning enough restarts the timer", function()
	local s = S.newState()
	t.eq((runFor(s, 0, 56, 100, gate)), nil)
	t.eq(S.sample(s, cfg, 58, nil, 100), nil, "left the radius")
	t.eq((runFor(s, 60, 116, 100, gate)), nil, "streak restarted at 60, not 0")
	t.eq((runFor(s, 118, 130, 100, gate)), 120, "fires 60 s after the restart")
	local s2 = S.newState()
	runFor(s2, 0, 50, 100, gate)
	S.sample(s2, cfg, 52, gate, 900) -- now holding 90 percent
	t.eq((runFor(s2, 54, 112, 100, gate)), nil)
end)

t.test("switching to another gate restarts the timer", function()
	local s = S.newState()
	runFor(s, 0, 50, 100, gate)
	local other: S.Gate = { stageId = "Meadow_05", x = 0, y = 0, z = 0, coins = 2000 }
	t.eq(S.sample(s, cfg, 52, other, 100), nil)
	t.eq((runFor(s, 54, 110, 100, other)), nil)
	t.eq((runFor(s, 112, 120, 100, other)), 112)
end)

t.test("one event per streak", function()
	local s = S.newState()
	t.eq((runFor(s, 0, 60, 100, gate)), 60)
	t.eq((runFor(s, 62, 1000, 100, gate)), nil, "still standing there: no repeat")
end)

t.test("a repeat streak on the same stage waits for the refire window", function()
	local s = S.newState()
	t.eq((runFor(s, 0, 60, 100, gate)), 60)
	S.sample(s, cfg, 70, nil, 100) -- walk off, streak breaks
	t.eq((runFor(s, 72, 200, 100, gate)), nil, "inside refireSeconds of the last event")
	S.sample(s, cfg, 700, nil, 100)
	t.eq((runFor(s, 702, 800, 100, gate)), 762, "after the window it can fire again")
end)

t.test("nearest picks the closest gate in radius and ignores free gates", function()
	local gates: { S.Gate } = {
		{ stageId = "A", x = 20, y = 0, z = 0, coins = 100 },
		{ stageId = "B", x = 10, y = 0, z = 0, coins = 100 },
		{ stageId = "C", x = 1, y = 0, z = 0, coins = 0 },
		{ stageId = "D", x = 40, y = 0, z = 0, coins = 100 },
	}
	local n = S.nearest(gates, 0, 0, 0, 24)
	t.ok(n ~= nil)
	t.eq((n :: S.Gate).stageId, "B")
	t.eq(S.nearest(gates, 100, 0, 0, 24), nil)
	t.eq(S.nearest({}, 0, 0, 0, 24), nil)
end)

-------------------------------------------------------------------- offer
-- robux12: which item, and when a pop-up may show at all, is Commerce/OfferLogic (tests/robux12_rules.spec.luau).
t.test("the gate moment offers the item Economy names", function()
	local Store = require("../src/Shared/Config/Store") :: any
	t.eq(Store.offers.moments.GateStuck[1], (Economy :: any).offers.gateStuck.offerId)
end)

t.test("GateStuck is a contract custom event with one field", function()
	local spec = Contract.Custom.GateStuck
	t.ok(spec ~= nil)
	t.eq(#spec.fields, 1)
	t.eq(spec.fields[1], "stageId")
	t.ok(Contract.Custom.StageUnlocked ~= nil)
	t.eq(Contract.Progression.StageReached, "StageReached")
	t.eq(Contract.Funnel[10].name, "Stage3Unlocked")
end)

return t.finish()
