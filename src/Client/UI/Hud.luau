--!strict
-- Always-on HUD: coins counter, income, goal card, pen chip, Golden Flock chip, paint meter on the aimed
-- creature, side buttons, coin burst. Roblox runtime; the maths lives in HudModel/Goals/Layout (Lune-tested).

local RunService = game:GetService("RunService")

local Audio = require(script.Parent.Audio)
local BlasterLink = require(script.Parent.BlasterLink)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local Goals = require(script.Parent.Goals)
local HudModel = require(script.Parent.HudModel)
local PanelModels = require(script.Parent.PanelModels)
local Layout = require(script.Parent.Layout)
local Sounds = require(script.Parent.Sounds)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.UiKit)

local Hud = {}

local C = Theme.colours
local Net = Deps.Net
local Config = Deps.Config

type Rect = Layout.Rect

local els: any = {}
local layoutInfo: Layout.Info
local hudRects: Layout.Hud
local coinDisplay = HudModel.newCoinDisplay()
local meter = HudModel.newMeter()
local flock = { phase = nil :: string?, phaseEndsAt = 0, nextFlockAt = 0 }
local goal: Goals.Goal = { id = "FirstTame" }
local goalListeners: { (Goals.Goal) -> () } = {}
local goalShownAt = 0
local goalReported = false
local lastCoinText = ""
local lastShown = 0
local REBIRTH_QUIET, REBIRTH_READY = 0x4A4670, 0xFFB31A
local buttonById = {
	index = { id = "index", label = Copy.buttons.index, fill = 0x6B5BFF },
	daily = { id = "daily", label = Copy.buttons.daily, fill = 0x2FC4B2 },
	shop = { id = "shop", label = Copy.buttons.shop, fill = 0xFF8FC7 },
	settings = { id = "settings", label = Copy.buttons.settings, fill = 0x7A7FA8 },
	rebirth = { id = "rebirth", label = Copy.buttons.rebirth, fill = REBIRTH_QUIET }, -- quiet until affordable
}
local buttonDefs = {}
for _, id in HudModel.sideOrder do
	table.insert(buttonDefs, buttonById[id])
end
local buttonHandlers: { [string]: () -> () } = {}

local function place(inst: GuiObject, r: Rect)
	inst.Position = UDim2.fromOffset(r.x, r.y)
	inst.Size = UDim2.fromOffset(r.w, r.h)
end

local function panelFrame(name: string, parent: Instance): Frame
	local f = Ui.frame({ Name = name, BackgroundColor3 = Ui.rgb(C.panel), ZIndex = 2 }, parent)
	Ui.corner(f, Theme.radius.normal)
	Ui.stroke(f, Theme.stroke.thick, C.ink)
	return f
end

------------------------------------------------------------------------ build
local function buildCoins(root: Instance)
	local f = panelFrame("Coins", root)
	els.coins = f
	local icon = Ui.coin(40, f)
	icon.Position = UDim2.fromOffset(12, 8)
	els.coinIcon = icon
	-- number and income are centred between the coin icon and an equal right margin
	local amount = Ui.text({ text = "0", size = 36, Size = UDim2.new(1, -116, 0, 44), Position = UDim2.fromOffset(58, 2), align = Enum.TextXAlignment.Center, colour = C.coin, Name = "Amount" }, f)
	els.amount = amount
	els.amountScale = Ui.make("UIScale", { Scale = 1 }, amount)
	els.income = Ui.text({ text = "", size = 20, Size = UDim2.new(1, -116, 0, 24), Position = UDim2.fromOffset(58, 46), align = Enum.TextXAlignment.Center, colour = C.good, Name = "Income" }, f)
end

local function buildGoal(root: Instance)
	local f = panelFrame("Goal", root)
	els.goal = f
	f.BackgroundColor3 = Ui.rgb(C.panelLight)
	els.goalScale = Ui.make("UIScale", { Scale = 1 }, f)
	els.goalText = Ui.text({ text = "", size = 19, wrapped = true, Size = UDim2.new(1, -16, 1, -18), Position = UDim2.fromOffset(8, 4), Name = "GoalText" }, f)
	Ui.make("UITextSizeConstraint", { MaxTextSize = 20, MinTextSize = 13 }, els.goalText)
	local bar = Ui.frame({ Name = "Bar", Size = UDim2.new(1, -20, 0, 8), Position = UDim2.new(0, 10, 1, -14), BackgroundColor3 = Ui.rgb(C.ink) }, f)
	Ui.pill(bar)
	local fill = Ui.frame({ Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = Ui.rgb(C.good) }, bar)
	Ui.pill(fill)
	els.goalBar, els.goalFill = bar, fill
end

local function buildChips(root: Instance)
	local flockChip = panelFrame("Flock", root)
	els.flock = flockChip
	els.flockText = Ui.text({ text = "", size = 18, Size = UDim2.new(1, -8, 1, 0), Position = UDim2.fromOffset(4, 0), Name = "FlockText" }, flockChip)
	Ui.make("UITextSizeConstraint", { MaxTextSize = 18, MinTextSize = 11 }, els.flockText)
	els.flockScale = Ui.make("UIScale", { Scale = 1 }, flockChip)

	local pen = panelFrame("Pen", root)
	els.pen = pen
	els.penText = Ui.text({ text = "", size = 18, Size = UDim2.new(1, -8, 1, -8), Position = UDim2.fromOffset(4, 0), Name = "PenText" }, pen)
	local bar = Ui.frame({ Name = "Bar", Size = UDim2.new(1, -20, 0, 6), Position = UDim2.new(0, 10, 1, -10), BackgroundColor3 = Ui.rgb(C.ink) }, pen)
	Ui.pill(bar)
	els.penFill = Ui.frame({ Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = Ui.rgb(C.buttonAlt) }, bar)
	Ui.pill(els.penFill)
end

local function buildMeter(root: Instance)
	local f = Ui.make("Frame", { Name = "PaintMeter", BackgroundTransparency = 1, Visible = false, ZIndex = 3 }, root)
	els.meter = f
	els.meterName = Ui.text({ text = "", size = 18, Size = UDim2.new(1, 0, 0, 22), Name = "Name" }, f)
	local bar = Ui.frame({ Name = "Bar", Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 24), BackgroundColor3 = Ui.rgb(C.ink) }, f)
	Ui.pill(bar)
	Ui.stroke(bar, Theme.stroke.normal, C.ink)
	els.meterFill = Ui.frame({ Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = Ui.rgb(C.white) }, bar)
	Ui.pill(els.meterFill)
end

local function buildSide(root: Instance)
	local f = Ui.make("Frame", { Name = "Side", BackgroundTransparency = 1, ZIndex = 3 }, root)
	els.side = f
	els.buttons = {}
	for _, def in buttonDefs do
		local b = Ui.button({
			Name = def.id, text = def.label, fill = def.fill, size = 16, minSize = 56,
			onClick = function()
				Audio.play("uiClick", 0.7)
				local h = buttonHandlers[def.id]
				if h then
					h()
				end
			end,
		}, f)
		local dot = Ui.frame({ Name = "Dot", Size = UDim2.fromOffset(16, 16), Position = UDim2.new(1, -4, 0, 4), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = Ui.rgb(C.bad), Visible = false, ZIndex = 4 }, b)
		Ui.pill(dot)
		Ui.stroke(dot, 2, C.ink)
		els.buttons[def.id] = { button = b, dot = dot }
	end
end

------------------------------------------------------------------------ layout
function Hud.applyLayout(info: Layout.Info, rects: Layout.Hud)
	layoutInfo, hudRects = info, rects
	place(els.coins, rects.coins)
	place(els.goal, rects.goal)
	place(els.flock, rects.flock)
	place(els.pen, rects.pen)
	place(els.meter, rects.paint)
	els.side.Position = UDim2.fromOffset(rects.side.x, rects.side.y)
	els.side.Size = UDim2.fromOffset(rects.side.w, rects.side.h)
	for i, def in buttonDefs do
		local col, row = Layout.sideCell(i, #buttonDefs, rects.sideCols)
		local b = els.buttons[def.id].button
		b.Size = UDim2.fromOffset(rects.sideSize, rects.sideSize)
		b.Position = UDim2.fromOffset(col * (rects.sideSize + rects.sideGap), row * (rects.sideSize + rects.sideGap))
	end
end

-- Rebirth stays muted until the player can afford it, then lights up.
local function refreshRebirthButton()
	local state = ClientState.get()
	local b = els.buttons and els.buttons.rebirth
	if not state or not b then
		return
	end
	local ready = PanelModels.rebirth(state, Config.Economy, Deps.rebirthCosts).canAfford
	if els.rebirthReady ~= ready then
		els.rebirthReady = ready
		local fill = if ready then REBIRTH_READY else REBIRTH_QUIET
		b.button.BackgroundColor3 = Ui.rgb(fill)
		b.button.TextColor3 = Ui.rgb(Theme.textOn(fill))
		local outline = b.button:FindFirstChildOfClass("UIStroke")
		if outline then
			outline.ApplyStrokeMode = if Theme.textOn(fill) == C.ink then Enum.ApplyStrokeMode.Border else Enum.ApplyStrokeMode.Contextual
		end
	end
end

-- The coins pill's coin icon: where coin flights land and punch (Panels get it through hooks.coinsTarget).
function Hud.coinsTarget(): GuiObject?
	return els.coinIcon
end

-- Hides or shows every HUD block (cinematics call this). Replaced by the animated version in the HUD redesign.
function Hud.setHidden(hidden: boolean, instant: boolean?)
	for _, name in { "coins", "goal", "flock", "pen", "side", "meter" } do
		local f = els[name]
		if f then
			f.Visible = not hidden
		end
	end
end

function Hud.buttonCount(): number
	return #buttonDefs
end

function Hud.onButton(id: string, fn: () -> ())
	buttonHandlers[id] = fn
end

function Hud.setBadge(id: string, on: boolean)
	local b = els.buttons[id]
	if b then
		b.dot.Visible = on
	end
end

------------------------------------------------------------------------ goal card
function Hud.onGoalChanged(fn: (Goals.Goal) -> ())
	table.insert(goalListeners, fn)
	fn(goal)
end

-- Three quick pulses on the goal card (first tame: draws the eye to the new goal).
function Hud.pulseGoal()
	task.spawn(function()
		for _ = 1, 3 do
			Ui.tween(els.goalScale, 0.14, { Scale = 1.15 })
			task.wait(0.16)
			Ui.tween(els.goalScale, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
			task.wait(0.3)
		end
	end)
end

function Hud.currentGoal(): Goals.Goal
	return goal
end

local function goalCtx(): Goals.Ctx
	return {
		islands = Config.Islands,
		upgrades = Config.Upgrades,
		goalTames = Config.Economy.onboarding.goalCardTames,
		rebirthCost = nil,
	}
end

local function refreshGoal()
	local state = ClientState.get()
	if not state then
		return
	end
	local next = Goals.current(state, goalCtx())
	local changed = next.id ~= goal.id or (next.params and goal.params and (next.params :: any).island ~= (goal.params :: any).island)
	local template = (Copy.goals :: any)[next.id] or ""
	els.goalText.Text = Copy.render(template, next.params, function(name: string, v: any): string
		if type(v) == "number" then
			return Format.coins(v)
		end
		return tostring(v)
	end)
	if next.progress ~= nil then
		els.goalBar.Visible = true
		Ui.tween(els.goalFill, 0.2, { Size = UDim2.fromScale(math.clamp(next.progress, 0, 1), 1) })
	else
		els.goalBar.Visible = false
	end
	goal = next
	if changed then
		goalShownAt = os.clock()
		Ui.tween(els.goalScale, 0.12, { Scale = 1.08 }).Completed:Once(function()
			Ui.tween(els.goalScale, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
		end)
		for _, fn in goalListeners do
			fn(goal)
		end
	end
	-- GoalCardSeen (Analytics.Funnel step 7): once the one-line card has been up for 2 s after income started,
	-- so the server's forward-only funnel never skips FirstTame or FirstIncome.
	if not goalReported and goal.id ~= "FirstTame" and state.incomePerSecond > 0 and os.clock() - goalShownAt >= 2 then
		goalReported = true
		local step = 7
		for _, s in Deps.Analytics.Funnel do
			if s.name == "GoalCardSeen" then
				step = s.step
			end
		end
		Net.send("TutorialStep", step)
	end
end

------------------------------------------------------------------------ chips
local function refreshPen()
	local state = ClientState.get()
	if not state then
		return
	end
	local v = HudModel.pen(#state.pen, state.penCapacity or 0)
	els.penText.Text = if v.full then Copy.hud.penFull else Copy.render(Copy.hud.pen, { count = v.count, cap = v.cap })
	Ui.tween(els.penFill, 0.2, { Size = UDim2.fromScale(v.ratio, 1) })
	els.penFill.BackgroundColor3 = Ui.rgb(if v.full then C.bad else C.buttonAlt)
	els.pen.BackgroundColor3 = Ui.rgb(if v.full then 0x7A2236 else C.panel)
	els.penFull = v.full
end

function Hud.setFlock(phase: string, phaseEndsAt: number, nextFlockAt: number)
	flock.phase, flock.phaseEndsAt, flock.nextFlockAt = phase, phaseEndsAt, nextFlockAt
end

local function refreshFlock()
	local v = HudModel.flock(flock.phase, flock.phaseEndsAt, flock.nextFlockAt, ClientState.serverNow())
	local text: string
	if v.mode == "Idle" then
		text = Copy.render(Copy.hud.flockIdle, { time = Format.clock(v.seconds) })
	elseif v.mode == "Warning" then
		text = Copy.render(Copy.hud.flockWarning, { seconds = v.seconds })
	elseif v.mode == "Active" then
		text = Copy.render(Copy.hud.flockActive, { time = Format.clock(v.seconds) })
	else
		text = Copy.hud.flockUnknown
	end
	els.flockText.Text = text
	local fill = if v.mode == "Active" then C.flock elseif v.mode == "Warning" then 0xC8374B else C.panel
	els.flock.BackgroundColor3 = Ui.rgb(fill)
	els.flockText.TextColor3 = Ui.rgb(if v.mode == "Active" then C.ink else C.flock)
	-- ink text on the gold fill must not carry the ink outline, or the glyphs blot together
	local outline = els.flockText:FindFirstChildOfClass("UIStroke")
	if outline then
		outline.Enabled = v.mode ~= "Active"
	end
	els.flockMode = v.mode
end

------------------------------------------------------------------------ coin burst
-- fx coins fly from a screen fraction (default centre) to the counter.
function Hud.coinBurst(count: number, fromFraction: Vector2?)
	if not layoutInfo then
		return
	end
	local from = fromFraction or Vector2.new(0.5, 0.5)
	local sx, sy = layoutInfo.viewW * from.X, layoutInfo.viewH * from.Y
	local target = Vector2.new(hudRects.coins.x + 32, hudRects.coins.y + 28)
	for i = 1, count do
		local coin = Ui.coin(26, els.fx)
		coin.AnchorPoint = Vector2.new(0.5, 0.5)
		local angle = math.random() * math.pi * 2
		local radius = 30 + math.random() * 50
		coin.Position = UDim2.fromOffset(sx, sy)
		coin.Size = UDim2.fromOffset(4, 4)
		task.delay((i - 1) * 0.03, function()
			Ui.tween(coin, 0.22, { Position = UDim2.fromOffset(sx + math.cos(angle) * radius, sy + math.sin(angle) * radius), Size = UDim2.fromOffset(26, 26) }, Enum.EasingStyle.Quad)
			task.wait(0.26)
			local tw = Ui.tween(coin, 0.45 + math.random() * 0.15, { Position = UDim2.fromOffset(target.X, target.Y), Size = UDim2.fromOffset(14, 14) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			tw.Completed:Once(function()
				coin:Destroy()
				Ui.tween(els.coinIcon, 0.06, { Size = UDim2.fromOffset(46, 46) }).Completed:Once(function()
					Ui.tween(els.coinIcon, 0.12, { Size = UDim2.fromOffset(40, 40) })
				end)
			end)
		end)
	end
	Audio.play("coinBurst", 0.9)
end

------------------------------------------------------------------------ per-frame
local acc = 0

local function frame(dt: number)
	-- coins counter
	local shown = HudModel.stepCoins(coinDisplay, ClientState.coinsNow(), dt)
	local text = Format.coins(shown)
	if shown > lastShown then
		local st = ClientState.get()
		if st and (st.incomePerSecond or 0) > 0 then
			-- soft tick as income lands; Audio limits it to once every 2 s
			Audio.play("penIncomeTick", Sounds.volumes.penIncomeTick, 2)
		end
	end
	lastShown = shown
	if text ~= lastCoinText then
		lastCoinText = text
		els.amount.Text = text
	end
	els.amountScale.Scale = 1 + 0.14 * coinDisplay.punch

	-- paint meter on the aimed creature
	local target = BlasterLink.getAimTarget()
	local paint: number? = nil
	if target then
		local p = target:GetAttribute(Deps.World.CreatureAttributes.Paint)
		paint = if type(p) == "number" then p else 0
	end
	HudModel.stepMeter(meter, paint, dt)
	els.meter.Visible = meter.visible
	if meter.visible then
		els.meterFill.Size = UDim2.fromScale(meter.fill, 1)
		if target then
			local rarity = target:GetAttribute(Deps.World.CreatureAttributes.Rarity)
			local colour = Deps.rarityColour(rarity) or C.white
			els.meterFill.BackgroundColor3 = Ui.rgb(colour)
			local cid = target:GetAttribute(Deps.World.CreatureAttributes.CreatureId)
			local def = if type(cid) == "string" then Config.CreatureById[cid] else nil
			els.meterName.Text = if def then def.displayName else ""
			els.meterName.TextColor3 = Ui.rgb(colour)
		end
	end

	-- flock pulse
	if els.flockMode == "Warning" then
		els.flockScale.Scale = 1 + 0.08 * math.abs(math.sin(os.clock() * 7))
	elseif els.flockMode == "Active" and els.flockScale.Scale ~= 1 then
		els.flockScale.Scale = 1
	end
	if els.penFull then
		els.pen.BackgroundColor3 = Ui.rgb(Theme.lerpHex(0x7A2236, 0xB8344F, 0.5 + 0.5 * math.sin(os.clock() * 5)))
	end

	acc += dt
	if acc >= 0.25 then
		acc = 0
		refreshFlock()
		refreshGoal()
		refreshRebirthButton()
	end
end

function Hud.init(root: Instance)
	els.fx = Ui.make("Frame", { Name = "Fx", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 9 }, root)
	buildCoins(root)
	buildGoal(root)
	buildChips(root)
	buildMeter(root)
	buildSide(root)

	local function onState()
		local state = ClientState.get()
		if state then
			els.income.Text = if state.incomePerSecond > 0 then Copy.render(Copy.hud.income, { rate = Format.rate(state.incomePerSecond) }) else ""
		end
	end
	ClientState.onChanged("incomePerSecond", onState)
	ClientState.onChanged("pen", refreshPen)
	ClientState.onChanged("penCapacity", refreshPen)
	for _, path in { "stats", "upgrades", "islands", "pen" } do
		ClientState.onChanged(path, refreshGoal)
	end
	task.spawn(function()
		ClientState.waitForReady()
		onState()
		refreshPen()
		refreshGoal()
		refreshFlock()
	end)
	refreshFlock()
	RunService.RenderStepped:Connect(frame)
end

return Hud
