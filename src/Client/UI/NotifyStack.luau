--!strict
-- One notification stack (pass 4), three lanes. Pure bookkeeping; Notify.luau draws it.
--   top toasts     ToastQueue (merge, cap, expire). Small and frequent: "Puff Bun collected x3".
--   centre popups  here: one at a time, queued by priority, never over a cinematic or an open panel.
--   side notices   here: short lines down the right edge for things that are true for a while or arrive in passing
--                  (a pet levelled up, offline earnings are on). Merged by key, capped, rate-limited per key.

local NotifyStack = {}

NotifyStack.config = {
	popupGap = 0.6, -- seconds between one popup closing and the next opening
	popupCap = 6, -- queued popups; past it the lowest priority (then the oldest) is dropped
	sideMax = 3,
	sideSeconds = 4,
	sideInterval = 1.5, -- the same side key shows a fresh row at most this often; inside it, it merges or is dropped
	sideRowH = 40,
	sideGap = 6,
}

-- Priorities callers use (higher shows first).
NotifyStack.priority = { low = 1, normal = 5, high = 8, urgent = 10 }

export type Popup = { id: string, priority: number, seq: number, spec: any }
export type SideItem = { id: number, key: string, text: string, tone: string, count: number, expires: number, seconds: number, icon: string? }
export type State = {
	queue: { Popup }, current: Popup?, seq: number, closedAt: number,
	side: { SideItem }, sideSeq: number, sideLast: { [string]: number },
}

function NotifyStack.new(): State
	return { queue = {}, current = nil, seq = 0, closedAt = -math.huge, side = {}, sideSeq = 0, sideLast = {} }
end

-- Height in px for a wrapped block of text on a popup card: enough lines for `chars` characters at `textSize` in a
-- column `width` px wide, with slack for words that wrap early, up to maxLines. QA pass 4 B7: the welcome-back body
-- was given two lines and needed three.
NotifyStack.GLYPH = 0.55 -- average glyph width as a share of the text size (Theme.glyphWidth.body)
function NotifyStack.textHeight(chars: number, width: number, textSize: number, maxLines: number?): (number, number)
	local perLine = math.max(8, math.floor(width / (textSize * NotifyStack.GLYPH)))
	local lines = math.clamp(math.ceil(chars * 1.2 / perLine), 1, maxLines or 6)
	return lines * math.ceil(textSize * 1.3) + 4, lines
end

NotifyStack.TITLE_CONTRAST = 4.5 -- a popup title against the card surface (TierStyle.readableOn)

------------------------------------------------------------------------ centre popups
-- "queued": waiting its turn. "updated": the same id was already waiting, its content is replaced (the newest numbers
-- win and it keeps its place). "showing": that id is on screen now; the caller may refresh it.
function NotifyStack.pushPopup(s: State, id: string, priority: number?, spec: any): string
	if s.current and s.current.id == id then
		s.current.spec = spec
		return "showing"
	end
	for _, p in s.queue do
		if p.id == id then
			p.spec = spec
			p.priority = math.max(p.priority, priority or NotifyStack.priority.normal)
			return "updated"
		end
	end
	s.seq += 1
	table.insert(s.queue, { id = id, priority = priority or NotifyStack.priority.normal, seq = s.seq, spec = spec })
	while #s.queue > NotifyStack.config.popupCap do
		local drop = 1
		for i, p in s.queue do
			local d = s.queue[drop]
			if p.priority < d.priority or (p.priority == d.priority and p.seq < d.seq) then
				drop = i
			end
		end
		table.remove(s.queue, drop)
	end
	return "queued"
end

-- The popup to open now, or nil: one is showing, the screen is busy, the gap has not passed, or nothing waits.
function NotifyStack.nextPopup(s: State, now: number, busy: boolean): Popup?
	if s.current ~= nil or busy or #s.queue == 0 or now - s.closedAt < NotifyStack.config.popupGap then
		return nil
	end
	local best = 1
	for i, p in s.queue do
		local b = s.queue[best]
		if p.priority > b.priority or (p.priority == b.priority and p.seq < b.seq) then
			best = i
		end
	end
	local p = table.remove(s.queue, best)
	s.current = p
	return p
end

function NotifyStack.closePopup(s: State, now: number): Popup?
	local p = s.current
	s.current = nil
	if p then
		s.closedAt = now
	end
	return p
end

function NotifyStack.cancelPopup(s: State, id: string): boolean
	for i, p in s.queue do
		if p.id == id then
			table.remove(s.queue, i)
			return true
		end
	end
	return false
end

function NotifyStack.pending(s: State): number
	return #s.queue + (if s.current then 1 else 0)
end

------------------------------------------------------------------------ side notices
-- Returns the item and "new", "merged" (same key still showing: count up, timer restarts) or "throttled" (dropped).
function NotifyStack.pushSide(s: State, key: string, text: string, tone: string, now: number, seconds: number?, icon: string?): (SideItem?, string)
	for _, it in s.side do
		if it.key == key then
			it.count += 1
			it.text = text
			it.expires = now + it.seconds
			return it, "merged"
		end
	end
	local last = s.sideLast[key]
	if last ~= nil and now - last < NotifyStack.config.sideInterval then
		return nil, "throttled"
	end
	s.sideLast[key] = now
	s.sideSeq += 1
	local secs = seconds or NotifyStack.config.sideSeconds
	local item: SideItem = { id = s.sideSeq, key = key, text = text, tone = tone, count = 1, expires = now + secs, seconds = secs, icon = icon }
	table.insert(s.side, item)
	while #s.side > NotifyStack.config.sideMax do
		table.remove(s.side, 1)
	end
	return item, "new"
end

-- Side notices that just expired.
function NotifyStack.updateSide(s: State, now: number): { SideItem }
	local gone: { SideItem } = {}
	for i = #s.side, 1, -1 do
		if s.side[i].expires <= now then
			table.insert(gone, table.remove(s.side, i))
		end
	end
	return gone
end

-- Where the side notices go, in design px: the right edge, about a third of the way down, and pushed below the
-- stage strip, the toast column and anything else passed in `avoid` that it would overlap. Pass 7: side notices,
-- top toasts and the HUD never share space.
function NotifyStack.sideRect(viewW: number, viewH: number, marginRight: number, phone: boolean, avoid: { { x: number, y: number, w: number, h: number } }): { x: number, y: number, w: number, h: number }
	local cfg = NotifyStack.config
	local w = if phone then 190 else 230
	local h = cfg.sideMax * (cfg.sideRowH + cfg.sideGap) - cfg.sideGap
	local x = viewW - marginRight - w
	local y = math.floor(viewH * 0.36)
	for _ = 1, #avoid + 1 do
		local moved = false
		for _, r in avoid do
			local overlapX = x < r.x + r.w and r.x < x + w
			local overlapY = y < r.y + r.h + 8 and r.y < y + h
			if overlapX and overlapY then
				y = math.ceil(r.y + r.h + 8)
				moved = true
			end
		end
		if not moved then
			break
		end
	end
	return { x = x, y = y, w = w, h = h }
end

function NotifyStack.sideY(index: number): number
	return (index - 1) * (NotifyStack.config.sideRowH + NotifyStack.config.sideGap)
end

return NotifyStack
