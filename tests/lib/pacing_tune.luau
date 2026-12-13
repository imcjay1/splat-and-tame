--!strict
-- Gate-cost tuner for the pacing model (pass 4). Not a test: run it after changing rewards, weights, income,
-- stands, toughness or rebirth rules, then write the printed gate costs into Config/Stages.luau.
--   lune run tests/lib/pacing_tune.luau [out.json]
-- The targets are the design's: Config.Rebalance.gates[].reachMinutes (minutes of play to first entry for the
-- typical free player). For each stage in order it searches the coin gate (2 significant figures, rising inside
-- an island) so the average first entry over Pacing.SEEDS seeds lands on the target. Rewards paid on entering a
-- stage are a fraction of the NEXT gate, so each search starts from the states just before the previous
-- stage's rewards. Rebirths 1 and 2 are priced so the rebirth lands REBIRTH_BEFORE minutes ahead of its gate,
-- and rebirth 3 (the first endgame one) so it takes ENDGAME_FIRST_MINUTES after stage 80.
local fs = require("@lune/fs")
local process = require("@lune/process")
local Pacing = require("./pacing")
local Stages = require("../../src/Shared/Config/Stages") :: { any }
local Economy = require("../../src/Shared/Config/Economy") :: any
local Rebalance = require("../../src/Shared/Config/Rebalance") :: any
local Progress = require("../../src/Shared/Logic/Progress")

-- Minutes before its island gate that the rebirth happens (tools/sim/pass4_sim.py REBIRTH_BEFORE).
local REBIRTH_BEFORE: { [number]: number } = { [1] = 25, [2] = 35 }
-- The first two goals of the first session are the design's own numbers (onboarding copy quotes them).
local FIXED: { [string]: number } = { Meadow_02 = 640, Meadow_03 = 1900 }
local ENDGAME_FIRST_MINUTES = 45

local TARGET: { number } = { 0 }
for i, g in Rebalance.gates do
	TARGET[i + 1] = g.reachMinutes
end

local function sig2(x: number): number
	local p = 10 ^ (math.floor(math.log10(x)) - 1)
	return math.floor(x / p + 0.5) * p
end
-- The next 2-significant-figure value strictly above x.
local function sig2Above(x: number): number
	if x < 10 then
		return 10
	end
	local v = sig2(x)
	if v > x then
		return v
	end
	local p = 10 ^ (math.floor(math.log10(x)) - 1)
	return v + p
end

local function setGate(st: any, coins: number)
	for _, g in st.gate do
		if g.kind == "Coins" then
			g.amount = coins
		end
	end
end

-- Average minutes to enter stage s from `states` (each just before the rewards of stage s - 1).
local function segment(states: { any }, s: number, rebirthOnly: boolean?): (number, { any }, number)
	local total, rebirth, n = 0, 0, 0
	local out = {}
	for i, st0 in states do
		local st = Pacing.clone(st0)
		Pacing.arrivalRewards(st, Stages)
		local rebBefore = st.reb
		local ok = Pacing.runToNext(st, Stages, st.tm + 900 * 60, rebirthOnly)
		local t = if ok then st.tm else st.tm + 1e6
		total += t
		if st.reb > rebBefore then
			rebirth += st.rebirthAt[#st.rebirthAt]
			n += 1
		end
		out[i] = st
	end
	return total / #states / 60, out, if n > 0 then rebirth / n / 60 else 0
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
	for _ = 1, 24 do
		local mid = math.sqrt(lo * hi)
		if f(mid) < target then
			lo = mid
		else
			hi = mid
		end
	end
	return math.sqrt(lo * hi)
end

local states = {}
for seed = 1, Pacing.SEEDS do
	states[seed] = Pacing.newState(seed, Pacing.TYPICAL)
end

local schedule = Economy.rebirth.costSchedule
local gates: { [string]: number } = {}
local reach: { [string]: number } = { [Stages[1].id] = 0 }
local prev = 0
local actualPrev = 0
for s = 2, #Stages do
	local st = Stages[s]
	-- Aim at the designed GAP from where the previous stage actually landed, pulling half of any drift back
	-- towards the absolute target (capped to +-40% of the gap), so one fast stage is not paid for by one
	-- very slow one and the run never wanders off the design's clock.
	local gap = TARGET[s] - TARGET[s - 1]
	local drift = math.clamp(0.5 * (TARGET[s - 1] - actualPrev), -0.4 * gap, 0.4 * gap)
	local target = actualPrev + gap + drift
	local rg = nil
	for _, g in st.gate do
		if g.kind == "Rebirths" then
			rg = g
		end
	end
	local function gateTime(c: number): number
		setGate(st, c)
		local m = segment(states, s)
		return m
	end
	-- A gate rises at least 5% on the one before it inside an island. An island's first gate may cost less only
	-- when it needs a rebirth (the rebirth has just reset coins; Schema allows this).
	local minCost = if rg then sig2Above(prev * 0.02) else sig2Above(prev * 1.05)
	local cost = search(gateTime, target, minCost)
	if FIXED[st.id] then
		cost = FIXED[st.id]
	end
	if rg then
		-- Two passes: the rebirth price moves the gate price and the gate price moves the rewards before it.
		local rebTarget = target - REBIRTH_BEFORE[rg.count]
		for _ = 1, 2 do
			setGate(st, sig2(cost))
			local i = rg.count
			schedule[i] = sig2(search(function(c: number): number
				schedule[i] = c
				local _, _, rt = segment(states, s, true) -- stops at the rebirth
				if rt <= 0 then
					return math.huge -- no rebirth inside the horizon: far too dear
				end
				return rt
			end, rebTarget, 1000))
			cost = search(gateTime, target, minCost)
		end
	end
	cost = sig2(cost)
	if cost < minCost then
		cost = minCost
	end
	setGate(st, cost)
	local m, out = segment(states, s)
	states = out
	gates[st.id] = cost
	reach[st.id] = math.floor(m * 10 + 0.5) / 10
	prev = cost
	actualPrev = m
	print(string.format("%-11s target %7.1f got %7.1f  gate %.3g", st.id, TARGET[s], m, cost))
end

-- First endgame rebirth: ENDGAME_FIRST_MINUTES after the last stage's rewards.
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
end, ENDGAME_FIRST_MINUTES, Progress.gateCoins(Stages[#Stages])))

print("rebirth costSchedule = { " .. table.concat((function()
	local t = {}
	for _, v in schedule do
		table.insert(t, string.format("%.2g", v))
	end
	return t
end)(), ", ") .. " }")

local outPath = process.args[1]
if outPath then
	local parts = {}
	for id, c in gates do
		table.insert(parts, string.format('"%s": %.17g', id, c))
	end
	local rparts = {}
	for id, m in reach do
		table.insert(rparts, string.format('"%s": %.1f', id, m))
	end
	local sch = {}
	for _, v in schedule do
		table.insert(sch, string.format("%.17g", v))
	end
	fs.writeFile(outPath, "{\"gates\": {" .. table.concat(parts, ", ") .. "}, \"reach\": {" .. table.concat(rparts, ", ")
		.. "}, \"rebirth\": [" .. table.concat(sch, ", ") .. "]}\n")
end
