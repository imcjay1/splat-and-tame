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
	drawnProbe: (() -> boolean)?, -- v145: true once the item is on screen (default: once show() has returned)
	downgrade: (() -> ())?, -- its toast form, for the first-session budget (FirstSession); without one it waits
	-- pass 11 QA2: drawn by Roblox (a system prompt such as the favourite prompt): it owns the queue and frees the
	-- pointer but never hides the HUD, since nothing of ours is on screen
	external: boolean?,
	hudSeconds: number?, -- how long this item may keep the HUD hidden (default PresentQueue.config.hudHideMax)
	-- pass 11 summary11: a reward or unlock that belongs on the ONE unlock summary panel (UnlockSummary) instead of a
	-- card of its own: its tiles (UnlockSummaryModel.Tile). The item's show() is then never called; summaryClosed
	-- runs when the panel that showed the tiles has closed (in place of the card's own onClose).
	summary: { any }?,
	summaryClosed: (() -> ())?,
}

local state = PresentQueue.new()
local blockedProbe: (() -> boolean)? = nil
-- R1 Quiet first minute: the first-session budget (FirstSession) may hold an item back, or show its toast instead.
-- It returns true when it has taken the item (and pushes it later through the function it is given).
local budget: ((Item, (Item) -> ()) -> boolean)? = nil
local listeners: { (boolean) -> () } = {}
local wasBusy = false
local running = false
-- v145 (Studio): the HUD went coins-only for 9 s after the Candy_01 unlock with nothing drawn. The HUD now hides only
-- while a centre moment is actually drawn: an item counts once its show() has returned (or its drawnProbe says so),
-- a hold (a reveal that draws itself) at once. Busy with nothing drawn hides the HUD for at most HIDE_CAP seconds.
local HIDE_CAP = 0.5
local drawnId: string? = nil -- the current item whose show() has returned
local busySince = 0
local returnedAt: number? = nil -- when the current item's show() returned
local everDrawn = false -- the current item's drawnProbe has said true at least once
local warnedId: string? = nil -- the item already warned about (once per item)

local function warnOnce(id: string, msg: string)
	if warnedId == id then
		return
	end
	warnedId = id
	warn("Present: '" .. id .. "' " .. msg)
end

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
	local now = os.clock()
	if not busy then
		busySince = 0
	elseif busySince == 0 then
		busySince = now
	end
	local cur = state.current
	local held = next(state.holds) ~= nil
	local drawn = false
	local external = false
	local hudSeconds: number? = nil
	local shownFor = 0
	if cur then
		local p: Item = cur.payload
		external = p.external == true
		hudSeconds = p.hudSeconds
		shownFor = now - (cur.shownAt or now)
		if p.drawnProbe then
			local ok, v = pcall(p.drawnProbe)
			drawn = ok and v == true
			if drawn then
				everDrawn = true
			end
		else
			drawn = drawnId == cur.id
		end
	end
	local hide, why = PresentQueue.hudHidden({
		busy = busy, held = held, drawn = drawn, external = external, busyFor = if busySince > 0 then now - busySince else 0,
		shownFor = shownFor, hudSeconds = hudSeconds, startCap = HIDE_CAP,
	})
	if why and cur then
		warnOnce(cur.id, string.format("kept the HUD hidden for %.0f s (no done() yet); HUD restored. Its show() drew nothing lasting or never reports done.", shownFor))
	end
	if hide == wasBusy then
		return
	end
	wasBusy = hide
	for _, fn in listeners do
		task.spawn(fn, hide)
	end
end

local function finish(id: string)
	-- the item has ended: it is no longer drawn (QA pass 10, v150: the debug read kept "onboard_PenIntro" as drawn
	-- after the queue had moved on)
	if drawnId == id then
		drawnId = nil
	end
	if state.current and state.current.id == id then
		returnedAt = nil
		everDrawn = false
	end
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
	notify() -- the hide cap and the drawn state move with time, not only with queue changes
	local cur = state.current
	if not item and cur then
		-- an item that never reports done must not hold the queue for ever
		local p: Item = cur.payload
		local probeNow = false
		if p.drawnProbe then
			local ok, v = pcall(p.drawnProbe)
			probeNow = ok and v == true
		end
		local returnedFor = if returnedAt then now - returnedAt else nil
		if PresentQueue.invisible(p.drawnProbe ~= nil, probeNow, everDrawn, returnedFor) then
			warnOnce(cur.id, "drew nothing (drawnProbe false) and was skipped")
			if p.hide then
				pcall(p.hide)
			end
			finish(cur.id)
		elseif now - (cur.shownAt or now) > (p.maxSeconds or PresentQueue.config.maxSeconds) then
			warnOnce(cur.id, "never reported done and was closed after " .. tostring(p.maxSeconds or PresentQueue.config.maxSeconds) .. " s")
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
		drawnId = nil
		returnedAt = nil
		everDrawn = false
		task.spawn(function()
			local ok, err = pcall(p.show, function()
				finish(id)
			end)
			if not ok then
				warn("Present: '" .. id .. "' failed to show: " .. tostring(err))
				finish(id)
			elseif state.current and state.current.id == id then
				drawnId = id
				returnedAt = os.clock()
				notify()
			end
		end)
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

-- pass 11 summary11: UnlockSummary installs this; it takes every item that carries summary tiles. It sits behind the
-- first-session budget (push, not enqueue), so items the tutorial held are released straight into one summary.
local collector: ((Item) -> boolean)? = nil
function Present.setCollector(fn: ((Item) -> boolean)?)
	collector = fn
end
function Present.hasCollector(): boolean
	return collector ~= nil
end

-- Returns "queued", "updated" (the same id was waiting: this one replaces it) or "showing".
local function push(item: Item): string
	if item.summary ~= nil and collector then
		local ok, taken = pcall(collector :: any, item)
		if ok and taken then
			return "queued"
		elseif not ok then
			warn("Present: summary collector failed for '" .. item.id .. "': " .. tostring(taken))
		end
	end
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

-- An item the budget held, now let through (FirstSession, as the tutorial ends): it skips the budget.
function Present.enqueueHeld(item: Item): string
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

-- Dev read (Studio, client DevHooks "present"): what owns the centre now, and whether the HUD is hidden for it.
function Present.devState(): { [string]: any }
	local holds = {}
	for name in state.holds do
		table.insert(holds, tostring(name))
	end
	local queued = {}
	for _, q in state.queue do
		table.insert(queued, q.id)
	end
	return {
		current = if state.current then state.current.id else nil, drawn = if state.current and state.current.id == drawnId then drawnId else nil, holds = holds, queued = queued,
		hudHidden = wasBusy, busyFor = if busySince > 0 then os.clock() - busySince else 0,
	}
end

-- tests (rbxmock has no scheduler): one pass of the loop
Present._step = function()
	step()
end

-- The HUD-hide signal (true only while a centre moment is drawn, or for HIDE_CAP while one is starting).
function Present.onBusyChanged(fn: (boolean) -> ())
	table.insert(listeners, fn)
end

-- While the probe is true (a panel is open) nothing new starts.
function Present.setBlockedProbe(fn: () -> boolean)
	blockedProbe = fn
end

return Present
