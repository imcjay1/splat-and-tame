--!strict
-- Prints the pass 4 pacing tables from the in-repo model (tests/lib/pacing.luau) on the live Config:
--   lune run tests/lib/pacing_report.luau
-- Time to each milestone for the typical and the engaged player against the design's targets
-- (Config.Rebalance.gates[].reachMinutes), player level reached, and the seconds of sustained fire a tame takes.
local Pacing = require("./pacing")
local Stages = require("../../src/Shared/Config/Stages") :: { any }
local Rebalance = require("../../src/Shared/Config/Rebalance") :: any

local MILESTONES = {
	{ 2, "Meadow_02 open" }, { 3, "Meadow_03 (first pet)" }, { 6, "Meadow_05 done" }, { 8, "Meadow_08 (fusion)" }, { 11, "Meadow_10 done" },
	{ 20, "Meadow_20 summit" }, { 21, "Candy_01 (Meadow done)" }, { 30, "Candy_10" }, { 40, "Candy_20 summit" }, { 41, "Crystal_01 (rebirth 1)" },
	{ 60, "Crystal_20 summit" }, { 61, "Storm_01 (rebirth 2)" }, { 80, "Storm_20 summit" },
}

local function fmt(m: number?): string
	if m == nil then
		return "      -   "
	end
	return if m < 120 then string.format("%6.1f min", m) else string.format("%6.1f h  ", m / 60)
end

-- Average over the seeds: minutes, day and level on arrival, level times, tame seconds.
local function average(profile: any): any
	local out = { reach = {}, day = {}, level = {}, levelAt = {}, ttk = {} :: { [string]: { number } }, info = {} }
	for seed = 1, Pacing.SEEDS do
		local st = Pacing.run(Stages, seed, profile)
		for order = 1, #Stages do
			if st.arrive[order] ~= nil then
				out.reach[order] = (out.reach[order] or 0) + st.arrive[order] / 60 / Pacing.SEEDS
				out.day[order] = (out.day[order] or 0) + st.arriveDay[order] / Pacing.SEEDS
				out.level[order] = (out.level[order] or 0) + st.arriveLevel[order] / Pacing.SEEDS
			end
		end
		for l, at in st.levelAt do
			out.levelAt[l] = out.levelAt[l] or {}
			table.insert(out.levelAt[l], at / 60)
		end
		for key, list in st.ttk do
			local all = out.ttk[key]
			if all == nil then
				all = {}
				out.ttk[key] = all
			end
			for _, v in list do
				table.insert(all, v)
			end
		end
		if seed == 1 then
			out.info = st.arriveInfo
		end
	end
	return out
end

local typ, eng = average(Pacing.TYPICAL), average(Pacing.ENGAGED)

print("Pass 4 pacing (in-repo model on the live Config): play time to each milestone, free player, no passes")
print(string.format("%-28s %10s | %10s %4s %4s | %10s %4s %4s", "milestone", "target", "typical", "day", "lvl", "engaged", "day", "lvl"))
for _, m in MILESTONES do
	local order = m[1]
	print(string.format("%-28s %s | %s %4.0f %4.0f | %s %4.0f %4.0f", m[2], fmt(Rebalance.gates[order - 1].reachMinutes),
		fmt(typ.reach[order]), typ.day[order] or 0, typ.level[order] or 0, fmt(eng.reach[order]), eng.day[order] or 0, eng.level[order] or 0))
end
print("")
print("Player level reached (minutes of play)")
local function levelTime(o: any, l: number): number?
	local list = o.levelAt[l]
	if list == nil or #list < Pacing.SEEDS then
		return nil
	end
	local sum = 0
	for _, v in list do
		sum += v
	end
	return sum / #list
end
for _, l in { 2, 3, 5, 10, 15, 20, 30, 40, 50, 60 } do
	print(string.format("  level %3d: typical %s   engaged %s", l, fmt(levelTime(typ, l)), fmt(levelTime(eng, l))))
end
print("")
print("Time to tame, typical player at the power they hold there (seconds of sustained fire, median)")
local RAR = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
print(string.format("%-16s %10s %10s %10s %10s %10s", "island band", RAR[1], RAR[2], RAR[3], RAR[4], RAR[5]))
for _, island in { "Meadow", "Candy", "Crystal", "Storm" } do
	for band = 1, 4 do
		local row = string.format("%-16s", island .. " " .. string.sub("ABCD", band, band))
		for _, r in RAR do
			local list = typ.ttk[island .. ":" .. band .. ":" .. r]
			if list and #list > 0 then
				table.sort(list)
				row ..= string.format(" %10.1f", list[math.floor(#list / 2) + 1])
			else
				row ..= string.format(" %10s", "-")
			end
		end
		print(row)
	end
end
print("")
print("Typical player on arrival: pen, coins a second, paint a hit, shots a second, the gate ahead")
for _, order in { 2, 5, 10, 15, 20, 21, 30, 40, 41, 50, 60, 61, 70, 79 } do
	local i = typ.info[order]
	local gate = 0
	for _, g in Stages[order + 1].gate do
		if g.kind == "Coins" then
			gate = g.amount
		end
	end
	if i then
		print(string.format("  %-11s pen %2d  %10.3g /s  %9.3g paint  %4.1f shots/s  next gate %9.3g", Stages[order].id, i.pen, i.income, i.damage, i.fireRate, gate))
	end
end
