--!strict
-- A dark silhouette of a real creature for undiscovered Index entries (QA ui7 N23: 22 identical "?" tiles broke the
-- "locked is a promise" rule). Roblox runtime. The creature's icon image tinted ink when Config.Icons has one;
-- otherwise its 3D model (ReplicatedStorage.CreatureModels.<modelKey>) in a ViewportFrame tinted ink, so the 50
-- pass 4 species without icon images get a true silhouette too. nil when neither exists (the tile keeps its "?").
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CreatureIcon = require(script.Parent.CreatureIcon)
local Theme7 = require(script.Parent.Theme7)

local Silhouette = {}

local INK = Theme7.colours.ink
local function rgb(hex: number): Color3
	local r, g, b = Theme7.toRgb(hex)
	return Color3.fromRGB(r, g, b)
end

-- Silhouettes per session are cheap to rebuild but a model clone is not: keep the prepared templates.
local prepared: { [string]: Model | false } = {}

local function template(modelKey: string): Model?
	local cached = prepared[modelKey]
	if cached ~= nil then
		return if cached then cached else nil
	end
	local folder = ReplicatedStorage:FindFirstChild("CreatureModels")
	local src = folder and folder:FindFirstChild(modelKey)
	if not (src and src:IsA("Model")) then
		prepared[modelKey] = false
		return nil
	end
	local m = src:Clone()
	for _, d in m:GetDescendants() do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Beam") or d:IsA("Trail") then
			d:Destroy()
		end
	end
	prepared[modelKey] = m
	return m
end

-- lit (pass 9 hatch reveal): the creature in its own colours instead of the black shape (same icon / model lookup).
export type Props = { Size: UDim2, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?, transparency: number?, lit: boolean? }

function Silhouette.draw(parent: Instance, icons: { [string]: string }?, def: any, p: Props): GuiObject?
	-- QA ui7 round 3, m7: an ink tint at 0.15 transparency let the creature's colours and the tile show through. A
	-- tint multiplies, so only black gives one flat shape whatever the art underneath: black, fully opaque.
	local tint = if p.lit then Color3.new(1, 1, 1) else Color3.new(0, 0, 0)
	local _ = rgb(INK)
	local icon = CreatureIcon.iconFor(icons, def and def.id, p.lit == true)
	if icon then
		local img = Instance.new("ImageLabel")
		img.Name = "Silhouette"
		img.BackgroundTransparency = 1
		img.Image = icon.image
		img.ImageColor3 = tint
		img.ImageTransparency = p.transparency or 0
		img.ScaleType = Enum.ScaleType.Fit
		img.Size = p.Size
		img.Position = p.Position or UDim2.new()
		img.AnchorPoint = p.AnchorPoint or Vector2.zero
		img.ZIndex = p.ZIndex or 3
		img.Parent = parent
		return img
	end
	local key = def and (def.modelKey or def.id)
	local tpl = if type(key) == "string" then template(key) else nil
	if not tpl then
		return nil
	end
	local vp = Instance.new("ViewportFrame")
	vp.Name = "Silhouette"
	vp.BackgroundTransparency = 1
	vp.Size = p.Size
	vp.Position = p.Position or UDim2.new()
	vp.AnchorPoint = p.AnchorPoint or Vector2.zero
	vp.ZIndex = p.ZIndex or 3
	-- full white light and then an ink tint: every pixel of the model comes out the same flat ink
	vp.Ambient = if p.lit then Color3.fromRGB(170, 170, 170) else Color3.new(1, 1, 1)
	vp.LightColor = Color3.new(1, 1, 1)
	if p.lit then
		vp.LightDirection = Vector3.new(-0.4, -1, -0.6)
	end
	vp.ImageColor3 = tint
	vp.ImageTransparency = p.transparency or 0
	local model = tpl:Clone()
	model.Parent = vp
	local ok, cf, size = pcall(function()
		return model:GetBoundingBox()
	end)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	if ok then
		local radius = math.max(size.X, size.Y, size.Z) * 0.5
		local dist = radius / math.tan(math.rad(cam.FieldOfView / 2)) * 1.25
		-- three-quarter view from the front-left, like the icon set
		local dir = Vector3.new(-0.55, 0.3, -1).Unit
		cam.CFrame = CFrame.lookAt(cf.Position + dir * dist, cf.Position)
	end
	cam.Parent = vp
	vp.CurrentCamera = cam
	vp.Parent = parent
	return vp
end

return Silhouette
