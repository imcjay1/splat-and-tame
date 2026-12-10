--!strict
-- Pure client state store: snapshot, ordered StatePatch application, dotted-path listeners and the
-- coin interpolation model. No Roblox globals and no requires, so Lune tests it directly.
-- ClientState.luau is the thin runtime wrapper (remotes, clock, events).
--
-- Patch format (Remotes.StatePatch): list of { path: {string}, value: any }. value == nil removes the key.
-- Numeric-looking path parts index arrays (e.g. {"pen", "3"}); setting nil on an array index removes it and
-- shifts the rest down. Whole-table replacement ({"pen"}) always works.

local StateStore = {}

export type Patch = { path: { string }, value: any }
export type Store = {
	state: any?,
	pending: { Patch },
	listeners: { { path: { string }, fn: (any) -> (), id: number } },
	nextId: number,
	desync: boolean,
	onApplied: ((Patch) -> ())?,
}

------------------------------------------------------------------------ path helpers
function StateStore.split(path: string): { string }
	local parts: { string } = {}
	for part in string.gmatch(path, "[^%.]+") do
		table.insert(parts, part)
	end
	return parts
end

function StateStore.join(parts: { string }): string
	return table.concat(parts, ".")
end

local function isArray(t: any): boolean
	if type(t) ~= "table" then
		return false
	end
	local n = #t
	if n > 0 then
		return true
	end
	return next(t) == nil
end

local function keyFor(container: any, part: string): any
	local num = tonumber(part)
	if num and num == math.floor(num) and num >= 1 and isArray(container) then
		return num
	end
	return part
end

function StateStore.get(root: any, parts: { string }): any
	local cur = root
	for _, part in parts do
		if type(cur) ~= "table" then
			return nil
		end
		cur = cur[keyFor(cur, part)]
	end
	return cur
end

-- Returns false if the parent path does not exist (a sign the client has desynced).
function StateStore.set(root: any, parts: { string }, value: any): boolean
	if #parts == 0 then
		return false
	end
	local cur = root
	for i = 1, #parts - 1 do
		if type(cur) ~= "table" then
			return false
		end
		local key = keyFor(cur, parts[i])
		local nxt = cur[key]
		if nxt == nil then
			if value == nil then
				return true -- removing something already absent
			end
			nxt = {}
			cur[key] = nxt
		end
		cur = nxt
	end
	if type(cur) ~= "table" then
		return false
	end
	local last = parts[#parts]
	local key = keyFor(cur, last)
	if value == nil and type(key) == "number" and isArray(cur) then
		if key <= #cur then
			table.remove(cur, key)
		end
	else
		cur[key] = value
	end
	return true
end

-- Two paths affect each other when one is a prefix of the other.
function StateStore.related(a: { string }, b: { string }): boolean
	for i = 1, math.min(#a, #b) do
		if a[i] ~= b[i] then
			return false
		end
	end
	return true
end

local function validPatch(p: any): boolean
	if type(p) ~= "table" or type(p.path) ~= "table" or #p.path == 0 then
		return false
	end
	for _, part in p.path do
		if type(part) ~= "string" then
			return false
		end
	end
	return true
end

------------------------------------------------------------------------ store
function StateStore.new(): Store
	return { state = nil, pending = {}, listeners = {}, nextId = 0, desync = false, onApplied = nil }
end

local function notify(store: Store, changedPath: { string })
	for _, l in table.clone(store.listeners) do
		if StateStore.related(l.path, changedPath) then
			local ok, err = pcall(l.fn, StateStore.get(store.state, l.path))
			if not ok then
				warn("StateStore: listener failed: " .. tostring(err))
			end
		end
	end
end

local function applyOne(store: Store, p: Patch)
	if not StateStore.set(store.state, p.path, p.value) then
		store.desync = true
		return
	end
	if store.onApplied then
		store.onApplied(p)
	end
	notify(store, p.path)
end

-- Patches that arrive before the first snapshot wait in `pending` and replay after it (they set absolute
-- values, so replaying one the snapshot already contains is harmless).
function StateStore.applyPatches(store: Store, patches: any)
	if type(patches) ~= "table" then
		return
	end
	for _, p in patches do
		if validPatch(p) then
			if store.state == nil then
				table.insert(store.pending, p)
			else
				applyOne(store, p)
			end
		end
	end
end

function StateStore.setSnapshot(store: Store, snapshot: any)
	store.state = snapshot
	store.desync = false
	local queued = store.pending
	store.pending = {}
	for _, p in queued do
		applyOne(store, p)
	end
	notify(store, {})
end

-- Local optimistic change (settings toggles). Same listeners fire.
function StateStore.setLocal(store: Store, path: string, value: any)
	if store.state == nil then
		return
	end
	applyOne(store, { path = StateStore.split(path), value = value })
end

-- Notify listeners about a path that was changed silently (CoinsSync writes coins without re-anchoring).
function StateStore.touch(store: Store, path: string)
	if store.state ~= nil then
		notify(store, StateStore.split(path))
	end
end

function StateStore.onChanged(store: Store, path: string, fn: (any) -> ()): () -> ()
	store.nextId += 1
	local id = store.nextId
	table.insert(store.listeners, { path = StateStore.split(path), fn = fn, id = id })
	return function()
		for i, l in store.listeners do
			if l.id == id then
				table.remove(store.listeners, i)
				break
			end
		end
	end
end

------------------------------------------------------------------------ coins model
-- Interpolates coins between the once-a-second CoinsSync messages. CoinsSync is unreliable, so a stale
-- (older serverTime) message is ignored; extrapolation stops after MAX_EXTRAPOLATE seconds so a dropped
-- run of syncs cannot run the counter away.
local MAX_EXTRAPOLATE = 2.5
local STALE_GUARD = 0.3

export type CoinsModel = {
	base: number,
	rate: number,
	at: number,
	lastServerTime: number,
	guardUntil: number, -- ignore syncs older than this server time (set by authoritative patches)
	ready: boolean,
}

function StateStore.newCoins(): CoinsModel
	return { base = 0, rate = 0, at = 0, lastServerTime = -math.huge, guardUntil = -math.huge, ready = false }
end

function StateStore.coinsSync(m: CoinsModel, coins: number, rate: number, serverTime: number, now: number): boolean
	if serverTime < m.lastServerTime or serverTime < m.guardUntil then
		return false
	end
	m.base, m.rate, m.at, m.lastServerTime, m.ready = coins, rate, now, serverTime, true
	return true
end

-- Authoritative value from a StatePatch (spend or grant). serverNow = Workspace:GetServerTimeNow() on receipt.
function StateStore.coinsSet(m: CoinsModel, coins: number, now: number, serverNow: number?)
	m.base, m.at, m.ready = coins, now, true
	if serverNow then
		m.guardUntil = serverNow - STALE_GUARD
	end
end

function StateStore.coinsRate(m: CoinsModel, rate: number, now: number)
	-- re-anchor so changing the rate does not jump the value
	m.base = StateStore.coinsNow(m, now)
	m.at = now
	m.rate = rate
end

function StateStore.coinsNow(m: CoinsModel, now: number): number
	local dt = math.clamp(now - m.at, 0, MAX_EXTRAPOLATE)
	return m.base + m.rate * dt
end

return StateStore
