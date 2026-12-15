--!strict
-- Pass 10: the busier-server offer. A player who has been the only one in the server for Config.Alone.offer.aloneSeconds
-- (and is not mid-tame, mid-cinematic or in the first three minutes of their first session) is offered one small card:
-- "Join a busier island?" with Join and Stay. Join flushes the save and teleports to a registry server with 3 to 7
-- players. All rules are in Shared/Logic/Alone (Lune-tested). Everything that talks to Roblox services is pcall'd, and
-- the registry and teleport are silently off in Studio. Roblox runtime; needs a live (published-server) check.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any
local World = require(Contracts:WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local Logic = require(Shared:WaitForChild("Logic"):WaitForChild("Alone")) :: any

local AloneState = require(script.Parent.AloneState)
local ServerRegistry = require(script.Parent.ServerRegistry)
local LifeSigns = require(script.Parent.LifeSigns)
local Bridge = require(script.Parent.BoostBridge)

local cfg = Config.Alone
local AloneService = {}

local CHECK_EVERY = 5 -- seconds between eligibility checks (server loop, no per-frame work)
local NO_SERVER_BACKOFF = 60 -- no busier server found: look again after this long (the cooldown is not spent)

local started = false
local joinedAt: { [Player]: number } = {}
local lastActive: { [Player]: number } = {} -- last shot or tame
local pending: { [Player]: number } = {} -- offer sent at os.clock()
local teleporting: { [Player]: boolean } = {}
local retryAt: { [Player]: number } = {}

local function log(player: Player, name: string, value: number)
	Bridge.log(player, name, value, { tostring(math.floor(AloneState.secondsAlone(player))) })
end

local function bonuses(player: Player): any?
	local d = Bridge.DataService.get(player)
	return if type(d) == "table" then d.bonuses else nil
end

local function check(player: Player, now: number)
	if not ServerRegistry.enabled() or teleporting[player] or (retryAt[player] or 0) > now then
		return
	end
	local b = bonuses(player)
	local data = Bridge.DataService.get(player)
	if not b or not data or AloneState.count() ~= 1 then
		return
	end
	local offerAt: number = b.busierOfferAt or 0
	local state = {
		players = AloneState.count(),
		aloneFor = AloneState.aloneFor(player),
		sinceActivity = now - (lastActive[player] or 0),
		sessionAge = now - (joinedAt[player] or now),
		firstSession = (data.stats and data.stats.sessions or 99) <= 1,
		stays = b.busierStays or 0,
		sinceLastOffer = if offerAt <= 0 then math.huge else math.max(0, os.time() - offerAt),
		pending = pending[player] ~= nil,
		teleporting = teleporting[player],
	}
	if not (Logic.eligible(state, cfg)) then
		return
	end
	local pick = Logic.pickServer(ServerRegistry.list(), game.JobId, World.MaxPlayers, cfg, math.random())
	if not pick then
		retryAt[player] = now + NO_SERVER_BACKOFF
		return
	end
	if AloneState.count() ~= 1 or player.Parent == nil then
		return
	end
	pending[player] = now
	Bridge.mutate(player, { "bonuses" }, function(data2: any)
		data2.bonuses.busierOfferAt = os.time()
	end)
	Net.fire("BusierOffer", player, pick.count)
	log(player, "BusierOfferShown", pick.count)
end

local function flush(player: Player): boolean
	for _ = 1, 3 do
		local ok, saved = pcall(Bridge.DataService.saveNow, player)
		if ok and saved == true then
			return true
		end
		task.wait(1.5) -- the save gate may have deferred it: the trailing save lands in a moment
	end
	return false
end

local function join(player: Player)
	local pick = Logic.pickServer(ServerRegistry.list(), game.JobId, World.MaxPlayers, cfg, math.random())
	if not pick or player.Parent == nil then
		return -- the busier server went away: the player simply stays, nothing lost
	end
	if not flush(player) then
		return
	end
	teleporting[player] = true
	log(player, "BusierOfferJoin", pick.count)
	local ok = pcall(function()
		TeleportService:TeleportToPlaceInstance(game.PlaceId, pick.id, player)
	end)
	if not ok then
		teleporting[player] = nil
	else
		task.delay(15, function()
			teleporting[player] = nil -- a teleport that failed quietly: allow the player to be asked again after the cooldown
		end)
	end
end

local function onReply(player: Player, choice: any)
	if pending[player] == nil or type(choice) ~= "string" then
		return
	end
	pending[player] = nil
	if choice == "Join" then
		task.spawn(join, player)
	elseif choice == "Stay" then
		local stays = Bridge.mutate(player, { "bonuses" }, function(data: any)
			data.bonuses.busierStays = Logic.afterAnswer(data.bonuses.busierStays or 0, "Stay")
			return data.bonuses.busierStays
		end)
		log(player, "BusierOfferStay", if type(stays) == "number" then stays else 1)
	end -- "Gone" and anything else: the card left by itself, nothing counts
end

function AloneService.start()
	if started then
		return
	end
	started = true
	AloneState.start()
	ServerRegistry.start()
	LifeSigns.start()
	local function onPlayer(p: Player)
		joinedAt[p] = os.clock()
		lastActive[p] = os.clock()
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerRemoving:Connect(function(p: Player)
		joinedAt[p], lastActive[p], pending[p], teleporting[p], retryAt[p] = nil, nil, nil, nil, nil
	end)
	local function active(p: any)
		if type(p) == "table" and typeof(p.player) == "Instance" then
			lastActive[p.player] = os.clock()
		end
	end
	Events.server:on(Events.Names.ShotFired, active)
	Events.server:on(Events.Names.CreatureTamed, active)
	Net.onEvent("BusierReply", onReply)
	TeleportService.TeleportInitFailed:Connect(function(p: Player)
		teleporting[p] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(CHECK_EVERY)
			if AloneState.count() == 1 and ServerRegistry.enabled() then
				for _, p in Players:GetPlayers() do
					pcall(check, p, os.clock())
				end
			end
		end
	end)
end

return AloneService
