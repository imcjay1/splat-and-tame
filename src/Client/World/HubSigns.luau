--!strict
-- Words on the hub's H_WayPost signposts (pass 9). Each post's kit piece carries Role "waypost:<upper>:<lower>"
-- (hub.json); this draws WorldCopy.signs[key] on both faces of each arrow board, client-side (cosmetic, same for
-- everyone). Kit pieces stream in and out: a post is drawn when its piece is added and its plates go with it.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Logic = require(script.Parent.HubSignLogic)
local Copy = require(script.Parent.WorldCopy) :: any

local HubSigns = {}

local INK = Color3.fromRGB(27, 29, 66) -- Paintbox ink
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Regular)

local function face(part: BasePart, which: Enum.NormalId, text: string)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Words" .. which.Name
	gui.Face = which
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.6
	gui.MaxDistance = 160
	gui.Adornee = part
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, -24, 1, -8)
	l.Position = UDim2.fromOffset(12, 4)
	l.FontFace = FONT
	l.Text = text
	l.TextColor3 = INK
	l.TextScaled = true
	l.Parent = gui
	gui.Parent = part
end

local function plate(model: Model, name: string, centre: { number }, text: string)
	local b = Logic.BOARD
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	-- a hair thicker than the board (1 stud) so both faces sit just proud of the art
	p.Size = Vector3.new(b.w - 0.6, b.h - 0.3, b.depth + 0.06)
	p.CFrame = model:GetPivot() * CFrame.new(centre[1], centre[2], 0)
	face(p, Enum.NormalId.Front, text)
	face(p, Enum.NormalId.Back, text)
	p.Parent = model
end

local function onPiece(inst: Instance)
	if not inst:IsA("Model") or inst:FindFirstChild("SignUpper") then
		return
	end
	local kit = inst:GetAttribute("KitId")
	if type(kit) ~= "string" or string.sub(kit, 1, 10) ~= "H_WayPost_" then
		return
	end
	local up, low = Logic.parseWaypost(inst:GetAttribute("Role"))
	local words = Copy.signs or {}
	if up and words[up] then
		plate(inst, "SignUpper", Logic.BOARD.upper, words[up])
	end
	if low and words[low] then
		plate(inst, "SignLower", Logic.lowerCentre(kit), words[low])
	end
end

function HubSigns.start()
	CollectionService:GetInstanceAddedSignal(World.Tags.KitPiece):Connect(onPiece)
	-- the KitPiece set is large: walk it once in a spawn, yielding now and then
	task.spawn(function()
		for i, inst in CollectionService:GetTagged(World.Tags.KitPiece) do
			onPiece(inst)
			if i % 300 == 0 then
				task.wait()
			end
		end
	end)
end

return HubSigns
