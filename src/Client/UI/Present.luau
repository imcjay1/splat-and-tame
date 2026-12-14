--!strict
-- Runs PresentQueue: the one door to the centre of the screen (pass 7). Roblox runtime; requires nothing but the
-- pure queue, so every UI module (and Onboarding, Retention) can require it without a cycle.
--
--   Present.enqueue({ id = "stage:Meadow_02", priority = Present.priority.high,
--       show = function(done) ... call done() when it has left the screen ... end,
--       hide = function() ... leave at once (a reveal could not wait any longer) ... end })
--   Present.hold("cinematic")  ... Present.release("cinematic")     -- reveals: yields until the centre is free
--
-- Notify.popup goes through here already, so cards from Onboarding, UnlockCards and Retention need no change.

local PresentQueue = require(script.Parent.PresentQueue)
local Cursor = require(script.Parent.Cursor) -- a leaf (BlasterLink only), so Present stays cycle-free

local Present = {}

Present.priority = PresentQueue.priority
Present.minRead = PresentQueue.config.minRead

export type Item = {
	id: string,
	priority: number?,
	ttl: number?, -- seconds it may wait for its turn before it is dropped (onDropped is called)
	show: (done: () -> ()) -> (),
	hide: (() -> ())?, -- leave the screen at once; `done` need not be called after it
	onDropped: (() -> ())?,
	maxSeconds: number?,
	downgrade: (() -> ())?, -- its toast form, for the first-session budget (FirstSession); without one it waits
}

local state = PresentQueue.new()
local blockedProbe: (() -> boolean)? = nil
-- R1 Quiet first minute: the first-session budget (FirstSession) may hold an item back, or show its toast instead.
-- It returns true when it has taken the item (and pushes it later through the function it is given).
local budget: ((Item, (Item) -> ()) -> boolean)? = nil
local listeners: { (boolean) -> () } = {}
local wasBusy = false
local running = false

local function notify()
	-- QA ui7 B1: every centre card (gate moment, onboarding and unlock cards, level-up) left the pointer hidden and
	-- the crosshair drawn over the card, because only some of them took a Cursor hold. The queue is the one place
	-- that knows a centre item is up, so the hold lives here: pointer free and blaster off for as long as an item
	-- shows. A reveal (a hold with its own timeline) has no buttons and keeps the mouse as it is.
	if state.current ~= nil then
		Cursor.hold("centre")
	else
		Cursor.release("centre")
	end
	local busy = PresentQueue.busy(state)
	if busy == wasBusy then
		return
	end
	wasBusy = busy
	for _, fn in listeners do
		task.spawn(fn, busy)
	end
end

local function finish(id: string)
	if PresentQueue.finish(state, id, os.clock()) then
		notify()
	end
end

local function step()
	local blocked = false
	if blockedProbe then
		local ok, v = pcall(blockedProbe)
		blocked = ok and v == true
	end
	local now = os.clock()
	local item, dropped = PresentQueue.next(state, now, blocked)
	for _, d in dropped do
		local p: Item = d.payload
		if p.onDropped then
			task.spawn(p.onDropped)
		end
	end
	local cur = state.current
	if not item and cur then
		-- an item that never reports done must not hold the queue for ever
		local p: Item = cur.payload
		if now - (cur.shownAt or now) > (p.maxSeconds or PresentQueue.config.maxSeconds) then
			if p.hide then
				pcall(p.hide)
			end
			finish(cur.id)
		end
		return
	end
	if item then
		notify()
		local p: Item = item.payload
		local id = item.id
		local ok, err = pcall(p.show, function()
			finish(id)
		end)
		if not ok then
			warn("Present: '" .. id .. "' failed to show: " .. tostring(err))
			finish(id)
		end
	end
end

local function ensureLoop()
	if running then
		return
	end
	running = true
	task.spawn(function()
		while true do
			local ok, err = pcall(step)
			if not ok then
				warn("Present: " .. tostring(err))
			end
			task.wait(0.1)
		end
	end)
end

-- Returns "queued", "updated" (the same id was waiting: this one replaces it) or "showing".
local function push(item: Item): string
	ensureLoop()
	return PresentQueue.push(state, item.id, item.priority, item, os.clock(), item.ttl)
end

function Present.enqueue(item: Item): string
	if budget then
		local ok, taken = pcall(budget :: any, item, push)
		if ok and taken then
			return "queued"
		end
	end
	return push(item)
end

-- FirstSession installs the budget once the player's state is known.
function Present.setBudget(fn: ((Item, (Item) -> ()) -> boolean)?)
	budget = fn
end

-- Removes a waiting item, or asks the one on screen to leave.
local cancelHooks: { (string) -> boolean } = {}
-- FirstSession: an item it holds back is cancelled there.
function Present.onCancel(fn: (string) -> boolean)
	table.insert(cancelHooks, fn)
end

function Present.cancel(id: string)
	for _, fn in cancelHooks do
		local ok, took = pcall(fn, id)
		if ok and took then
			return
		end
	end
	if PresentQueue.cancel(state, id) then
		return
	end
	local cur = state.current
	if cur and cur.id == id then
		local p: Item = cur.payload
		if p.hide then
			pcall(p.hide)
		end
		finish(id)
	end
end

-- For a reveal with its own timeline (tame cinematics). Yields until the centre is free and then owns it until
-- release(name). If the item on screen has not gone after PresentQueue.config.holdWait seconds it is told to hide.
function Present.hold(name: string)
	ensureLoop()
	while true do
		local granted, evict = PresentQueue.hold(state, name, os.clock())
		if granted then
			notify()
			return
		end
		local cur = state.current
		if evict and cur then
			local p: Item = cur.payload
			if p.hide then
				pcall(p.hide)
			end
			finish(cur.id)
		else
			task.wait(0.1)
		end
	end
end

function Present.release(name: string)
	PresentQueue.release(state, name, os.clock())
	notify()
end

-- True while an item or a reveal owns the centre. Toasts and side notices wait while it is.
function Present.isBusy(): boolean
	return PresentQueue.busy(state)
end

function Present.current(): string?
	return if state.current then state.current.id else nil
end

function Present.pending(): number
	return PresentQueue.pending(state)
end

-- Whether something automatic may close the item on screen yet (it has had its read time).
function Present.readDone(): boolean
	return PresentQueue.readDone(state, os.clock())
end

function Present.readSeconds(requested: number?): number
	return PresentQueue.readSeconds(requested)
end

function Present.onBusyChanged(fn: (boolean) -> ())
	table.insert(listeners, fn)
end

-- While the probe is true (a panel is open) nothing new starts.
function Present.setBlockedProbe(fn: () -> boolean)
	blockedProbe = fn
end

return Present
