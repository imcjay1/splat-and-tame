--!strict
-- Toast bookkeeping: merge repeats ("Not enough coins x3"), cap visible rows, expire by time. Pure.

local ToastQueue = {}

ToastQueue.ROW_H = 52 -- two lines fit (spec 5.4)
ToastQueue.ROW_GAP = 6
-- Tone gradients { top, bottom } (spec 5.4)
ToastQueue.TONES = {
	good = { 0x3FC45A, 0x248A3D },
	bad = { 0xE0485A, 0xA82536 },
	info = { 0x5A52B0, 0x3E3787 },
	warn = { 0xF0A020, 0xC07400 },
}

ToastQueue.COMPACT_H = 38 -- the small one-line row ("Puff Bun collected")

function ToastQueue.slotY(index: number): number
	return (index - 1) * (ToastQueue.ROW_H + ToastQueue.ROW_GAP)
end

-- How a row looks and groups (pass 4). tint: a 0xRRGGBB fill instead of the tone gradient (collect toasts are tinted
-- by rarity). compact: the small one-line row. group and groupMax: at most groupMax rows of that group show at once;
-- one more replaces the group's oldest row, so a run of collects never pushes out an error toast.
-- icon: an Icons7 key drawn instead of the tone glyph; early: the text already passed EarlyCopy (pass 11 QA3)
export type Style = { tint: number?, compact: boolean?, group: string?, groupMax: number?, icon: string?, early: boolean? }

-- Toasts raised while a big reveal plays wait here and show when it ends (oldest first, capped, repeats merged).
export type Held = { key: string, text: string, tone: string, seconds: number?, creatureId: string?, count: number, style: Style? }
function ToastQueue.hold(held: { Held }, h: Held, cap: number)
	for _, o in held do
		if o.key == h.key then
			o.count += h.count
			o.text = h.text
			return
		end
	end
	table.insert(held, h)
	while #held > cap do
		table.remove(held, 1)
	end
end

-- Pause owners. A big reveal and the rebirth sequence can both pause the toasts; the toasts stay paused until every
-- owner has let go, so one finishing early never frees them under the other.
export type Pause = { owners: { [string]: boolean } }
function ToastQueue.newPause(): Pause
	return { owners = {} }
end

function ToastQueue.isPaused(p: Pause): boolean
	return next(p.owners) ~= nil
end

-- Returns true when this call flipped the overall paused state.
function ToastQueue.setPause(p: Pause, owner: string, on: boolean): boolean
	local before = ToastQueue.isPaused(p)
	p.owners[owner] = if on then true else nil
	return before ~= ToastQueue.isPaused(p)
end

export type Item = { id: number, key: string, text: string, tone: string, count: number, born: number, expires: number, seconds: number, h: number, group: string?, style: Style? }
export type Queue = { items: { Item }, nextId: number, maxVisible: number, defaultSeconds: number }

function ToastQueue.new(maxVisible: number, defaultSeconds: number?): Queue
	return { items = {}, nextId = 0, maxVisible = maxVisible, defaultSeconds = defaultSeconds or 2.6 }
end

-- Same key already showing -> bump its count and restart its timer (returns that item, isNew = false).
-- The pill hugs its text (polish 8, Toasts 2; QA ui7 round 4: toasts were clipped). Width = the icon block, the
-- text, 16 px of padding and the count pill's 58 px when the row is counted, never under `minW` (220) and never
-- over the room there is. Returns the width and whether the text fits at full size (it shrinks when it does not).
-- Where the stack sits (polish 8, Toasts 4): 8 px under the coin plate on every form, centred on the plate and
-- kept inside the view. `rect` is the layout's toast rect (its width and height are kept).
function ToastQueue.underPlate(rect: { x: number, y: number, w: number, h: number }, coins: { x: number, y: number, w: number, h: number }, viewW: number, margin: number?): { x: number, y: number, w: number, h: number }
	local m = margin or 8
	local w = math.min(rect.w, viewW - 2 * m)
	local x = math.clamp(coins.x + coins.w / 2 - w / 2, m, math.max(m, viewW - m - w))
	return { x = math.floor(x), y = coins.y + coins.h + 8, w = w, h = rect.h }
end

ToastQueue.PILL_MIN = 220
ToastQueue.COUNT_W = 58
function ToastQueue.pillWidth(textW: number, iconBlock: number, counted: boolean, roomW: number): (number, boolean)
	local want = math.ceil(iconBlock + textW + 16 + (if counted then ToastQueue.COUNT_W else 0))
	local room = math.max(1, math.floor(roomW))
	return math.clamp(want, math.min(ToastQueue.PILL_MIN, room), room), want <= room
end

-- Pass 11 QA2 (a phone toast read "...you are awa"): one line shrinks down to MIN_PX; when even that is wider than the
-- label's room the row wraps to two lines (TextScaled then fits both), so the end of a line is never cut off.
ToastQueue.MIN_PX = 11
function ToastQueue.wrapNeeded(textW: number, designPx: number, labelRoom: number): boolean
	if designPx <= 0 or labelRoom <= 0 then
		return false
	end
	return textW * (ToastQueue.MIN_PX / designPx) > labelRoom
end

function ToastQueue.push(q: Queue, key: string, text: string, tone: string, now: number, seconds: number?, style: Style?): (Item, boolean)
	for _, it in q.items do
		-- merge on the key alone: the text of a counted row may change ("Copies 3/5" then "Copies 4/5"), and the
		-- row takes the newest wording
		if it.key == key then
			it.count += 1
			it.text = text
			it.expires = now + it.seconds
			return it, false
		end
	end
	q.nextId += 1
	local secs = seconds or q.defaultSeconds
	local st: Style = style or {}
	local item: Item = {
		id = q.nextId, key = key, text = text, tone = tone, count = 1, born = now, expires = now + secs, seconds = secs,
		h = if st.compact then ToastQueue.COMPACT_H else ToastQueue.ROW_H, group = st.group, style = style,
	}
	if st.group and st.groupMax then
		local n = 0
		for _, it in q.items do
			if it.group == st.group then
				n += 1
			end
		end
		while n >= math.max(1, st.groupMax) do
			for i, it in q.items do
				if it.group == st.group then
					table.remove(q.items, i)
					break
				end
			end
			n -= 1
		end
	end
	table.insert(q.items, item)
	while #q.items > q.maxVisible do
		table.remove(q.items, 1) -- drop the oldest
	end
	return item, true
end

-- Top of row `index` in px: rows can have different heights (compact collect rows under full ones).
function ToastQueue.yOf(q: Queue, index: number): number
	local y = 0
	for i = 1, math.min(index, #q.items + 1) - 1 do
		y += q.items[i].h + ToastQueue.ROW_GAP
	end
	return y
end

-- Returns items that just expired (so the view can fade them out).
function ToastQueue.update(q: Queue, now: number): { Item }
	local gone: { Item } = {}
	for i = #q.items, 1, -1 do
		if q.items[i].expires <= now then
			table.insert(gone, table.remove(q.items, i))
		end
	end
	return gone
end

-- Rows kept on screen through a pause keep the time they had left: push every expiry on by the pause length.
function ToastQueue.shift(q: Queue, dt: number)
	for _, it in q.items do
		it.expires += dt
	end
end

function ToastQueue.setMax(q: Queue, maxVisible: number)
	q.maxVisible = math.max(1, maxVisible)
	while #q.items > q.maxVisible do
		table.remove(q.items, 1)
	end
end

return ToastQueue
