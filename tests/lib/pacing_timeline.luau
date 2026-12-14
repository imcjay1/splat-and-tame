--!strict
-- Pass 9 timeline (docs/economy9.md): a new player minute by minute, from the in-repo model on the live Config.
--   lune run tests/lib/pacing_timeline.luau <out.json> [hours]
-- Writes, for the typical player (first sitting 60 minutes, then 30 a day), the engaged player and the design
-- review's 20-minute-a-day player (docs/retention9.md 3.1), seed by seed: every logged event (gates, levels,
-- quests, species, stamps, pods, rebirths...), a sample a minute (coins, income), arrivals with the gate ahead.
-- tools/sim/pass9_timeline.py turns it into the chart and the tables; tests/econ9_pacing.spec.luau pins the
-- targets on the same functions (Timeline.run below).
local Pacing = require("./pacing")
local Stages = require("../../src/Shared/Config/Stages") :: { any }

local Timeline = {}

-- Plays `profile` for `hours` of play (or until `days` calendar days have passed) with the log on.
function Timeline.run(seed: number, profile: any, hours: number, days: number?): any
	local st = Pacing.newState(seed, profile)
	Pacing.enableLog(st)
	st.slotOrders = nil
	local limit = hours * 3600
	Pacing.arrivalRewards(st, Stages)
	while st.tm < limit and (days == nil or st.day <= days) do
		local horizon = limit
		if days then
			horizon = math.min(limit, st.tm + 6 * 3600)
		end
		if Pacing.runToNext(st, Stages, horizon) then
			Pacing.arrivalRewards(st, Stages)
		elseif st.s >= #Stages then
			break
		end
	end
	return st
end

local function export(st: any): any
	local arrivals = {}
	for order, tm in st.arrive do
		local info = st.arriveInfo[order]
		table.insert(arrivals, {
			order = order, id = Stages[order].id, t = tm, day = st.arriveDay[order], session = st.arriveSession[order],
			level = st.arriveLevel[order], income = info and info.income or 0, gate = info and info.gate or 0,
		})
	end
	table.sort(arrivals, function(a: any, b: any)
		return a.order < b.order
	end)
	local events = {}
	for _, e in st.log do
		table.insert(events, { t = e.t, kind = e.kind, a = if type(e.a) == "table" then nil else e.a, b = if type(e.b) == "table" then nil else e.b })
	end
	return {
		events = events, samples = st.samples, arrivals = arrivals, rebirthAt = st.rebirthAt, sourceCoins = st.sourceCoins,
		earned = st.earned, sessionMinutes = st.p.sessionMinutes, firstSessionMinutes = st.p.firstSessionMinutes,
	}
end
Timeline.export = export

do
	local ok, process = pcall(require, "@lune/process")
	local isMain = ok and (process :: any).args ~= nil and (process :: any).args[1] ~= nil
		and string.find(string.lower((process :: any).args[1]), "%.json$") ~= nil
	if isMain then
		local fs = require("@lune/fs")
		local serde = require("@lune/serde")
		local args = (process :: any).args
		local hours = tonumber(args[2]) or 10
		local out = { typical = {}, engaged = {}, daily20 = {} }
		for seed = 1, Pacing.SEEDS do
			table.insert(out.typical, export(Timeline.run(seed, Pacing.TYPICAL, hours)))
			table.insert(out.engaged, export(Timeline.run(seed, Pacing.ENGAGED, hours)))
			table.insert(out.daily20, export(Timeline.run(seed, Pacing.DAILY20, 24, 7)))
		end
		fs.writeFile(args[1], serde.encode("json", out))
		print("wrote " .. args[1])
	end
end

return Timeline
