--!strict
-- isle5: the hub's big name boards (tag BigSign, built from hub.json functional.signs by tools/studio/BuildStages with
-- attributes Text, Icon, Colour). One bold name and one picture on both faces, large enough to read from the other end
-- of the street, so nobody has to walk up to a building to find out what it is. Client-side, cosmetic.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Icons7 = require(Shared:WaitForChild("Ui"):WaitForChild("Icons7")) :: any

local HubSigns = {}

HubSigns.TAG = "BigSign"
local INK = Color3.fromRGB(27, 29, 66)
local FONT = Font.new("rbxasset://fonts/families/LuckiestGuy.json", Enum.FontWeight.Regular)
local PX = 24 -- pixels a stud
local FAR = 420 -- the whole hub

-- A SurfaceGui filling one face of `part` with one line of outlined text (and a picture before it). Returns the label.
function HubSigns.board(part: BasePart, face: Enum.NormalId, name: string, icon: string?, text: string): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = PX
	gui.LightInfluence = 0
	gui.MaxDistance = FAR
	gui.Adornee = part
	local h = part.Size.Y * PX
	local left = 10
	local img = if icon then Icons7.get(icon) else ""
	if img ~= "" then
		local il = Instance.new("ImageLabel")
		il.Name = "Icon"
		il.BackgroundTransparency = 1
		il.Image = img
		il.ScaleType = Enum.ScaleType.Fit
		il.Size = UDim2.fromOffset(h * 0.84, h * 0.84)
		il.AnchorPoint = Vector2.new(0, 0.5)
		il.Position = UDim2.new(0, 12, 0.5, 0)
		il.Parent = gui
		left = 12 + h * 0.84 + 8
	end
	local l = Instance.new("TextLabel")
	l.Name = "Text"
	l.BackgroundTransparency = 1
	l.Position = UDim2.new(0, left, 0.12, 0)
	l.Size = UDim2.new(1, -left - 12, 0.76, 0)
	l.FontFace = FONT
	l.Text = text
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextScaled = true
	l.Parent = gui
	local st = Instance.new("UIStroke")
	st.Color = INK
	st.Thickness = 5
	st.Parent = l
	gui.Parent = part
	return l
end

local function onSign(inst: Instance)
	if not inst:IsA("BasePart") or inst:FindFirstChild("WordsFront") then
		return
	end
	local text, icon = inst:GetAttribute("Text"), inst:GetAttribute("Icon")
	if type(text) ~= "string" then
		return
	end
	local key = if type(icon) == "string" then icon else nil
	HubSigns.board(inst, Enum.NormalId.Front, "WordsFront", key, text)
	HubSigns.board(inst, Enum.NormalId.Back, "WordsBack", key, text)
end

function HubSigns.start()
	CollectionService:GetInstanceAddedSignal(HubSigns.TAG):Connect(onSign)
	for _, inst in CollectionService:GetTagged(HubSigns.TAG) do
		onSign(inst)
	end
end

return HubSigns
