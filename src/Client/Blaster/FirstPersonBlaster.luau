--!strict
-- The held blaster in first person (QA pass 9, v144 and v145). In first person Roblox's camera hides every part of
-- the character (LocalTransparencyModifier 1), the world blaster with them, and that stays so: the world blaster,
-- swinging with the arm, covered the right third of the view and drifted with pitch. Instead a local viewmodel copy
-- (never replicated: it lives under the camera) is fixed to the camera, lower right, about 15 % of the width, clear
-- of the centre box at any pitch (ViewmodelMath). Third person is untouched, and other players see the world
-- blaster as always. First person is noticed by the Head's modifier changing (an event); the render bind exists only
-- while in first person (registered in tests/perf_budget).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ViewmodelMath = require(script.Parent.ViewmodelMath)

local FirstPersonBlaster = {}

local player = Players.LocalPlayer
local started = false
local BIND = "SplatBlasterViewmodel"

local view: Model? = nil
local boxToPivot = CFrame.identity -- the clone's pivot from its bounding box frame
local boxRot = CFrame.identity -- the box frame's turn relative to the character, captured as held
local extent = 2
local bound = false

local function clear()
	if bound then
		RunService:UnbindFromRenderStep(BIND)
		bound = false
	end
	if view then
		view:Destroy()
		view = nil
	end
end

local function build(character: Model): boolean
	local src = character:FindFirstChild("Blaster")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (src and src:IsA("Model") and root and root:IsA("BasePart")) then
		return false
	end
	local okC, clone = pcall(function(): Instance
		src.Archivable = true
		return src:Clone()
	end)
	if not okC or not clone or not clone:IsA("Model") then
		return false
	end
	local m = clone :: Model
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow = false, false, false, false
			d.LocalTransparencyModifier = 0
			d.Massless = true
		elseif d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("Script") or d:IsA("LocalScript") then
			-- welds to the hand would drag it back: the copy is anchored and moved as one
			if d:IsA("JointInstance") or d:IsA("WeldConstraint") then
				local p0 = (d :: any).Part0
				local p1 = (d :: any).Part1
				if not (p0 and p0:IsDescendantOf(m)) or not (p1 and p1:IsDescendantOf(m)) then
					d:Destroy()
				end
			else
				d:Destroy()
			end
		end
	end
	local boxCf, size = src:GetBoundingBox()
	boxToPivot = boxCf:ToObjectSpace(src:GetPivot())
	-- the held orientation (HoldPose: arm forward), relative to the character, nozzle ahead
	boxRot = (root.CFrame:ToObjectSpace(boxCf)).Rotation
	-- the real bounds' diagonal: whatever way the copy is turned, it stays inside that sphere (ViewmodelMath)
	extent = math.max(size.Magnitude, 0.5)
	m.Name = "BlasterViewmodel"
	m.Parent = Workspace.CurrentCamera
	view = m
	return true
end

local function step()
	local cam = Workspace.CurrentCamera
	local m = view
	if not (cam and m and m.Parent) then
		return
	end
	local vp = cam.ViewportSize
	local p = ViewmodelMath.place(vp.X, vp.Y, cam.FieldOfView, extent)
	local box = cam.CFrame * CFrame.new(p.x, p.y, -p.depth) * boxRot
	m:PivotTo(box * boxToPivot)
end

local function enter(character: Model)
	clear()
	if build(character) then
		RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 2, step)
		bound = true
	end
end

local function firstPerson(character: Model): boolean
	-- live11: a reveal hides the character while it has the camera; that is not first person (the viewmodel gun hung in
	-- the corner of every big reveal)
	local cam = Workspace.CurrentCamera
	if cam and cam.CameraType == Enum.CameraType.Scriptable then
		return false
	end
	local head = character:FindFirstChild("Head")
	return head ~= nil and head:IsA("BasePart") and head.LocalTransparencyModifier > 0.5
end

local function onCharacter(character: Model)
	clear()
	local function refresh()
		if firstPerson(character) and character:FindFirstChild("Blaster") then
			if not view then
				enter(character)
			end
		else
			clear()
		end
	end
	local head = character:WaitForChild("Head", 10)
	if head and head:IsA("BasePart") then
		head:GetPropertyChangedSignal("LocalTransparencyModifier"):Connect(refresh)
	end
	character.ChildAdded:Connect(function(c: Instance)
		if c.Name == "Blaster" then
			clear() -- a new tier: rebuilt from it on the next check
			task.defer(refresh)
		end
	end)
	character.ChildRemoved:Connect(function(c: Instance)
		if c.Name == "Blaster" then
			clear()
		end
	end)
	refresh()
end

function FirstPersonBlaster.start()
	if started then
		return
	end
	started = true
	player.CharacterAdded:Connect(function(c: Model)
		task.spawn(onCharacter, c)
	end)
	player.CharacterRemoving:Connect(clear)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

return FirstPersonBlaster
