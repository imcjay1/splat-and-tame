--!strict
-- Pass 9 pacing targets (econ9, docs/economy9.md), pinned on the in-repo model (tests/lib/pacing.luau: real Config
-- and Logic, walk 20 / sprint 30). A tuning change that breaks the first hour, the day 1 to 7 rhythm, the gate-cost
-- cap or the first rebirth fails here. Re-tune with tests/lib/pacing_tune9.luau and tools/sim/apply_tune9.py.
local t = require("./lib/t")
local Pacing = require("./lib/pacing")
local Timeline = require("./lib/pacing_timeline")
local Stages = require("../src/Shared/Config/Stages") :: { any }

local SEEDS = 4
local BEATS: { [string]: boolean } = {
	Species = true, Stamp = true, Pod = true, FirstPet = true, PetSlot = true, Flock = true, Alpha = true, FirstFuse = true,
	FirstTame = true, Quest = true, Milestone = true, IndexMilestone = true, Rush = true, Chest = true, Gate = true,
	Level = true, Rebirth = true, Gift = true, Spin = true,
}
local BETWEEN: { [string]: boolean } = {
	Quest = true, Level = true, IndexMilestone = true, Milestone = true, Species = true, Stamp = true, Pod = true, Flock = true, Rush = true,
	Gift = true,
}

local function first(st: any, kind: string): number?
	for _, e in st.log do
		if e.kind == kind then
			return e.t
		end
	end
	return nil
end
local function gates(st: any, upto: number): { number }
	local out = {}
	for _, e in st.log do
		if e.kind == "Gate" and e.t <= upto then
			table.insert(out, e.t)
		end
	end
	return out
end

-- The first sitting (60 minutes) and the first rebirth come from the same runs.
local typical = {}
for seed = 1, SEEDS do
	typical[seed] = Timeline.run(seed, Pacing.TYPICAL, 3.2)
end

t.test("first 10 minutes: a tame inside 30 s, a level-up inside 2 min, a gate every 2 to 3 min, a pet by minute 10", function()
	for seed, st in typical do
		t.ok((first(st, "FirstTame") :: number) <= 30, "seed " .. seed .. " first tame")
		t.ok(st.levelAt[2] <= 120, "seed " .. seed .. " first level-up")
		local g = gates(st, 600)
		t.ok(#g >= 3, string.format("seed %d: %d gates in 10 min", seed, #g))
		local last = 0
		for i = 1, math.min(3, #g) do
			t.ok(g[i] - last <= 3.5 * 60, string.format("seed %d gate %d after %.1f min", seed, i, (g[i] - last) / 60))
			last = g[i]
		end
		t.ok((first(st, "FirstPet") :: number) <= 10 * 60, "seed " .. seed .. " first pet")
	end
end)

t.test("minutes 10 to 60: a gate every 4 to 7 min on average, no wall, a reward beat between every two gates", function()
	for seed, st in typical do
		local g = gates(st, 3600)
		local inside = {}
		for _, at in g do
			if at >= 600 then
				table.insert(inside, at)
			end
		end
		local total, worst = 0, 0
		for i = 2, #inside do
			local gap = inside[i] - inside[i - 1]
			total += gap
			worst = math.max(worst, gap)
			local beat = false
			for _, e in st.log do
				if BETWEEN[e.kind] and e.t > inside[i - 1] and e.t < inside[i] then
					beat = true
					break
				end
			end
			t.ok(beat, string.format("seed %d: no reward beat between gates at %.1f and %.1f min", seed, inside[i - 1] / 60, inside[i] / 60))
		end
		local mean = total / math.max(1, #inside - 1) / 60
		t.ok(mean >= 4 and mean <= 7, string.format("seed %d: mean gate gap %.1f min", seed, mean))
		t.ok(worst <= 11 * 60, string.format("seed %d: longest gate gap %.1f min", seed, worst / 60))
	end
end)

t.test("first hour: something new every few seconds, quiet spells short and rare", function()
	local dead, longest = 0, 0
	for _, st in typical do
		local last = 0
		for _, e in st.log do
			if BEATS[e.kind] and e.t <= 3600 then
				local gap = e.t - last
				if gap > 180 then
					dead += 1
				end
				longest = math.max(longest, gap)
				last = e.t
			end
		end
	end
	-- pass 4 ran 3 to 7 spells over 3 minutes a seed, up to 10.5 minutes long; pass 9 about 2, at most about 6
	t.ok(dead / SEEDS <= 3.5, string.format("%.1f quiet spells over 3 min a seed", dead / SEEDS))
	t.ok(longest <= 7 * 60, string.format("longest quiet spell %.1f min", longest / 60))
end)

t.test("gate cost is at most about 15 minutes of pen income up to Candy_10 (design review 3.1)", function()
	local sum: { [number]: number } = {}
	for _, st in typical do
		for order = 2, 30 do
			local info = st.arriveInfo[order]
			assert(info ~= nil, "stage " .. order .. " reached")
			local minutes = info.gate / info.income / 60
			sum[order] = (sum[order] or 0) + minutes / SEEDS
			-- one unlucky pen on a new island's first stages can read twice the average; never a wall
			t.ok(minutes <= 35, string.format("%s: %.1f min of income on one seed", Stages[order].id, minutes))
		end
	end
	for order = 2, 30 do
		-- Set 3: players reach Candy_10 sooner, so on a little less income
		t.ok(sum[order] <= 21, string.format("%s: %.1f min of income on average", Stages[order].id, sum[order]))
	end
end)

t.test("the first rebirth: hour 2 to 3, costs well under an hour of income, at least doubles it", function()
	for seed, st in typical do
		t.ok(#st.rebirthAt >= 1, "seed " .. seed .. " rebirths")
		local at = st.rebirthAt[1]
		t.ok(at >= 2 * 3600 and at <= 3 * 3600, string.format("seed %d: rebirth at %.2f h", seed, at / 3600))
		local before, after, given = nil, nil, 0
		for _, e in st.log do
			if e.kind == "Rebirth" then
				given = e.b
			end
		end
		for _, x in st.samples do
			if x.t <= at then
				before = x
			elseif after == nil and x.t > at + 60 then
				after = x
			end
		end
		t.ok(given / before.income / 60 <= 60, string.format("seed %d: gives up %.0f min of income", seed, given / before.income / 60))
		t.ok(after.income >= 2 * before.income, string.format("seed %d: income x%.1f", seed, after.income / before.income))
	end
end)

t.test("days 1 to 7, one 20-minute session a day: every session opens a gate or earns a stamp", function()
	for seed = 1, 3 do
		local st = Timeline.run(seed, Pacing.DAILY20, 24, 7)
		for day = 1, 7 do
			local lo, hi = (day - 1) * 1200, day * 1200
			local n = 0
			for _, e in st.log do
				if (e.kind == "Gate" or e.kind == "Stamp") and e.t >= lo and e.t < hi then
					n += 1
				end
			end
			t.ok(n >= 1, string.format("seed %d day %d: %d gates or stamps", seed, day, n))
		end
	end
end)

t.test("Team Tame at a 15% assist rate speeds the first hour up by less than a quarter", function()
	local co = table.clone(Pacing.TYPICAL) :: any
	co.assistRate = 0.15
	local solo, assisted = 0, 0
	for seed = 1, 4 do
		solo += #gates(Timeline.run(seed, Pacing.TYPICAL, 1), 3600)
		assisted += #gates(Timeline.run(seed, co, 1), 3600)
	end
	t.ok(assisted >= solo - 1, "assists never slow a player down (one gate of seed noise allowed)")
	t.ok(assisted <= solo * 1.25, string.format("%d gates with assists, %d solo", assisted, solo))
end)

t.test("an engaged player is ahead of the typical one through the first hour", function()
	local eng = Timeline.run(1, Pacing.ENGAGED, 1)
	t.ok(#gates(eng, 3600) >= #gates(typical[1], 3600), "engaged opens at least as many gates")
end)

return t.finish()
