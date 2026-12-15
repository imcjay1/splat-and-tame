--!strict
-- A paint blaster in a ViewportFrame, turning slowly (pass 9, blasters9): the Blasters shop cards and the
-- new-blaster reveal. Roblox runtime. One RenderStepped connection turns every live view and disconnects itself
-- when the last view is gone (registered in tests/perf_budget.spec.luau). Reduced motion: the models hold still
-- at their three-quarter pose.
--
--   local vf = BlasterView.new(parent, "W_Sprinkler", 0x2FE6C8, { Size = ..., Position = ..., ZIndex = 6, spin = 0.6 })

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlasterBuild = require(Shared:WaitForChild("Art"):WaitForChild("BlasterBuild")) :: any
local Motion = require(script.Parent.Motion)

local BlasterView = {}

type View = { vf: ViewportFrame, model: Model, speed: number, angle: number, centre: Vector3 }

local views: { [ViewportFrame]: View } = {}
local conn: RBXScriptConnection? = nil

local TILT = math.rad(-12) -- a little from above, so the tank on top reads
local BASE_YAW = math.rad(115) -- three-quarter view: nozzle to the left and toward the viewer (the camera looks along -Z)

local function pose(v: View)
	v.model:PivotTo(CFrame.new(v.centre) * CFrame.Angles(0, BASE_YAW + v.angle, 0) * CFrame.new(-v.centre))
end

local function step(dt: number)
	local any = false
	for vf, v in views do
		if vf.Parent == nil then
			views[vf] = nil
			continue
		end
		any = true
		if v.speed ~= 0 and vf.Visible then
			v.angle = (v.angle + dt * v.speed) % (math.pi * 2)
			pose(v)
		end
	end
	if not any and conn then
		conn:Disconnect()
		conn = nil
	end
end

local function hex(n: number): Color3
	return Color3.fromRGB(bit32.extract(n, 16, 8), bit32.extract(n, 8, 8), bit32.extract(n, 0, 8))
end

export type Opts = { Size: UDim2, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?, spin: number?, dim: boolean? }

function BlasterView.new(parent: Instance, kitId: string, paintColour: number, o: Opts): ViewportFrame
	local vf = Instance.new("ViewportFrame")
	vf.Name = "BlasterView"
	vf.BackgroundTransparency = 1
	vf.Size = o.Size
	vf.Position = o.Position or UDim2.new()
	vf.AnchorPoint = o.AnchorPoint or Vector2.zero
	vf.ZIndex = o.ZIndex or 5
	vf.Ambient = Color3.fromRGB(190, 190, 205)
	vf.LightColor = Color3.fromRGB(255, 250, 240)
	vf.LightDirection = Vector3.new(-0.6, -1, -0.4)
	if o.dim then
		vf.ImageColor3 = Color3.fromRGB(120, 120, 135) -- a locked tier: seen, but greyed
	end
	local ok, model = pcall(BlasterBuild.fromBoxes, kitId, hex(paintColour), 1, true)
	if not ok then
		vf.Parent = parent
		return vf
	end
	local m = model :: Model
	m.Parent = vf
	local cf, size = m:GetBoundingBox()
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	local radius = size.Magnitude * 0.5
	local dist = radius / math.sin(math.rad(cam.FieldOfView) * 0.5) * 1.02
	local dir = (CFrame.Angles(0, 0, 0) * CFrame.Angles(TILT, 0, 0)).LookVector
	cam.CFrame = CFrame.lookAt(cf.Position - dir * dist, cf.Position)
	cam.Parent = vf
	vf.CurrentCamera = cam
	local v: View = { vf = vf, model = m, speed = if Motion.isReduced() then 0 else (o.spin or 0.6), angle = 0, centre = cf.Position }
	pose(v)
	vf.Parent = parent
	if v.speed ~= 0 then
		views[vf] = v
		if conn == nil then
			conn = RunService.RenderStepped:Connect(step)
		end
	end
	return vf
end

-- A burst of speed (the reveal's entrance, a purchase): the view turns `boost` times faster for `seconds`.
function BlasterView.spinUp(vf: ViewportFrame, boost: number, seconds: number)
	local v = views[vf]
	if not v then
		return
	end
	local base = v.speed
	v.speed = base * boost
	task.delay(seconds, function()
		if views[vf] then
			v.speed = base
		end
	end)
end

return BlasterView
