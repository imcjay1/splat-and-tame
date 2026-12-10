--!strict
-- Toast bookkeeping: merge repeats ("Not enough coins x3"), cap visible rows, expire by time. Pure.

local ToastQueue = {}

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

function ToastQueue.setMax(q: Queue, maxVisible: number)
	q.maxVisible = math.max(1, maxVisible)
	while #q.items > q.maxVisible do
		table.remove(q.items, 1)
	end
end

return ToastQueue
