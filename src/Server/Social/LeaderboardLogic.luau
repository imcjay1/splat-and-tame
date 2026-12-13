--!strict
-- Pure rules for the highest-stage leaderboard. No requires, no Roblox globals (Lune tests load it by path).
--
-- OrderedDataStore holds one integer per player, so the score packs two numbers: stage * 1000 + rebirths. Ranking by
-- the packed value ranks by stage first and breaks ties by rebirths. The board shows "Stage N".

local LeaderboardLogic = {}

LeaderboardLogic.PACK = 1000
LeaderboardLogic.MAX_STAGE = 80
LeaderboardLogic.MAX_REBIRTHS = 999
LeaderboardLogic.REFRESH_SECONDS = 180 -- the board redraws this often (a few minutes keeps GetSortedAsync well inside budget)
LeaderboardLogic.WRITE_GAP = 60 -- one write per player per minute at most
LeaderboardLogic.ROWS = 10

local function whole(n: any): number
	if type(n) ~= "number" or n ~= n or n == math.huge or n == -math.huge then
		return 0
	end
	return math.floor(n)
end

function LeaderboardLogic.encode(stage: any, rebirths: any): number
	local s = math.clamp(whole(stage), 0, LeaderboardLogic.MAX_STAGE)
	local r = math.clamp(whole(rebirths), 0, LeaderboardLogic.MAX_REBIRTHS)
	return s * LeaderboardLogic.PACK + r
end

function LeaderboardLogic.decode(score: any): (number, number)
	local v = math.max(whole(score), 0)
	return v // LeaderboardLogic.PACK, v % LeaderboardLogic.PACK
end

-- UpdateAsync transform: the stored score only ever goes up (a failed or stale write cannot lower a rank).
function LeaderboardLogic.merge(old: any, new: number): number
	return math.max(whole(old), new)
end

-- Write when the score rose above what was last written and the gap has passed (or `force` on leaving).
function LeaderboardLogic.shouldWrite(lastWritten: number?, score: number, lastAt: number?, now: number, force: boolean?): boolean
	if score <= 0 then
		return false
	end
	if lastWritten ~= nil and score <= lastWritten then
		return false
	end
	if force then
		return true
	end
	return lastAt == nil or now - lastAt >= LeaderboardLogic.WRITE_GAP
end

-- Seconds until the next refresh: the normal interval, doubling after each failure up to 15 minutes.
function LeaderboardLogic.nextDelay(failures: number): number
	if failures <= 0 then
		return LeaderboardLogic.REFRESH_SECONDS
	end
	return math.min(LeaderboardLogic.REFRESH_SECONDS * 2 ^ failures, 900)
end

export type Entry = { key: string, value: number }
export type Row = { rank: number, userId: number, stage: number, rebirths: number }

-- Turn one page of GetSortedAsync results into rows. Skips junk keys and empty scores; ranks stay 1..n in order.
function LeaderboardLogic.rows(entries: { Entry }, limit: number?): { Row }
	local out: { Row } = {}
	local cap = limit or LeaderboardLogic.ROWS
	for _, e in entries do
		if #out >= cap then
			break
		end
		local id = tonumber(e.key)
		local stage, rebirths = LeaderboardLogic.decode(e.value)
		if id and id > 0 and id == math.floor(id) and stage > 0 then
			table.insert(out, { rank = #out + 1, userId = id, stage = stage, rebirths = rebirths })
		end
	end
	return out
end

-- Left and right text for a board row. `name` may be nil when the lookup failed.
function LeaderboardLogic.rowText(row: Row, name: string?, stageWord: string): (string, string)
	return string.format("%d  %s", row.rank, name or "Player"), string.format("%s %d", stageWord, row.stage)
end

export type Live = { userId: number, stage: number, rebirths: number }

-- Rows for the board when the store has nothing to show (empty store, Studio offline, read failed): the players in this
-- server, best first. Merged over the stored rows so a fresh server never shows a blank board.
-- Same-user entries keep the higher score; ranks are renumbered 1..n.
function LeaderboardLogic.mergeRows(stored: { Row }?, live: { Live }?, limit: number?): { Row }
	local best: { [number]: Row } = {}
	local function take(userId: number, stage: number, rebirths: number)
		local score = LeaderboardLogic.encode(stage, rebirths)
		local cur = best[userId]
		if score > 0 and (cur == nil or score > LeaderboardLogic.encode(cur.stage, cur.rebirths)) then
			best[userId] = { rank = 0, userId = userId, stage = whole(stage), rebirths = whole(rebirths) }
		end
	end
	for _, r in stored or {} do
		take(r.userId, r.stage, r.rebirths)
	end
	for _, l in live or {} do
		take(l.userId, l.stage, l.rebirths)
	end
	local out: { Row } = {}
	for _, r in best do
		table.insert(out, r)
	end
	table.sort(out, function(a: Row, b: Row)
		local sa, sb = LeaderboardLogic.encode(a.stage, a.rebirths), LeaderboardLogic.encode(b.stage, b.rebirths)
		if sa ~= sb then
			return sa > sb
		end
		return a.userId < b.userId
	end)
	local cap = limit or LeaderboardLogic.ROWS
	while #out > cap do
		table.remove(out)
	end
	for i, r in out do
		r.rank = i
	end
	return out
end

LeaderboardLogic.EMPTY_NOTE = "No scores yet. Reach a new stage to appear here."

-- Leaderstats values for a player from their saved data: nil-safe, clamped to the same range as the board.
function LeaderboardLogic.stats(data: any): (number, number)
	if type(data) ~= "table" then
		return 1, 0
	end
	return math.clamp(whole(data.highestStage), 1, LeaderboardLogic.MAX_STAGE), math.clamp(whole(data.rebirths), 0, LeaderboardLogic.MAX_REBIRTHS)
end

-- 12 Dec: Studio without "Enable Studio Access to API Services" fails every DataStore call (HTTP 502 in the output).
-- The service probes once there; a failed probe means the board runs quietly offline for the rest of the session.
-- Live servers never probe: a transient failure there is the normal back-off path.
function LeaderboardLogic.shouldProbe(isStudio: boolean, probed: boolean): boolean
	return isStudio and not probed
end

LeaderboardLogic.OFFLINE_RETRY = 3600 -- seconds between idle checks of an offline board (it never calls the store)
LeaderboardLogic.OFFLINE_NOTE = "Leaderboard is offline in Studio"

return LeaderboardLogic
