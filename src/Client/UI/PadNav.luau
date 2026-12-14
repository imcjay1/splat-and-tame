--!strict
-- Gamepad navigation for the main panels. When a panel opens while the last input was a gamepad, focus moves to its
-- first button (reading order) so the D-pad and stick walk the panel; B closes it (see Panels); Y focuses the HUD side buttons when
-- nothing is open. Buttons are GuiButtons, so Roblox's own selection handles the movement; a gold rounded outline
-- replaces the default white box. Roblox runtime; the choices are PadNavModel (Lune-tested).

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local RunService = game:GetService("RunService")

local Motion = require(script.Parent.Motion)
local PadNavModel = require(script.Parent.PadNavModel)
local Theme7 = require(script.Parent.Theme7)
local Ui = require(script.Parent.UiKit)

local PadNav = {}

local onGamepad = false
local wasOpen = false
local outline: Frame? = nil

-- The selection ring (pass 9; brand: thick, the brand blue, gently animated). A 5 px blue line sitting 4 px outside
-- the button, with a thin white line outside that so it reads on any face colour. It breathes in thickness
-- (PadNavModel.ringThickness); reduced motion holds it still. One shared ring: its corner follows the button's.
local ringStroke: UIStroke? = nil
local ringCorner: UICorner? = nil
local haloCorner: UICorner? = nil
local function selectionImage(): Frame
	if outline then
		return outline
	end
	local R = PadNavModel.ring
	local f = Instance.new("Frame")
	f.Name = "PadSelection"
	f.BackgroundTransparency = 1
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.Size = UDim2.new(1, R.inset * 2, 1, R.inset * 2)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme7.radius.button + R.inset)
	corner.Parent = f
	local stroke = Instance.new("UIStroke")
	stroke.Color = Ui.rgb(Theme7.accent.blue.base)
	stroke.Thickness = R.thickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = f
	local halo = Instance.new("Frame")
	halo.Name = "Halo"
	halo.BackgroundTransparency = 1
	halo.AnchorPoint = Vector2.new(0.5, 0.5)
	halo.Position = UDim2.fromScale(0.5, 0.5)
	halo.Size = UDim2.new(1, (R.max + 1) * 2, 1, (R.max + 1) * 2)
	halo.Parent = f
	local hc = Instance.new("UICorner")
	hc.CornerRadius = UDim.new(0, Theme7.radius.button + R.inset + R.max + 1)
	hc.Parent = halo
	local hs = Instance.new("UIStroke")
	hs.Color = Color3.new(1, 1, 1)
	hs.Thickness = R.halo
	hs.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	hs.Parent = halo
	outline, ringStroke, ringCorner, haloCorner = f, stroke, corner, hc
	return f
end

-- The ring takes the selected button's corner radius, so it hugs a pill, a card or a square tile alike.
local function fitRing(target: GuiObject)
	local R = PadNavModel.ring
	local c = target:FindFirstChildOfClass("UICorner")
	local px = if c then math.min(c.CornerRadius.Offset, target.AbsoluteSize.Y / 2) else Theme7.radius.button
	if ringCorner and haloCorner then
		ringCorner.CornerRadius = UDim.new(0, px + R.inset)
		haloCorner.CornerRadius = UDim.new(0, px + R.inset + R.max + 1)
	end
end

local function collect(root: GuiObject): ({ PadNavModel.Item }, { [number]: GuiButton })
	local items: { PadNavModel.Item } = {}
	local byId: { [number]: GuiButton } = {}
	local win = root.AbsoluteSize
	for _, d in root:GetDescendants() do
		if d:IsA("GuiButton") then
			local item: PadNavModel.Item = {
				id = #items + 1, x = d.AbsolutePosition.X, y = d.AbsolutePosition.Y, w = d.AbsoluteSize.X, h = d.AbsoluteSize.Y,
				visible = d.Visible and d:IsDescendantOf(game), selectable = d.Selectable and d.Active ~= false,
				-- the primary action is the green button (UiKit records the colour a face was built with)
				primary = PadNavModel.isPrimaryVariant(d:GetAttribute("Variant")),
				close = d.Name == "Close" or (d.Parent ~= nil and d.Parent.Name == "Close"),
			}
			-- a button that is not on screen (scrolled away, a hidden ancestor) cannot be where selection starts
			local anc: Instance? = d.Parent
			while anc and anc ~= root do
				if anc:IsA("GuiObject") and not anc.Visible then
					item.visible = false
					break
				end
				anc = anc.Parent
			end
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
	local id = PadNavModel.start(items) -- the primary action when there is one (pass 9)
	if id and byId[id] then
		GuiService.SelectedObject = byId[id]
	end
end

function PadNav.release()
	GuiService.SelectedObject = nil
end

-- panels: the Panels module (isOpen, window, close). hudRoot: a function returning the HUD side block to focus on Y.
function PadNav.init(panels: any, hudRoot: () -> GuiObject?, utilityRoot: (() -> GuiObject?)?)
	onGamepad = PadNavModel.isGamepad(UserInputService:GetLastInputType().Name)
	UserInputService.LastInputTypeChanged:Connect(function(t)
		onGamepad = PadNavModel.isGamepad(t.Name)
		if not onGamepad and GuiService.SelectedObject ~= nil then
			GuiService.SelectedObject = nil -- back to touch or mouse: no stray gamepad highlight
		end
	end)
	GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
		local s = GuiService.SelectedObject
		if s and s:IsA("GuiObject") then
			if s.SelectionImageObject == nil then
				s.SelectionImageObject = selectionImage()
			end
			fitRing(s)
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
	-- the ring breathes (and holds still under reduced motion)
	RunService.RenderStepped:Connect(function()
		if ringStroke and GuiService.SelectedObject ~= nil then
			ringStroke.Thickness = PadNavModel.ringThickness(os.clock(), Motion.isReduced())
		end
	end)
	-- LB / RB switch tabs in the open panel; with no panel open, D-pad left goes to the rail and D-pad right to the
	-- utility row (then the D-pad walks the buttons), and B lets go of a HUD selection. PadNavModel.action decides.
	local function onPad(_: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		local what = PadNavModel.action(input.KeyCode.Name, panels.isOpen(), GuiService.SelectedObject ~= nil)
		if what == "tabPrev" or what == "tabNext" then
			local index, count = 1, 0
			if panels.tabInfo then
				index, count = panels.tabInfo()
			end
			local nextTab = PadNavModel.tabStep(index, count, if what == "tabPrev" then -1 else 1)
			if nextTab and panels.setTab(nextTab) then
				task.delay(0.3, function()
					if panels.isOpen() and onGamepad then
						PadNav.focus(panels.window()) -- the new tab's content: start on its primary again
					end
				end)
			end
			return Enum.ContextActionResult.Sink
		elseif what == "rail" then
			PadNav.focus(hudRoot())
			return Enum.ContextActionResult.Sink
		elseif what == "utility" then
			PadNav.focus(if utilityRoot then utilityRoot() else hudRoot())
			return Enum.ContextActionResult.Sink
		elseif what == "clear" then
			PadNav.release()
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end
	ContextActionService:BindActionAtPriority("SplatPadNav", onPad, false, Enum.ContextActionPriority.Medium.Value,
		Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1, Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight, Enum.KeyCode.ButtonB)
	-- B closes the open panel through Panels.requestClose (bound in Panels.init with Escape, so every close route is one
	-- path). Y puts the focus on the HUD buttons.
	ContextActionService:BindActionAtPriority("SplatPadHud", function(_, state)
		if state == Enum.UserInputState.Begin and not panels.isOpen() then
			PadNav.focus(hudRoot())
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.Medium.Value, Enum.KeyCode.ButtonY)
end

return PadNav
