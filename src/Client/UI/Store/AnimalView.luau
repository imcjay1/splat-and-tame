--!strict
-- A shop animal in a ViewportFrame, on a pool of light, with the camera swaying round it. Used by the big card, the
-- item page and the thank-you card. No script runs per frame: the camera is one Motion loop (stops when hidden, holds
-- still under Reduce motion, counted in Motion's cap).
--   AnimalView.new(parent, "Rollodillo", { Size =, Position =, ZIndex =, shadow = true })  -> ViewportFrame?, reveal()
-- shadow: the model as a dark shape until reveal() is called. nil when the model does not exist: draw the art instead.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent
local Blocks7 = require(UI.Blocks7)
local Deps = require(UI.Deps)
local Motion = require(UI.Motion)
local Theme7 = require(UI.Theme7)

local AnimalView = {}

local SWAY = math.rad(26)
local LOW = math.rad(-9) -- from a little above
local FOV = 28
local FRONT = Vector3.new(0, 0, -1) -- templates face -Z (tools/voxel rig)

export type Opts = { Size: UDim2, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?, shadow: boolean?, still: boolean? }

function AnimalView.template(creatureId: string): Model?
	local def = Deps.Config.CreatureById[creatureId]
	local folder = ReplicatedStorage:FindFirstChild("CreatureModels")
	local found = if def ~= nil and folder ~= nil then folder:FindFirstChild(def.modelKey) else nil
	return if found ~= nil and found:IsA("Model") then found else nil
end

function AnimalView.new(parent: Instance, creatureId: string, o: Opts): (ViewportFrame?, () -> ())
	local source = AnimalView.template(creatureId)
	if source == nil then
		return nil, function() end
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
	local model = source:Clone()
	for _, d in model:GetDescendants() do
		if d:IsA("BaseScript") or d:IsA("ParticleEmitter") or d:IsA("BillboardGui") then
			d:Destroy()
		end
	end
	model:PivotTo(CFrame.new())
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
	return vf, function()
		if vf.Parent ~= nil then
			Motion.tween(vf, 0.35, "decel", { ImageColor3 = Blocks7.rgb(Theme7.colours.white) })
		end
	end
end

-- The animal when its model exists, else the item's picture. Fills `parent` (a tile).
function AnimalView.fill(parent: GuiObject, creatureId: string?, art: string, artSize: number, z: number, shadow: boolean?): () -> ()
	if creatureId ~= nil then
		local vf, reveal = AnimalView.new(parent, creatureId, { Size = UDim2.fromScale(1, 1), ZIndex = z, shadow = shadow })
		if vf ~= nil then
			return reveal
		end
	end
	Blocks7.art(parent, art, artSize, { Position = UDim2.new(0.5, 0, 0.5, 0), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = z })
	return function() end
end

return AnimalView
