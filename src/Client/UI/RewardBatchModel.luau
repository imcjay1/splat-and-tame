--!strict
-- Pass 9 reward bundling (Cameron, 16 Dec: "so many stamp earned popups one after the other"). Pure rules, no requires,
-- no Roblox globals, so Lune tests them; RewardCard.luau is the runtime that draws what this decides.
--
-- Reward moments (a stamp, a level up, an achievement, a quest or milestone claim, an unlock, a skill point) are
-- collected here instead of each opening its own centre card:
--   submit  adds one. Within WINDOW seconds of the last one they batch (MAX_HOLD caps a trickle). While a card is
--           already open or waiting in Present, a new one is appended to it live.
--   due     the batch has been quiet long enough to show.
--   flush   decides how: one "card" (every item is a row) or "chip" (each item a short auto-dismissing toast).
--           Compact (the default): only level ups, unlocks and rare drops use the card; minor items are chips unless
--           they batch with one of those. Full: everything is on the card.
--   view    the rows to draw: ROW_CAP, then "+N more" (expandable), and the summed totals.
-- A "separate" beat (new island, Legendary tame, rebirth) keeps its own presenter and is never a row; it only
-- extends the window, so whatever lands with it is grouped into the one card that queues underneath.

local RewardBatchModel = {}

RewardBatchModel.WINDOW = 1.5 -- seconds between two moments that still count as one batch
RewardBatchModel.MAX_HOLD = 4 -- a steady trickle still shows after this long
RewardBatchModel.ROW_CAP = 5 -- rows visible before "+N more"
RewardBatchModel.CHIP_SECONDS = 2.5 -- a chip dismisses itself after this
-- Kinds that earn the card in Compact mode. Everything else is a chip on its own.
RewardBatchModel.MAJOR_KINDS = { level = true, unlock = true, rare = true } :: { [string]: boolean }

export type Item = {
	id: string,
	kind: string, -- stamp | level | badge | achievement | milestone | quest | unlock | skillpoint | rare
	icon: string?, -- an Icons7 key
	title: string,
	line: string?,
	coins: number?,
	gems: number?,
	separate: boolean?, -- a big beat with its own presenter: it only extends the window
	value: number?, -- pass 11 summary11: the number its summary tile shows (a level)
	tiles: { any }?, -- pass 11 summary11: extra summary tiles (a level's skill point, pod, boost)
}
export type State = {
	pending: { Item },
	items: { Item }, -- the card's rows once a card is open (waiting or showing)
	open: boolean,
	ids: { [string]: boolean },
	firstAt: number,
	lastAt: number,
	expanded: boolean,
}

function RewardBatchModel.new(): State
	return { pending = {}, items = {}, open = false, ids = {}, firstAt = 0, lastAt = 0, expanded = false }
end

-- "Full" or "Compact" from the player's settings (settings.rewardsFull, default off = Compact).
function RewardBatchModel.mode(settings: { [string]: any }?): string
	return if settings and settings.rewardsFull == true then "Full" else "Compact"
end

function RewardBatchModel.isMajor(item: Item): boolean
	return RewardBatchModel.MAJOR_KINDS[item.kind] == true
end

-- "dup" (same id already collected), "separate" (a beat that is not a row), "append" (joined an open card) or "pending".
function RewardBatchModel.submit(s: State, item: Item, now: number): string
	if item.separate == true then
		if #s.pending > 0 then
			s.lastAt = now -- followers of the beat group with what is already waiting
		end
		return "separate"
	end
	if s.ids[item.id] then
		return "dup"
	end
	s.ids[item.id] = true
	if s.open then
		table.insert(s.items, item)
		return "append"
	end
	if #s.pending == 0 then
		s.firstAt = now
	end
	s.lastAt = now
	table.insert(s.pending, item)
	return "pending"
end

function RewardBatchModel.due(s: State, now: number): boolean
	if s.open or #s.pending == 0 then
		return false
	end
	return now - s.lastAt >= RewardBatchModel.WINDOW or now - s.firstAt >= RewardBatchModel.MAX_HOLD
end

-- Seconds until the batch is due if nothing else arrives (for a delay), nil when nothing waits.
function RewardBatchModel.waitLeft(s: State, now: number): number?
	if s.open or #s.pending == 0 then
		return nil
	end
	return math.max(0, math.min(s.lastAt + RewardBatchModel.WINDOW, s.firstAt + RewardBatchModel.MAX_HOLD) - now)
end

-- "card" or "chip" for a set of items under a mode.
function RewardBatchModel.route(mode: string, items: { Item }): string
	if mode == "Full" then
		return "card"
	end
	for _, it in items do
		if RewardBatchModel.isMajor(it) then
			return "card"
		end
	end
	return "chip"
end

-- Takes the pending batch. A card opens (later submits append to it until close); chips are returned and forgotten.
function RewardBatchModel.flush(s: State, mode: string): (string, { Item })
	if #s.pending == 0 then
		return "none", {}
	end
	local items = s.pending
	s.pending = {}
	local how = RewardBatchModel.route(mode, items)
	if how == "card" then
		s.open = true
		s.items = items
		s.expanded = false
	end
	return how, items
end

-- The card has left: forget it so the next moment starts a new batch. Ids stay known so a repeat of the same
-- moment (a stamp announced twice) is not shown twice in a row.
function RewardBatchModel.close(s: State)
	s.open = false
	s.items = {}
	s.expanded = false
end

function RewardBatchModel.totals(items: { Item }): { coins: number, gems: number }
	local coins, gems = 0, 0
	for _, it in items do
		coins += it.coins or 0
		gems += it.gems or 0
	end
	return { coins = coins, gems = gems }
end

-- What to draw: the first `cap` rows (all of them when expanded), how many are folded into "+N more", the totals.
function RewardBatchModel.view(s: State, cap: number?): { rows: { Item }, more: number, total: number, totals: { coins: number, gems: number } }
	local limit = math.max(1, cap or RewardBatchModel.ROW_CAP)
	local rows: { Item } = {}
	local n = #s.items
	local shown = if s.expanded then n else math.min(n, limit)
	for i = 1, shown do
		rows[i] = s.items[i]
	end
	return { rows = rows, more = n - shown, total = n, totals = RewardBatchModel.totals(s.items) }
end

return RewardBatchModel
