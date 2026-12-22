--!strict
-- Paint Storm and Coin Rush for the whole server (docs/robux12.md B4). The minutes are banked in the buyer's save by the
-- receipt; this takes them and runs them, thanks the buyer by name, and hands unused minutes back when the server closes.
-- Time rules: ServerBoostLogic (pure, tested). Effects: DataService.setPaintStorm and setStoreCoins.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net"))
local Events = require(Contracts:WaitForChild("Events"))
local Config = require(Shared:WaitForChild("Config")) :: any
local Logic = require(script.Parent.ServerBoostLogic)

local ServerBoosts = {}

local Cfg = Config.Store.serverBoost
local KINDS = { "PaintStorm", "CoinRush" }
local boosts: { [string]: Logic.Boost } = { PaintStorm = Logic.new(), CoinRush = Logic.new() }
local freeCoinsUntil = 0 -- the free Coin Rush event, when one is running
local ds: any = nil
local on: { [string]: boolean } = {}

local function send(kind: string, to: Player?, fresh: boolean)
	local b = boosts[kind]
	if to ~= nil then
		Net.fire("ServerBoost", to, kind, b.endsAt, Logic.buyer(b), fresh)
	else
		Net.fireAll("ServerBoost", kind, b.endsAt, Logic.buyer(b), fresh)
	end
end

-- Switches the effects to match the clock. Cheap: sets only what changed.
local function apply()
	local now = os.time()
	for _, kind in KINDS do
		local running = Logic.remaining(boosts[kind], now) > 0
		if on[kind] ~= running then
			on[kind] = running
			if kind == "PaintStorm" then
				ds.setPaintStorm(running)
			else
				ds.setStoreCoins(if running then Cfg.coinMultiplier else 1)
			end
			if not running then
				send(kind, nil, false)
			end
		end
	end
end

-- Whole minutes of this boost that would still run on this server.
function ServerBoosts.room(kind: string): number
	local b = boosts[kind]
	return if b then Logic.room(b, os.time(), Cfg.maxMinutes) else 0
end

-- Runs what the player has banked, as much as fits. Returns the minutes started (0: all of it stays saved).
function ServerBoosts.use(player: Player, kind: string): number
	local b = boosts[kind]
	if b == nil then
		return 0
	end
	local now = os.time()
	local minutes = ds.act(player, function(s: any)
		return ds.engine.storeTakeToken(s, kind, Logic.room(b, now, Cfg.maxMinutes))
	end)
	if type(minutes) ~= "number" or minutes <= 0 then
		return 0
	end
	Logic.add(b, now, minutes, player.UserId, player.DisplayName, if kind == "CoinRush" then freeCoinsUntil else nil)
	apply()
	send(kind, nil, true)
	return minutes
end

-- The server is closing: minutes that never ran go back to buyers who are still here.
local function handBack()
	local now = os.time()
	for _, kind in KINDS do
		local b = boosts[kind]
		for userId, minutes in Logic.unused(b, now) do
			local player = Players:GetPlayerByUserId(userId)
			if player ~= nil and ds.get(player) ~= nil then
				ds.act(player, function(s: any)
					ds.engine.storeAddToken(s, kind, minutes)
				end)
			end
		end
		boosts[kind] = Logic.new()
	end
end

function ServerBoosts.start(dataService: any)
	ds = dataService
	ds.addBeforeClose(handBack)
	-- The last player leaving closes the server too; their profile is saved right after this event.
	Events.server:on(Events.Names.PlayerDataReleasing, function(p: any)
		local others = 0
		for _, other in Players:GetPlayers() do
			if other ~= p.player then
				others += 1
			end
		end
		if others == 0 then
			local now = os.time()
			for _, kind in KINDS do
				local minutes = Logic.unused(boosts[kind], now)[p.player.UserId]
				if minutes ~= nil then
					-- the session is already closing, so the save is written to directly
					local tokens = p.data.store.tokens
					tokens[kind] = (tokens[kind] or 0) + minutes
				end
				boosts[kind] = Logic.new()
			end
			apply()
		end
	end)
	Events.server:on(Events.Names.ServerEventChanged, function(p: any)
		local now = os.time()
		if type(p.coins) == "number" and p.coins > 1 and p.endsAt > now then
			if freeCoinsUntil <= now then
				Logic.overlap(boosts.CoinRush, now, p.endsAt)
				if Logic.remaining(boosts.CoinRush, now) > 0 then
					send("CoinRush", nil, false)
				end
			end
			freeCoinsUntil = p.endsAt
		else
			freeCoinsUntil = 0
		end
	end)
	Players.PlayerAdded:Connect(function(player)
		task.delay(3, function()
			for _, kind in KINDS do
				if player.Parent ~= nil and Logic.remaining(boosts[kind], os.time()) > 0 then
					send(kind, player, false)
				end
			end
		end)
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			local ok, err = pcall(apply)
			if not ok then
				warn("Commerce: server boosts: " .. tostring(err))
			end
		end
	end)
end

return ServerBoosts
