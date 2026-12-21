--!strict
-- The combo meter (pass 9 game feel): the server's ComboState drawn near the crosshair. A Paintbox block (orange
-- ramp face, ink outline, block edge) with the step ("x4") big, COMBO under it, the banked bonus ("+12") and a bar
-- that drains over the combo window. Each step punches the block (Motion.punch) and climbs the step sound's pitch;
-- the bonus coins fly to the coin plate (Hud.coinBurst).
--
-- Design review (docs/retention9.md 3.7): a phone player at 70 % accuracy breaks combos all the time, so the end is
-- a reward, never a loss: the meter shows the peak and the banked coins, fades gently and plays a soft bank chime.
-- On phones it stays out of the HUD's centre box (Onboarding/HudRects' centre keep-out) and clear of every HUD
-- button, the movement tiles and the fire button (JuiceMath.meterPlace). Hidden with the blaster (panels, centre
-- moments); still counting underneath. Roblox runtime.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any

local CombatCopy = require(script.Parent.CombatCopy)
local FxSettings = require(script.Parent.FxSettings)
local JuiceMath = require(script.Parent.JuiceMath)
local Sfx = require(script.Parent.Sfx)
local StateView = require(script.Parent.StateView)

local Client = script.Parent.Parent
local UI = Client:WaitForChild("UI")
local Blocks7 = require(UI:WaitForChild("Blocks7")) :: any
local Theme7 = require(UI:WaitForChild("Theme7")) :: any
local Motion = require(UI:WaitForChild("Motion")) :: any

local ComboMeter = {}

local SND = Config.Combat.feelSounds
local T = Theme7
local GAP = 8

local meter = JuiceMath.newMeter()
local peak = 0 -- highest step in the current combo
local bankedCoins = 0

local gui: ScreenGui
local root: Frame
local holder: Frame? = nil
local stepLabel: TextLabel? = nil
local subLabel: TextLabel? = nil
local bar: Frame? = nil
local visible = true
local placedAt = -math.huge
local lastForm = ""

local hudRects: any = nil
local hud: any = nil

local function optional(folder: Instance?, name: string): any
	local mod = folder and folder:FindFirstChild(name)
	if mod and mod:IsA("ModuleScript") then
		local ok, m = pcall(require, mod)
		if ok then
			return m
		end
	end
	return false
end

-- Screen rects to stay clear of, in this gui's space: every HUD button and the centre box (HudRects), the movement
-- tiles and the touch fire button.
local function avoidRects(): ({ JuiceMath.Rect }, JuiceMath.Rect?)
	if hudRects == nil then
		hudRects = optional(Client:FindFirstChild("Onboarding"), "HudRects")
	end
	local o = root.AbsolutePosition
	local out: { JuiceMath.Rect } = {}
	local centre: JuiceMath.Rect? = nil
	if hudRects then
		local ok, list = pcall(hudRects.list)
		if ok and type(list) == "table" then
			for _, r in list do
				local rr = { x = r.x - o.X, y = r.y - o.Y, w = r.w, h = r.h }
				if (r :: any).centre then
					centre = rr
				else
					table.insert(out, rr)
				end
			end
		end
	end
	-- the thumbstick lives in the bottom-left on touch (Layout.phoneZones: 35 % wide, the bottom 40 %), and Roblox's
	-- top bar row is theirs (this gui ignores the inset, so its root starts that far above the HUD's space)
	local vs = root.AbsoluteSize
	table.insert(out, { x = 0, y = 0, w = vs.X, h = math.max(36, -o.Y) })
	table.insert(out, { x = 0, y = vs.Y * 0.6, w = vs.X * 0.35, h = vs.Y * 0.4 })
	local pg = Players.LocalPlayer:FindFirstChild("PlayerGui")
	for _, name in { "SplatMovement", "BlasterReticle", "TouchGui" } do
		local g = pg and pg:FindFirstChild(name)
		if g then
			for _, d in g:GetDescendants() do
				if d:IsA("GuiObject") and d.Visible and (d:IsA("GuiButton") or d.Name == "FireButton" or d.Name == "JumpButton") and d.AbsoluteSize.X > 12 then
					local p, s = d.AbsolutePosition, d.AbsoluteSize
					table.insert(out, { x = p.X - o.X, y = p.Y - o.Y, w = s.X, h = s.Y })
				end
			end
		end
	end
	return out, centre
end

local function build(form: string)
	if holder then
		holder:Destroy()
	end
	local w, h = JuiceMath.meterSize(form)
	local hl, face = Blocks7.block(root, {
		ramp = "orange", radius = T.radius.button, outline = T.outline.normal, edge = T.edge.chip,
		Size = UDim2.fromOffset(w, h), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 4, Name = "ComboMeter",
	})
	hl.Visible = false
	stepLabel = Blocks7.text(face, {
		text = "", token = "heading", form = form, colour = T.colours.white, onColour = true, fit = true,
		align = Enum.TextXAlignment.Left, Size = UDim2.new(0.5, -6, 1, -12), Position = UDim2.fromOffset(8, 2), ZIndex = 5,
	})
	subLabel = Blocks7.text(face, {
		text = "", token = "micro", form = form, colour = T.colours.white, onColour = true, fit = true,
		align = Enum.TextXAlignment.Right, Size = UDim2.new(0.5, -6, 1, -12), Position = UDim2.new(0.5, -2, 0, 2), ZIndex = 5,
	})
	local track = Instance.new("Frame")
	track.Name = "Drain"
	track.BackgroundColor3 = Blocks7.rgb(T.colours.ink)
	track.BackgroundTransparency = 0.35
	track.BorderSizePixel = 0
	track.Position = UDim2.new(0, 8, 1, -10)
	track.Size = UDim2.new(1, -16, 0, 4)
	track.ZIndex = 5
	track.Parent = face
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(1, 1)
	fill.ZIndex = 6
	fill.Parent = track
	holder, bar = hl, fill
	lastForm = form
end

local function setTexts(stepN: number, coins: number)
	if stepLabel then
		stepLabel.Text = CombatCopy.render(CombatCopy.comboStep, { n = stepN })
	end
	if subLabel then
		subLabel.Text = if coins > 0 then CombatCopy.render(CombatCopy.comboCoins, { coins = coins }) else string.upper(CombatCopy.comboLabel)
	end
end

local function place(cx: number, cy: number)
	local h = holder
	if not h then
		return
	end
	local vs = root.AbsoluteSize
	local avoid, centre = avoidRects()
	-- the centre box is a keep-out on phones only (the review's rule); elsewhere the meter sits by the crosshair
	-- live2: tablet and PC too (Cameron: the x4 card sat on the crosshair). With no HUD centre box, keep a box round the
	-- crosshair clear so the card lands to a side of it.
	local useCentre = centre
	if useCentre == nil then
		useCentre = { x = cx - 150, y = cy - 110, w = 300, h = 220 }
	end
	local r = JuiceMath.meterPlaceFit(cx, cy, JuiceMath.meterSizes(FxSettings.form()), vs.X, vs.Y, useCentre, avoid, GAP)
	h.Size = UDim2.fromOffset(r.w, r.h)
	h.Position = UDim2.fromOffset(r.x + r.w / 2, r.y + r.h / 2)
end

-- From the server (Remotes.ComboState) after every blaster tame.
function ComboMeter.onState(combo: number, coins: number, banked: number, window: number)
	if not StateView.tutorialDone() then
		return -- onb1: the first minutes show one thing at a time; the bonus coins still land
	end
	local now = os.clock()
	local wasLive = meter.phase == "Live"
	if JuiceMath.meterTame(meter, combo, coins, window, now) then
		if not wasLive then
			peak = 0
		end
		peak = math.max(peak, meter.count)
		bankedCoins = if type(banked) == "number" then banked else bankedCoins + meter.coins
		setTexts(meter.count, meter.coins)
		placedAt = -math.huge -- re-place on the next frame
		local h = holder
		if h then
			h.Visible = visible
			for _, d in h:GetDescendants() do
				if d:IsA("TextLabel") then
					d.TextTransparency = 0
				end
			end
			Motion.punch(h, 0.14)
		end
		Sfx.cue(SND.comboStep, nil, JuiceMath.comboPitch(meter.count))
		local fly = JuiceMath.comboFly(meter.count, meter.coins)
		if fly > 0 then
			if hud == nil then
				hud = optional(UI, "Hud")
			end
			if hud and type(hud.coinBurst) == "function" and h then
				-- viewport space, like Cinematics' creatureScreen (this gui ignores the inset)
				pcall(hud.coinBurst, fly, nil, h.AbsolutePosition - root.AbsolutePosition + h.AbsoluteSize * 0.5)
			end
			Sfx.cue(SND.comboCoins)
		end
	end
end

-- Blaster shown or hidden (panels, centre moments): the meter follows; the combo keeps counting underneath.
function ComboMeter.setVisible(on: boolean)
	visible = on
	if holder and meter.phase ~= "Hidden" then
		holder.Visible = on
	end
end

-- Every frame with the crosshair's screen point (the reticle's own space).
function ComboMeter.step(cx: number, cy: number)
	local form = FxSettings.form()
	if form ~= lastForm then
		build(form)
	end
	local h = holder
	if not h then
		return
	end
	local now = os.clock()
	local before = meter.phase
	local phase, v = JuiceMath.meterStep(meter, now)
	if phase == "Hidden" then
		h.Visible = false
		return
	end
	if before == "Live" and phase == "Breaking" then
		-- the gentle end: show the peak and the banked coins, a soft chime, no shake
		setTexts(peak, bankedCoins)
		Sfx.cue(SND.comboBreak)
	end
	h.Visible = visible
	if bar then
		bar.Size = UDim2.fromScale(if phase == "Live" then v else 0, 1)
	end
	if phase == "Breaking" then
		for _, d in h:GetDescendants() do
			if d:IsA("TextLabel") then
				d.TextTransparency = v
			end
		end
		local face = h:FindFirstChild("Face")
		if face and face:IsA("GuiObject") then
			face.BackgroundTransparency = v
		end
		h.BackgroundTransparency = v
	else
		h.BackgroundTransparency = 0
		local face = h:FindFirstChild("Face")
		if face and face:IsA("GuiObject") then
			face.BackgroundTransparency = 0
		end
	end
	if now - placedAt > 1 then
		placedAt = now
		place(cx, cy)
	end
end

function ComboMeter.start()
	gui = Instance.new("ScreenGui")
	gui.Name = "SplatCombo"
	gui.IgnoreGuiInset = true -- the reticle's space (crosshair points come from it)
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 1 -- with the reticle: under every panel and cinematic
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	build(FxSettings.form())
end

return ComboMeter
