--!strict
-- Pass 9 reward budget (Config.EconBudget, Logic/EconBudget, docs/economy9.md).
local t = require("./lib/t")
local EconBudget = require("../src/Shared/Logic/EconBudget")
local Schema = require("../src/Shared/Config/Schema")
local Cfg = require("../src/Shared/Config/EconBudget") :: any
local Stages = require("../src/Shared/Config/Stages") :: { any }
local Economy = require("../src/Shared/Config/Economy") :: any
local Progression = require("../src/Shared/Config/Progression") :: any
local Achievements = require("../src/Shared/Config/Achievements") :: any

local Config = { EconBudget = Cfg, Stages = Stages, Economy = Economy, Progression = Progression }

local function gateOf(st: any): number
	for _, g in st.gate do
		if g.kind == "Coins" then
			return g.amount
		end
	end
	return 0
end

t.test("the shipped budget holds: under 15% of an hour, pods and luck under their caps", function()
	t.eq(#EconBudget.check(Cfg), 0, table.concat(EconBudget.check(Cfg), "; "))
	t.ok(EconBudget.totalShare(Cfg) <= Cfg.extraShareCap + 1e-9)
	local errs = {}
	Schema.validateEconBudget(Cfg, function(fmt: string, ...: any)
		table.insert(errs, string.format(fmt, ...))
	end)
	t.eq(#errs, 0, table.concat(errs, "; "))
	for _, id in { "PlaytimeGift", "DailySpin", "ServerEvent", "Achievement", "ComboStreak", "Mastery", "StageStamp" } do
		t.ok(EconBudget.source(Cfg, id) ~= nil, id)
	end
end)

t.test("a budget over its cap, a jackpot over 10 minutes or a repeated id is refused", function()
	local bad = table.clone(Cfg)
	bad.sources = table.clone(Cfg.sources)
	table.insert(bad.sources, { id = "Greedy", minutes = 5, perHour = 4, maxMinutes = 12, xpLevelShare = 0, podsPerHour = 0, luckMinutesPerHour = 0, live = false })
	table.insert(bad.sources, table.clone(Cfg.sources[1]))
	local errs = EconBudget.check(bad)
	t.ok(#errs >= 3, table.concat(errs, "; "))
	local schemaErrs = 0
	Schema.validateEconBudget(bad, function()
		schemaErrs += 1
	end)
	t.ok(schemaErrs >= 3)
end)

t.test("progressRate: the next gate over the minutes a stage takes there (3-gap window), gaps floored", function()
	local o = 10
	local gap = math.max(Cfg.minGapMinutes, (Stages[o + 2].reachMinutes - Stages[o - 1].reachMinutes) / 3)
	t.near(EconBudget.gapMinutes(Cfg, Stages, o), gap, 1e-9)
	t.near(EconBudget.progressRate(Cfg, Stages, Economy, o), gateOf(Stages[o + 1]) / (gap * 60), 1e-6)
	t.eq(EconBudget.gapMinutes(Cfg, Stages, 1), math.max(Cfg.minGapMinutes, Stages[3].reachMinutes / 2))
	-- past the last stage: the last gate x lastStageGrowth over the last gap
	t.ok(EconBudget.progressRate(Cfg, Stages, Economy, 80) > EconBudget.progressRate(Cfg, Stages, Economy, 79))
	t.eq(EconBudget.nextGate(Stages, Economy, 999), gateOf(Stages[80]) * Economy.rewards.lastStageGrowth)
end)

t.test("rewardFor: minutes of progress at the player's stage, rising with progress, clamped and floored", function()
	local last = 0
	for o = 1, 80 do
		local c = EconBudget.rewardFor(Config, "PlaytimeGift", { highestStage = o })
		t.ok(c >= Cfg.minCoins)
		t.ok(c <= Cfg.maxSingleGateShare * EconBudget.nextGate(Stages, Economy, o) + 1 or c == Cfg.minCoins, "stage " .. o)
		if o >= 5 then
			t.ok(c >= last * 0.5, "no cliff at stage " .. o)
		end
		last = c
	end
	local avg = EconBudget.rewardFor(Config, "DailySpin", { highestStage = 30 })
	local jackpot = EconBudget.rewardFor(Config, "DailySpin", { highestStage = 30, multiplier = 99 })
	local cap = math.floor(Cfg.maxSingleGateShare * EconBudget.nextGate(Stages, Economy, 30))
	t.near(jackpot, math.min(math.floor(avg * 5), cap), avg * 0.01 + 1, "clamped to maxMinutes / minutes, then to a quarter gate")
	t.ok(jackpot <= cap + 1, "never more than a quarter of the next gate")
	t.eq(EconBudget.rewardFor(Config, "DailySpin", { highestStage = 30, multiplier = 0 }), 0)
	t.eq(EconBudget.rewardFor(Config, "NoSuchSource", { highestStage = 30 }), 0, "unknown sources pay nothing")
	-- a gift is about half a minute of the player's own climb: well under a gate
	local gift = EconBudget.rewardFor(Config, "PlaytimeGift", { highestStage = 30 })
	t.ok(gift < 0.15 * EconBudget.nextGate(Stages, Economy, 30))
	-- bad input never errors or pays a guessed amount
	t.ok(EconBudget.rewardFor(Config, "PlaytimeGift", { highestStage = 0 / 0 } :: any) >= Cfg.minCoins)
	local bound = EconBudget.bind(Config)
	t.eq(bound.rewardFor("Mastery", 12), EconBudget.rewardFor(Config, "Mastery", { highestStage = 12 }))
end)

t.test("xpFor: a share of the XP to the next level", function()
	local need = math.floor(Progression.xpBase * 10 ^ Progression.xpExponent + 0.5)
	t.eq(EconBudget.xpFor(Config, "Achievement", 10), math.floor(0.15 * need + 0.5))
	t.eq(EconBudget.xpFor(Config, "ComboStreak", 10), 0)
	t.eq(EconBudget.xpFor(Config, "NoSuchSource", 10), 0)
	t.eq(EconBudget.bind(Config).xpFor("Achievement", 10), EconBudget.xpFor(Config, "Achievement", 10))
end)

t.test("live sources: the achievements are live and priced inside their budget", function()
	local live = EconBudget.liveSources(Cfg)
	local ids = {}
	for _, s in live do
		ids[s.id] = s.minutesPerHour
	end
	t.ok(ids.Achievement ~= nil, "Achievement is live")
	-- every tier pays at most maxMinutes of progress at a typical stage
	local src = EconBudget.source(Cfg, "Achievement") :: any
	for _, o in { 10, 30, 50, 70 } do
		local gap = EconBudget.gapMinutes(Cfg, Stages, o)
		for tier, r in Achievements.rewards do
			t.ok(r.gateFraction * gap <= src.maxMinutes, string.format("%s at stage %d: %.2f min", tier, o, r.gateFraction * gap))
		end
	end
end)

return t.finish()
