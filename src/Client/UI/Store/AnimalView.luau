--!strict
-- A shop animal in a ViewportFrame, on a pool of light, with the camera swaying round it. Used by the big card, the
-- item page and the thank-you card. The camera is one Motion loop and the animal one show in the World's ShowLoop: both
-- stop when it is hidden and hold still under Reduce motion.
--   AnimalView.new(parent, "Rollodillo", { Size =, Position =, ZIndex =, shadow = true })
--     -> ViewportFrame?, reveal(), trick(startedAt)
-- shadow: the model as a dark shape until reveal() is called. trick: plays its Trick from that os.clock() time, if it
-- has one (false: it did not start); the view widens so that it stays in the picture. nil when the model does not exist: draw the art instead.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent
local Blocks7 = require(UI.Blocks7)
local Deps = require(UI.Deps)
local Motion = require(UI.Motion)
local Theme7 = require(UI.Theme7)
local ShowLoop = require(UI.Parent:WaitForChild("World"):WaitForChild("ShowLoop"))
local TrickLogic = require(UI.Parent:WaitForChild("Fx"):WaitForChild("TrickLogic"))
local Performer = require(script.Parent.Performer)

local AnimalView = {}

local SWAY = math.rad(26)
local LOW = math.rad(-9) -- from a little above
local FOV = 28
local FOV_MAX = 62
local FRONT = Vector3.new(0, 0, -1) -- templates face -Z (tools/voxel rig)

export type Opts = { Size: UDim2, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?, shadow: boolean?, still: boolean? }

function AnimalView.template(creatureId: string): Model?
	local def = Deps.Config.CreatureById[creatureId]
	local folder = ReplicatedStorage:FindFirstChild("CreatureModels")
	local found = if def ~= nil and folder ~= nil then folder:FindFirstChild(def.modelKey) else nil
	return if found ~= nil and found:IsA("Model") then found else nil
end

local function noTrick(_startedAt: number): boolean
	return false
end

-- Is it really on screen? (a closed panel keeps its content)
local function showing(vf: Instance): boolean
	local at: Instance? = vf
	while at ~= nil do
		if at:IsA("GuiObject") and not at.Visible then
			return false
		elseif at:IsA("LayerCollector") then
			return at.Enabled
		end
		at = at.Parent
	end
	return false
end

function AnimalView.new(parent: Instance, creatureId: string, o: Opts): (ViewportFrame?, () -> (), (number) -> boolean)
	local source = AnimalView.template(creatureId)
	local animal = if source ~= nil then Performer.new(source, false) else nil
	if animal == nil then
		return nil, function() end, noTrick
	end
	local vf = Instance.new("ViewportFrame")
	vf.Name = "Animal"
	vf.BackgroundTransparency = 1
	vf.Size = o.Size
	vf.Position = o.Position or UDim2.new()
	vf.AnchorPoint = o.AnchorPoint or Vector2.zero
	vf.ZIndex = o.ZIndex or 5
	vf.Ambient = Blocks7.rgb(Theme7.lerpHex(Theme7.colours.white, Theme7.accent.violet.top, 0.25))
	vf.LightColor = Blocks7.rgb(Theme7.colours.white)
	vf.LightDirection = Vector3.new(-0.5, -1, 0.6)
	if o.shadow then
		vf.ImageColor3 = Blocks7.rgb(Theme7.colours.ink)
	end
	local model = animal.model
	model.Parent = vf
	local box, size = model:GetBoundingBox()
	local cam = Instance.new("Camera")
	cam.FieldOfView = FOV
	local dist = size.Magnitude * 0.5 / math.sin(math.rad(FOV) * 0.5) * 0.95
	local function from(yaw: number): CFrame
		local dir = (CFrame.Angles(0, yaw, 0) * CFrame.Angles(-LOW, 0, 0)):VectorToWorldSpace(FRONT)
		return CFrame.lookAt(box.Position + dir * dist, box.Position)
	end
	cam.CFrame = from(SWAY)
	cam.Parent = vf
	vf.CurrentCamera = cam
	vf.Parent = parent
	if o.still ~= true and not Motion.isReduced() then
		Motion.loop(cam, 3.2, "sine", { CFrame = from(-SWAY) }, true)
	end
	-- as wide as the Trick needs, only while it plays
	local wide = math.clamp(math.deg(2 * math.asin(math.min(0.9, (size.Magnitude * 0.5 + animal.travel) / dist))), FOV, FOV_MAX)
	local stop = if o.still == true then nil else ShowLoop.add({
		at = function(): Vector3?
			local eye = workspace.CurrentCamera
			return if eye ~= nil and showing(vf) then eye.CFrame.Position else nil -- on the screen: nothing is nearer
		end,
		radius = 10,
		cost = 1,
		step = function(_t: number, dt: number)
			local now = os.clock()
			animal.step(CFrame.identity, now, dt, false)
			local want = if TrickLogic.playing(animal.trick, now) then wide else FOV
			cam.FieldOfView += (want - cam.FieldOfView) * math.min(1, dt * 6)
		end,
		rest = function()
			if vf.Parent ~= nil then
				animal.still(CFrame.identity)
				cam.FieldOfView = FOV
			end
		end,
	})
	if stop ~= nil then
		vf.Destroying:Connect(stop)
	end
	return vf, function()
		if vf.Parent ~= nil then
			Motion.tween(vf, 0.35, "decel", { ImageColor3 = Blocks7.rgb(Theme7.colours.white) })
		end
	end, function(startedAt: number): boolean
		return not Motion.isReduced() and TrickLogic.play(animal.trick, startedAt)
	end
end

-- The animal when its model exists, else the item's picture. Fills `parent` (a tile).
function AnimalView.fill(parent: GuiObject, creatureId: string?, art: string, artSize: number, z: number, shadow: boolean?): (() -> (), (number) -> boolean)
	if creatureId ~= nil then
		local vf, reveal, trick = AnimalView.new(parent, creatureId, { Size = UDim2.fromScale(1, 1), ZIndex = z, shadow = shadow })
		if vf ~= nil then
			return reveal, trick
		end
	end
	Blocks7.art(parent, art, artSize, { Position = UDim2.new(0.5, 0, 0.5, 0), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = z })
	return function() end, noTrick
end

return AnimalView
