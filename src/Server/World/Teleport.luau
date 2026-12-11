--!strict
-- Moves a character safely: asks the server to stream the destination first, finds the real ground
-- with a raycast (so a Config floorY that differs by a stud or two never buries or drops anyone),
-- zeroes velocity so a fall does not carry over, and never moves a dead or missing character.
-- Yields (streaming and the raycast are quick, streaming can take up to 2 s). Roblox runtime.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local World = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("World"))

local Teleport = {}

local STAND_HEIGHT = 3.5 -- root centre above the ground: R15 hip height plus half the root part
local STREAM_FAR = 200 -- only ask for streaming when the destination is this far from the root
local RAY_UP = 12
local RAY_DOWN = 60

local function rayParams(): RaycastParams
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	-- Parts with CanCollide false (StageZone volumes, spawn zones) must not count as ground.
	p.RespectCanCollide = true
	local ex: { Instance } = {}
	for _, pl in Players:GetPlayers() do
		if pl.Character then
			table.insert(ex, pl.Character)
		end
	end
	for _, name in { World.Folders.Creatures, World.Folders.PenCreatures } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(ex, f)
		end
	end
	p.FilterDescendantsInstances = ex
	return p
end

-- Ground Y at x, z found just above `y`, or nil.
function Teleport.groundY(x: number, y: number, z: number): number?
	local r = Workspace:Raycast(Vector3.new(x, y + RAY_UP, z), Vector3.new(0, -(RAY_UP + RAY_DOWN), 0), rayParams())
	return if r then r.Position.Y else nil
end

local function liveRoot(player: Player): (Model?, BasePart?)
	local char = player.Character
	if not char then
		return nil, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil
	end
	return char, root
end
Teleport.liveRoot = liveRoot

-- `pos` is where the root centre should end up. `facing` is a point to look at (horizontal only).
function Teleport.toStand(player: Player, pos: Vector3, facing: Vector3?): boolean
	local char, root = liveRoot(player)
	if not char or not root then
		return false
	end
	if Workspace.StreamingEnabled and (pos - root.Position).Magnitude > STREAM_FAR then
		pcall(function()
			player:RequestStreamAroundAsync(pos, 2)
		end)
		-- the player may have died or left while we waited
		char, root = liveRoot(player)
		if not char or not root then
			return false
		end
	end
	local cf = CFrame.new(pos)
	if facing then
		local flat = Vector3.new(facing.X - pos.X, 0, facing.Z - pos.Z)
		if flat.Magnitude > 0.1 then
			cf = CFrame.lookAt(pos, pos + flat)
		end
	end
	char:PivotTo(cf)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	return true
end

-- Floor point (x, floorY, z): stands on the real ground if a raycast finds it, else on floorY.
function Teleport.toPoint(player: Player, x: number, floorY: number, z: number, facing: Vector3?): boolean
	local ground = Teleport.groundY(x, floorY, z) or floorY
	return Teleport.toStand(player, Vector3.new(x, ground + STAND_HEIGHT, z), facing)
end

Teleport.STAND_HEIGHT = STAND_HEIGHT

return Teleport
