--!strict
-- The one queue for everything that takes the centre of the screen (pass 7). Pure; Present.luau runs it.
-- Cameron, 14 Dec: "When opening a gate a bunch of UI stacks above each other and you just can't read it all. UI
-- should never stack." Stage cards, unlock cards, onboarding cards, level-ups, the offline popup, island ribbons, the
-- rebirth stack and tame reveals all pass through here, so:
--   * one centre item at a time, highest priority first, first come first served inside a priority;
--   * each stays at least `minRead` seconds unless the player dismisses it, with a short gap before the next;
--   * a reveal (a "hold": the cinematic system keeps its own timeline) waits for the item on screen to finish, and
--     nothing new starts while a hold is wanted or held;
--   * an item that would be stale by its turn (an "entering stage" banner) can carry a time to live and is dropped.

local PresentQueue = {}

PresentQueue.config = {
	minRead = 2.5, -- seconds an item is guaranteed on screen before anything automatic may replace it
	gap = 0.35, -- breathing room between two items
	cap = 12, -- queued items; past it the lowest priority (then the oldest) is dropped
	maxSeconds = 30, -- an item that never reports done is closed after this
	holdWait = 8, -- a reveal waits this long for the item on screen, then the item steps aside
	-- pass 11 QA2: the HUD stayed hidden ~70 s on "boosts:favourite" (a Roblox system prompt Present cannot see, which
	-- Studio never draws). An item may hide the HUD for at most hudHideMax seconds (raise it per item with hudSeconds),
	-- and an item whose drawnProbe stays false for invisibleSkip seconds after show() returned is skipped.
	hudHideMax = 20,
	invisibleSkip = 4,
}

export type HudInput = {
	busy: boolean, -- an item or a hold owns the centre
	held: boolean, -- a hold (a reveal that draws itself) is active
	drawn: boolean, -- the current item says it is on screen
	external: boolean, -- the current item is drawn by Roblox (a system prompt): it never hides the HUD
	busyFor: number, -- seconds the centre has been busy
	shownFor: number, -- seconds the current item has been up
	hudSeconds: number?, -- the item's own HUD-hide allowance
	startCap: number, -- seconds busy-with-nothing-drawn may hide the HUD while an item starts
}

-- Whether the HUD hides now; the second value names why it was forced back (for a warn), else nil.
function PresentQueue.hudHidden(i: HudInput): (boolean, string?)
	if not i.busy then
		return false, nil
	end
	if i.held then
		return true, nil
	end
	if i.external then
		return false, nil
	end
	if i.drawn then
		local cap = i.hudSeconds or PresentQueue.config.hudHideMax
		if i.shownFor > cap then
			return false, "hud_cap"
		end
		return true, nil
	end
	return i.busyFor <= i.startCap, nil
end

-- True when an item with a drawnProbe has reported nothing on screen for invisibleSkip seconds after show() returned:
-- it is skipped so it cannot own the centre (and the HUD) with nothing drawn.
function PresentQueue.invisible(hasProbe: boolean, probeSaysDrawn: boolean, everDrawn: boolean, returnedFor: number?): boolean
	if not hasProbe or probeSaysDrawn or everDrawn or returnedFor == nil then
		return false
	end
	return returnedFor > PresentQueue.config.invisibleSkip
end

PresentQueue.priority = { low = 1, normal = 5, high = 8, urgent = 10 }

export type Item = { id: string, priority: number, seq: number, payload: any, expires: number?, shownAt: number? }
export type State = {
	queue: { Item }, current: Item?, seq: number, freeAt: number,
	holds: { [string]: boolean }, wanted: { [string]: number },
}

function PresentQueue.new(): State
	return { queue = {}, current = nil, seq = 0, freeAt = -math.huge, holds = {}, wanted = {} }
end

-- "queued", "updated" (same id was waiting: the payload is replaced and it keeps its place) or "showing".
-- ttl: seconds the item may wait; nil waits for ever.
function PresentQueue.push(s: State, id: string, priority: number?, payload: any, now: number, ttl: number?): string
	if s.current and s.current.id == id then
		return "showing"
	end
	local pr = priority or PresentQueue.priority.normal
	for _, it in s.queue do
		if it.id == id then
			it.payload = payload
			it.priority = math.max(it.priority, pr)
			return "updated"
		end
	end
	s.seq += 1
	table.insert(s.queue, { id = id, priority = pr, seq = s.seq, payload = payload, expires = if ttl then now + ttl else nil })
	while #s.queue > PresentQueue.config.cap do
		local drop = 1
		for i, it in s.queue do
			local d = s.queue[drop]
			if it.priority < d.priority or (it.priority == d.priority and it.seq < d.seq) then
				drop = i
			end
		end
		table.remove(s.queue, drop)
	end
	return "queued"
end

-- True while something owns the centre: an item, or a reveal.
function PresentQueue.busy(s: State): boolean
	return s.current ~= nil or next(s.holds) ~= nil
end

-- The item to show now, or nil. `blocked`: the screen is not ours (a panel is open). Expired items are dropped and
-- returned in the second value so the runtime can tell their owners.
function PresentQueue.next(s: State, now: number, blocked: boolean): (Item?, { Item })
	local dropped: { Item } = {}
	for i = #s.queue, 1, -1 do
		local e = s.queue[i].expires
		if e ~= nil and now > e then
			table.insert(dropped, table.remove(s.queue, i))
		end
	end
	if blocked or PresentQueue.busy(s) or next(s.wanted) ~= nil or now < s.freeAt or #s.queue == 0 then
		return nil, dropped
	end
	local best = 1
	for i, it in s.queue do
		local b = s.queue[best]
		if it.priority > b.priority or (it.priority == b.priority and it.seq < b.seq) then
			best = i
		end
	end
	local item = table.remove(s.queue, best)
	item.shownAt = now
	s.current = item
	return item, dropped
end

-- The item on screen has gone. False when `id` is not the one showing (a late or repeated report).
function PresentQueue.finish(s: State, id: string, now: number): boolean
	local c = s.current
	if c == nil or c.id ~= id then
		return false
	end
	s.current = nil
	s.freeAt = now + PresentQueue.config.gap
	return true
end

function PresentQueue.cancel(s: State, id: string): boolean
	for i, it in s.queue do
		if it.id == id then
			table.remove(s.queue, i)
			return true
		end
	end
	return false
end

-- How long an item that closes by itself stays up: what it asked for, never less than minRead.
function PresentQueue.readSeconds(requested: number?): number
	return math.max(PresentQueue.config.minRead, requested or 0)
end

-- Whether something automatic may close the item on screen yet. A tap by the player is always allowed.
function PresentQueue.readDone(s: State, now: number): boolean
	local c = s.current
	return c == nil or now - (c.shownAt or now) >= PresentQueue.config.minRead
end

-- A reveal asks for the centre. Granted at once when it is free; otherwise it is recorded as wanted (so nothing new
-- starts) and the caller asks again. After holdWait seconds of asking, `evict` comes back true: the item on screen
-- must step aside.
function PresentQueue.hold(s: State, name: string, now: number): (boolean, boolean)
	if s.holds[name] then
		return true, false
	end
	if s.current == nil then
		s.wanted[name] = nil
		s.holds[name] = true
		return true, false
	end
	local since = s.wanted[name]
	if since == nil then
		since = now
		s.wanted[name] = now
	end
	return false, now - since >= PresentQueue.config.holdWait
end

function PresentQueue.release(s: State, name: string, now: number)
	s.wanted[name] = nil
	if s.holds[name] then
		s.holds[name] = nil
		s.freeAt = math.max(s.freeAt, now + PresentQueue.config.gap)
	end
end

function PresentQueue.pending(s: State): number
	return #s.queue + (if s.current then 1 else 0)
end

return PresentQueue
