--!strict
-- Runtime wrapper over Remotes.luau. The ONLY way any role sends or receives a remote.
-- Server handlers get validated arguments and per-player rate limits for free.
--
-- Server:
--   Net.onEvent("FireShot", function(player, origin, direction, targetUid, clientTime) end)
--   Net.onInvoke("BuyUpgrade", function(player, upgradeId) return { ok = true, code = "Ok", data = {...} } end)
--   Net.fire("TameResult", player, result)      Net.fireAll("Announcement", kind, data)
--   Net.fireAllExcept("ShotFx", player, ...)
-- Client:
--   Net.onEvent("StatePatch", function(patches) end)
--   Net.send("FireShot", origin, direction, targetUid, clientTime)
--   local result = Net.invoke("BuyUpgrade", "FireRate")  -- always an ActionResult, never throws

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(script.Parent.Remotes)
local RateLimit = require(script.Parent.RateLimit)
local Validate = require(script.Parent.Validate)

local IS_SERVER = RunService:IsServer()
local FOLDER_NAME = "Remotes"

local Net = {}

local folder: Folder
local instances: { [string]: Instance } = {}
local limiters: { [string]: any } = {}
local handled: { [string]: boolean } = {}

local CLASS = { Event = "RemoteEvent", Unreliable = "UnreliableRemoteEvent", Function = "RemoteFunction" }

-- Typed as any so method calls on the three remote classes type-check without casts.
local function inst(name: string): any
	return instances[name]
end

local function spec(name: string)
	local s = Remotes[name]
	assert(s, "Net: unknown remote '" .. name .. "' (add it to Contracts/Remotes via the orchestrator)")
	return s
end

local function init()
	if folder then
		return
	end
	if IS_SERVER then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		for name, s in Remotes do
			local inst = Instance.new(CLASS[s.kind])
			inst.Name = name
			inst.Parent = folder
			instances[name] = inst
			if s.limit then
				limiters[name] = RateLimit.new(s.limit.perSecond, s.limit.burst)
			end
		end
		folder.Parent = ReplicatedStorage
		Players.PlayerRemoving:Connect(function(player)
			for _, lim in limiters do
				lim:forget(player)
			end
		end)
	else
		folder = ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
		for name in Remotes do
			instances[name] = folder:WaitForChild(name)
		end
	end
end

local function guard(name: string, player: Player, ...): (boolean, string?)
	local s = Remotes[name]
	local lim = limiters[name]
	if lim and not lim:take(player, os.clock()) then
		return false, "RateLimited"
	end
	local ok, bad = Validate.args(s.args, { ... }, select("#", ...))
	if not ok then
		warn(string.format("Net: %s from %s rejected, bad arg %s", name, player.Name, tostring(bad)))
		return false, "Invalid"
	end
	return true, nil
end

function Net.onEvent(name: string, handler: (...any) -> ())
	init()
	local s = spec(name)
	assert(s.kind ~= "Function", "Net.onEvent used on Function remote " .. name)
	if IS_SERVER then
		assert(s.dir == "C2S", "Net.onEvent on server needs a C2S remote: " .. name)
		assert(not handled[name], "Net: " .. name .. " already has a server handler")
		handled[name] = true
		inst(name).OnServerEvent:Connect(function(player: Player, ...)
			if guard(name, player, ...) then
				handler(player, ...)
			end
		end)
	else
		assert(s.dir == "S2C", "Net.onEvent on client needs an S2C remote: " .. name)
		inst(name).OnClientEvent:Connect(handler)
	end
end

function Net.onInvoke(name: string, handler: (Player, ...any) -> any)
	init()
	assert(IS_SERVER, "Net.onInvoke is server only")
	local s = spec(name)
	assert(s.kind == "Function" and s.dir == "C2S", "Net.onInvoke needs a C2S Function: " .. name)
	assert(not handled[name], "Net: " .. name .. " already has a server handler")
	handled[name] = true
	inst(name).OnServerInvoke = function(player: Player, ...)
		local ok, code = guard(name, player, ...)
		if not ok then
			return { ok = false, code = code }
		end
		local success, result = pcall(handler, player, ...)
		if not success then
			warn("Net: handler error in " .. name .. ": " .. tostring(result))
			return { ok = false, code = "Busy" }
		end
		return result
	end
end

-- Server -> one client
function Net.fire(name: string, player: Player, ...)
	init()
	assert(IS_SERVER and spec(name).dir == "S2C", "Net.fire needs an S2C remote on the server: " .. name)
	inst(name):FireClient(player, ...)
end

function Net.fireAll(name: string, ...)
	init()
	assert(IS_SERVER and spec(name).dir == "S2C", "Net.fireAll needs an S2C remote on the server: " .. name)
	inst(name):FireAllClients(...)
end

function Net.fireAllExcept(name: string, except: Player, ...)
	init()
	assert(IS_SERVER and spec(name).dir == "S2C", "Net.fireAllExcept needs an S2C remote: " .. name)
	for _, p in Players:GetPlayers() do
		if p ~= except then
			inst(name):FireClient(p, ...)
		end
	end
end

-- Client -> server
function Net.send(name: string, ...)
	init()
	local s = spec(name)
	assert(not IS_SERVER and s.dir == "C2S" and s.kind ~= "Function", "Net.send needs a C2S Event on the client: " .. name)
	inst(name):FireServer(...)
end

function Net.invoke(name: string, ...): any
	init()
	local s = spec(name)
	assert(not IS_SERVER and s.kind == "Function", "Net.invoke needs a Function on the client: " .. name)
	local args = table.pack(...)
	local ok, result = pcall(function()
		return inst(name):InvokeServer(table.unpack(args, 1, args.n))
	end)
	if not ok or type(result) ~= "table" then
		return { ok = false, code = "Busy" }
	end
	return result
end

return Net
