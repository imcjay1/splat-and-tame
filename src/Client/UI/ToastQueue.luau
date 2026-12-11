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

function ToastQueue.slotY(index: number): number
	return (index - 1) * (ToastQueue.ROW_H + ToastQueue.ROW_GAP)
end

-- Toasts raised while a big reveal plays wait here and show when it ends (oldest first, capped, repeats merged).
export type Held = { key: string, text: string, tone: string, seconds: number?, creatureId: string?, count: number }
function ToastQueue.hold(held: { Held }, h: Held, cap: number)
	for _, o in held do
		if o.key == h.key and o.text == h.text then
			o.count += 1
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

export type Item = { id: number, key: string, text: string, tone: string, count: number, born: number, expires: number, seconds: number }
export type Queue = { items: { Item }, nextId: number, maxVisible: number, defaultSeconds: number }

function ToastQueue.new(maxVisible: number, defaultSeconds: number?): Queue
	return { items = {}, nextId = 0, maxVisible = maxVisible, defaultSeconds = defaultSeconds or 2.6 }
end

-- Same key already showing -> bump its count and restart its timer (returns that item, isNew = false).
function ToastQueue.push(q: Queue, key: string, text: string, tone: string, now: number, seconds: number?): (Item, boolean)
	for _, it in q.items do
		if it.key == key and it.text == text then
			it.count += 1
			it.expires = now + it.seconds
			return it, false
		end
	end
	q.nextId += 1
	local secs = seconds or q.defaultSeconds
	local item: Item = { id = q.nextId, key = key, text = text, tone = tone, count = 1, born = now, expires = now + secs, seconds = secs }
	table.insert(q.items, item)
	while #q.items > q.maxVisible do
		table.remove(q.items, 1) -- drop the oldest
	end
	return item, true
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
