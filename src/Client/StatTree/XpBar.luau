--!strict
-- The XP bar and level badge on the HUD (pass 4, restyled for pass 7 "Paintbox": a violet striped fill on an ink
-- track with the level as a chunky violet block; docs/ui_brand.md section 11). Always on from the first tame: the badge
-- with the bar running out of it along the bottom edge, clear of the fire thumb and the side buttons (XpModel.rect).
-- Gains fill with a spring, a level-up fills to the end, flashes, pops the badge and starts again from empty.
-- Tapping it opens the Skills panel; the badge shows unspent skill points.
--
-- It lives in its own ScreenGui with the HUD's insets and scale, because Hud.luau belongs to the retention builder.
-- XpBar.mount(parent) exists so the HUD can adopt it later without changes here.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Audio = require(UI:WaitForChild("Audio"))
local Deps = require(UI:WaitForChild("Deps"))
local FeatureGateClient = require(UI:WaitForChild("FeatureGateClient")) :: any
local Format = require(UI:WaitForChild("Format"))
local HudSlots = require(UI:WaitForChild("HudSlots"))
local Layout = require(UI:WaitForChild("Layout"))
local Motion = require(UI:WaitForChild("Motion"))
local Theme7 = require(UI:WaitForChild("Theme7"))
local Ui: any = require(UI:WaitForChild("UiKit"))

local Draw = require(script.Parent.TreeDraw)

local TreeController = require(script.Parent.TreeController)
local TreeCopy = require(script.Parent.TreeCopy)
local XpModel = require(script.Parent.XpModel)

local XpBar = {}

local T7: any = Theme7
local C = T7.colours
local VIOLET = T7.ramp(T7.role.skill)
local PROGRESSION: any = Deps.Config.Progression

local gui: ScreenGui? = nil
local root: Frame
local rootScale: UIScale
local widget: any
local bar: any
local barHolder: Frame
local badgeFace: any
local levelLabel: TextLabel
local xpLabel: TextLabel
local flashFrame: Frame
local pointsBadge: any

local shownLevel = 1
local shownRatio = 0
local playing = false
local queued = false
local token = 0
local lastFloat = 0

local function xpText(xp: number, need: number): string
	if need <= 0 then
		return TreeCopy.ui.maxLevel
	end
	return Format.abbreviate(math.floor(xp), false) .. " / " .. Format.abbreviate(need, false) .. " " .. TreeCopy.ui.xp
end

local function setLevelText(level: number)
	levelLabel.Text = tostring(level)
end

local function target(): (number, number, number, number)
	local c = TreeController.ctx()
	local need = XpModel.need(PROGRESSION, c.level)
	return c.level, XpModel.ratio(c.xp, need), c.xp, need
end

-- The bar's own beat: badge number, pop and flash. The "LEVEL N" text and the chime are retention's level-up
-- moment (Client/Retention), so a level-up shows one banner and plays one sound (review #7).
local function levelUpBeat(level: number)
	setLevelText(level)
	Motion.pop(badgeFace.Parent, { peak = 1.3 })
	flashFrame.BackgroundTransparency = 0.1
	Motion.tween(flashFrame, 0.35, "exit", { BackgroundTransparency = 1 })
	task.delay(0.5, function()
		flashFrame.BackgroundTransparency = 1 -- a cut tween left the whole bar white (seen in Studio, 21 Dec)
	end)
end

-- Plays the fills from what is shown to the current state, one level at a time. A change that lands while a run
-- is playing queues exactly one more run.
local function play()
	if playing then
		queued = true
		return
	end
	local level, ratio, xp, need = target()
	local steps = XpModel.steps(shownLevel, shownRatio, level, ratio)
	xpLabel.Text = xpText(xp, need)
	if #steps == 1 and steps[1].from == steps[1].to then
		shownLevel, shownRatio = level, ratio
		setLevelText(level)
		bar.set(ratio, false)
		return
	end
	playing = true
	token += 1
	local mine = token
	local i = 0
	local function nextStep()
		if mine ~= token or not widget.Parent then
			playing = false
			return
		end
		i += 1
		local st = steps[i]
		if not st then
			playing = false
			shownLevel, shownRatio = level, ratio
			if queued then
				queued = false
				play()
			end
			return
		end
		bar.set(st.from, false)
		bar.set(st.to, true)
		if st.levelUp then
			task.delay(0.3, function()
				if mine == token then
					levelUpBeat(st.level)
					task.delay(0.22, nextStep)
				end
			end)
		else
			if st.to > st.from then
				Motion.punch(barHolder, 0.04)
			end
			task.delay(0.32, nextStep)
		end
	end
	nextStep()
end

local function refreshPoints()
	local c = TreeController.ctx()
	local n = if c.featureOpen then c.pointsLeft else 0
	if n > 0 then
		pointsBadge.set(n)
	else
		pointsBadge.show(false)
	end
end

local function build(parent: Instance)
	local H, BH = XpModel.HEIGHT, XpModel.BAR_H
	widget = Ui.make("TextButton", {
		Name = "XpBar", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromOffset(300, H), ZIndex = 3,
	}, parent)
	barHolder = Ui.make("Frame", {
		Name = "Bar", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, H - 14, 0.5, 0),
		Size = UDim2.new(1, -(H - 14), 0, BH), ZIndex = 3, Active = false,
	}, widget)
	bar = Ui.progress(barHolder, { ratio = 0, variant = "button", height = BH, stripes = true, stroke = T7.component.progress.outline })
	-- Paintbox colours over the kit bar: an ink track and the skill violet for the fill
	bar.frame.BackgroundColor3 = Draw.rgb(C.plate)
	local fillGradient = bar.fill:FindFirstChildOfClass("UIGradient")
	if fillGradient then
		fillGradient.Color = ColorSequence.new(Draw.rgb(VIOLET.top), Draw.rgb(VIOLET.bottom))
	end
	flashFrame = Ui.make("Frame", {
		Name = "Flash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1,
		BorderSizePixel = 0, ZIndex = 5, Active = false,
	}, bar.frame)
	Ui.pill(flashFrame)
	xpLabel = Draw.text(bar.frame, {
		Name = "Xp", text = "", size = 12, font = "bodyBold", onColour = true, fit = 10, Size = UDim2.new(1, -24, 1, 0),
		Position = UDim2.fromOffset(18, 0), ZIndex = 6,
	})
	-- the level badge: a violet block, the number white with the ink stroke
	local holder, face = Draw.block(widget, {
		Name = "Level", Size = UDim2.fromOffset(H, H), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), ZIndex = 4,
		ramp = VIOLET, radius = T7.radius.button, outline = T7.outline.normal, edge = T7.edge.chip + 1,
	})
	badgeFace = face
	Draw.text(face, {
		Name = "Lv", text = TreeCopy.ui.level, size = 10, font = "bodyBold", colour = C.paper, Size = UDim2.new(1, 0, 0, 11),
		Position = UDim2.fromOffset(0, 3), ZIndex = 6,
	})
	levelLabel = Draw.text(face, {
		Name = "Number", text = "1", size = 20, font = "display", onColour = true, fit = 11, Size = UDim2.new(1, -6, 0, 22),
		Position = UDim2.fromOffset(3, 13), ZIndex = 6,
	})
	pointsBadge = Ui.badge(holder)
	widget.Activated:Connect(function()
		-- QA4: after Skills opens, a tap opens the tree only through OpenGuard (TreeController.open)
		-- onb7 (Cameron: "nothing comes up when clicking my level"): before that it says what is missing
		if not TreeController.featureOpen() then
			Motion.shake(badgeFace.Parent, { amplitude = 3, flash = false })
			Audio.play("denied", 0.4)
			-- over the badge, not a toast: the tutorial holds toasts back
			local c = TreeController.ctx()
			local text = if c.level < c.unlockLevel then TreeCopy.render(TreeCopy.ui.lockedLevel, { level = c.unlockLevel }) else TreeCopy.ui.lockedGate
			local at = badgeFace.AbsolutePosition + Vector2.new(badgeFace.AbsoluteSize.X / 2, -10)
			Motion.floatText(at, text, VIOLET.top, { size = 20, hud = true })
			return
		end
		Motion.punch(badgeFace.Parent, 0.1)
		Audio.play("uiClick", 0.5)
		TreeController.open(nil)
	end)
end

-- Once the HUD has adopted the widget (XpBar.mount) its place is the HUD's business: this layout stands down.
local mountParent: Instance? = nil

local function applyLayout()
	local g = gui
	if not g or mountParent then
		return
	end
	local size = g.AbsoluteSize
	if size.X < 10 or size.Y < 10 then
		return
	end
	local touch = UserInputService.TouchEnabled
	local info = Layout.compute(size.X, size.Y, touch, nil)
	rootScale.Scale = info.scale
	root.Size = UDim2.fromScale(1 / info.scale, 1 / info.scale)
	local hud = Layout.hud(info, math.max(1, HudSlots.count()), { quest = true })
	local r = XpModel.rect(info.viewW, info.viewH, info.margin, info.form ~= "desktop", hud.side, hud.fireZone.x)
	widget.Position = UDim2.fromOffset(r.x, r.y)
	widget.Size = UDim2.fromOffset(r.w, r.h)
end

-- Puts the widget inside a frame the caller sizes (for a HUD that wants to own its place).
-- Works before XpBar.start too: the widget is seated in `parent` as soon as it exists.
function XpBar.mount(parent: Instance)
	mountParent = parent
	if widget then
		widget.Parent = parent
		widget.Position = UDim2.new()
		widget.Size = UDim2.fromScale(1, 1)
		if gui then
			gui.Enabled = false
		end
	end
end

function XpBar.start()
	if gui then
		return
	end
	local g = Ui.make("ScreenGui", {
		Name = "SplatXp", ResetOnSpawn = false, IgnoreGuiInset = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		DisplayOrder = 9, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))
	gui = g
	root = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, g)
	rootScale = Ui.make("UIScale", { Scale = 1 }, root)
	build(root)

	local level, ratio, xp, need = target()
	shownLevel, shownRatio = level, ratio
	setLevelText(level)
	bar.set(ratio, false)
	xpLabel.Text = xpText(xp, need)
	refreshPoints()
	applyLayout()
	if mountParent then
		XpBar.mount(mountParent)
	end
	g:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout)
	HudSlots.onChanged(applyLayout)
	Motion.popIn(widget, { delay = 0.4 })

	FeatureGateClient.onChanged(refreshPoints) -- the first gate opens Skills, and with it the points badge
	TreeController.onChanged(function()
		play()
		refreshPoints()
	end)
	-- "+12 XP" over the badge, at most twice a second (the server already batches tames)
	Deps.Net.onEvent("XpGained", function(amount: number, _reason: string)
		local now = os.clock()
		if type(amount) ~= "number" or amount <= 0 or now - lastFloat < 0.5 or not widget.Parent then
			return
		end
		lastFloat = now
		local at = badgeFace.AbsolutePosition + Vector2.new(badgeFace.AbsoluteSize.X / 2, -6)
		Motion.floatText(at, TreeCopy.render(TreeCopy.ui.xpGain, { amount = Format.abbreviate(math.floor(amount + 0.5), false) }), VIOLET.top, { size = 16, hud = true })
	end)
end

return XpBar
