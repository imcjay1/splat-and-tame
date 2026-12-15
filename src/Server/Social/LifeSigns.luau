--!strict
-- Pass 10: life signs across servers. Notable moments here (a Rare-or-better tame, a rebirth, a Thunderhead stage
-- unlocked) are published over MessagingService; a server with three or fewer players shows what other servers sent
-- as one low-priority ticker line at most every Config.Alone.life.tickerGapSeconds.
-- Safety: the message carries a display name (from Players, never a user id) and a short word; the receiving server
-- builds the line from fixed templates (Logic/Alone.readSign), so no free text from another server is ever shown.
-- Off in Studio. A server only listens while it is small (so a busy server is not flooded). Roblox runtime; live check.

local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local Logic = require(Shared:WaitForChild("Logic"):WaitForChild("Alone")) :: any

local cfg = Config.Alone
local LifeSigns = {}

local started = false
local lastPublish = -math.huge
local lastTicker = -math.huge
local connection: RBXScriptConnection? = nil

local function publish(kind: string, player: Player, thing: string?)
	if not Logic.notable(kind, thing, cfg) then
		return
	end
	local now = os.clock()
	if not Logic.publishAllow(lastPublish, now, cfg) then
		return
	end
	local sign = Logic.makeSign(kind, player.DisplayName, thing)
	if not sign then
		return
	end
	lastPublish = now
	local payload: { [string]: string } = sign
	payload.j = game.JobId
	task.spawn(function()
		pcall(function()
			MessagingService:PublishAsync(cfg.life.topic, payload)
		end)
	end)
end

local function onMessage(message: any)
	local data = if type(message) == "table" then message.Data else nil
	if type(data) ~= "table" or data.j == game.JobId then
		return
	end
	local players = Players:GetPlayers()
	local now = os.clock()
	if not Logic.tickerAllow(lastTicker, now, #players, cfg) then
		return
	end
	local text = Logic.readSign(data, cfg)
	if not text then
		return
	end
	lastTicker = now
	for _, p in players do
		Net.fire("LifeSign", p, text)
	end
end

-- Listens only while the server is small (events: joins and leaves), so a busy server never reads the feed.
local function sync()
	local small = #Players:GetPlayers() <= cfg.life.maxPlayers
	if small and connection == nil then
		local ok, conn = pcall(function()
			return MessagingService:SubscribeAsync(cfg.life.topic, onMessage)
		end)
		if ok then
			connection = conn
		end
	elseif not small and connection ~= nil then
		pcall(function()
			(connection :: RBXScriptConnection):Disconnect()
		end)
		connection = nil
	end
end

function LifeSigns.start()
	if started or RunService:IsStudio() or game.PrivateServerId ~= "" then
		return
	end
	started = true
	Events.server:on(Events.Names.CreatureTamed, function(p: any)
		if type(p) == "table" and typeof(p.player) == "Instance" and type(p.result) == "table" then
			publish("Tame", p.player, p.result.rarity)
		end
	end)
	Events.server:on(Events.Names.Rebirth, function(p: any)
		if type(p) == "table" and typeof(p.player) == "Instance" then
			publish("Rebirth", p.player, nil)
		end
	end)
	Events.server:on(Events.Names.StageUnlocked, function(p: any)
		if type(p) == "table" and typeof(p.player) == "Instance" and type(p.stageId) == "string" then
			publish("Storm", p.player, string.match(p.stageId, "^(%a+)_%d+$"))
		end
	end)
	Players.PlayerAdded:Connect(function()
		task.spawn(sync)
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(sync)
	end)
	task.spawn(sync)
end

return LifeSigns
