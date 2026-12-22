--!strict
-- The onboarding's two screen layers (Roblox runtime):
--   coach   DisplayOrder 19, under panels (20) and popups (22): the coach line and the "You're ready" moment;
--           scaled with the HUD (Ui.scale) so it matches the rest of the interface.
--   pointer DisplayOrder 21, over panels so it can point inside one: the HUD ring and bouncing pointer, in raw
--           screen pixels because it frames real buttons.
-- Neither ever takes a tap: every frame is Active = false.

local Players = game:GetService("Players")

local UI = script.Parent.Parent:WaitForChild("UI")
local Ui: any = require(UI:WaitForChild("UiKit"))

local Layers = {}

local coachRoot: Frame? = nil
local coachScale: UIScale? = nil
local pointerRoot: Frame? = nil

local function screen(name: string, order: number): ScreenGui
	return Ui.make("ScreenGui", {
		-- the same insets as the HUD and Notify, so HUD rects (Targets.hud) line up and nothing reaches the top bar row
		Name = name, ResetOnSpawn = false, IgnoreGuiInset = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets, DisplayOrder = order,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))
end

function Layers.coach(): Frame
	if coachRoot then
		return coachRoot
	end
	local gui = screen("SplatOnboardingCoach", 19)
	local root = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, gui)
	-- never takes a tap: a HUD tile under the bubble must still work (QA ui7c B1)
	pcall(function()
		(root :: any).Interactable = false
	end)
	coachScale = Ui.make("UIScale", { Scale = 1 }, root)
	coachRoot = root
	Layers.applyScale()
	return root
end

-- Keeps the coach layer at the HUD's scale (call after a layout change).
function Layers.applyScale()
	local root, sc = coachRoot, coachScale
	if root and sc then
		local s = Ui.scale()
		if type(s) ~= "number" or s <= 0 then
			s = 1
		end
		sc.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
	end
end

function Layers.pointer(): Frame
	if pointerRoot then
		return pointerRoot
	end
	local gui = screen("SplatOnboardingPointer", 21)
	local root = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, gui)
	pcall(function()
		(root :: any).Interactable = false
	end)
	pointerRoot = root
	return root
end

-- The skill tree is its own full screen (order 23), not a panel: the pointer goes over it while the tree is what it points into.
function Layers.pointerOverTree(on: boolean)
	local gui = Layers.pointer().Parent
	local order = if on then 24 else 21
	if gui and gui:IsA("ScreenGui") and gui.DisplayOrder ~= order then
		gui.DisplayOrder = order
	end
end

-- The coach layer's size in its own (design) pixels.
function Layers.coachSize(): Vector2
	local root = Layers.coach()
	local s = coachScale and coachScale.Scale or 1
	return root.AbsoluteSize / s
end

return Layers
