--!strict
-- R4 Kaizen Games group perk and the one favourite prompt (docs/retention9.md). Roblox runtime; the rules are
-- Shared/Logic/Boosts.
--
-- Group: while Config.Boosts.group.groupId is 0 the perk is off and nothing here runs. Members get +luck for ever (the
-- "Group" bonus source in Data) and, once per account, a free pod (PlayerData.bonuses.groupPodClaimed). Checked on
-- join with Player:IsInGroup (Roblox caches it for the session), and again on the CheckGroup remote with
-- GroupService:GetGroupsAsync, which is not cached, so a player who joins the group mid-session gets it at once.
--
-- Favourite: the client shows AvatarEditorService:PromptSetFavorite once and reports it (BoostSeen "Favourite"); the
-- server only records that it was asked, so no device asks again. Nothing is granted for favouriting (Roblox rules).

local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local World = require(Contracts:WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local Logic = require(Shared:WaitForChild("Logic"):WaitForChild("Boosts")) :: any

local BoostBridge = require(script.Parent.BoostBridge)

local GroupPerkService = {}

local cfg = Config.Boosts.group
local ATTR = World.PlayerAttributes.GroupMember
local started = false
local member: { [Player]: boolean } = {}

local function inGroupCached(player: Player): boolean?
	local ok, res = pcall(function()
		return player:IsInGroup(cfg.groupId)
	end)
	return if ok then res == true else nil
end

local function inGroupFresh(player: Player): boolean?
	local ok, groups = pcall(function()
		return GroupService:GetGroupsAsync(player.UserId)
	end)
	if not ok or type(groups) ~= "table" then
		return nil
	end
	for _, g in groups do
		if type(g) == "table" and g.Id == cfg.groupId then
			return true
		end
	end
	return false
end

-- Applies membership: attribute, luck source, and the one-time pod. Returns whether the pod was granted now.
local function apply(player: Player, isMember: boolean, source: string): boolean
	member[player] = isMember
	player:SetAttribute(ATTR, isMember)
	BoostBridge.DataService.setBonusSource(player, "Group", 0, Logic.groupLuck(isMember, cfg))
	if not isMember then
		return false
	end
	local d = BoostBridge.DataService.get(player)
	local claimed = d ~= nil and d.bonuses ~= nil and d.bonuses.groupPodClaimed == true
	if not Logic.groupPodDue(isMember, claimed, cfg) then
		return false
	end
	local first = BoostBridge.mutate(player, { "bonuses" }, function(data: any)
		if data.bonuses.groupPodClaimed then
			return false
		end
		data.bonuses.groupPodClaimed = true
		return true
	end)
	if first ~= true then
		return false
	end
	BoostBridge.DataService.grantReward(player, { pod = cfg.pod }, "Group")
	Net.fire("Notify", player, "GroupPerk", { percent = math.floor(cfg.luck * 100 + 0.5) })
	BoostBridge.log(player, "GroupJoined", 1, { source })
	return true
end

local function onJoin(player: Player)
	if not BoostBridge.DataService.waitForData(player) or player.Parent == nil then
		return
	end
	local res = inGroupCached(player)
	if res == nil then
		task.wait(5)
		if player.Parent == nil then
			return
		end
		res = inGroupCached(player)
	end
	apply(player, res == true, "join")
end

local function checkGroup(player: Player): any
	if not Logic.groupEnabled(cfg) then
		return { ok = false, code = "Off" }
	end
	if not BoostBridge.DataService.get(player) then
		return { ok = false, code = "NotReady" }
	end
	local res = inGroupFresh(player)
	if res == nil then
		return { ok = false, code = "NotReady" }
	end
	local granted = apply(player, res, "check")
	return { ok = true, code = "Ok", data = { member = res, podGranted = granted } }
end

-- BoostSeen: a one-time client moment was shown. Only the first report counts; unknown keys are ignored.
local SEEN_FIELD: { [string]: string } = { Favourite = "favouriteAsked", FriendsTip = "friendsTipSeen" }
local function boostSeen(player: Player, key: string, accepted: boolean?)
	local field = SEEN_FIELD[key]
	if field == nil then
		return
	end
	local first = BoostBridge.mutate(player, { "bonuses" }, function(data: any)
		if data.bonuses[field] then
			return false
		end
		data.bonuses[field] = true
		return true
	end)
	if first == true and key == "Favourite" then
		BoostBridge.log(player, "FavouritePrompted", if accepted == true then 1 else 0, {})
	end
end

function GroupPerkService.start()
	if started then
		return
	end
	started = true
	Net.onInvoke("CheckGroup", checkGroup)
	Net.onEvent("BoostSeen", boostSeen)
	if not Logic.groupEnabled(cfg) then
		return -- TODO(Cameron): Config.Boosts.group.groupId; until then the perk is off
	end
	Players.PlayerAdded:Connect(function(p)
		task.spawn(onJoin, p)
	end)
	Players.PlayerRemoving:Connect(function(p)
		member[p] = nil
	end)
	for _, p in Players:GetPlayers() do
		task.spawn(onJoin, p)
	end
end

return GroupPerkService
