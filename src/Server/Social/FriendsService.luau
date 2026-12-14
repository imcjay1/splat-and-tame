--!strict
-- R2 Friends Together (docs/retention9.md): +coins and +luck per Roblox friend in the same server, capped
-- (Config.Boosts.friends). Every pair is checked once with Player:IsFriendsWith when the second of the two joins
-- (8-player servers: at most 28 checks a server), cached for the session, retried once after a failure. The count
-- goes to the FriendsHere attribute (the HUD chip) and to Data as the "Friends" bonus source (income and luck).
-- Roblox runtime; the maths is Shared/Logic/Boosts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local World = require(Contracts:WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local Logic = require(Shared:WaitForChild("Logic"):WaitForChild("Boosts")) :: any

local BoostBridge = require(script.Parent.BoostBridge)

local FriendsService = {}

local cfg = Config.Boosts.friends
local ATTR = World.PlayerAttributes.FriendsHere
local LOG_EVERY = 60

local pairs_: { [string]: boolean } = {} -- pairKey -> friends (only checked pairs are present)
local counts: { [Player]: number } = {}
local loggedAt: { [Player]: number } = {}
local started = false

local function check(a: Player, b: Player): boolean?
	local ok, res = pcall(function()
		return a:IsFriendsWith(b.UserId)
	end)
	if ok then
		return res == true
	end
	return nil
end

local function isPair(a: number, b: number): boolean
	return pairs_[Logic.pairKey(a, b)] == true
end

-- Recounts everyone and pushes the changes. `joined` (optional) is the player whose arrival caused this.
local function recount(joined: Player?)
	-- only players whose data has loaded (counts set in onJoin) and who are not leaving (counts cleared)
	local list: { Player } = {}
	local ids: { number } = {}
	for _, p in Players:GetPlayers() do
		if counts[p] ~= nil and p.Parent ~= nil then
			table.insert(list, p)
			table.insert(ids, p.UserId)
		end
	end
	local byId = Logic.friendCounts(ids, isPair)
	for _, p in list do
		local raw = byId[p.UserId] or 0
		local coins, luck, n = Logic.friendsBonus(raw, cfg)
		local before = counts[p] or 0
		if n ~= before then
			counts[p] = n
			p:SetAttribute(ATTR, n)
			BoostBridge.DataService.setBonusSource(p, "Friends", coins, luck)
			if n > before and joined ~= nil and joined ~= p and isPair(p.UserId, joined.UserId) then
				Net.fire("Notify", p, "FriendsBonusUp", { friend = joined.DisplayName, percent = math.floor(coins * 100 + 0.5) })
			end
			local now = os.clock()
			if n > 0 and now - (loggedAt[p] or -math.huge) >= LOG_EVERY then
				loggedAt[p] = now
				BoostBridge.log(p, "FriendsBonusActive", n, {})
			end
		end
	end
end

local function onJoin(player: Player)
	if not BoostBridge.DataService.waitForData(player) or player.Parent == nil then
		return
	end
	counts[player] = 0
	player:SetAttribute(ATTR, 0)
	local failed: { Player } = {}
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local key = Logic.pairKey(player.UserId, other.UserId)
			if pairs_[key] == nil then
				local res = check(player, other)
				if res == nil then
					table.insert(failed, other)
				else
					pairs_[key] = res
				end
			end
		end
	end
	recount(player)
	if #failed > 0 then
		task.delay(cfg.retrySeconds, function()
			if player.Parent == nil then
				return
			end
			for _, other in failed do
				if other.Parent ~= nil then
					local res = check(player, other)
					pairs_[Logic.pairKey(player.UserId, other.UserId)] = res == true -- a second failure counts as not friends
				end
			end
			recount(player)
		end)
	end
end

function FriendsService.start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(function(p)
		task.spawn(onJoin, p)
	end)
	Players.PlayerRemoving:Connect(function(p)
		counts[p] = nil
		loggedAt[p] = nil
		for key in pairs_ do
			local a, b = string.match(key, "^(%d+):(%d+)$")
			if tonumber(a) == p.UserId or tonumber(b) == p.UserId then
				pairs_[key] = nil
			end
		end
		task.defer(recount, nil)
	end)
	for _, p in Players:GetPlayers() do
		task.spawn(onJoin, p)
	end
end

-- Studio test hook: friends counted for a player right now.
function FriendsService.countFor(player: Player): number
	return counts[player] or 0
end

return FriendsService
