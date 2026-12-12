--!strict
-- Gate-cost tuner for the pacing model (Economy, 12 Dec). Not a test: run it after changing rewards,
-- weights, income or rebirth rules, then copy the printed gate costs into Config/Stages.luau.
--   lune run tests/lib/pacing_tune.luau [out.json]
-- For each stage in order it searches the coin gate (2 significant figures, strictly rising) so the
-- average first entry over Pacing.SEEDS seeds lands on TARGET (minutes). Rewards paid on entering a stage
-- are a fraction of the NEXT gate, so each search starts from the states just before the previous stage's
-- rewards. Rebirths 1 and 2 are priced so the rebirth lands REBIRTH_SHARE of the way through its gap, and
-- rebirth 3 (the first endgame one) so it takes ENDGAME_FIRST_MINUTES after stage 80.
local fs = require("@lune/fs")
local process = require("@lune/process")
local Pacing = require("./pacing")
local Stages = require("../../src/Shared/Config/Stages") :: { any }
local Economy = require("../../src/Shared/Config/Economy") :: any
local Progress = require("../../src/Shared/Logic/Progress")

local REBIRTH_SHARE = 0.3
-- Gates kept as they are: Meadow_02 and Meadow_03 are the first goals of the first session (the onboarding
-- copy and the UI's goal card use them).
local FIXED: { [string]: number } = { Meadow_02 = 250, Meadow_03 = 700 }
local ENDGAME_FIRST_MINUTES = 20

-- Target minutes to first entry. Island 1: the world spec 4.4 milestones. Island 2: gaps 7 then 7.5 -> 10.5
-- (ends at 247 as the spec). Island 3: 14 for the rebirth gate, then 11 -> 12.8. Island 4: 15 for the
-- rebirth gate, then 12.5 -> 15.5 (the 12 Dec audit caps; the spec's 957 needed 20 to 27-minute gates).
local function targets(): { number }
	local t = { 0, 1.2, 2.8, 5, 7.3, 10, 13.7, 17, 20, 23.5, 27, 31, 35, 39, 43.6, 49, 54, 59, 65, 69.5 }
	local function island(first: number, a: number, b: number)
		table.insert(t, t[#t] + first)
		for k = 2, 20 do
			table.insert(t, t[#t] + a + (b - a) * (k - 2) / 18)
		end
	end
	island(7, 7.5, 10.45)
	island(14, 11, 12.8)
	island(15, 12.5, 15.5)
	return t
end
local TARGET = targets()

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
		local ok = Pacing.runToNext(st, Stages, st.tm + 600 * 60, rebirthOnly)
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
	for _ = 1, 30 do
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
	states[seed] = Pacing.newState(seed, "stages")
end

local schedule = Economy.rebirth.costSchedule
local gates: { [string]: number } = {}
local reach: { [string]: number } = { [Stages[1].id] = 0 }
local prev = 0
local actualPrev = 0
for s = 2, #Stages do
	local st = Stages[s]
	-- Aim at the designed GAP from where the previous stage actually landed, pulling 30% of any drift back
	-- towards the absolute target (capped to +-30% of the gap), so one fast stage is not paid for by one
	-- very slow one.
	local gap = TARGET[s] - TARGET[s - 1]
	local drift = math.clamp(0.3 * (TARGET[s - 1] - actualPrev), -0.3 * gap, 0.3 * gap)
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
	-- Gates rise 1.05 to 1.6 x the previous gate (Puffmeadow up to 5 x, as the spec's early ratios; an
	-- island's first gate up to 4 x and its second up to 6 x: entering an island pays a burst of rewards,
	-- a free pod and first catches, all scaled on the second gate). Without the cap, rewards that are a fraction of the next gate let the search inflate one
	-- gate and stall the next.
	local maxRatio = if st.island == "Meadow" then 5 elseif st.index == 1 then 4 elseif st.index == 2 then 6 else 1.6
	-- A gate that needs a rebirth may cost less than the one before: the rebirth has just reset coins, and
	-- pricing it above the previous gate made the rebirth stage a 20-minute wall (Schema allows this).
	local needsRebirth = false
	for _, g in st.gate do
		if g.kind == "Rebirths" then
			needsRebirth = true
		end
	end
	local minCost = if needsRebirth then sig2Above(prev * 0.02) else sig2Above(math.max(prev * 1.05, prev))
	local function bounded(c: number): number
		if prev <= 0 then
			return c
		end
		return math.min(c, math.max(minCost, prev * maxRatio))
	end
	local cost = bounded(search(gateTime, target, minCost))
	if FIXED[st.id] then
		cost = FIXED[st.id]
	end
	if rg then
		-- Two passes: the rebirth price moves the gate price and the gate price moves the rewards before it.
		local rebTarget = actualPrev + REBIRTH_SHARE * (target - actualPrev)
		for _ = 1, 2 do
			setGate(st, sig2Above(math.max(cost, prev)))
			local i = rg.count
			schedule[i] = sig2(search(function(c: number): number
				schedule[i] = c
				local _, _, rt = segment(states, s, true) -- stops at the rebirth
				if rt <= 0 then
					return math.huge -- no rebirth inside the horizon: far too dear
				end
				return rt
			end, rebTarget, 1000))
			cost = bounded(search(gateTime, target, minCost))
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
	if not needsRebirth then
		prev = cost -- the next gate rises from the last ordinary gate, not from a cheap rebirth gate
	end
	actualPrev = m
	print(string.format("%-11s target %6.1f got %6.1f  gate %.3g", st.id, target, m, cost))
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
		table.insert(parts, string.format('"%s": %d', id, c))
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
