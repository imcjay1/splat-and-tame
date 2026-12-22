--!strict
-- What the join cover waits for (Cameron on an iPhone 13, 22 Dec: "loading screen barely even showed, have it actually
-- allow for loading"): the art a new player sees in the first seconds. Without it the cover lifted on grey meshes and
-- empty buttons. One entry per picture or mesh, the most wanted first. Roblox runtime.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Icons7 = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Ui"):WaitForChild("Icons7")) :: any

local NearArt = {}

NearArt.NEAR = 190 -- studs round the player: their pen, the fountain and the way to the first island
-- the HUD's and the first minutes' own pictures
NearArt.ICONS = { "coin", "guide_arrow", "blaster", "level_up", "quests", "pets", "skills", "index", "map", "shop", "upgrade", "lock", "tame", "check", "crown" }

function NearArt.icons(): { string }
	local out = {}
	for _, key in NearArt.ICONS do
		local id = Icons7.ids[key]
		if type(id) == "string" then
			table.insert(out, id)
		end
	end
	return out
end

type Found = { inst: Instance, d: number }

-- Meshes in the world now, one for each texture (or mesh, where there is none), nearest first. The islands' outsides
-- are far off but stand in every first view, so they count as near.
function NearArt.world(): { Instance }
	local player = Players.LocalPlayer
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local at = if root and root:IsA("BasePart") then root.Position else Vector3.zero
	local best: { [string]: Found } = {}
	local function take(holder: Instance?, far: number, fixed: number?)
		if not holder then
			return
		end
		for _, d in holder:GetDescendants() do
			if d:IsA("MeshPart") then
				local dist = fixed or math.max(0, (d.Position - at).Magnitude - d.Size.Magnitude / 2)
				if dist <= far then
					local key = if d.TextureID ~= "" then d.TextureID else d.MeshId
					local b = best[key]
					if not b or dist < b.d then
						best[key] = { inst = d, d = dist }
					end
				end
			end
		end
	end
	take(char, math.huge, 0)
	take(player:FindFirstChildOfClass("Backpack"), math.huge, 0)
	take(Workspace:FindFirstChild("Hub"), NearArt.NEAR)
	take(Workspace:FindFirstChild("Plots"), NearArt.NEAR)
	take(ReplicatedStorage:FindFirstChild("WorldLod"), math.huge, 100)
	local islands = Workspace:FindFirstChild("Islands")
	for _, isl in if islands then islands:GetChildren() else {} do
		local shell = isl:FindFirstChild("Shell")
		take(shell and shell:FindFirstChild("Rim"), math.huge, 110)
		take(isl:FindFirstChild("Centrepiece"), math.huge, 120)
	end
	local list: { Found } = {}
	for _, f in best do
		table.insert(list, f)
	end
	table.sort(list, function(a, b)
		return a.d < b.d
	end)
	local out = {}
	for _, f in list do
		table.insert(out, f.inst)
	end
	return out
end

return NearArt
