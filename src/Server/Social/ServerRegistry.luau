--!strict
-- Pass 10: which servers of this place are busy enough to be worth joining. Each public server writes its own player
-- count into a MemoryStore sorted map (jobId -> count, sort key = count) every Config.Alone.registry.refreshSeconds
-- with a TTL, so a closed or crashed server drops out by itself. Every call is wrapped in pcall; the whole thing is
-- silently off in Studio and in private or reserved servers. MemoryStore does not work fully in Studio: live check.

local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local cfg = Config.Alone.registry

local ServerRegistry = {}

local map: any = nil
local started = false

-- Registry traffic is only for public servers running for real.
function ServerRegistry.enabled(): boolean
	return not RunService:IsStudio() and game.PrivateServerId == "" and game.JobId ~= ""
end

local function getMap(): any
	if map == nil then
		local ok, res = pcall(function()
			return MemoryStoreService:GetSortedMap(cfg.mapName)
		end)
		if ok then
			map = res
		end
	end
	return map
end

local function write()
	local m = getMap()
	if m == nil then
		return
	end
	local n = #Players:GetPlayers()
	if n < 1 then
		return
	end
	pcall(function()
		m:SetAsync(game.JobId, n, cfg.ttlSeconds, n)
	end)
end

local function remove()
	local m = getMap()
	if m ~= nil then
		pcall(function()
			m:RemoveAsync(game.JobId)
		end)
	end
end

-- Other servers' counts, fullest first: { { id, count } }. Empty on any failure.
function ServerRegistry.list(): { { id: string, count: number } }
	local out: { { id: string, count: number } } = {}
	local m = getMap()
	if m == nil then
		return out
	end
	local ok, items = pcall(function()
		return m:GetRangeAsync(Enum.SortDirection.Descending, cfg.readLimit)
	end)
	if not ok or type(items) ~= "table" then
		return out
	end
	for _, it in items do
		if type(it.key) == "string" and type(it.value) == "number" then
			table.insert(out, { id = it.key, count = it.value })
		end
	end
	return out
end

function ServerRegistry.start()
	if started or not ServerRegistry.enabled() then
		return
	end
	started = true
	task.spawn(function()
		while true do
			write()
			task.wait(cfg.refreshSeconds)
		end
	end)
	game:BindToClose(remove)
end

return ServerRegistry
