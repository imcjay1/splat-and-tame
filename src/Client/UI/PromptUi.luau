--!strict
-- Custom look for the walk-up ProximityPrompts (stands, chest, shrine, forge, board, gates), in the Paintbox look
-- (pass 7). Touch can tap the card to trigger it.
-- The prompt keeps working through the default path if anything here fails. Roblox runtime.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")

local Motion = require(script.Parent.Motion)
local Theme7 = require(script.Parent.Theme7)
local Ui = require(script.Parent.UiKit)
local Paint = require(script.Parent.Parent:WaitForChild("Onboarding"):WaitForChild("Paint"))

local PromptUi = {}

local T = Theme7
local C = T.colours

-- The 3D icon a prompt carries: attribute PromptIcon (a ui7 key) on the prompt or its parent wins; otherwise it is
-- read from what the prompt sits on (the shrine, the forge, a stand by its upgrade, a chest, a gate).
local STAND_ICONS = { FireRate = "stat_firerate", PaintPower = "stat_paint", Range = "stat_range", PenSpace = "pen" } :: { [string]: string }
local function iconFor(prompt: ProximityPrompt): string?
	local own = prompt:GetAttribute("PromptIcon")
	if type(own) == "string" then
		return own
	end
	local node: Instance? = prompt.Parent
	for _ = 1, 6 do
		if not node then
			break
		end
		local attr = node:GetAttribute("PromptIcon")
		if type(attr) == "string" then
			return attr
		end
		if CollectionService:HasTag(node, "SkillShrine") then
			return "skills"
		elseif CollectionService:HasTag(node, "FusionForge") then
			return "star"
		elseif CollectionService:HasTag(node, "UpgradeStand") then
			local id = node:GetAttribute("UpgradeId")
			return if type(id) == "string" then STAND_ICONS[id] or "coin" else "coin"
		elseif CollectionService:HasTag(node, "StageChest") or CollectionService:HasTag(node, "DailyGiftChest") then
			return "chest"
		elseif CollectionService:HasTag(node, "StageGate") then
			return "map"
		elseif CollectionService:HasTag(node, "EggStand") or CollectionService:HasTag(node, "EggAltar") then
			return "egg"
		end
		node = node.Parent
	end
	return nil
end

-- Switch `prompt` to the Paintbox style (brand section 6, world billboards): an ink plate with the block edge, a gold
-- key block (the key on keyboard, a pointing arrow on touch), white action text with the ink stroke, the object in
-- the light grey, the thing's 3D icon breaking out of the right edge, and a gold hold bar. Idempotent.
function PromptUi.style(prompt: ProximityPrompt)
	if prompt:GetAttribute("SplatPromptUi") then
		return
	end
	prompt:SetAttribute("SplatPromptUi", true)
	prompt.Style = Enum.ProximityPromptStyle.Custom
	local gui: BillboardGui? = nil
	local conns: { RBXScriptConnection } = {}
	local function hide()
		for _, c in conns do
			c:Disconnect()
		end
		conns = {}
		if gui then
			local g = gui
			gui = nil
			Motion.cancelAll(g)
			g:Destroy()
		end
	end
	prompt.PromptShown:Connect(function()
		hide()
		local pg = Players.LocalPlayer:FindFirstChild("PlayerGui")
		if not pg then
			return
		end
		local touch = UserInputService.TouchEnabled
		local icon = iconFor(prompt)
		local h = math.max(T.touch.comfortable + 20, Ui.minTouch() + 20)
		local g = Ui.make("BillboardGui", {
			Name = "SplatPrompt", Adornee = prompt.Parent, Size = UDim2.fromOffset(if icon then 300 else 270, h + 18),
			-- a prompt on an Attachment (the gate's low anchor) sits right on it; on a part, just above it
			StudsOffset = Vector3.new(0, if prompt.Parent and prompt.Parent:IsA("Attachment") then 0 else 2.5, 0), AlwaysOnTop = true, LightInfluence = 0, ResetOnSpawn = false, Active = true,
		}, pg)
		gui = g
		local block = Paint.block(g, {
			name = "Card", ramp = "plate", size = UDim2.new(1, if icon then -30 else 0, 0, h), position = UDim2.fromOffset(0, 14),
			radius = T.component.hudPlate.radius, outline = T.outline.normal, edge = T.edge.hud, zindex = 2, bevel = false,
		})
		local holder, face = block.holder, block.face
		-- key block: gold, ink label (keyboard) or the gold voxel arrow pointing in (touch)
		local keySize = h - T.edge.hud - 16
		local key = Paint.block(face, {
			name = "Key", ramp = "gold", size = UDim2.fromOffset(keySize, keySize), position = UDim2.fromOffset(8, 6),
			radius = T.radius.button, outline = T.outline.normal, edge = T.edge.chip, zindex = 5,
		})
		if touch then
			local spin = Paint.make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Rotation = -90, ZIndex = 7 }, key.face)
			local a = Paint.arrow(spin, math.floor(keySize * 0.62), 7)
			a.AnchorPoint = Vector2.new(0.5, 0.5)
			a.Position = UDim2.fromScale(0.5, 0.5)
		else
			local k = prompt.KeyboardKeyCode.Name
			Paint.text(key.face, { text = if #k == 1 then k else "E", token = "heading", colour = C.ink, size = UDim2.fromScale(1, 1), zindex = 7 })
		end
		local textX = keySize + 18
		local action = Paint.text(face, {
			text = prompt.ActionText, token = "heading", onColour = true, align = Enum.TextXAlignment.Left,
			size = UDim2.new(1, -(textX + (if icon then 40 else 12)), 0, 28), position = UDim2.fromOffset(textX, 6), zindex = 5,
		})
		action.Name = "Action"
		local object = Paint.text(face, {
			text = prompt.ObjectText, token = "label", colour = T.accent.grey.top, align = Enum.TextXAlignment.Left,
			size = UDim2.new(1, -(textX + (if icon then 40 else 12)), 0, 20), position = UDim2.fromOffset(textX, 34), zindex = 5,
		})
		object.Name = "Object"
		if icon then
			local ic = Paint.icon(g, icon, 64, 8)
			ic.AnchorPoint = Vector2.new(1, 0)
			ic.Position = UDim2.new(1, 0, 0, 0)
			Motion.pop(ic, { peak = 1.2, rotate = 8, delay = 0.08 })
		end
		local fill: Frame
		do
			-- the gold hold bar, in an ink well along the bottom of the plate
			local track = Paint.make("Frame", {
				Name = "HoldTrack", BackgroundColor3 = Paint.rgb(C.plateEdge), BorderSizePixel = 0,
				Size = UDim2.new(1, -(textX + 12), 0, 8), Position = UDim2.new(0, textX, 1, -14), ZIndex = 5, Active = false,
			}, face)
			Paint.corner(track, 999)
			fill = Paint.make("Frame", { Name = "Fill", BackgroundColor3 = Paint.rgb(T.accent.gold.base), BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 6, Active = false }, track) :: Frame
			Paint.corner(fill, 999)
			if prompt.HoldDuration <= 0 then
				track.Visible = false
			end
		end
		local bar = fill.Parent :: Frame
		local _ = bar
		-- tapping the card triggers the prompt
		local btn = Ui.make("TextButton", { Name = "Tap", BackgroundTransparency = 1, Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 9 }, face)
		btn.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				prompt:InputHoldBegin()
			end
		end)
		btn.InputEnded:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				prompt:InputHoldEnd()
			end
		end)
		local sc = Motion.scaleOf(holder)
		sc.Scale = 0.8
		Motion.tween(sc, 0.2, "back", { Scale = 1 })
		table.insert(conns, prompt.PromptButtonHoldBegan:Connect(function()
			if fill.Parent then
				fill.Size = UDim2.fromScale(0, 1)
				Motion.tween(fill, math.max(prompt.HoldDuration, 0.05), "linear", { Size = UDim2.fromScale(1, 1) })
			end
		end))
		table.insert(conns, prompt.PromptButtonHoldEnded:Connect(function()
			if fill.Parent then
				Motion.cancelAll(fill)
				fill.Size = UDim2.fromScale(0, 1)
			end
		end))
		table.insert(conns, prompt.Triggered:Connect(function()
			if holder.Parent then
				Motion.punch(holder, 0.1)
			end
		end))
	end)
	prompt.PromptHidden:Connect(hide)
	prompt.Destroying:Connect(hide)
end

-- ProximityPromptService fires for every prompt; nothing global is needed, but the require keeps the service loaded.
local _ = ProximityPromptService

return PromptUi
