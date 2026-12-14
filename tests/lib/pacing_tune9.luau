--!strict
-- Pass 9 gate tuner (econ9, docs/economy9.md). Not a test: run it after changing rewards, weights, income, stands,
-- toughness, quests or rebirth rules, then apply the output with tools/sim/apply_tune9.py.
--   lune run tests/lib/pacing_tune9.luau /tmp/tune9.json
-- The plan is Config.Rebalance.pass9:
--   * timeTargets: minutes of play to first entry for the first hour (the typical player's first sitting).
--     Each gate is searched (2 significant figures, rising) so the seed average lands on its target.
--   * past them, gate cost = ratio x minutes of the typical player's pen income on arrival at the stage before.
--     ratio ramps from ratioRampStart (at ratioRampFrom) by ratioRampStep a stage up to ratioCap, holds there to
--     ratioCapUntil (design review 3.1: about 15 minutes of income to Candy_10), then x ratioGrowth a stage
--     (smooth, no island cliff). The typical player rebirths, so the prices include it; a player who skips a
--     rebirth sees every later gate cost 2.5 times the minutes (the reason to take it).
--   * rebirth 1 opens at Economy.rebirth.minHighestStage and costs rebirthOneMinutes of that income (players take
--     it as soon as they can afford it); rebirth 2 costs rebirthTwoMinutes of the income on arrival at the stage
--     before the gate that needs it; rebirth 3 (the first endgame one) takes endgameFirstMinutes after stage 80.
--   * PlayerLevel requirements: levelShare of the level the typical player holds on arrival (two passes), never
--     above PlayerData.seedLevel(order), the level an old save migrated at that stage is given.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Pacing = require("./pacing")
local Stages = require("../../src/Shared/Config/Stages") :: { any }
local Economy = require("../../src/Shared/Config/Economy") :: any
local Rebalance = require("../../src/Shared/Config/Rebalance") :: any
local Progress = require("../../src/Shared/Logic/Progress")
local PlayerData = require("../../src/Shared/Contracts/PlayerData")

local plan = Rebalance.pass9
local FIXED: { [string]: number } = { Meadow_02 = 640, Meadow_03 = 1900 } -- the onboarding copy quotes them

local function sig2(x: number): number
	local p = 10 ^ (math.floor(math.log10(x)) - 1)
	return math.floor(x / p + 0.5) * p
end
local function sig2Above(x: number): number
	if x < 10 then
		return 10
	end
	local v = sig2(x)
	if v > x then
		return v
	end
	return v + 10 ^ (math.floor(math.log10(x)) - 1)
end

local function gateOf(st: any, kind: string): any?
	for _, g in st.gate do
		if g.kind == kind then
			return g
		end
	end
	return nil
end
local function setGate(st: any, coins: number)
	(gateOf(st, "Coins") :: any).amount = coins
end

local function ratioAt(order: number): number
	if order <= plan.ratioCapUntil then
		-- a ramp from the first hour's gates (about 7 minutes of income) up to the cap
		return math.min(plan.ratioCap, plan.ratioRampStart + plan.ratioRampStep * (order - plan.ratioRampFrom))
	end
	-- geometric growth plus a straight-line part (ratioSlope a stage): flatter late gaps than growth alone
	local k = order - plan.ratioCapUntil
	return plan.ratioCap * plan.ratioGrowth ^ k + (plan.ratioSlope or 0) * k
end

-- Average minutes to enter stage s from `states` (each just before the rewards of stage s - 1), the states after,
-- the mean minute of a rebirth inside the segment and the mean no-rebirth pen income on arrival at s - 1.
local function segment(states: { any }, s: number, stopOnRebirth: boolean?): (number, { any }, number, number)
	local total, rebirth, n, inc = 0, 0, 0, 0
	local out = {}
	for i, st0 in states do
		local st = Pacing.clone(st0)
		Pacing.arrivalRewards(st, Stages)
		inc += Pacing.income(st, Stages)
		local rebBefore = st.reb
		local ok = Pacing.runToNext(st, Stages, st.tm + 900 * 60, stopOnRebirth)
		total += if ok then st.tm else st.tm + 1e6
		if st.reb > rebBefore then
			rebirth += st.rebirthAt[#st.rebirthAt]
			n += 1
		end
		out[i] = st
	end
	return total / #states / 60, out, if n > 0 then rebirth / n / 60 else 0, inc / #states
end

local function search(f: (number) -> number, target: number, lo: number): number
	if f(lo) >= target then
		return lo
	end
	local hi = lo * 2
	local guard = 0
	while f(hi) < target do
		lo, hi = hi, hi * 2
		guard += 1
		assert(guard < 200, "search: target never reached")
	end
	for _ = 1, 22 do
		local mid = math.sqrt(lo * hi)
		if f(mid) < target then
			lo = mid
		else
			hi = mid
		end
	end
	return math.sqrt(lo * hi)
end

local schedule = Economy.rebirth.costSchedule
local result: any = {}

local function pass(): any
	local states = {}
	for seed = 1, Pacing.SEEDS do
		states[seed] = Pacing.newState(seed, Pacing.TYPICAL)
		states[seed].slotOrders = nil
	end
	local gates: { [string]: number } = {}
	local reach: { [string]: number } = { [Stages[1].id] = 0 }
	local levels: { [string]: number } = {}
	local ratios: { [string]: number } = {}
	local prev, actualPrev = 0, 0
	local rebirthOne = 0
	for s = 2, #Stages do
		local st = Stages[s]
		local rg = gateOf(st, "Rebirths")
		local minCost = if rg then sig2Above(prev * 0.02) else sig2Above(prev * 1.05)
		-- rebirth 1: priced from the income on arrival at the stage where it opens
		if s - 1 == Economy.rebirth.minHighestStage then
			local _, _, _, inc = segment(states, s)
			schedule[1] = sig2(plan.rebirthOneMinutes * 60 * inc)
		end
		local cost: number
		local target = plan.timeTargets[st.id]
		if FIXED[st.id] then
			cost = FIXED[st.id]
		elseif target then
			local gap = target - (plan.timeTargets[Stages[s - 1].id] or actualPrev)
			local drift = math.clamp(0.5 * ((plan.timeTargets[Stages[s - 1].id] or actualPrev) - actualPrev), -0.4 * gap, 0.4 * gap)
			local aim = actualPrev + gap + drift
			cost = search(function(c: number): number
				setGate(st, c)
				return (segment(states, s))
			end, aim, minCost)
		else
			setGate(st, minCost)
			local _, _, _, inc = segment(states, s)
			cost = ratioAt(s) * 60 * inc
		end
		if rg and rg.count > Pacing.EAGER_REBIRTHS then
			-- the rebirth this gate needs: rebirthTwoMinutes of the income on arrival at the stage before it
			local _, _, _, inc = segment(states, s)
			schedule[rg.count] = sig2(plan.rebirthTwoMinutes * 60 * inc)
		end
		cost = math.max(sig2(cost), minCost)
		setGate(st, cost)
		local m, out, _, inc = segment(states, s)
		states = out
		gates[st.id] = cost
		ratios[st.id] = cost / (inc * 60)
		reach[st.id] = math.floor(m * 10 + 0.5) / 10
		local lv = 0
		for _, x in states do
			lv += x.arriveLevel[s] / #states
		end
		levels[st.id] = lv
		prev, actualPrev = cost, m
		for _, x in states do
			if #x.rebirthAt >= 1 and rebirthOne == 0 then
				rebirthOne = x.rebirthAt[1] / 60
			end
		end
		print(string.format("%-11s %s got %7.1f  gate %-9.3g ratio %5.1f  level %4.1f", st.id,
			if target then string.format("target %6.1f", target) else "             ", m, cost, ratios[st.id], lv))
	end
	-- first endgame rebirth
	local n = #schedule
	schedule[n] = sig2(search(function(c: number): number
		schedule[n] = c
		local total = 0
		for _, st0 in states do
			local st = Pacing.clone(st0)
			Pacing.arrivalRewards(st, Stages)
			local mins = Pacing.runEndgame(st, Stages, 1)
			total += mins[1] or 1e6
		end
		return total / #states
	end, plan.endgameFirstMinutes, Progress.gateCoins(Stages[#Stages])))
	return { gates = gates, reach = reach, levels = levels, ratios = ratios, rebirth = table.clone(schedule) }
end

-- Two passes: the PlayerLevel requirements follow the levels the first pass produced.
for p = 1, 2 do
	print("---- pass " .. p)
	result = pass()
	for _, st in Stages do
		local g = gateOf(st, "PlayerLevel")
		if g and result.levels[st.id] then
			-- never above the level a migrated old save at this stage is seeded with (PlayerData.seedLevel)
			g.level = math.max(1, math.min(math.floor(result.levels[st.id] * plan.levelShare), PlayerData.seedLevel(st.order)))
		end
	end
end
local lv = {}
for _, st in Stages do
	local g = gateOf(st, "PlayerLevel")
	if g then
		lv[st.id] = g.level
	end
end
result.levelReq = lv
print("rebirth costSchedule = { " .. table.concat((function()
	local t = {}
	for _, v in result.rebirth do
		table.insert(t, string.format("%.2g", v))
	end
	return t
end)(), ", ") .. " }")
if process.args[1] then
	fs.writeFile(process.args[1], serde.encode("json", result))
	print("wrote " .. process.args[1])
end
