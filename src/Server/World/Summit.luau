--!strict
-- Summit badge. Each island's last stage has a Summit part (tag World.Tags.Summit, else a part named
-- "Summit" under Workspace.Islands, attributes StageId and Badge). A player standing on it earns that
-- island's badge once, through the same BadgeService.AwardBadge call DataService.markStageVisited uses for
-- firstEntry Badge rewards. Position polling, not Touched, because BuildStages leaves CanTouch off.
-- Roblox runtime. Studio cannot award real badges: the outcome is always logged, and robloxId 0 skips.

local BadgeService = game:GetService("BadgeService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World"))
local Config = require(Shared:WaitForChild("Config")) :: any

local SummitLogic = require(script.Parent.SummitLogic)
local DataBridge = require(script.Parent.DataBridge)

local Summit = {}

local POLL_SECONDS = 0.5
local awarded: { [number]: { [string]: boolean } } = {}
local started = false

local deps: SummitLogic.Deps = {
	badgeById = Config.BadgeById,
	hasBadge = function(userId, robloxId)
		local ok, has = pcall(BadgeService.UserHasBadgeAsync, BadgeService, userId, robloxId)
		return ok and has == true
	end,
	awardBadge = function(userId, robloxId)
		local ok, err = pcall(BadgeService.AwardBadge, BadgeService, userId, robloxId)
		if not ok then
			warn("World: summit badge not awarded: " .. tostring(err))
		end
		return ok
	end,
	log = function(message)
		print(message)
	end,
}
-- Tests and Studio can swap the Roblox side without touching BadgeService.
function Summit.setDeps(d: SummitLogic.Deps)
	deps = d
end

local function summitParts(): { BasePart }
	local out: { BasePart } = {}
	local seen: { [Instance]: boolean } = {}
	for _, inst in CollectionService:GetTagged(World.Tags.Summit) do
		if inst:IsA("BasePart") then
			seen[inst] = true
			table.insert(out, inst)
		end
	end
	local islands = Workspace:FindFirstChild(World.Folders.Islands)
	if islands then
		for _, d in islands:GetDescendants() do
			if d.Name == World.Tags.Summit and d:IsA("BasePart") and not seen[d] then
				table.insert(out, d)
			end
		end
	end
	return out
end

local function stageOf(part: BasePart): string?
	local id = part:GetAttribute(World.StageAttributes.StageId)
	return if type(id) == "string" then id else nil
end

local function check(summits: { BasePart })
	for _, player in Players:GetPlayers() do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			for _, part in summits do
				local p, s, r = part.Position, part.Size, root.Position
				if SummitLogic.reached(p.X, p.Y, p.Z, s.X, s.Z, r.X, r.Y, r.Z) then
					local stageId = stageOf(part)
					local key = SummitLogic.badgeKey(part:GetAttribute("Badge"), if stageId then Config.StageById[stageId] else nil)
					local data = DataBridge.get(player)
					-- a player carried up by a bug rather than earning the stage gets nothing
					if key and (stageId == nil or (data ~= nil and DataBridge.isUnlocked(data, stageId))) then
						task.spawn(SummitLogic.award, awarded, player.UserId, key, deps)
					end
				end
			end
		end
	end
end

function Summit.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local cached: { BasePart } = {}
		local nextScan = 0
		while true do
			local now = os.clock()
			if now >= nextScan then
				cached = summitParts() -- streaming and late builds: rescan every few seconds
				nextScan = now + 5
			end
			if #cached > 0 then
				check(cached)
			end
			task.wait(POLL_SECONDS)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		awarded[player.UserId] = nil
	end)
end

return Summit
