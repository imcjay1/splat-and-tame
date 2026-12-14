--!strict
-- Pure rules for the hub leaderboards (pass 9): Top Income, Total Tames and Rebirths, each turning through an
-- all-time page, a "this server" page and (tames) a weekly page. No requires, no Roblox globals.

local HubBoardLogic = {}

export type Row = { userId: number, score: number }
export type Entry = { key: string, value: any }

-- Words drawn on the boards. They are drawn by the server on a SurfaceGui (like the Highest Stage board), so they
-- live here and not in the client copy tables.
HubBoardLogic.TEXT = {
	titles = { TopIncome = "Top Income", TotalTames = "Total Tames", Rebirths = "Rebirths" },
	pages = { AllTime = "All time", Week = "This week", Server = "This server" },
	empty = "Be the first on this board",
	resting = "Board is resting. Back soon.",
	offline = "Offline in Studio",
	weekNote = "Resets on Monday",
}

local function whole(n: any): number
	if type(n) ~= "number" or n ~= n or n == math.huge or n == -math.huge then
		return 0
	end
	return math.floor(n)
end

-- Sorted rows from a store page: junk keys and scores of 0 or less are dropped.
function HubBoardLogic.rows(entries: { Entry }, limit: number): { Row }
	local out: { Row } = {}
	for _, e in entries do
		local userId = tonumber(e.key)
		local score = whole(e.value)
		if userId and userId == math.floor(userId) and userId > 0 and score > 0 then
			table.insert(out, { userId = userId, score = score })
		end
	end
	table.sort(out, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.userId < b.userId
	end)
	while #out > limit do
		table.remove(out)
	end
	return out
end

-- The "this server" page: the players here now, best first. Everyone with a score is listed, so a new player
-- always sees their own name on a board.
function HubBoardLogic.serverRows(live: { Row }, limit: number): { Row }
	local entries: { Entry } = {}
	for _, r in live do
		table.insert(entries, { key = tostring(r.userId), value = r.score })
	end
	return HubBoardLogic.rows(entries, limit)
end

-- A stored page with the players in this server folded in (a score that rose since the last write shows at once,
-- and the board is never blank while the store is empty or failing).
function HubBoardLogic.merge(stored: { Row }?, live: { Row }?, limit: number): { Row }
	local best: { [number]: number } = {}
	for _, list in { stored or {}, live or {} } do
		for _, r in list do
			if r.score > 0 and (best[r.userId] == nil or r.score > best[r.userId]) then
				best[r.userId] = r.score
			end
		end
	end
	local entries: { Entry } = {}
	for userId, score in best do
		table.insert(entries, { key = tostring(userId), value = score })
	end
	return HubBoardLogic.rows(entries, limit)
end

-- UpdateAsync transform: a stored score only ever goes up.
function HubBoardLogic.keepHighest(old: any, new: number): number
	return math.max(whole(old), whole(new))
end

function HubBoardLogic.shouldWrite(lastWritten: number?, score: number, lastAt: number?, now: number, gap: number, force: boolean?): boolean
	if score <= 0 or (lastWritten ~= nil and score <= lastWritten) then
		return false
	end
	if force then
		return true
	end
	return lastAt == nil or now - lastAt >= gap
end

-- Which page a board shows at `clock` seconds: they turn in order, `seconds` each.
function HubBoardLogic.pageAt(pages: { string }, clock: number, seconds: number): string
	local n = math.max(1, #pages)
	return pages[(math.floor(math.max(0, clock) / math.max(1, seconds)) % n) + 1]
end

-- The weekly page has a store of its own per week, so Monday starts it empty with nothing to delete.
function HubBoardLogic.storeName(store: string, page: string, week: number): string
	return if page == "Week" then string.format("%s_w%d", store, week) else store
end

-- "1,234", "12.4K", "3.2M": short enough for a board row.
function HubBoardLogic.short(n: number): string
	local v = math.max(0, whole(n))
	if v < 10000 then
		local s = tostring(v)
		local out = string.gsub(s, "^(%d)(%d%d%d)$", "%1,%2")
		return out
	end
	for _, unit in { { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } do
		local size, letter = unit[1] :: number, unit[2] :: string
		if v >= size then
			local x = math.floor(v / size * 10) / 10
			return (if x >= 100 or x == math.floor(x) then string.format("%d", x) else string.format("%.1f", x)) .. letter
		end
	end
	return tostring(v)
end

function HubBoardLogic.scoreText(metric: string, score: number): string
	if metric == "income" then
		return HubBoardLogic.short(score) .. "/s"
	end
	return HubBoardLogic.short(score)
end

-- Seconds until the next store read: the normal interval, doubling after each failure up to 15 minutes.
function HubBoardLogic.nextDelay(refresh: number, failures: number): number
	if failures <= 0 then
		return refresh
	end
	return math.min(refresh * 2 ^ failures, 900)
end

return HubBoardLogic
