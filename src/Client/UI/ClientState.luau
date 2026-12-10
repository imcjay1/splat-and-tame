--!strict
-- Services.ClientState (owner: Interface). The client's copy of PlayerData.ClientState.
--   get() / waitForReady() / coinsNow() / onChanged(path, fn)
-- Starts itself on first require: RequestSnapshot with retry, StatePatch applied in order, CoinsSync
-- interpolated. Pure logic is in StateStore.luau (Lune-tested). Also emits Events.client StateChanged.

local Workspace = game:GetService("Workspace")

local Deps = require(script.Parent.Deps)
local StateStore = require(script.Parent.StateStore)

local Net = Deps.Net
local Events = Deps.Events

local ClientState = {}

local store = StateStore.new()
local coins = StateStore.newCoins()
local readyEvent = Instance.new("BindableEvent")
local resyncing = false

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function emit(path: { string }, value: any)
	Events.client:emit(Events.Names.StateChanged, { path = path, value = value })
end

store.onApplied = function(p: StateStore.Patch)
	if p.path[1] == "coins" and #p.path == 1 and type(p.value) == "number" then
		StateStore.coinsSet(coins, p.value, os.clock(), serverNow())
	elseif p.path[1] == "incomePerSecond" and #p.path == 1 and type(p.value) == "number" then
		StateStore.coinsRate(coins, p.value, os.clock())
	end
	emit(p.path, p.value)
end

local function requestSnapshot(): any?
	local delay = 0.5
	for _ = 1, 60 do
		local r = Net.invoke("RequestSnapshot")
		if r.ok and type(r.data) == "table" then
			return r.data
		end
		task.wait(delay) -- NotReady while data loads, Busy on errors: back off and retry
		delay = math.min(delay * 1.5, 3)
	end
	return nil
end

local function applySnapshot(snapshot: any)
	local firstTime = store.state == nil
	StateStore.setSnapshot(store, snapshot)
	local now = os.clock()
	StateStore.coinsSet(coins, tonumber(snapshot.coins) or 0, now, nil)
	StateStore.coinsRate(coins, tonumber(snapshot.incomePerSecond) or 0, now)
	if firstTime then
		readyEvent:Fire()
	end
end

-- Ask for a fresh copy after a detected desync (a patch hit a missing parent). Debounced.
local function resync()
	if resyncing then
		return
	end
	resyncing = true
	task.spawn(function()
		task.wait(1)
		local snap = requestSnapshot()
		if snap then
			applySnapshot(snap)
		end
		resyncing = false
	end)
end

Net.onEvent("StatePatch", function(patches: any)
	StateStore.applyPatches(store, patches)
	if store.desync then
		resync()
	end
end)

Net.onEvent("CoinsSync", function(value: number, rate: number, serverTime: number)
	if store.state == nil or type(value) ~= "number" or type(rate) ~= "number" then
		return
	end
	if not StateStore.coinsSync(coins, value, rate, serverTime, os.clock()) then
		return
	end
	local s = store.state
	s.coins = value
	StateStore.touch(store, "coins")
	if s.incomePerSecond ~= rate then
		s.incomePerSecond = rate
		StateStore.touch(store, "incomePerSecond")
	end
end)

task.spawn(function()
	local snap = requestSnapshot()
	if snap then
		applySnapshot(snap)
	else
		warn("ClientState: no snapshot from the server")
	end
end)

------------------------------------------------------------------------ public API
function ClientState.get(): any?
	return store.state
end

function ClientState.waitForReady(): any
	if store.state == nil then
		readyEvent.Event:Wait()
	end
	return store.state
end

function ClientState.isReady(): boolean
	return store.state ~= nil
end

function ClientState.coinsNow(): number
	return StateStore.coinsNow(coins, os.clock())
end

-- path like "upgrades.FireRate". Fires on any change at, above or below that path. Returns a disconnect.
function ClientState.onChanged(path: string, fn: (any) -> ()): () -> ()
	return StateStore.onChanged(store, path, fn)
end

-- Optimistic local change (settings toggles); the server's next patch overwrites it.
function ClientState.setLocal(path: string, value: any)
	StateStore.setLocal(store, path, value)
end

function ClientState.serverNow(): number
	return serverNow()
end

function ClientState.resync()
	resync()
end

return ClientState
