--!strict
-- Invite reward: when a friend joins through an invite, both players get the existing Invite income multiplier for
-- Economy.inviteDoubleSeconds (DataService.addBoost "Invite"). Roblox runtime; every rule that decides lives in
-- InviteLogic (Lune-tested): see its header for why this cannot be farmed.
--
-- The client's "Invite friends" button calls SocialService:PromptGameInvite with LaunchData "inv:<userId>"; Roblox also
-- sets ReferredByPlayerId in the joiner's join data. Nothing here trusts the client: both are only claims that the
-- checks below must confirm (friends, account age, first session, inviter in the server, one-time atomic claims).

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Contracts = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any

local DataService = require(script.Parent.Parent:WaitForChild("Data"):WaitForChild("DataService"))
local Logic = require(script.Parent.InviteLogic)

local InviteService = {}

local STORE_NAME = "SplatInvites_v1"
local started = false
local store: DataStore? = nil

local function getStore(): DataStore?
	if store then
		return store
	end
	local ok, res = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = res :: DataStore
	end
	return store
end

-- UpdateAsync with a retry. fn gets the old value and returns the new one (nil keeps it unchanged).
local function update(key: string, fn: (any) -> any): (boolean, any)
	local s = getStore()
	if not s then
		return false, "NoStore"
	end
	local last: any = "unknown"
	for attempt = 1, 3 do
		local ok, res = pcall(function()
			return s:UpdateAsync(key, fn)
		end)
		if ok then
			return true, res
		end
		last = res
		if attempt < 3 then
			task.wait(2 ^ attempt)
		end
	end
	return false, last
end

local function remaining(data: any): number
	local untilT = data and data.boosts and data.boosts.inviteUntil or 0
	return math.max(0, untilT - os.time())
end

-- Joiner's one-time claim. Returns true when this call made it.
local function claimJoiner(joinerId: number, inviterId: number): boolean
	local won = false
	local ok = update("j_" .. joinerId, function(old: any)
		if old ~= nil then
			won = false
			return nil -- already claimed: leave it alone
		end
		won = true
		return { by = inviterId, at = os.time() }
	end)
	return ok and won
end

-- Gives the joiner's claim back when the inviter turned out to be capped. RemoveAsync, because an UpdateAsync that
-- returns nil only cancels the write.
local function releaseJoiner(joinerId: number)
	local s = getStore()
	if s then
		pcall(function()
			s:RemoveAsync("j_" .. joinerId)
		end)
	end
end

local function handle(joiner: Player)
	local joinerData = DataService.waitForData(joiner)
	if not joinerData or joiner.Parent == nil then
		return
	end
	local okJoin, joinData = pcall(function()
		return joiner:GetJoinData()
	end)
	if not okJoin then
		return
	end
	local inviterId, source = Logic.claimedInviter(joinData)
	if not inviterId or not source then
		return
	end
	local inviter = Players:GetPlayerByUserId(inviterId)
	local friends = false
	if inviter then
		local okF, res = pcall(function()
			return inviter:IsFriendsWith(joiner.UserId)
		end)
		friends = okF and res == true
	end
	local ok, reason = Logic.check({
		inviterId = inviterId, joinerId = joiner.UserId, source = source, inviterInServer = inviter ~= nil,
		areFriends = friends, joinerAgeDays = joiner.AccountAge, joinerSessions = (joinerData.stats and joinerData.stats.sessions) or 99,
	})
	if not ok or not inviter then
		return -- quiet: a normal join, or a claim that did not hold up
	end
	local inviterData = DataService.waitForData(inviter)
	if not inviterData then
		return
	end

	local base = Config.Economy.inviteDoubleSeconds
	local forInviter = Logic.grantSeconds(base, remaining(inviterData))
	local forJoiner = Logic.grantSeconds(base, remaining(joinerData))
	if forInviter <= 0 then
		return -- already near the stack cap: do not burn a claim for nothing
	end

	if not claimJoiner(joiner.UserId, inviterId) then
		return
	end
	local day = os.time() // 86400
	local granted = false
	local stored = update("i_" .. inviterId, function(old: any)
		local rec, claimed = Logic.claim(old, joiner.UserId, day)
		granted = claimed
		return if claimed then rec else nil
	end)
	if not stored or not granted then
		releaseJoiner(joiner.UserId) -- the inviter is capped: the joiner's claim stays free for someone else
		return
	end

	DataService.addBoost(inviter, "Invite", forInviter)
	Net.fire("Notify", inviter, "InviteFriendJoined", { friend = joiner.DisplayName })
	if forJoiner > 0 and joiner.Parent ~= nil then
		DataService.addBoost(joiner, "Invite", forJoiner)
		Net.fire("Notify", joiner, "InviteWelcome", { friend = inviter.DisplayName })
	end
end

function InviteService.start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(function(p)
		task.spawn(function()
			local ok, err = pcall(handle, p)
			if not ok then
				warn("Social: invite check failed: " .. tostring(err))
			end
		end)
	end)
	for _, p in Players:GetPlayers() do
		task.spawn(function()
			pcall(handle, p)
		end)
	end
end

return InviteService
