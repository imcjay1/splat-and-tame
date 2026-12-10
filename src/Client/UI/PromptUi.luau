--!strict
-- Custom look for the walk-up ProximityPrompts (stands, chest, shrine, board, gates): a gold-trimmed card with a key
-- chip (or an arrow on touch), the action and object text, and a hold bar. Touch can tap the card to trigger it.
-- The prompt keeps working through the default path if anything here fails. Roblox runtime.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")

local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.UiKit)

local PromptUi = {}

local C = Theme.colours

-- Switch `prompt` to the custom style. Idempotent.
function PromptUi.style(prompt: ProximityPrompt)
	if prompt:GetAttribute("SplatPromptUi") then
		return
	end
	prompt:SetAttribute("SplatPromptUi", true)
	prompt.Style = Enum.ProximityPromptStyle.Custom
	local gui: ScreenGui? = nil
	local function hide()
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
		local g = Ui.make("BillboardGui", {
			Name = "SplatPrompt", Adornee = prompt.Parent, Size = UDim2.fromOffset(260, math.max(76, Ui.minTouch() + 16)),
			StudsOffset = Vector3.new(0, 2.5, 0), AlwaysOnTop = true, LightInfluence = 0, ResetOnSpawn = false, Active = true,
		}, pg)
		gui = g
		local holder, face = Ui.surface({ Name = "Card", Size = UDim2.fromScale(1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), radius = Theme.radius.normal, elevation = 2, fill = "surface", canvas = false }, g)
		local stroke = face:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = Ui.rgb(C.gold)
		end
		-- key chip: the key on keyboard, an arrow on touch
		local chipHolder, chipFace = Ui.surface({ Name = "Key", Size = UDim2.fromOffset(44, 44), Position = UDim2.fromOffset(12, 16), radius = Theme.radius.small, elevation = 1, fill = "gold", ZIndex = 5 }, face)
		if touch then
			local arrow = Ui.icon("arrowRight", 30, C.inkText, chipFace)
			arrow.AnchorPoint = Vector2.new(0.5, 0.5)
			arrow.Position = UDim2.fromScale(0.5, 0.5)
			arrow.ZIndex = 6
		else
			local key = prompt.KeyboardKeyCode.Name
			Ui.text({ text = if #key == 1 then key else "E", type = "heading", colour = C.inkText, ZIndex = 6 }, chipFace)
		end
		local action = Ui.text({ text = prompt.ActionText, type = "heading", Size = UDim2.new(1, -80, 0, 28), Position = UDim2.fromOffset(68, 8), align = Enum.TextXAlignment.Left, scaled = true, ZIndex = 5 }, face)
		action.Name = "Action"
		Ui.text({ text = prompt.ObjectText, type = "label", colour = C.muted, Size = UDim2.new(1, -80, 0, 22), Position = UDim2.fromOffset(68, 36), align = Enum.TextXAlignment.Left, scaled = true, ZIndex = 5 }, face).Name = "Object"
		-- hold bar along the bottom
		local bar = Ui.frame({ Name = "HoldTrack", Size = UDim2.new(1, -24, 0, 6), Position = UDim2.new(0, 12, 1, -12), BackgroundColor3 = Ui.rgb(C.sunk), ZIndex = 5, Active = false }, face)
		Ui.pill(bar)
		local fill = Ui.frame({ Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = Ui.rgb(C.gold), ZIndex = 6, Active = false }, bar)
		Ui.pill(fill)
		if prompt.HoldDuration <= 0 then
			bar.Visible = false
		end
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
		prompt.PromptButtonHoldBegan:Connect(function()
			if fill.Parent then
				fill.Size = UDim2.fromScale(0, 1)
				Motion.tween(fill, math.max(prompt.HoldDuration, 0.05), "linear", { Size = UDim2.fromScale(1, 1) })
			end
		end)
		prompt.PromptButtonHoldEnded:Connect(function()
			if fill.Parent then
				Motion.cancelAll(fill)
				fill.Size = UDim2.fromScale(0, 1)
			end
		end)
		prompt.Triggered:Connect(function()
			if holder.Parent then
				Motion.punch(holder, 0.1)
			end
		end)
		local _ = chipHolder
	end)
	prompt.PromptHidden:Connect(hide)
	prompt.Destroying:Connect(hide)
end

-- ProximityPromptService fires for every prompt; nothing global is needed, but the require keeps the service loaded.
local _ = ProximityPromptService

return PromptUi
