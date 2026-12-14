--!strict
-- Rows for the compact player list (pass 7). Pure. Roblox's own PlayerList sat on top of the Golden Flock and Pen
-- chips and the stage card (Cameron's screenshot), and its size cannot be read from a script, so it is switched off
-- and this small list opens on Tab instead, placed by our own layout where nothing else is.

local LeaderboardModel = {}

LeaderboardModel.MAX_ROWS = 8 -- the server size
LeaderboardModel.ROW_H = 24
LeaderboardModel.HEADER_H = 28
LeaderboardModel.PAD = 8
LeaderboardModel.WIDTH = 236

export type Entry = { userId: number, name: string, stage: number, rebirths: number }
export type Row = { userId: number, name: string, stage: number, rebirths: number, me: boolean, rank: number }

-- Highest rebirths first, then highest stage, then name; the local player is flagged, never moved.
function LeaderboardModel.rows(entries: { Entry }, myUserId: number): { Row }
	local list = table.clone(entries)
	table.sort(list, function(a: Entry, b: Entry): boolean
		if a.rebirths ~= b.rebirths then
			return a.rebirths > b.rebirths
		elseif a.stage ~= b.stage then
			return a.stage > b.stage
		elseif a.name ~= b.name then
			return a.name < b.name
		end
		return a.userId < b.userId
	end)
	local out: { Row } = {}
	for i, e in list do
		if i > LeaderboardModel.MAX_ROWS then
			break
		end
		out[i] = { userId = e.userId, name = e.name, stage = e.stage, rebirths = e.rebirths, me = e.userId == myUserId, rank = i }
	end
	return out
end

function LeaderboardModel.height(rowCount: number): number
	return LeaderboardModel.HEADER_H + math.max(1, rowCount) * LeaderboardModel.ROW_H + LeaderboardModel.PAD * 2
end

-- Where the list goes, in design px: against the right margin, under the stage strip, and never off the bottom.
-- `strip` is Layout.hud().strip; in portrait the strip is centred, so the list still hangs under it on the right.
function LeaderboardModel.place(viewW: number, viewH: number, marginRight: number, marginBottom: number, strip: { x: number, y: number, w: number, h: number }, rowCount: number): { x: number, y: number, w: number, h: number }
	local w = math.min(LeaderboardModel.WIDTH, viewW - marginRight * 2)
	local h = LeaderboardModel.height(rowCount)
	local y = strip.y + strip.h + 8
	y = math.max(0, math.min(y, viewH - marginBottom - h))
	return { x = viewW - marginRight - w, y = y, w = w, h = h }
end

-- A long display name is cut with an ellipsis so the two number columns always fit.
function LeaderboardModel.shortName(name: string, max: number?): string
	local m = max or 14
	if #name <= m then
		return name
	end
	return string.sub(name, 1, m - 1) .. "…"
end

return LeaderboardModel
