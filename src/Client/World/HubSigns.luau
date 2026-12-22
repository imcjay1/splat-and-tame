--!strict
-- premium12: the nine names are built signs now (World/Signs, placed by tools/studio/world/SignsBuild). What is left here:
-- the words on the index boards' plates, `board` (the text helper PlotSigns uses), and the old flat boards for a place
-- where the tool has not run yet.
-- hub13: one name board an area (tag BigSign, built from Config.HubLayout.signs by tools/studio/world/Hub13 with
-- attributes Text, Icon). One bold name and one picture on both faces, large enough to read from the other end
-- of the street, so nobody has to walk up to a building to find out what it is. Client-side, cosmetic.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Icons7 = require(Shared:WaitForChild("Ui"):WaitForChild("Icons7")) :: any

local HubSigns = {}

HubSigns.TAG = "BigSign"
local INK = Color3.fromRGB(27, 29, 66)
local FONT = Font.new("rbxasset://fonts/families/LuckiestGuy.json", Enum.FontWeight.Regular)
-- pixels a stud. Text is capped at MAX_TEXT: 80 px and more, on dozens of faces, emptied Roblox's glyph cache and letters
-- went missing at distance ("CA C", blank planks: seen on 22 Dec)
local PX = 20
local MAX_TEXT = 60
local SIGN_PX = 12 -- an area sign: MAX_TEXT is then letters 5 studs tall
local FAR = 420 -- the whole hub

-- A SurfaceGui filling one face of `part` with one line of outlined text (and a picture before it). Returns the label.
function HubSigns.board(part: BasePart, face: Enum.NormalId, name: string, icon: string?, text: string, density: number?): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	local px = density or PX
	gui.PixelsPerStud = px
	gui.LightInfluence = 0
	gui.MaxDistance = FAR
	gui.Adornee = part
	local h = part.Size.Y * px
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
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = MAX_TEXT
	cap.Parent = l
	local st = Instance.new("UIStroke")
	st.Color = INK
	st.Thickness = 3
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
	HubSigns.board(inst, Enum.NormalId.Front, "WordsFront", key, text, SIGN_PX)
	HubSigns.board(inst, Enum.NormalId.Back, "WordsBack", key, text, SIGN_PX)
end

-- Kit pieces with a blank pale plate made for a name (their `plateFront` socket: size and centre in studs from the
-- piece's bottom centre). The index plate is the same on the old board and the new book (docs/machines12.md): the word in
-- blue paint on the plate itself. The pod shop's plank is lettered only where the great PET PODS sign is not standing.
type Plate = { size: Vector2, at: Vector3, icon: string, text: string, shop: boolean? }
local INDEX: Plate = { size = Vector2.new(8, 5), at = Vector3.new(0, 8.5, -3), icon = "index", text = "INDEX" }
local PLATES: { [string]: Plate } = {
	H_EggShop_A = { size = Vector2.new(14, 2.5), at = Vector3.new(0, 13.25, -11), icon = "egg", text = "HATCH PETS", shop = true },
	P_IndexBoard_A = INDEX, M_Index_Body = INDEX,
}
local BLUE, PINK = Color3.fromRGB(20, 89, 196), Color3.fromRGB(255, 79, 163)

local function podSign(): boolean
	for _, m in CollectionService:GetTagged("Sign12") do
		if m:GetAttribute("SignId") == "Pods" then
			return true
		end
	end
	return false
end

local function onPiece(inst: Instance)
	local spec = PLATES[inst.Name]
	local piece = inst.Parent
	if not spec or not inst:IsA("MeshPart") or not piece or not piece:IsA("Model") or piece:FindFirstChild("NamePlateFace") then
		return
	end
	if spec.shop and podSign() then
		return
	end
	local p = Instance.new("Part")
	p.Name = "NamePlateFace"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(spec.size.X, spec.size.Y, 0.1)
	-- the piece Model's pivot is its bottom centre (KitLoader sets it)
	p.CFrame = piece:GetPivot() * CFrame.new(spec.at + Vector3.new(0, 0, -0.08))
	p.Parent = piece
	local label = HubSigns.board(p, Enum.NormalId.Front, "Words", spec.icon, spec.text)
	local gui = label.Parent :: SurfaceGui
	if spec.shop then
		local bg = Instance.new("Frame")
		bg.Name = "Paint"
		bg.BorderSizePixel = 0
		bg.Size = UDim2.fromScale(1, 1)
		bg.BackgroundColor3 = PINK
		bg.ZIndex = 0
		bg.Parent = gui
		return
	end
	-- paper and paint: the picture over the word, no box round them
	local il = gui:FindFirstChild("Icon") :: ImageLabel?
	if il then
		il.AnchorPoint, il.Position, il.Size = Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.05), UDim2.fromScale(0.5, 0.56)
	end
	label.Position, label.Size = UDim2.fromScale(0.06, 0.6), UDim2.fromScale(0.88, 0.34)
	label.TextColor3 = BLUE
	local st = label:FindFirstChildOfClass("UIStroke")
	if st then
		st:Destroy()
	end
end

function HubSigns.start()
	for _, name in { "Hub", "Plots" } do
		task.spawn(function()
			local root = workspace:WaitForChild(name, 60)
			if root then
				root.DescendantAdded:Connect(onPiece)
				for _, d in root:GetDescendants() do
					onPiece(d)
				end
			end
		end)
	end
	CollectionService:GetInstanceAddedSignal(HubSigns.TAG):Connect(onSign)
	for _, inst in CollectionService:GetTagged(HubSigns.TAG) do
		onSign(inst)
	end
end

return HubSigns
