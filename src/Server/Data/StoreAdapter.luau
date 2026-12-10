--!strict
-- The only module that touches DataStoreService. In Studio without API access it falls back to an
-- in-memory store (and warns once) so Test 1 can run offline. In a live server a missing DataStore
-- is never papered over: update() simply fails and DataService kicks rather than play unsaved.

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local MemoryStore = require(script.Parent.MemoryStore)

local StoreAdapter = {}

local store: DataStore? = nil
local memory: MemoryStore.Store? = nil
local started = false

local function useMemory(reason: string)
	if memory == nil then
		memory = MemoryStore.new()
		warn("==============================================================================")
		warn("StoreAdapter: IN-MEMORY STORE IN USE. Progress will NOT persist after this session.")
		warn("Reason: " .. reason)
		warn("Fix: Game Settings > Security > Enable Studio Access to API Services, and publish the place.")
		warn("==============================================================================")
	end
end

function StoreAdapter.start(name: string)
	if started then
		return
	end
	started = true
	local ok, ds = pcall(function()
		return DataStoreService:GetDataStore(name)
	end)
	if not ok then
		if RunService:IsStudio() then
			useMemory("GetDataStore failed: " .. tostring(ds))
		end
		return
	end
	store = ds :: DataStore
	if RunService:IsStudio() then
		-- Probe once: Studio without "Enable Studio Access to API Services" errors on the first call.
		local probeOk, probeErr = pcall(function()
			return (store :: DataStore):GetAsync("__probe")
		end)
		if not probeOk then
			store = nil
			useMemory(tostring(probeErr))
		end
	end
end

function StoreAdapter.isMemory(): boolean
	return memory ~= nil
end

-- Same contract as UpdateAsync: transform(old) returns the new value or nil to cancel.
-- Returns (true, nil) or (false, errorMessage). Never throws.
function StoreAdapter.update(key: string, transform: (any) -> any): (boolean, any)
	local mem = memory
	if mem ~= nil then
		local ok, err = pcall(function()
			mem:update(key, transform)
		end)
		return ok, if ok then nil else err
	end
	if store == nil then
		return false, "no DataStore available"
	end
	local ds = store :: DataStore
	local ok, err = pcall(function()
		ds:UpdateAsync(key, transform)
	end)
	return ok, if ok then nil else err
end

return StoreAdapter
