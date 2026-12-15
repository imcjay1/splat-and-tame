--!strict
-- Pass 10 first-day targets (docs/first_session10.md), on the live Config through tests/lib/session_model.luau:
-- predicted median first-day minutes >= 15, p25 >= 8, D1 return >= 30%, and the first-minute beats on time.
-- A change that adds dead air, a card before the first tame or drops a come-back hook fails here.
local t = require("./lib/t")
local SM = require("./lib/session_model")
local Onboarding = require("../src/Shared/Config/Onboarding") :: any
local FirstSessionPlan = require("../src/Client/UI/FirstSessionPlan")
local Retention = require("../src/Shared/Config/Retention") :: any
local Economy = require("../src/Shared/Config/Economy") :: any

local P = SM.predict()

t.test("first day: median >= 15 min, p25 >= 8 min, D1 >= 30%", function()
	t.ok(P.median >= 15, string.format("median %.1f min", P.median))
	t.ok(P.p25 >= 8, string.format("p25 %.1f min", P.p25))
	t.ok(P.d1 >= 0.30, string.format("D1 %.1f%%", P.d1 * 100))
end)

t.test("the Config.FirstSession layer is what lifts it (features off is lower)", function()
	local off = SM.predict({ features = false })
	t.ok(P.d1 > off.d1 + 0.05, string.format("D1 %.1f%% vs %.1f%% without", P.d1 * 100, off.d1 * 100))
	t.ok(P.p25 > off.p25, "p25 rises with the arrival and the sparkle first tame")
end)

t.test("first 60 s to 10 min: tame by 20 s, reward by 30 s, upgrade by 90 s, reveal by 4 min, gate by 10 min", function()
	t.ok(P.firstTameSeconds <= 20, string.format("first tame %.0f s", P.firstTameSeconds))
	local beats = SM.beats(1)
	local function first(pred: (any) -> boolean): number
		for _, b in beats do
			if pred(b) then
				return b.t
			end
		end
		return math.huge
	end
	t.ok(first(function(b) return b.class == "reward" or b.kind == "FirstTame" end) <= 30, "a visible reward by 30 s")
	t.ok(first(function(b) return b.kind == "Stand" end) <= 90, "first upgrade by 90 s")
	t.ok(first(function(b) return (b.kind == "Species" or b.kind == "Pod") and b.t > 20 end) <= 240, "a new creature or hatch by 4 min")
	t.ok(first(function(b) return b.kind == "Gate" end) <= 600, "a gate reveal by 10 min")
end)

t.test("no card before the first tame, and no dead stretch over 2 minutes in the first 10", function()
	for _, step in Onboarding.steps do
		if step.popup then
			t.ok(step.targetMinute * 60 > P.firstTameSeconds, step.id .. " is a card before the first tame")
		end
	end
	for _, g in P.gaps do
		if g.from < 600 then
			t.ok(g.seconds <= 120, string.format("dead air %.1f -> %.1f min", g.from / 60, g.to / 60))
		end
	end
end)

t.test("tame milestones land in the quiet minutes 17, 23 and 28 (visible goals the player acts on, 4% of a gate each)", function()
	local Ret = require("../src/Shared/Config/Retention") :: any
	local have: { [number]: boolean } = {}
	for _, n in Ret.milestones.tames do
		have[n] = true
	end
	t.ok(have[120] and have[160] and have[200], "steps at 120, 160 and 200 tames")
	for _, n in { 120, 160, 200 } do
		t.ok(Ret.milestones.tameRewardAt[n].gateFraction <= 0.04, "4% of a gate a step")
	end
	-- beats at minutes 15 to 30 never leave a gap over 3 minutes
	for seed = 1, SM.K.seeds do
		local last = 15 * 60
		for _, b in SM.beats(seed) do
			if b.class ~= "minor" and b.t >= 15 * 60 and b.t <= 1800 then
				t.ok(b.t - last <= 180, string.format("seed %d: %.0f s dead before minute %.1f", seed, b.t - last, b.t / 60))
				last = b.t
			end
		end
	end
end)

t.test("harsh constants (15%% bounce, 4%% to 2.8%% base): median and D1 hold, p25 is reported", function()
	local H = SM.predict({ k = SM.HARSH })
	t.ok(H.median >= 15, string.format("harsh median %.1f", H.median))
	t.ok(H.d1 >= 0.30, string.format("harsh D1 %.1f%%", H.d1 * 100))
	t.ok(H.p25 >= 7, string.format("harsh p25 %.1f", H.p25)) -- target 8: see docs/first_session10.md
	t.ok(H.p25 < P.p25, "harsh is harsher")
end)

t.test("tomorrow toast: the overnight egg wins over the gift; the gift names tomorrow's day", function()
	local words = { coins = "a bag of coins", luck = "{minutes} min luck boost", egg = "a free {name}", podFallback = "pod" }
	local now = 1_800_000_000
	local today = now // 86400
	local state: any = { daily = { streak = 1, lastClaimDay = today }, nest = { slots = {} } }
	local key, params = FirstSessionPlan.tomorrow(state, Retention.nest.tiers, Economy.dailyGift, {}, now, words)
	t.eq(key, "TomorrowGift")
	t.eq(params.day, 2)
	t.eq(params.gift, "10 min luck boost")
	state.nest.slots["1"] = { tierId = "Overnight", startedAt = now - 60 }
	key, params = FirstSessionPlan.tomorrow(state, Retention.nest.tiers, Economy.dailyGift, {}, now, words)
	t.eq(key, "TomorrowNest")
	t.eq(params.time, "7h 59m")
	local k2 = FirstSessionPlan.nestNews({}, { ["ftue:starterNest"] = true }, state, Retention.nest.tiers, now)
	t.eq(k2, "StarterNestStarter")
	t.eq(FirstSessionPlan.nestNews({ ["ftue:starterNest"] = true }, { ["ftue:starterNest"] = true }, state, Retention.nest.tiers, now), nil)
	t.ok(FirstSessionPlan.isFirst({ stats = { tames = 0, playSeconds = 5000 } }, 600))
	t.ok(not FirstSessionPlan.isFirst({ stats = { tames = 40, playSeconds = 5000 } }, 600))
end)

return t.finish()
