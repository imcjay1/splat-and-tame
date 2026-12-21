--!strict
-- The touch sprint and auto-run tiles (14 Dec movement; design note docs/ui_polish8.md). Square Paintbox HUD tiles
-- with the rail tiles' anatomy: ink plate, 3 px outline, 5 px block edge, radius 16, 3D icon, a micro caption. "On" is
-- the orange ramp face with a slow breathe and nothing else; "off" is the ink plate; a remembered auto-run (the player
-- uses it, saved) adds an orange outline to the ink plate. Never circles (the fire button's translucent disc breaks
-- "everything is a block"). Touch only: on PC there are no on-screen movement buttons.
--
-- The gui copies the HUD's frame (CoreUISafeInsets and the HUD's UIScale, like XpBar), so MovementLayout.place works
-- in the HUD's design px next to Layout.hud. Shown while Roblox's touch jump button is on screen; hidden while a
-- panel or centre moment is up (like the fire button). Roblox runtime.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local MovementCopy = require(script.Parent.MovementCopy)
local MovementLayout = require(script.Parent.MovementLayout)

local UI = script.Parent.Parent:WaitForChild("UI")
local Blocks7 = require(UI:WaitForChild("Blocks7")) :: any
local Theme7 = require(UI:WaitForChild("Theme7")) :: any
local Motion = require(UI:WaitForChild("Motion")) :: any
local Layout = require(UI:WaitForChild("Layout")) :: any
local FeatureGateClient = require(UI:WaitForChild("FeatureGateClient")) :: any

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any

local TouchButtons = {}

local T = Theme7
local player = Players.LocalPlayer

type Button = { frame: Frame, icon: string, caption: string, on: boolean, lit: boolean, onTap: () -> (), breathe: any }

local gui: ScreenGui
local root: Frame
local rootScale: UIScale
local buttons: { [string]: Button } = {}
local hudModule: any = nil

-- The HUD's tap-only drop-downs (Hud.dropDownOpen), false while the HUD is not loaded.
local function dropDownBusy(within: number): boolean
	if hudModule == nil then
		local mod = UI:FindFirstChild("Hud")
		if mod and mod:IsA("ModuleScript") then
			local ok, m = pcall(require, mod)
			hudModule = if ok then m else false
		end
	end
	if hudModule and type((hudModule :: any).dropDownOpen) == "function" then
		local ok, v = pcall((hudModule :: any).dropDownOpen, within)
		return ok and v == true
	end
	return false
end

local function draw(b: Button)
	if b.breathe then
		pcall(function()
			b.breathe:cancel(false)
		end)
		b.breathe = nil
	end
	b.frame:ClearAllChildren()
	local size = b.frame.Size.X.Offset
	local holder, face = Blocks7.block(b.frame, {
		ramp = if b.on then "orange" else "plate", radius = T.radius.card, outline = T.outline.normal, edge = T.edge.hud,
		Size = UDim2.fromScale(1, 1), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 2,
	})
	if b.lit and not b.on then
		-- remembered but not running (the player uses auto-run): the ink plate keeps its face, the outline turns orange
		local outline = holder:FindFirstChildOfClass("UIStroke")
		if outline then
			outline.Color = Blocks7.rgb(T.ramp("orange").base)
		end
	end
	local icon = Blocks7.icon(b.icon, math.floor(size * 0.6), face)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.42)
	icon.ZIndex = 3
	Blocks7.text(face, {
		text = b.caption, token = "micro", form = "phone", colour = T.colours.white, onColour = true, fit = true,
		Size = UDim2.new(1, -6, 0, 14), Position = UDim2.new(0.5, 0, 1, -3), AnchorPoint = Vector2.new(0.5, 1), ZIndex = 3,
	})
	local hit = Instance.new("TextButton")
	hit.Name = "Hit"
	hit.BackgroundTransparency = 1
	hit.Text = ""
	hit.AutoButtonColor = false
	hit.Size = UDim2.fromScale(1, 1)
	hit.ZIndex = 10
	hit.Parent = b.frame
	Blocks7.pressable(hit, face)
	hit.Activated:Connect(function()
		-- a tap meant for the HUD's fan or gate detail (drawn over the tiles) never toggles sprint or auto-run
		if dropDownBusy(0.35) then
			return
		end
		b.onTap()
	end)
	if b.on then
		b.breathe = Motion.breathe(holder, { period = Config.Movement.touchButton.breatheSeconds, peak = 1.04 })
	end
end

local function make(name: string, icon: string, caption: string, onTap: () -> ()): Button
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromOffset(56, 56)
	f.Visible = false
	f.Parent = root
	local b: Button = { frame = f, icon = icon, caption = caption, on = false, lit = false, onTap = onTap, breathe = nil }
	draw(b)
	return b
end

local function visibleChain(obj: Instance, stop: Instance): boolean
	local o: Instance? = obj
	while o and o ~= stop do
		if o:IsA("GuiObject") and not o.Visible then
			return false
		end
		o = o.Parent
	end
	return true
end

-- The HUD's slot count and options, for the same Layout.hud the HUD draws (Hud is required lazily: it is the UI
-- role's module and may not be loaded yet when movement starts).
local function hudRects(info: any): any
	if hudModule == nil then
		local mod = UI:FindFirstChild("Hud")
		if mod and mod:IsA("ModuleScript") then
			local ok, m = pcall(require, mod)
			hudModule = if ok then m else false
		end
	end
	local count, opts = 6, { quest = true, utility = 4, players = true }
	if hudModule then
		local ok, c, o = pcall(function()
			return hudModule.buttonCount(), hudModule.layoutOpts()
		end)
		if ok and type(c) == "number" then
			count, opts = c, o
		end
	end
	return Layout.hud(info, count, opts)
end

function TouchButtons.start(onSprint: () -> (), onAutoRun: () -> ())
	gui = Instance.new("ScreenGui")
	gui.Name = "SplatMovement"
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets -- the HUD's frame
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 9 -- under the HUD (10), so its tap-only drop-downs draw over the tiles
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = gui
	rootScale = Instance.new("UIScale")
	rootScale.Parent = root
	buttons.sprint = make("SprintTile", "lightning", MovementCopy.sprint, onSprint)
	buttons.autoRun = make("AutoRunTile", "stat_speed", MovementCopy.autoRun, onAutoRun)
	gui.Parent = player:WaitForChild("PlayerGui")
end

function TouchButtons.setState(key: string, on: boolean)
	local b = buttons[key]
	if b and b.on ~= on then
		b.on = on
		draw(b)
	end
end

-- "Highlighted": the feature is in use this account (saved), shown as an orange outline while not running.
function TouchButtons.setHighlight(key: string, lit: boolean)
	local b = buttons[key]
	if b and b.lit ~= lit then
		b.lit = lit
		draw(b)
	end
end

-- QA ui8 (phone coverage 16.7 %): AUTO only appears once the player has walked for a few seconds this session (or
-- already uses auto-run: the remembered, highlighted state). A new player at spawn sees SPRINT alone.
local AUTO_AFTER = 5
local walked = 0
local autoPopped = false
local lastTick = os.clock()
local function autoAvailable(): boolean
	local now = os.clock()
	local dt = math.min(now - lastTick, 1)
	lastTick = now
	local b = buttons.autoRun
	if walked < AUTO_AFTER then
		local ch = player.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if hum and hum.MoveDirection.Magnitude > 0.1 then
			walked += dt
		end
	end
	return walked >= AUTO_AFTER or (b ~= nil and (b.lit or b.on))
end

-- Called a few times a second: place above the jump keep-out, or hide (also while a HUD drop-down is open over them).
function TouchButtons.update(allowed: boolean)
	if not gui then
		return
	end
	local pg = player:FindFirstChild("PlayerGui")
	local tg = pg and pg:FindFirstChild("TouchGui")
	local jump = tg and tg:FindFirstChild("JumpButton", true)
	local size = gui.AbsoluteSize
	local show = allowed and not dropDownBusy(0) and UserInputService.TouchEnabled and tg ~= nil and tg:IsA("ScreenGui") and tg.Enabled
		and jump ~= nil and jump:IsA("GuiObject") and jump.AbsoluteSize.X > 0 and visibleChain(jump, tg)
		and size.X >= 10 and size.Y >= 10
	if not show then
		for _, b in buttons do
			b.frame.Visible = false
		end
		return
	end
	local info = Layout.compute(size.X, size.Y, true, nil)
	rootScale.Scale = info.scale
	root.Size = UDim2.fromScale(1 / info.scale, 1 / info.scale)
	local hud = hudRects(info)
	local S = Layout.SPACING
	local tb = Config.Movement.touchButton
	-- the live jump button in this gui's design px (on tablets it reaches above the 180 pt keep-out)
	local jp, js, rp = jump.AbsolutePosition, jump.AbsoluteSize, root.AbsolutePosition
	local jumpRect = { x = (jp.X - rp.X) / info.scale, y = (jp.Y - rp.Y) / info.scale, w = js.X / info.scale, h = js.Y / info.scale }
	local placed = MovementLayout.place(info, Layout.keepOuts(info, true)[2], MovementLayout.avoidFrom(hud), MovementLayout.tokensFor(info, tb, S), jumpRect)
	local autoOn = autoAvailable()
	for key, r in { sprint = placed.sprint, autoRun = placed.autoRun } :: { [string]: MovementLayout.Rect } do
		local b = buttons[key]
		local resized = math.abs(b.frame.Size.X.Offset - r.w) > 0.5
		b.frame.Position = UDim2.fromOffset(r.x, r.y)
		b.frame.Size = UDim2.fromOffset(r.w, r.h)
		-- onb1: not in the tutorial: a new thumb gets the stick, the paint button and jump, nothing else to wonder about
		local want = (key ~= "autoRun" or autoOn) and FeatureGateClient.isUnlocked("tutorial")
		if want and key == "autoRun" and not autoPopped then
			autoPopped = true -- its first appearance pops in; later shows are plain
			Motion.popIn(b.frame)
		end
		b.frame.Visible = want
		if resized then
			draw(b)
		end
	end
end

return TouchButtons
