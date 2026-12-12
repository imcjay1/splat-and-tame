--!strict
-- Gamepad navigation for the main panels. When a panel opens while the last input was a gamepad, focus moves to its
-- first button (reading order) so the D-pad and stick walk the panel; B closes it; Y focuses the HUD side buttons when
-- nothing is open. Buttons are GuiButtons, so Roblox's own selection handles the movement; a gold rounded outline
-- replaces the default white box. Roblox runtime; the choices are PadNavModel (Lune-tested).

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local PadNavModel = require(script.Parent.PadNavModel)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.UiKit)

local PadNav = {}

local onGamepad = false
local wasOpen = false
local outline: Frame? = nil

local function selectionImage(): Frame
	if outline then
		return outline
	end
	local f = Instance.new("Frame")
	f.Name = "PadSelection"
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromScale(1, 1)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.radius.normal)
	corner.Parent = f
	local stroke = Instance.new("UIStroke")
	stroke.Color = Ui.rgb(Theme.grad.gold.top)
	stroke.Thickness = 4
	stroke.Parent = f
	outline = f
	return f
end

local function collect(root: GuiObject): ({ PadNavModel.Item }, { [number]: GuiButton })
	local items: { PadNavModel.Item } = {}
	local byId: { [number]: GuiButton } = {}
	local win = root.AbsoluteSize
	for _, d in root:GetDescendants() do
		if d:IsA("GuiButton") then
			local item: PadNavModel.Item = {
				id = #items + 1, x = d.AbsolutePosition.X, y = d.AbsolutePosition.Y, w = d.AbsoluteSize.X, h = d.AbsoluteSize.Y,
				visible = d.Visible and d:IsDescendantOf(game), selectable = d.Selectable,
			}
			if not PadNavModel.coversWindow(item, win.X, win.Y) then
				table.insert(items, item)
				byId[item.id] = d
			end
		end
	end
	return items, byId
end

-- Focus the first button of `root` (a panel window or the HUD side block).
function PadNav.focus(root: GuiObject?)
	if not root then
		return
	end
	local items, byId = collect(root)
	local id = PadNavModel.first(items)
	if id and byId[id] then
		GuiService.SelectedObject = byId[id]
	end
end

function PadNav.release()
	GuiService.SelectedObject = nil
end

-- panels: the Panels module (isOpen, window, close). hudRoot: a function returning the HUD side block to focus on Y.
function PadNav.init(panels: any, hudRoot: () -> GuiObject?)
	onGamepad = PadNavModel.isGamepad(UserInputService:GetLastInputType().Name)
	UserInputService.LastInputTypeChanged:Connect(function(t)
		onGamepad = PadNavModel.isGamepad(t.Name)
		if not onGamepad and GuiService.SelectedObject ~= nil then
			GuiService.SelectedObject = nil -- back to touch or mouse: no stray gamepad highlight
		end
	end)
	GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
		local s = GuiService.SelectedObject
		if s and s:IsA("GuiObject") and s.SelectionImageObject == nil then
			s.SelectionImageObject = selectionImage()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.15)
			local open = panels.isOpen()
			local what = PadNavModel.step(onGamepad, wasOpen, open)
			wasOpen = open
			if what == "focus" then
				task.wait(0.25) -- the content staggers in after the window opens
				PadNav.focus(panels.window())
			elseif what == "release" then
				PadNav.release()
			end
		end
	end)
	-- B closes the open panel; Y puts the focus on the HUD buttons. Sunk only while a panel is open (B) so the
	-- default back behaviour is untouched otherwise.
	ContextActionService:BindActionAtPriority("SplatPadBack", function(_, state)
		if state == Enum.UserInputState.Begin and panels.isOpen() then
			panels.close()
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB)
	ContextActionService:BindActionAtPriority("SplatPadHud", function(_, state)
		if state == Enum.UserInputState.Begin and not panels.isOpen() then
			PadNav.focus(hudRoot())
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.Medium.Value, Enum.KeyCode.ButtonY)
end

return PadNav
