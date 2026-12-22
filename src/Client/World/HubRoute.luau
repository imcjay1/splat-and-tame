--!strict
-- hub13: which way to point a player who is on the main island at something out on another one. The four portals stand
-- together beside the pens (Config.HubLayout.portals), so the arrow leads into the right one instead of over a bridge
-- 200 studs long. Off the hub, or for something on it, the target is left as it is. Roblox runtime.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local HubLayout = require(Shared:WaitForChild("Config"):WaitForChild("HubLayout"))

local HubRoute = {}

function HubRoute.onHub(p: Vector3): boolean
	return math.max(math.abs(p.X), math.abs(p.Z)) <= HubLayout.bounds and p.Y < 60
end

function HubRoute.playerOnHub(): boolean
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return root ~= nil and root:IsA("BasePart") and HubRoute.onHub(root.Position)
end

-- The hub's portal to an island, or nil (not built, or not streamed in).
function HubRoute.portal(islandId: string): Instance?
	for _, inst in CollectionService:GetTagged(World.Tags.IslandGate) do
		if inst:GetAttribute("IslandId") == islandId and inst:IsA("BasePart") and inst:IsDescendantOf(Workspace) and HubRoute.onHub(inst.Position) then
			return inst
		end
	end
	return nil
end

-- islandId: when the caller knows it (a guide marker of an island may be kept in the hub's folder).
function HubRoute.via(target: Instance?, islandId: string?): Instance?
	if not target or not HubRoute.playerOnHub() then
		return target
	end
	if islandId then
		return HubRoute.portal(islandId) or target
	end
	local islands = Workspace:FindFirstChild(World.Folders.Islands)
	if not islands or not target:IsDescendantOf(islands) then
		return target
	end
	local island = target
	while island.Parent ~= nil and island.Parent ~= islands do
		island = island.Parent :: Instance
	end
	return HubRoute.portal(island.Name) or target
end

return HubRoute
