--!strict
-- Always-on HUD (spec section 3): coins pill with number roll, income sub-pill, goal card, side buttons, pen chip,
-- Golden Flock chip and the paint meter. Roblox runtime; the maths lives in HudModel/Goals/Layout (Lune-tested).
--
-- Every block is a CanvasGroup (transparent, padded so shadows, badges and glow rings are not clipped) holding an
-- inner Frame at the block's layout rect. Hud.setHidden fades the groups, which is how cinematics clear the screen.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Audio = require(script.Parent.Audio)
local BlasterLink = require(script.Parent.BlasterLink)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local FeatureGateClient = require(script.Parent.FeatureGateClient)
local Format = require(script.Parent.Format)
local Goals = require(script.Parent.Goals)
local HudFit = require(script.Parent.HudFit)
local HudModel = require(script.Parent.HudModel)
local HudSlots = require(script.Parent.HudSlots)
local Retention4 = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Retention4")) :: any
local Layout = require(script.Parent.Layout)
local Curves = require(script.Parent.MotionCurves)
local Motion = require(script.Parent.Motion)
local PanelModels = require(script.Parent.PanelModels)
local PenRest = require(script.Parent.PenRest)
local RewardAdapter = require(script.Parent.RewardAdapter)
local BuffChip = require(script.Parent.BuffChip)
local BoostChip = require(script.Parent.BoostChip)
local BoostModel = require(script.Parent.BoostModel)
local QuestChip = require(script.Parent.QuestChip)
local BuffModel = require(script.Parent.BuffModel)
local Sounds = require(script.Parent.Sounds)
local StageStrip = require(script.Parent.StageStrip)
local Theme = require(script.Parent.Theme)
local Theme7 = require(script.Parent.Theme7)
local Assets = require(script.Parent.Assets)
local Ui = require(script.Parent.UiKit)

local Hud = {}

local C = Theme.colours
local Net = Deps.Net
local Config = Deps.Config

type Rect = Layout.Rect
-- off: retired or folded away, never shown; movedAt: when Hud last moved it (the settle check leaves it alone then)
type Block = { group: any, inner: any, pad: number, base: UDim2, order: number, off: boolean?, movedAt: number? }

local els: any = {}
-- the coin plate while it rides in a phone panel header (Hud.setPlateSpot)
local plateSpot: { x: number, y: number, scale: number }? = nil
local plateHome: Instance? = nil
local plateGui: ScreenGui? = nil
local plateRoot: Frame? = nil
local plateScale: UIScale? = nil

local function plateTarget(spot: { x: number, y: number, scale: number }): UDim2
	local inner = els.coinsBlock.inner.Position
	return UDim2.fromOffset(spot.x - inner.X.Offset * spot.scale, spot.y - inner.Y.Offset * spot.scale)
end
local blocks: { Block } = {}
local layoutInfo: Layout.Info
local hudRects: Layout.Hud
local coinDisplay = HudModel.newCoinDisplay()
local meter = HudModel.newMeter()
local flock = { phase = nil :: string?, phaseEndsAt = 0, nextFlockAt = 0 }
local goal: Goals.Goal = { id = "FirstTame" }
local goalListeners: { (Goals.Goal) -> () } = {}
local goalTapHandlers: { (Goals.Goal) -> () } = {}
local goalInitialised = false
local goalAnimating = false
local goalReported = false
local goalShownAt = 0
local lastCoinText = ""
local lastShown = 0
local prevCoinTarget: number? = nil
local rolling: any = nil
local hudReady = false
local hudHidden = false
local lastIncome = 0
local lastPenCount: number? = nil
local flockTotal = 0
local flockMode = "Unknown"
local flockSecondsShown = -1
local flockWarnPhase = -1
local flockShine: any = nil
local penPulse: any = nil
local penShakeAt = 0

-- The HUD's own side buttons, registered through HudSlots like every feature's (pass 4). `featureId` puts the
-- Config.Unlocks lock on the button; order comes from HudModel.slotOrder.
-- Pass 7: colours, 3D icons, order and group (main rail or utility row) come from HudSlots / HudModel by id.
local buttonDefs = {
	{ id = "quests", label = Copy.quests.title, icon = "quests", featureId = "Quests" },
	{ id = "pets", label = Copy.buttons.pets, icon = "pets", featureId = "Pets" },
	{ id = "index", label = Copy.buttons.index, icon = "index", featureId = "Index" },
	{ id = "map", label = Copy.buttons.map, icon = "map", featureId = "TravelMap" },
	{ id = "shop", label = Copy.buttons.shop, icon = "shop" },
	{ id = "daily", label = Copy.buttons.daily, icon = "daily", featureId = "DailyGift" },
	{ id = "settings", label = Copy.buttons.settings, icon = "settings" },
	{ id = "rebirth", label = Copy.buttons.rebirth, variant = "disabled", icon = "rebirth", featureId = "Rebirth" }, -- quiet until affordable
}
-- The Players tile on touch devices (keyboards also have Tab). QA ui7b m6: every touch device gets it (Studio's phone emulator also reports a keyboard, which hid it); on a compact
-- phone it lives in the "more" fan.
-- Pass 11 QA1: every device. Settings and Players are the two tiles a brand-new player sees (FeatureGate.hud
-- "always"); a PC player found no Players button (Tab still opens the same list).
local function wantsPlayersTile(): boolean
	return true
end
local buttonHandlers: { [string]: () -> () } = {}
local badgeOn: { [string]: number } = {} -- side button id -> badge count (0 = no badge)
local attentionId: string? = nil
local attentionLoop: any = nil
local incomeFloat = HudModel.newIncomeFloat()
local rebirthLoops: { any } = {}

------------------------------------------------------------------------ helpers
-- A padded CanvasGroup block. `order` is its place in the return stagger (coins, goal, chips, side).
local function newBlock(name: string, root: Instance, pad: number, order: number): Block
	local group = Ui.make("CanvasGroup", {
		Name = name, BackgroundTransparency = 1, BorderSizePixel = 0, GroupTransparency = 0, ZIndex = 3, Active = false,
	}, root)
	local inner = Ui.make("Frame", {
		Name = "Inner", BackgroundTransparency = 1, Position = UDim2.fromOffset(pad, pad), Size = UDim2.fromOffset(100, 40), Active = false,
	}, group)
	local blk: Block = { group = group, inner = inner, pad = pad, base = UDim2.new(), order = order }
	table.insert(blocks, blk)
	return blk
end

-- The pad (room for punches and shadows inside the CanvasGroup) is clamped at each screen edge, so no block's bounds
-- ever run past the screen (QA ui7 B5: the utility row and the stage strip measured 17 and 13 pt off screen).
local viewW7, viewH7 = 1e9, 1e9
local function setBlock(blk: Block, r: Rect)
	local b, pl, pt = Layout.blockBounds(r, blk.pad, viewW7, viewH7)
	blk.movedAt = os.clock()
	blk.base = UDim2.fromOffset(b.x, b.y)
	blk.group.Position = blk.base
	blk.group.Size = UDim2.fromOffset(b.w, b.h)
	blk.inner.Position = UDim2.fromOffset(pl, pt)
	blk.inner.Size = UDim2.fromOffset(r.w, r.h)
end

-- Centre-anchored placement inside a block so scale effects pivot on the middle.
local function centre(inst: GuiObject, x: number, y: number, w: number, h: number)
	inst.AnchorPoint = Vector2.new(0.5, 0.5)
	inst.Position = UDim2.fromOffset(x + w / 2, y + h / 2)
	inst.Size = UDim2.fromOffset(w, h)
end

local function screenCentre(obj: GuiObject): Vector2
	return obj.AbsolutePosition + obj.AbsoluteSize / 2
end

-- HUD float text: on the HUD float layer (under open panels) and never while the HUD is hidden (cinematics).
local function hudFloat(at: Vector2, text: string, colour: number, down: boolean?)
	if hudHidden then
		return
	end
	Motion.floatText(at, text, colour, { hud = true, down = down })
end

-- Where coin floats spawn: just under the coins pill (or under the income sub-pill when it shows), clear of the
-- amount, drifting down. Never over the number (QA 10 Dec issue 7).
local function belowCoins(share: number?): Vector2
	local pill = els.pill
	local bottom = pill.AbsolutePosition.Y + pill.AbsoluteSize.Y
	local inc = els.incomeHolder
	if inc and inc.Visible then
		bottom = math.max(bottom, inc.AbsolutePosition.Y + inc.AbsoluteSize.Y)
	end
	return Vector2.new(pill.AbsolutePosition.X + pill.AbsoluteSize.X * (share or 0.3), bottom + 14)
end

local function form(): string
	return if layoutInfo then layoutInfo.form else "phone"
end

local function typeSize(token: string): number
	return Theme.type(token, form(), if layoutInfo then layoutInfo.scale else 1)
end

-- Single-line labels (Ui.text fit) take a new maximum and refit; anything else just gets the size.
local function setLabelCap(label: any, size: number)
	Ui.setFitMax(label, size)
end

local function faceOf(holder: any): any
	return holder:FindFirstChild("Face")
end

------------------------------------------------------------------------ compact phone
-- Owner, 14 Dec: "The UI on phone takes up way too much of the screen and visibility of the actual map." On a compact
-- phone (Layout.hudCompact) the objective folds to its icon tab a few seconds after it changes (a tap opens it again),
-- and the utility tiles fan out of one "more" button. Both only do anything while hudRects.compact is set.
local GOAL_OPEN_SECONDS = 6
local goalCollapsed = false
local goalExpandUntil = 0
local goalFoldAt = 0
local fanOpen = false
local moreBadgeN = 0
local moreOnTop = false
local moreHome: Instance? = nil
local centreBusy = false -- a centre moment or a panel is up (applyCoinsOnly)
local plateHidden = false
local setGoalText: (string) -> () = function(_: string) end
local lastGoalMain = ""
local nextUnlockLine: string? = nil -- the goal card's second line (Hud.setNextUnlockLine)
-- clean11 (QA p11c_10: "Pets unlocks at Mushroom Hollow" ran into "Free egg in 3 stages"): the card's bottom row holds
-- ONE thing. The goal's own bar and reward tail win; the next-unlock line shows only when neither does.
local goalRewardOn = false
local goalLineShown = false

local relayoutSlots: () -> () = function() end -- set below
local doneSince = 0 -- when this session first saw the tutorial over
local function compactNow(): boolean
	return hudRects ~= nil and hudRects.compact == true
end

-- clean11: the width the goal card's content needs (HudFit.goalW), at most its layout slot. The line is measured by
-- a hidden twin at the starting size (so the fit never chases the shrink-to-fit in setGoalText).
local function goalFitW(r: Rect): number
	local info = layoutInfo
	local m = els.goalMeasure
	local scale = if info then math.max(info.scale, 0.01) else 1
	local textW = 0
	if m and lastGoalMain ~= "" then
		local base: number = els.goalBaseSize or els.goalText.TextSize
		m.TextSize = base
		m.Text = lastGoalMain
		textW = m.TextBounds.X / scale
		if textW <= 0 then
			textW = HudFit.estimate(lastGoalMain, base)
		end
		if goalLineShown and nextUnlockLine and nextUnlockLine ~= "" then
			m.TextSize = math.max(11, math.floor(base * 0.72))
			m.Text = nextUnlockLine
			textW = math.max(textW, m.TextBounds.X / scale)
		end
	end
	local barOn = els.goalBar ~= nil and els.goalBar.frame.Visible
	local tile = math.floor(r.h * 0.72)
	local w = HudFit.goalW(r.h, tile, textW, if barOn then HudFit.GOAL_BAR_MIN else 0, hudRects.compact == true)
	if goalRewardOn and m then
		m.TextSize = 12 -- els.goalReward's size
		m.Text = els.goalReward.Text
		local tailW = m.TextBounds.X / scale
		w = math.max(w, HudFit.goalRewardCardW(if tailW > 0 then tailW else HudFit.estimate(els.goalReward.Text, 12)))
	end
	return math.min(r.w, w)
end

-- The goal holder's place inside the goal block: the pill hugging its content (clean11), or the icon tab.
local function goalShape(collapsed: boolean): (number, number, number, number)
	local r = hudRects.goal
	if collapsed and hudRects.compact then
		local tab = hudRects.goalTab
		return tab.x - r.x, tab.y - r.y, tab.w, tab.h
	end
	local w = goalFitW(r)
	if hudRects.upright then
		return if doneSince == 0 then (r.w - w) / 2 else r.w - w, 0, w, r.h -- centred alone, else beside the stage pill
	elseif hudRects.compact then
		return r.w - w, 0, w, r.h -- beside the coin plate: it keeps its right edge
	end
	return 0, 0, w, r.h
end

-- Re-fits the goal card to its content now (no animation; a new goal's slide-in carries its own motion).
local function refitGoal()
	if not hudRects or not els.goalHolder or goalAnimating then
		return
	end
	local x, y, w, h = goalShape(goalCollapsed)
	els.goalHolder.Position = UDim2.fromOffset(x + w / 2, y + h / 2)
	els.goalHolder.Size = UDim2.fromOffset(w, h)
end

-- ui8 HUD phone 4: the compact phone's "+" (more) and the folded objective tab carry no caption. The first time each
-- shows in a session a small ink caption chip names it under the button for a few seconds. The chips live on a plain
-- layer over the HUD (a block's CanvasGroup would clip them).
local CAPTION_SECONDS = 5
local captionShown: { [string]: boolean } = {}
local function showCaption(key: string, r: Rect, text: string)
	local layer = els.captionLayer
	-- onb1: not during the wordless first minutes (two labels sat on the coins while the first pet was being caught)
	-- nor on a phone held upright: under More it lay on the stage pill
	if captionShown[key] or not layer or not layoutInfo or (hudRects and hudRects.upright) or doneSince == 0 or os.clock() - doneSince < 25 then
		return
	end
	captionShown[key] = true
	local s = layoutInfo.scale
	local size = math.ceil(13 / s)
	local w = math.ceil(#text * size * 0.62) + 20
	local h = math.ceil(size * 1.9)
	local holder, face = Ui.surface({ Name = "Caption_" .. key, radius = Theme7.radius.chip, elevation = 1, fill = "plate", stroke = Theme7.outline.thin, ZIndex = 8 }, layer)
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Size = UDim2.fromOffset(w, h)
	holder.Position = UDim2.fromOffset(r.x + r.w / 2, r.y + r.h + Layout.SPACING.hudBleed.bottom + math.ceil(6 / s))
	local label = Ui.text({ Name = "Label", text = text, font = "bodyBold", size = size, outline = false, Size = UDim2.fromScale(1, 1), ZIndex = 9 }, face)
	label.Active = false
	Motion.popIn(holder)
	task.delay(CAPTION_SECONDS, function()
		if holder.Parent then
			Motion.fade(holder, 1, Motion.dur.base)
			task.delay(Motion.dur.base + 0.05, function()
				holder:Destroy()
			end)
		end
	end)
end

-- onb1: a new player sees coins, level and one thing to do. The goal card joins when it is the thing to tap (the first
-- gate); More and the stage plate join when the tutorial ends.
local function applyFirstMinutes()
	if not (els.moreBlock and els.utilBlock and els.stripBlock and els.goalBlock) then
		return
	end
	local st = ClientState.get()
	if not st then
		return
	end
	local done = FeatureGateClient.isUnlocked("tutorial")
	if done and doneSince == 0 then
		doneSince = os.clock()
		if hudRects and hudRects.upright then
			relayoutSlots() -- the stage pill joins the objective's row
		end
	end
	local step = if type(st.onboarding) == "table" then (Config.Onboarding :: any).steps[st.onboarding.step] else nil
	-- the utility row too (iPad and PC): with the stage plate above it hidden, its two tiles hung in mid-air
	for blk, on in { [els.moreBlock] = done, [els.utilBlock] = done, [els.stripBlock] = done, [els.goalBlock] = done or (step ~= nil and step.id == (Config.Onboarding :: any).tutorialEnd) } do
		if blk.inner.Visible ~= on then
			blk.inner.Visible = on
			if on and not hudHidden and blk == els.goalBlock then
				Motion.popIn(els.goalHolder)
			end
		end
	end
end

local function applyGoalFold(collapsed: boolean, instant: boolean?)
	if not hudRects or not els.goalHolder then
		return
	end
	goalCollapsed = collapsed and hudRects.compact == true
	goalFoldAt = os.clock()
	local x, y, w, h = goalShape(goalCollapsed)
	local holder = els.goalHolder
	local pos, size = UDim2.fromOffset(x + w / 2, y + h / 2), UDim2.fromOffset(w, h)
	if goalCollapsed then
		els.goalContent.Visible = false
	end
	if instant then
		holder.Position, holder.Size = pos, size
		els.goalContent.Visible = not goalCollapsed
		return
	end
	Motion.tween(holder, Motion.dur.medium, "standard", { Position = pos, Size = size }):onDone(function()
		if not goalCollapsed then
			els.goalContent.Visible = true
		end
	end)
	if goalCollapsed and not hudHidden and not centreBusy then
		showCaption("goal", hudRects.goalTab, Copy.ui7Hud.goalCaption)
	end
end

-- Open the objective pill for `seconds` (a new objective, a tap, a pulse). Elsewhere it never folds.
local function expandGoal(seconds: number?)
	goalExpandUntil = os.clock() + (seconds or GOAL_OPEN_SECONDS)
	if goalCollapsed then
		applyGoalFold(false)
	end
end

-- Pass 10, v157: on touch phones the utility tiles no longer fan out of More (tiles ran off the edge and taps were
-- lost in Studio); More opens the More sheet (Panels/More). The utility block stays hidden on a compact phone, and
-- this only folds it away wherever older callers still ask.
local function setFan(_open: boolean)
	fanOpen = false
	local blk = els.utilBlock
	if blk and compactNow() then
		blk.off = true
		blk.group.Visible = false
	end
end

-- The XP widget (StatTree/XpBar) sits in a host frame Hud owns. On a compact phone the host carries a UIScale so the
-- widget is drawn at half its size (a 22 pt badge, a 10 pt bar) and is no tap target there (it would be under 44 pt;
-- Skills is on the rail). The widget's own MotionScale stays free for its pops.
local function applyXpScale()
	local host = els.xpHost
	if not host or not hudRects then
		return
	end
	local k = hudRects.xpScale
	local sc = host:FindFirstChild("CompactScale")
	if k ~= 1 then
		if not sc then
			sc = Ui.make("UIScale", { Name = "CompactScale", Scale = k }, host)
		end
		(sc :: UIScale).Scale = k
		host.Size = UDim2.fromOffset(hudRects.xp.w / k, hudRects.xp.h / k)
	else
		if sc then
			sc:Destroy()
		end
		host.Size = UDim2.fromScale(1, 1)
	end
	local widget = host:FindFirstChild("XpBar")
	if widget then
		pcall(function()
			(widget :: any).Interactable = k == 1
		end)
		-- ui8 HUD phone 5: the "203 / 788 XP" line would draw under the 12 pt floor at this size: hidden (the level
		-- badge carries the number)
		local label = widget:FindFirstChild("Xp", true)
		if label and label:IsA("TextLabel") then
			label.Visible = k == 1
		end
	end
end

-- ui8 HUD PC 5 (A9): the coin plate's width follows its content: the coin, the count, 8 px, then the +n/s chip, with
-- 12 px padding and a minimum of 220 (the layout rect is the maximum). The 0-coin spawn plate is no longer a wide empty
-- slab. Compact phones keep their fixed small plate. The count is measured at its cap size by a hidden twin label.
local function hugPlate()
	local r, info = hudRects, layoutInfo
	if not r or not info or not els.pill then
		return
	end
	local fullW, h = r.pill.w, r.pill.h
	local w = fullW
	local incW = r.income.w
	local incomeOn = els.incomeHolder.Visible
	local coinSize = math.floor(h * 1.25)
	local amountX = math.floor(coinSize * 0.75)
	if not r.compact or r.upright then
		local m = els.amountMeasure
		m.TextSize = els.amount:GetAttribute("FitMax") or els.amount.TextSize
		m.Text = els.amount.Text
		local textW = m.TextBounds.X / math.max(info.scale, 0.01)
		if textW > 0 then
			-- clean11: the plate hugs the count (HudFit.coinW); a 0-coin plate is a coin and a "0", not a 220 slab
			w = math.min(HudFit.coinW(h, textW, if incomeOn then incW else nil), fullW)
		end
	end
	centre(els.pill, (fullW - w) / 2, 0, w, h)
	local incX = (fullW + w) / 2 - incW - (if r.compact then (r.coins.x + r.coins.w - r.income.x - incW) else 10)
	centre(els.incomeHolder, incX, r.income.y - r.coins.y, incW, r.income.h)
	els.amount.Size = UDim2.new(0, math.max(40, w - amountX - (if incomeOn then incW + 16 else 12)), 1, 0)
end

------------------------------------------------------------------------ build
local function buildCoins(root: Instance)
	local blk = newBlock("Coins", root, 28, 1)
	els.coinsBlock = blk
	-- pass 7 coin plate: an ink plate, the 3D coin overlapping its left end, the count in hero gold, the +n/s chip
	local holder, face = Ui.plate({ Name = "Pill" }, blk.inner)
	els.pill, els.pillFace = holder, face
	if Assets.has("glow_soft") then
		local glow = Ui.icon("glow_soft", 90, C.coin, holder)
		glow.AnchorPoint = Vector2.new(0.5, 0.5)
		glow.Position = UDim2.new(0, 18, 0.5, 0)
		glow.ImageTransparency = 0.7
		glow.ZIndex = 3
		els.coinGlow = glow
	end
	local icon = Ui.icon("coin", 60, nil, holder)
	icon.Name = "Coin"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.new(0, 10, 0.5, 0)
	icon.ZIndex = 6
	els.coinIcon = icon
	local amount = Ui.text({
		Name = "Amount", text = "0", type = "hero", font = "hero", colour = Theme7.accent.gold.base, fit = true,
		strokeThickness = Theme7.textStroke.large,
		Size = UDim2.new(0.6, -40, 1, -6), Position = UDim2.new(0, 44, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), ZIndex = 5,
	}, face)
	amount.TextXAlignment = Enum.TextXAlignment.Left
	els.amount = amount
	-- the count's twin at its cap size, invisible, so the plate can hug the number (hugPlate)
	local measure = Ui.make("TextLabel", {
		Name = "AmountMeasure", BackgroundTransparency = 1, TextTransparency = 1, FontFace = amount.FontFace, TextSize = amount.TextSize,
		Text = "", Size = UDim2.fromOffset(2000, 10), Position = UDim2.fromOffset(-4000, 0), Active = false,
	}, face)
	els.amountMeasure = measure
	amount:GetPropertyChangedSignal("Text"):Connect(function()
		hugPlate()
	end)
	-- QA ui7c m1: the count-up's closing punch (Motion.countTo, up to 1.26 x) grew the number over the +n/s chip for
	-- half a second. The punch scales from the label's left edge, so it is capped where the text would leave its
	-- own box (which ends short of the chip): TextBounds and AbsoluteSize scale together, so their ratio holds.
	local amountScale = Motion.scaleOf(amount)
	amountScale:GetPropertyChangedSignal("Scale"):Connect(function()
		local lw, tw = amount.AbsoluteSize.X, amount.TextBounds.X
		if lw <= 0 or tw <= 0 then
			return
		end
		local cap = math.max(1, lw / tw)
		if amountScale.Scale > cap then
			amountScale.Scale = cap
		end
	end)

	local iHolder, iFace = Ui.surface({ Name = "Income", radius = Theme7.radius.chip, elevation = 1, fill = "green", stroke = Theme7.outline.thin }, blk.inner)
	els.incomeHolder = iHolder
	els.income = Ui.text({ Name = "Label", text = "", font = "heavy", size = 15, Size = UDim2.fromScale(1, 1), fit = true, ZIndex = 5 }, iFace)
	iHolder.Visible = false
	iHolder.ZIndex = 4
end

local function buildGoal(root: Instance)
	local blk = newBlock("Goal", root, 20, 2)
	els.goalBlock = blk
	-- pass 7 objective plate: an ink plate, a gold icon tile, the line in white and the next-unlock sub-line in gold
	-- QA4 (Studio: "Claim your milesto... / Make Gold unlocks at Spr..." cut off): every placement of this card
	-- (refitGoal, applyGoalFold, the HUD watchdog) writes its CENTRE (x + w/2, y + h/2), but Ui.plate made the holder
	-- with AnchorPoint (0, 0), so the card sat half its width right and half its height down, and the goal block's
	-- CanvasGroup cut off its right side and its words. The holder is centre-anchored now.
	local holder, face = Ui.plate({ Name = "Card", AnchorPoint = Vector2.new(0.5, 0.5) }, blk.inner)
	els.goalHolder, els.goalFace = holder, face
	-- pass 11 QA2: the tutorial's OpenGate step points here ("Hud:Goal"); Onboarding/Targets finds it by this tag
	holder:SetAttribute("HudSlot", "goal")
	els.goalAccent = Ui.frame({ Name = "Accent", Visible = false, Size = UDim2.fromOffset(0, 0), BackgroundTransparency = 1 }, face)
	-- the line, the bar and the reward tail: hidden together while the compact pill is folded to its tab
	local content = Ui.make("Frame", { Name = "Content", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Active = false }, face)
	els.goalContent = content
	local tHolder, tFace = Ui.surface({ Name = "IconTile", Size = UDim2.fromOffset(40, 40), radius = Theme7.radius.chip, elevation = 1, fill = "gold", stroke = Theme7.outline.thin, ZIndex = 4 }, face)
	tHolder.AnchorPoint = Vector2.new(0, 0.5)
	tHolder.Position = UDim2.new(0, 10, 0.5, 0)
	els.goalTile = tFace
	els.goalTileHolder = tHolder
	els.goalText = Ui.text({
		Name = "GoalText", text = "", type = "heading", wrapped = true, align = Enum.TextXAlignment.Left, ZIndex = 5,
		Size = UDim2.new(1, -66, 1, -6), Position = UDim2.fromOffset(58, 3),
	}, content)
	-- QA ui7b N6: never trailing dots; setGoalText shrinks the text (and drops the next-unlock line) until it fits
	els.goalText.TextTruncate = Enum.TextTruncate.None
	-- clean11: the line's invisible twin, one line at the starting size, so the card can hug its words (goalFitW)
	els.goalMeasure = Ui.make("TextLabel", {
		Name = "GoalMeasure", BackgroundTransparency = 1, TextTransparency = 1, FontFace = els.goalText.FontFace,
		TextSize = els.goalText.TextSize, Text = "", Size = UDim2.fromOffset(2000, 10), Position = UDim2.fromOffset(-4000, 0),
		Active = false, TextWrapped = false,
	}, face)
	els.goalText:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		setGoalText(lastGoalMain)
	end)
	els.goalText.RichText = true -- the next-unlock line (pass 4) is a smaller second line in the same label
	local bar = Ui.progress(content, { height = 10, variant = "good", stripes = true, ratio = 0, stroke = Theme.stroke.thin })
	bar.frame.AnchorPoint = Vector2.new(0, 1)
	bar.frame.Position = UDim2.new(0, 58, 1, -9)
	bar.frame.Size = UDim2.new(1, -90, 0, 10)
	bar.frame.ZIndex = 5
	els.goalBar = bar
	-- what the goal's gate gives (and the next pet slot), right of the bar; hidden when the goal has no gate
	els.goalReward = Ui.text({
		Name = "GoalReward", text = "", font = "heavy", size = 12, fit = true, minSize = 9, colour = Theme.grad.gold.top, outline = false,
		align = Enum.TextXAlignment.Right, Size = UDim2.new(0.5, -44, 0, 14), Position = UDim2.new(0.5, 34, 1, -23), ZIndex = 5, Active = false,
	}, content)
	els.goalReward.Visible = false
	-- pass 4: tapping the goal card asks the retention layer to point the guide at the goal
	local tap = Ui.make("TextButton", { Name = "Tap", Text = "", BackgroundTransparency = 1, AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 9 }, face)
	tap.Activated:Connect(function()
		Motion.squash(face, 0.08)
		Audio.play("uiClick", 0.5)
		if compactNow() and FeatureGateClient.isUnlocked("tutorial") then
			-- onb1: in the tutorial the arrow says "tap this", so the first tap must do the thing (it only unfolded the card)
			-- compact phones: a tap on the folded tab only opens it again
			local was = goalCollapsed
			expandGoal()
			if was then
				return
			end
		end
		for _, fn in goalTapHandlers do
			task.spawn(fn, goal)
		end
	end)
end

local function buildChips(root: Instance)
	local fblk = newBlock("Flock", root, 20, 3)
	els.flockBlock = fblk
	local fHolder, fLabel = Ui.chip({ Name = "Chip", text = "", icon = "flock", width = 176, height = 46, stroke = Theme.stroke.thick }, fblk.inner)
	els.flockHolder, els.flockText = fHolder, fLabel
	els.flockFace = faceOf(fHolder)
	els.flockIcon = els.flockFace:FindFirstChild("Icon")
	Ui.tintIcon(els.flockIcon, C.flock)
	fLabel.TextColor3 = Ui.rgb(C.flock)
	els.flockBar = Ui.progress(els.flockFace, { height = 6, variant = "white", ratio = 1, stroke = 0 })
	els.flockBar.frame.AnchorPoint = Vector2.new(0, 1)
	els.flockBar.frame.Position = UDim2.new(0, 14, 1, -6)
	els.flockBar.frame.Size = UDim2.new(1, -28, 0, 6)
	els.flockBar.frame.ZIndex = 5
	els.flockBar.fill.BackgroundTransparency = 0.3
	els.flockBar.frame.Visible = false

	local pblk = newBlock("Pen", root, 20, 3)
	els.penBlock = pblk
	local pHolder, pLabel = Ui.chip({ Name = "Chip", text = "", icon = "pen", width = 176, height = 46, stroke = Theme.stroke.thick }, pblk.inner)
	els.penHolder, els.penText = pHolder, pLabel
	els.penFace = faceOf(pHolder)
	els.penIcon = els.penFace:FindFirstChild("Icon")
	pLabel.Size = UDim2.new(1, -64, 1, -12)
	pLabel.Position = UDim2.fromOffset(44, 0)
	els.penBar = Ui.progress(els.penFace, { height = 6, variant = "buttonAlt", ratio = 0, stroke = 0 })
	els.penBar.frame.AnchorPoint = Vector2.new(0, 1)
	els.penBar.frame.Position = UDim2.new(0, 14, 1, -6)
	els.penBar.frame.Size = UDim2.new(1, -28, 0, 6)
	els.penBar.frame.ZIndex = 5
	els.penPulseOverlay = Ui.make("Frame", {
		Name = "Pulse", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(Theme.grad.bad.top), BackgroundTransparency = 1,
		BorderSizePixel = 0, ZIndex = 0, Active = false,
	}, els.penFace)
	Ui.pill(els.penPulseOverlay)
	-- one white flash when the pen fills up
	els.penFlash = Ui.make("Frame", {
		Name = "Flash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1,
		BorderSizePixel = 0, ZIndex = 9, Active = false,
	}, els.penFace)
	Ui.pill(els.penFlash)
end

local function buildStrip(root: Instance)
	local blk = newBlock("Strip", root, 24, 3)
	els.stripBlock = blk
	StageStrip.build(blk.inner, {
		openMap = function()
			local h = buttonHandlers.map
			if h then
				h()
			end
		end,
		continue = function()
			local h = buttonHandlers.continue
			if h then
				h()
			end
		end,
		onDetail = function(on: boolean)
			if on then
				setFan(false)
			end
		end,
	})
end

local function buildMeter(root: Instance)
	local blk = newBlock("PaintMeter", root, 20, 5)
	els.meterBlock = blk
	blk.group.Visible = false
	blk.group.GroupTransparency = 1
	local row = Ui.make("Frame", { Name = "Row", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), Active = false }, blk.inner)
	local cHolder, cFace = Ui.surface({ Name = "Tier", Size = UDim2.fromOffset(80, 24), radius = Theme.radius.pill, elevation = 1, fill = "rarityDeep:Common", stroke = Theme.stroke.thin }, row)
	cHolder.Position = UDim2.fromOffset(0, 1)
	els.meterChip = cHolder
	els.meterChipFace = cFace
	els.meterTier = Ui.text({ Name = "Label", text = "", font = "heavy", size = 14, Size = UDim2.fromScale(1, 1), fit = true, ZIndex = 5, colour = C.white }, cFace)
	els.meterName = Ui.text({
		Name = "Name", text = "", font = "display", type = "heading", align = Enum.TextXAlignment.Left, fit = true,
		Size = UDim2.new(1, -88, 1, 0), Position = UDim2.fromOffset(88, 0), ZIndex = 3,
	}, row)
	els.meterBar = Ui.progress(blk.inner, { height = 18, variant = "rarity:Common", ratio = 0, segments = 1, stroke = Theme.stroke.thick })
	els.meterBar.frame.Position = UDim2.fromOffset(0, 32)
	els.meterRarity = ""
	els.meterSegments = 1
	els.meterFilled = 0
	els.meterTarget = nil
end


-- Size a HUD tile's 3D icon to its tile: captioned rail tiles keep room for the caption; utility tiles are icon-only.
local function fitTile(face: any, size: number, captioned: boolean)
	local icon = face:FindFirstChild("Icon")
	if icon and icon:IsA("GuiObject") then
		-- ui8 HUD PC 4: a captioned rail tile keeps its icon in the upper 72 % (sized 66 % so it never meets the
		-- caption); icon-only tiles use the book's utility scale
		local k = if captioned then 0.66 else Theme7.component.hudButton.iconScale
		icon.Size = UDim2.fromOffset(math.floor(size * k), math.floor(size * k))
		icon.Position = UDim2.fromScale(0.5, if captioned then 0.37 else 0.48)
	end
	local label = face:FindFirstChild("Label")
	if label and label:IsA("GuiObject") then
		label.Visible = captioned
		if captioned and label:IsA("TextLabel") then
			-- the caption in `label` (16 on PC), inside the face's lower 28 %, never below the readable floor
			label.AnchorPoint = Vector2.new(0.5, 0.5)
			label.Position = UDim2.fromScale(0.5, 0.86)
			label.Size = UDim2.new(1, -6, 0.28, 0)
			local info = layoutInfo
			local cap = Theme7.type("label", form(), if info then info.scale else 1)
			label:SetAttribute("FitMin", math.ceil(12 / (if info then info.scale else 1)))
			Ui.setFitMax(label, math.min(cap, math.floor(size * 0.26)))
		end
	end
end

local function buildSide(root: Instance)
	local blk = newBlock("Side", root, 28, 4)
	els.sideBlock = blk
	els.utilBlock = newBlock("Utility", root, 28, 4)
	els.buttons = {}
	local defs = table.clone(buttonDefs)
	if wantsPlayersTile() then
		table.insert(defs, { id = "players", label = Copy.ui7Hud.players, icon = "leaderboard" })
	end
	for _, def in defs do
		local slot = HudSlots.register({
			id = def.id, featureId = def.featureId, icon = def.icon, label = def.label, variant = def.variant,
			order = (HudModel.slotOrder :: any)[def.id],
			onActivated = function()
				local h = buttonHandlers[def.id]
				if h then
					h()
				end
			end,
		})
		local face = slot.button
		els.buttons[def.id] = { button = face, holder = face.Parent, badge = nil, slot = slot }
	end
	HudSlots.attach(blk.inner)
	-- compact phones: the "more" button the utility tiles fan out of (off elsewhere)
	local mblk = newBlock("More", root, 20, 4)
	els.moreBlock = mblk
	mblk.off = true
	mblk.group.Visible = false
	local more = Ui.button({
		Name = "More", label = "", variant = "plate", icon = "plus", layout = "stack", width = 56, height = 56, minSize = 44,
		radius = Theme7.component.hudButton.radius, elevation = 2, onClick = function()
			-- the More sheet: More opens it, More again closes it (Panels: one panel at a time, so no second panel)
			local ok, P = pcall(function(): any
				return require(script.Parent:WaitForChild("Panels") :: any)
			end)
			if ok and P then
				if P.current() == "more" then
					P.close()
				else
					P.open("more")
				end
			end
		end,
	}, mblk.inner)
	els.moreButton = more
	els.moreHolder = more.Parent
	els.moreHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	els.moreIcon = more:FindFirstChild("Icon")
	els.moreBadge = Ui.badge(more)
	-- a feature registering its own slot later (Skills, retention panels) re-flows the side block
	HudSlots.onChanged(function()
		relayoutSlots()
	end)
end

------------------------------------------------------------------------ layout
function Hud.applyLayout(info: Layout.Info, rects: Layout.Hud)
	layoutInfo, hudRects = info, rects
	-- a phone held upright: with no stage pill yet the objective has its row to itself, centred
	if rects.upright and rects.goalAlone and doneSince == 0 then
		local a = rects.goalAlone
		rects.goal, rects.objective = a, a
		rects.goalTab = { x = (info.viewW - rects.goalTab.w) / 2, y = a.y, w = rects.goalTab.w, h = rects.goalTab.h }
	end
	viewW7, viewH7 = info.viewW, info.viewH
	local z = Layout.hudSizes(info)

	-- coins: the pill at the block origin, the sub-pill hanging below it
	setBlock(els.coinsBlock, rects.coins)
	if plateSpot then
		els.coinsBlock.group.Position = plateTarget(plateSpot) -- a resize while the plate sits in a panel header
	end
	centre(els.pill, 0, 0, rects.pill.w, rects.pill.h)
	-- the coin overlaps the plate's left end, a little bigger than the plate is tall (mock ui7_mock_hud_*)
	local coinSize = math.floor(rects.pill.h * 1.25)
	els.coinIcon.Size = UDim2.fromOffset(coinSize, coinSize)
	els.coinIcon.Position = UDim2.new(0, math.floor(coinSize * 0.2), 0.5, 0)
	if els.coinGlow then
		els.coinGlow.Size = UDim2.fromOffset(coinSize * 1.7, coinSize * 1.7)
		-- compact phones: the soft glow reached 24 pt left of the plate, over the objective beside it (QA ui7c M6)
		els.coinGlow.Visible = not rects.compact
	end
	els.amount.Position = UDim2.new(0, math.floor(coinSize * 0.75), 0.5, 0)
	els.amount.Size = UDim2.new(0, math.max(40, rects.income.x - rects.coins.x - math.floor(coinSize * 0.75) - 6), 1, 0)
	-- QA ui7 B3: the hero face needs its full line height; cap the size to the plate and let fitLine shrink a long
	-- count ("18.5K", "2.8B" from Format.coins) to the width, never truncate it
	els.amount.TextTruncate = Enum.TextTruncate.None
	setLabelCap(els.amount, math.min(Theme7.type("hero", info.form, info.scale), rects.pill.h - 6))
	centre(els.incomeHolder, rects.income.x - rects.coins.x, rects.income.y - rects.coins.y, rects.income.w, rects.income.h)
	setLabelCap(els.income, if rects.compact then math.max(10, math.floor(rects.income.h * 0.7)) elseif info.form == "phone" then (if info.landscape then 14 else 15) else 16)
	hugPlate()

	-- goal card
	setBlock(els.goalBlock, rects.goal)
	local gh = rects.goal.h
	local tile = math.floor(gh * 0.72)
	els.goalTileHolder.Size = UDim2.fromOffset(tile, tile)
	if rects.compact then
		-- one line: the tile centred in the left square (it stays put when the pill folds to its tab), the line, a
		-- thin bar under it
		els.goalTileHolder.AnchorPoint = Vector2.new(0.5, 0.5)
		els.goalTileHolder.Position = UDim2.new(0, math.floor(gh / 2), 0.5, 0)
		els.goalText.TextWrapped = false
		els.goalText.Position = UDim2.fromOffset(gh + 2, 2)
		els.goalText.Size = UDim2.new(1, -(gh + 10), 1, -12)
		local bh = math.max(3, math.floor(4 / info.scale))
		els.goalBar.frame.Position = UDim2.new(0, gh + 2, 1, -5)
		els.goalBar.frame.Size = UDim2.new(1, -(gh + 12), 0, bh)
		els.goalReward.Visible = false
	else
		els.goalTileHolder.AnchorPoint = Vector2.new(0, 0.5)
		els.goalTileHolder.Position = UDim2.new(0, 10, 0.5, 0)
		els.goalText.TextWrapped = true
		els.goalText.Position = UDim2.fromOffset(tile + 18, 3)
		els.goalText.Size = UDim2.new(1, -tile - 26, 1, -6)
		els.goalBar.frame.Position = UDim2.new(0, 58, 1, -9)
		els.goalBar.frame.Size = UDim2.new(1, -90, 0, 10)
	end
	-- the line's starting size; setGoalText shrinks it to fit (QA ui7b N6)
	els.goalBaseSize = if rects.compact then math.floor(15 / info.scale) elseif info.form == "phone" then 16 else 20
	els.goalText.TextSize = els.goalBaseSize
	applyGoalFold(goalCollapsed, true)
	setGoalText(lastGoalMain)

	-- quest chip (12 Dec): under the goal card; a zero-height rect (Layout.hud called without opts.quest) hides it
	if els.questBlock and rects.quest then
		els.questRect = rects.quest
		setBlock(els.questBlock, rects.quest)
		QuestChip.applyLayout(info, rects.quest)
	end

	-- chips
	setBlock(els.flockBlock, rects.flock)
	-- pass 7: the flock and pen chips are retired (QA ui7 M2: a "Pen 2/18" fragment poked into the top bar)
	els.flockBlock.off, els.penBlock.off = true, true
	els.flockBlock.group.Visible, els.penBlock.group.Visible = false, false
	centre(els.flockHolder, 0, 0, rects.flock.w, rects.flock.h)
	setLabelCap(els.flockText, if info.form == "phone" then 15 else 16)
	setBlock(els.penBlock, rects.pen)
	centre(els.penHolder, 0, 0, rects.pen.w, rects.pen.h)
	setLabelCap(els.penText, if info.form == "phone" then 15 else 16)

	-- stage strip
	if rects.compact then
		-- the block spans the pill and the gate detail under it, so its CanvasGroup never clips the detail
		local st, gc = rects.stage, rects.gateChip
		local x0, y0 = math.min(st.x, gc.x), st.y
		local span = { x = x0, y = y0, w = math.max(st.x + st.w, gc.x + gc.w) - x0, h = gc.y + gc.h - y0 }
		setBlock(els.stripBlock, span)
		StageStrip.applyLayout(info, span, st.h, {
			card = { x = st.x - x0, y = 0, w = st.w, h = st.h },
			chip = { x = gc.x - x0, y = gc.y - y0, w = gc.w, h = gc.h },
			compact = true, noIcon = rects.gateIcon == false,
		})
	else
		-- the plate and the gate chip at Layout's rects, the spacing token apart (owner, 15 Dec)
		-- the block spans the plate AND the gate chip (Layout.stripSpan): on phones the chip sat outside rects.strip
		-- and the block's CanvasGroup cut the Next gate bar (iPad 16 Dec clip walker)
		local st, gc = rects.stage, rects.gateChip
		local sr = Layout.stripSpan(rects.strip, st, gc)
		setBlock(els.stripBlock, sr)
		StageStrip.applyLayout(info, sr, st.h, {
			card = { x = st.x - sr.x, y = st.y - sr.y, w = st.w, h = st.h },
			chip = { x = gc.x - sr.x, y = gc.y - sr.y, w = gc.w, h = gc.h },
		})
	end
	-- Belt and braces for QA round 3 issue 2: measure the real card and pull it back inside the gui's safe area.
	local stripGui = if rects.compact then nil else els.stripBlock.group:FindFirstAncestorOfClass("ScreenGui")
	if stripGui then
		local card = StageStrip.holder()
		local pos, size = card.AbsolutePosition, card.AbsoluteSize
		local gp, gs = stripGui.AbsolutePosition, stripGui.AbsoluteSize
		local dx = Layout.overshoot(pos.X, pos.X + size.X, gp.X + info.margin.left * info.scale, gp.X + gs.X - info.margin.right * info.scale, info.scale)
		if math.abs(dx) > 0.5 then
			local sp = Layout.stripSpan(rects.strip, rects.stage, rects.gateChip)
			setBlock(els.stripBlock, { x = sp.x + dx, y = sp.y, w = sp.w, h = sp.h })
		end
	end

	-- paint meter
	setBlock(els.meterBlock, rects.paint)
	els.meterBar.frame.Position = UDim2.fromOffset(0, rects.paint.h - 18)
	setLabelCap(els.meterName, typeSize("heading"))

	local buffRect = BuffModel.place(info.landscape, info.viewW, info.margin.right, z.gap, rects :: any)
	if buffRect then
		setBlock(els.buffBlock, buffRect)
	end
	els.buffBlock.group.Visible = buffRect ~= nil
	els.buffBlock.off = buffRect == nil
	BuffChip.applyLayout(buffRect)

	-- pass 9 boosts (BoostChip): a chip beside the coin plate on tablets and PCs; on a compact phone a tile in the free
	-- cell of the "more" fan (it opens and closes with the fan, so the standing phone HUD is unchanged)
	if els.boostBlock then
		local boostRect = BoostModel.place(rects, info, Layout, BoostChip.MAX_W)
		if boostRect then
			setBlock(els.boostBlock, boostRect)
		end
		els.boostBlock.group.Visible = boostRect ~= nil
		els.boostBlock.off = boostRect == nil
		local m = Layout.hudMargins(info)
		local alignRight = boostRect ~= nil and (boostRect.x < rects.coins.x or boostRect.x + boostRect.w >= info.viewW - m.right - 1)
		local o = Hud.layoutOpts()
		local cell = if rects.compact then BoostModel.fanCell(rects, o.utility + (if o.players then 1 else 0)) else nil
		BoostChip.applyLayout(if boostRect then { x = 0, y = 0, w = boostRect.w, h = boostRect.h } else nil, alignRight,
			if cell then els.utilBlock.inner else nil, cell)
	end

	-- the stat tree's XP bar (StatTree/XpBar mounted into this block): clear of the thumbstick and the fire zone
	if els.xpBlock then
		setBlock(els.xpBlock, rects.xp) -- pass 7: bottom centre (portrait: under the objective), tested clear of every keep-out
		applyXpScale()
	end

	-- pass 7: the main rail (grid, captions) and the utility row (icon-only; a column in portrait). The touch Players
	-- tile sits at rects.players: the end of the utility row, or beside the stage plate on phone landscape.
	setBlock(els.sideBlock, rects.side)
	setBlock(els.utilBlock, rects.utility)
	-- compact phones: the "more" button stands, the utility tiles fan out of it on a tap
	local mblk, ublk = els.moreBlock, els.utilBlock
	if rects.compact then
		setBlock(mblk, rects.more)
		centre(els.moreHolder, 0, 0, rects.more.w, rects.more.h)
		fitTile(els.moreButton, rects.more.w, false)
		if mblk.off then
			mblk.off = false
			mblk.group.Visible = not hudHidden and not centreBusy
			mblk.group.GroupTransparency = if mblk.group.Visible then 0 else 1
		end
		if not fanOpen then
			ublk.off = true
			ublk.group.Visible = false
		end
	else
		fanOpen = false
		mblk.off = true
		mblk.group.Visible = false
		if ublk.off then
			ublk.off = false
			ublk.group.Visible = not hudHidden and not centreBusy
			ublk.group.GroupTransparency = if ublk.group.Visible then 0 else 1
			ublk.group.Position = ublk.base
		end
	end
	local mainI, utilI = 0, 0
	local ux, uy = rects.utility.x, rects.utility.y
	for _, sl in HudSlots.list() do
		local holder = sl.holder
		if sl.group == "main" then
			mainI += 1
			holder.Parent = els.sideBlock.inner
			local col, row = Layout.gridCell(mainI, rects.sideCols)
			centre(holder, col * (rects.sideSize + rects.sideGap), row * (rects.sideSize + rects.sideGapV), rects.sideSize, rects.sideSize)
			fitTile(sl.button, rects.sideSize, not rects.compact) -- compact phones: icon-only tiles
		elseif sl.id == "players" and rects.players.w > 0 and (rects.players.x < ux or rects.players.y < uy or rects.players.x >= ux + rects.utility.w) then
			-- phone landscape: beside the stage plate, outside the utility block
			holder.Parent = els.utilBlock.inner
			centre(holder, rects.players.x - ux, rects.players.y - uy, rects.players.w, rects.players.h)
			fitTile(sl.button, rects.players.w, false)
		else
			utilI += 1
			holder.Parent = els.utilBlock.inner
			local dx, dy = Layout.utilOffset(rects, utilI) -- tested end to end in tests/qa10b_fixes
			centre(holder, dx, dy, rects.utilSize, rects.utilSize)
			-- a tile with no cell (the Players tile where the fan has no room for it, Layout playersDropped) hides
			holder.Visible = not (rects.utilCount ~= nil and utilI > rects.utilCount)
			fitTile(sl.button, rects.utilSize, false)
		end
	end
	if hudHidden then
		Hud.setHidden(true, true)
	end
	local _ = z
end

------------------------------------------------------------------------ side buttons
local function startRebirthLoops(face: any)
	for _, h in rebirthLoops do
		h:cancel(false)
	end
	rebirthLoops = {
		Motion.breathe(face, { glow = C.gold }),
		Motion.shine(face, { period = 3.3 }),
	}
end

-- Rebirth stays grey until the player can afford it, then turns gold, breathes and shines.
local function refreshRebirthButton()
	local state = ClientState.get()
	local b = els.buttons and els.buttons.rebirth
	if not state or not b then
		return
	end
	local ready = PanelModels.rebirth(state, Config.Economy, Deps.rebirthCosts).canAfford
	if els.rebirthReady == ready then
		return
	end
	local first = els.rebirthReady == nil
	els.rebirthReady = ready
	Hud.setBadge("rebirth", ready)
	local face = b.button
	if ready then
		if first then
			Ui.setVariant(face, "gold")
			startRebirthLoops(face)
		else
			Ui.setVariant(face, "gold", 0.3)
			Motion.pop(face):onDone(function()
				if els.rebirthReady then
					startRebirthLoops(face)
				end
			end)
		end
	else
		for _, h in rebirthLoops do
			h:cancel(false)
		end
		rebirthLoops = {}
		Ui.setVariant(face, "disabled")
	end
end

-- Number of island sets whose bonus can be claimed right now (the Index button's badge).
local function refreshIndexBadge()
	local state = ClientState.get()
	if not state then
		return
	end
	local n = 0
	for _, g in PanelModels.index(state, Config.Creatures, Config.Islands, Config.RarityById) do
		if g.claimable then
			n += 1
		end
	end
	Hud.setBadge("index", n > 0, n)
end

-- Tiles on the main rail (Layout.hud's buttonCount).
-- Is a tap-only drop-down (the fan or the gate detail) open, or did the fan close in the last `within` seconds?
-- The touch movement tiles sit under them and stand down meanwhile (QA pass 9: taps meant for the fan hit Sprint).
function Hud.dropDownOpen(within: number?): boolean
	local _ = within
	return StageStrip.detailShown() -- the fan is gone on touch phones (pass 10, v157): only the gate detail remains
end

function Hud.buttonCount(): number
	local n = 0
	for _, sl in HudSlots.list() do
		if sl.group == "main" then
			n += 1
		end
	end
	return math.max(5, n)
end

-- Everything else Layout.hud needs from the HUD: the quest tracker, the utility tile count, the Players tile.
function Hud.layoutOpts(): { quest: boolean, utility: number, players: boolean }
	local util, players = 0, false
	for _, sl in HudSlots.list() do
		if sl.group ~= "main" then
			if sl.id == "players" then
				players = true
			else
				util += 1
			end
		end
	end
	return { quest = true, utility = math.max(5, util), players = players }
end

-- Re-flow after a slot is added or removed. UI.client also re-runs its whole layout on size changes; this keeps the
-- side block right in between (other blocks that read rects.side catch up on the next full layout).
relayoutSlots = function()
	if not layoutInfo or not els.sideBlock then
		return
	end
	Hud.applyLayout(layoutInfo, Layout.hud(layoutInfo, Hud.buttonCount(), Hud.layoutOpts()))
end

-- On-screen rects of the side buttons (AbsolutePosition space), for Panels' backdrop: a tap on a side button while
-- another panel is open must switch to that panel (spec 4.1), but the panel backdrop sits above the HUD and takes the tap.
-- The side button block, for gamepad focus (PadNav).
-- The utility row's block (Daily, Goals, Rebirth, Settings): the gamepad's D-pad right lands here (pass 9).
function Hud.utilityGroup(): GuiObject?
	return if els.utilBlock then els.utilBlock.group else nil
end

function Hud.sideGroup(): GuiObject?
	return if els.sideBlock then els.sideBlock.group else nil
end

function Hud.sideRects(): { { id: string, x: number, y: number, w: number, h: number } }
	-- a locked slot is left out, so a tap on it over an open panel never opens what the lock refuses
	local out = {}
	for _, sl in HudSlots.list() do
		if sl.holder and sl.holder.Visible and HudSlots.isOpen(sl.id) then
			local p, sz = sl.holder.AbsolutePosition, sl.holder.AbsoluteSize
			table.insert(out, { id = sl.id, x = p.X, y = p.Y, w = sz.X, h = sz.Y })
		end
	end
	return out
end

-- The visible face of a HUD button (pass 11 pet popups: a new pet flies to Pets), or nil while it is hidden / absent.
function Hud.buttonObject(id: string): GuiObject?
	local b = els.buttons and els.buttons[id]
	return if b then b.button else nil
end

function Hud.onButton(id: string, fn: () -> ())
	buttonHandlers[id] = fn
end

-- Only one side button breathes at a time: the one that needs attention (Daily, then Index). Rebirth keeps its own
-- gold breathe and shine, so it never competes.
local function applyAttention()
	local want = HudModel.attention({ daily = (badgeOn.daily or 0) > 0, index = badgeOn.index or 0 })
	if want == attentionId then
		return
	end
	if attentionLoop then
		attentionLoop:cancel(false)
		attentionLoop = nil
	end
	attentionId = want
	local b = if want and els.buttons then els.buttons[want] else nil
	if b then
		attentionLoop = Motion.breathe(b.button, { glow = if want == "daily" then C.buttonAlt else C.button })
	end
end

-- Notification badge on a side button (Daily ready, a claimable Index set, an affordable rebirth). `count` above 1
-- shows a number; the badge pops in, and pops again when the count changes.
function Hud.setBadge(id: string, on: boolean, count: number?)
	local b = els.buttons and els.buttons[id]
	if not b then
		return
	end
	local n = if on then math.max(1, count or 1) else 0
	if (badgeOn[id] or 0) == n then
		return
	end
	badgeOn[id] = n
	b.slot.setBadge(n)
	applyAttention()
end

-- The coins pill's coin icon: where coin flights land and punch (Panels get it through hooks.coinsTarget).
-- The coin plate (and its +n/s chip) in viewport px, for world boards that must stay clear of it (Stands).
function Hud.plateRects(): { { x: number, y: number, w: number, h: number } }
	local out = {}
	for _, g in { els.pill, els.incomeHolder } do
		if g and g.Parent and g.Visible and g.AbsoluteSize.X > 0 then
			local sg = g:FindFirstAncestorOfClass("ScreenGui")
			local dy = if sg and not sg.IgnoreGuiInset then game:GetService("GuiService"):GetGuiInset().Y else 0
			table.insert(out, { x = g.AbsolutePosition.X, y = g.AbsolutePosition.Y + dy, w = g.AbsoluteSize.X, h = g.AbsoluteSize.Y })
		end
	end
	return out
end

-- Pass 11 QA1: every HUD block on screen (coins, goal, strip, rails...) in viewport px, for world signs that must not
-- sit behind HUD cards ("Your Pen" / "Free Plot" were clipped, World/PlotSigns).
function Hud.blockRects(): { { x: number, y: number, w: number, h: number } }
	local out = {}
	local dy: number? = nil
	for _, blk in blocks do
		local g = blk.inner
		if blk.group.Parent and blk.group.Visible and blk.group.GroupTransparency < 0.5 and g.AbsoluteSize.X > 0 then
			if dy == nil then
				local sg = g:FindFirstAncestorOfClass("ScreenGui")
				dy = if sg and not sg.IgnoreGuiInset then game:GetService("GuiService"):GetGuiInset().Y else 0
			end
			table.insert(out, { x = g.AbsolutePosition.X, y = g.AbsolutePosition.Y + (dy :: number), w = g.AbsoluteSize.X, h = g.AbsoluteSize.Y })
		end
	end
	return out
end

function Hud.coinsTarget(): GuiObject?
	return els.coinIcon
end

local entrancePlayed = false
------------------------------------------------------------------------ hide and show
-- Fades every HUD block out (cinematics) or back in staggered 40 ms: coins, goal, chips, side buttons. The paint
-- meter simply stays hidden while the HUD is hidden. Side buttons also slide 24 px to the left.
-- Pass 7 (brand book 8 and 11): while a centre moment plays or a panel is open, only the coin plate stays. Reasons
-- stack ("present", "panel"); the HUD comes back when none is left. Every block is put back at its base position:
-- a slide or entrance cut short here used to leave the rail 20 px off the left edge (QA ui7 B5).
local coinsOnly: { [string]: boolean } = {}
local function applyCoinsOnly()
	local on = next(coinsOnly) ~= nil
	if centreBusy == on or not els.coinsBlock then
		centreBusy = on
		return
	end
	centreBusy = on
	if on then
		setFan(false)
	end
	if hudHidden then
		return -- a cinematic already has everything down; setHidden(false) restores what is allowed
	end
	for _, blk in blocks do
		if blk ~= els.meterBlock and blk ~= els.coinsBlock and not blk.off and not (moreOnTop and blk == els.moreBlock) then
			local g = blk.group
			blk.movedAt = os.clock()
			Motion.cancelAll(g)
			Motion.scaleOf(g).Scale = 1
			g.Position = blk.base
			if on then
				Motion.tween(g, Motion.dur.fast, "exit", { GroupTransparency = 1 }):onDone(function()
					if centreBusy then
						g.Visible = false
					end
				end)
			else
				g.Visible = true
				Motion.tween(g, Motion.dur.base, "standard", { GroupTransparency = 0 }, (blk.order - 1) * 0.03)
			end
		end
	end
end

-- Phones (coordinator, 14 Dec): while a panel is open the coin plate moves into the panel's header slab, left of the
-- close button (Layout.plateInHeader gives the spot), so the panel keeps its full height. The plate's block is
-- lifted into its own gui above the panels (DisplayOrder 21, same insets and scale as the HUD) for the trip and
-- tweened there and back. nil sends it home.

local function ensurePlateGui(): Frame
	if not plateGui then
		local g = Ui.make("ScreenGui", {
			Name = "SplatCoinsTop", ResetOnSpawn = false, IgnoreGuiInset = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
			DisplayOrder = 21, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, -- above the panels (20), under the popups (22)
		}, Players.LocalPlayer:WaitForChild("PlayerGui"))
		plateGui = g
		plateRoot = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, g)
		plateScale = Ui.make("UIScale", { Scale = 1 }, plateRoot)
	end
	local s = if layoutInfo then layoutInfo.scale else 1
	;(plateScale :: UIScale).Scale = s
	;(plateRoot :: Frame).Size = UDim2.fromScale(1 / s, 1 / s)
	return plateRoot :: Frame
end

function Hud.setPlateSpot(spot: { x: number, y: number, scale: number }?)
	local blk = els.coinsBlock
	if not blk then
		return
	end
	local g = blk.group
	local sc = Motion.scaleOf(g)
	blk.movedAt = os.clock()
	if spot then
		if not plateHome then
			plateHome = g.Parent
			g.Parent = ensurePlateGui()
		end
		plateSpot = spot
		Motion.cancelAll(g)
		Motion.cancelAll(sc)
		Motion.tween(g, Motion.dur.base, "decel", { Position = plateTarget(spot) })
		Motion.tween(sc, Motion.dur.base, "decel", { Scale = spot.scale })
	elseif plateHome then
		plateSpot = nil
		local home = plateHome
		Motion.cancelAll(g)
		Motion.cancelAll(sc)
		Motion.tween(sc, Motion.dur.base, "decel", { Scale = 1 })
		Motion.tween(g, Motion.dur.base, "decel", { Position = blk.base }):onDone(function()
			if plateSpot == nil and plateHome == home then
				plateHome = nil
				g.Parent = home
			end
		end)
	end
end

-- Phones (cam-aim1): while the More sheet is open the More button stays visible above the panels (the plate's
-- gui, DisplayOrder 21), so tapping it again closes the sheet. Off puts it back in the HUD root.
function Hud.setMoreOnTop(on: boolean)
	local blk = els.moreBlock
	if not blk or moreOnTop == on then
		return
	end
	moreOnTop = on
	local g = blk.group
	if on then
		moreHome = g.Parent
		g.Parent = ensurePlateGui()
		Motion.cancelAll(g)
		g.Visible = not blk.off
		g.GroupTransparency = 0
	elseif moreHome then
		g.Parent = moreHome
		moreHome = nil
		g.Visible = not blk.off and not hudHidden and not centreBusy
		g.GroupTransparency = if g.Visible then 0 else 1
	end
end

function Hud.setCoinsOnly(reason: string, on: boolean)
	coinsOnly[reason] = if on then true else nil
	applyCoinsOnly()
end

-- QA ui7b N16: a panel with its own coin plate in the header (Shop, Eggs) hides the HUD's, so coins never show twice;
-- so does a phone panel whose header carries another plate (Skills shows skill points, QA N10). Safe to call every
-- tick: only a change does anything.
function Hud.setPlateHidden(on: boolean)
	local blk = els.coinsBlock
	if not blk or plateHidden == on then
		return
	end
	plateHidden = on
	blk.off = on -- the hide, show and entrance passes leave it alone meanwhile
	blk.movedAt = os.clock()
	local g = blk.group
	if on then
		Motion.tween(g, Motion.dur.fast, "exit", { GroupTransparency = 1 }):onDone(function()
			if plateHidden then
				g.Visible = false
			end
		end)
	elseif not hudHidden then
		g.Visible = true
		Motion.tween(g, Motion.dur.base, "standard", { GroupTransparency = 0 })
	end
end

-- QA ui8 (phone coverage): on a compact phone the coach's tip pill has the XP bar's lane (Layout.hudCompact tip),
-- under the centre box. While it shows, the XP bar and the objective pill step aside (the tip is the instruction of
-- the moment), so the tip adds no coverage. Onboarding/Coach calls this a few times a second; only a change acts.
local tipShowing = false
function Hud.setTipShowing(on: boolean)
	on = on and compactNow()
	if tipShowing == on then
		return
	end
	tipShowing = on
	for _, blk in { els.goalBlock, els.xpBlock } do
		if blk then
			blk.off = on
			blk.movedAt = os.clock()
			local g = blk.group
			if on then
				Motion.tween(g, Motion.dur.fast, "exit", { GroupTransparency = 1 }):onDone(function()
					if tipShowing then
						g.Visible = false
					end
				end)
			elseif not hudHidden and not centreBusy then
				g.Visible = true
				g.Position = blk.base
				Motion.tween(g, Motion.dur.base, "standard", { GroupTransparency = 0 })
			end
		end
	end
end

-- The HUD's current layout rects (design px of the HUD frame), for the coach and the edge arrow.
-- onb2: a walk-up card docks where the XP bar is on a phone (it covered the player from higher up), so the bar steps
-- aside while one is open.
local xpCovers: { [string]: boolean } = {}
function Hud.coverXp(who: string, on: boolean)
	xpCovers[who] = if on then true else nil
	if els.xpBlock then
		els.xpBlock.inner.Visible = not (compactNow() and next(xpCovers) ~= nil)
	end
end

-- Where the coin plate ends, in full-screen px (0 while the HUD is away): popups over animals stay under it.
function Hud.topRowBottom(): number
	local pill = els.pill
	if not pill or hudHidden or centreBusy then
		return 0
	end
	return pill.AbsolutePosition.Y + pill.AbsoluteSize.Y + (game:GetService("GuiService"):GetGuiInset()).Y
end

function Hud.rects(): Layout.Hud?
	return hudRects
end

function Hud.setCentreBusy(on: boolean)
	Hud.setCoinsOnly("present", on)
end

function Hud.setHidden(hidden: boolean, instant: boolean?)
	if not els.coinsBlock then
		return
	end
	local was = hudHidden
	if hidden then
		setFan(false)
	end
	hudHidden = hidden
	if was == hidden and not instant then
		return
	end
	for _, blk in blocks do
		if blk ~= els.meterBlock and not blk.off then
			local g = blk.group
			blk.movedAt = os.clock()
			local isSide = blk == els.sideBlock
			local away = UDim2.new(blk.base.X.Scale, blk.base.X.Offset - 24, blk.base.Y.Scale, blk.base.Y.Offset)
			Motion.cancelAll(g)
			if entrancePlayed then
				Motion.scaleOf(g).Scale = 1 -- an entrance cut short must not leave a block part-scaled
			end
			if hidden then
				if instant then
					g.GroupTransparency = 1
					g.Visible = false
					if isSide then
						g.Position = away
					end
				else
					Motion.tween(g, 0.2, "exit", { GroupTransparency = 1 }):onDone(function()
						if hudHidden then
							g.Visible = false
						end
					end)
					if isSide then
						Motion.tween(g, 0.2, "exit", { Position = away })
					end
				end
			elseif centreBusy and blk ~= els.coinsBlock then
				-- a centre moment is still up: these come back when it ends (setCentreBusy(false))
				g.Visible = false
				g.GroupTransparency = 1
			else
				g.Visible = true
				local delay = (blk.order - 1) * 0.04
				g.Position = blk.base -- whatever motion was cut short, start from the block's own place
				if instant then
					g.GroupTransparency = 0
				else
					if isSide then
						g.Position = away
						Motion.tween(g, 0.28, "back", { Position = blk.base }, delay) -- pass 4: lands with a small overshoot
					end
					Motion.tween(g, 0.2, "standard", { GroupTransparency = 0 }, delay)
				end
			end
		end
	end
	if hidden then
		els.meterBlock.group.Visible = false
		els.meterShown = false
	end
end

-- First show after the intro (pass 4): the coin counter, goal card, chips, strip and buttons pop in one after
-- another. Each block scales about its own centre (the Position tween keeps the pivot there) and fades in.
-- Once per session; does nothing while a cinematic has the HUD hidden. Reduced motion: a staggered fade.
function Hud.playEntrance()
	if entrancePlayed or hudHidden or not els.coinsBlock then
		return
	end
	entrancePlayed = true
	local E = Curves.hudEntrance
	local reduced = Motion.isReduced()
	for _, blk in blocks do
		if blk ~= els.meterBlock and blk.group.Visible and not blk.off then
			local g = blk.group
			blk.movedAt = os.clock() + 1
			local delay = (blk.order - 1) * E.step
			g.GroupTransparency = 1
			Motion.tween(g, E.fade, "standard", { GroupTransparency = 0 }, delay)
			if not reduced then
				local sc = Motion.scaleOf(g)
				local dx, dy = Curves.centrePivot(g.Size.X.Offset, g.Size.Y.Offset, E.from)
				sc.Scale = E.from
				g.Position = UDim2.new(blk.base.X.Scale, blk.base.X.Offset + dx, blk.base.Y.Scale, blk.base.Y.Offset + dy)
				Motion.tween(sc, E.dur, "back", { Scale = 1 }, delay)
				Motion.tween(g, E.dur, "back", { Position = blk.base }, delay)
			end
		end
	end
end

------------------------------------------------------------------------ goal card
function Hud.onGoalChanged(fn: (Goals.Goal) -> ())
	table.insert(goalListeners, fn)
	fn(goal)
end

-- Three quick punches on the goal card (first tame: draws the eye to the new goal).
-- A tap on the goal card (Client/Retention points the guide beam, or opens the claim).
function Hud.onGoalTap(fn: (Goals.Goal) -> ())
	table.insert(goalTapHandlers, fn)
end

function Hud.pulseGoal()
	expandGoal()
	local holder = els.goalHolder
	for i = 0, 2 do
		task.delay(i * 0.45, function()
			Motion.punch(holder, 0.1)
		end)
	end
	if Assets.has("glow_ring") then
		local ring = Ui.glowRing(holder, C.gold, 1.12)
		local target, prop = Ui.ringTransparency(ring)
		local t: any = target
		t[prop] = 0.5
		task.delay(1.5, function()
			ring:Destroy()
		end)
	end
end

function Hud.currentGoal(): Goals.Goal
	return goal
end

local function goalCtx(): Goals.Ctx
	return {
		model = Deps.StageModel,
		stages = Deps.stages,
		creatures = Config.Creatures,
		rarityById = Config.RarityById,
		upgrades = Config.Upgrades,
		goalTames = Config.Economy.onboarding.goalCardTames,
		rebirthCost = nil,
		currentStage = (function(): string?
			local v = Players.LocalPlayer:GetAttribute(Deps.World.PlayerAttributes.CurrentStage)
			return if type(v) == "string" then v else nil
		end)(),
		upgradeCost = Deps.costs.upgradeCost,
	}
end

-- The reward tail on the goal card: only for goals about a gate. The bar shrinks to make room for it.
local goalRewardAlt = false
-- QA ui7b N6: one short item ("Gives 4.2K coins", "Next pet slot in 2 stages"), never the whole list cut short.
local function goalTail(stageId: string, alt: boolean): string?
	if alt then
		local cd = RewardAdapter.tail(nil, true)
		if cd then
			return cd
		end
	end
	local lines = RewardAdapter.lines(stageId)
	return if lines[1] then Copy.render(Copy.stage.givesTail, { what = lines[1] }) else nil
end

local function paintGoalReward()
	if compactNow() then
		els.goalReward.Visible = false -- one line on a compact phone; the stage pill's detail shows the reward
		goalRewardOn = false
		return
	end
	local text: string? = nil
	-- pass 11 QA1: the reward tail ("Gives 191 coins", "Pet slot: 2 stages") waits for the end of the tutorial
	if goal.stageId and goal.id ~= "CrossBridge" and goal.id ~= "AllStages" and not FeatureGateClient.wordless() then
		text = goalTail(goal.stageId, goalRewardAlt)
	end
	els.goalReward.Visible = text ~= nil
	goalRewardOn = text ~= nil
	if text and els.goalReward.Text ~= text then
		els.goalReward.Text = text
		refitGoal()
	end
	els.goalBar.frame.Size = if text then UDim2.new(0.5, -50, 0, 10) else UDim2.new(1, -90, 0, 10)
end

-- "hub" | "outpost": where the Buy goal's stand is, set by UI.client from the player's position.
local goalWhere = "hub"
local goalTextFor: (Goals.Goal) -> string
local cardText: (string) -> string
function Hud.setGoalWhere(where: string)
	if where == goalWhere then
		return
	end
	goalWhere = where
	if goal.id == "BuyUpgrade" and goalInitialised and not goalAnimating then
		setGoalText(goalTextFor(goal))
	end
end

-- Pass 4 retention layer (Client/Retention): a goal that outranks the stage goals (something to claim, unspent
-- skill points) and the always-visible next-unlock line under the goal.
local goalOverride: Goals.Goal? = nil
local refreshGoalFn: () -> () = function() end

local function richEscape(text: string): string
	return (string.gsub(string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

-- The goal card text: the goal, then the next locked feature in a smaller, muted line.
cardText = function(main: string): string
	-- pass 11 QA1: no "Fire Rate unlocks after your first tame" during the wordless tutorial
	if not nextUnlockLine or nextUnlockLine == "" or FeatureGateClient.wordless() then
		return richEscape(main)
	end
	local size = math.max(11, math.floor(els.goalText.TextSize * 0.72))
	return string.format('%s\n<font size="%d" color="#%06X">%s</font>', richEscape(main), size, Theme.grad.gold.top, richEscape(nextUnlockLine))
end

-- Sets the objective line and fits it (QA ui7b N6: no trailing dots). The line starts at the layout's size and shrinks
-- a point at a time; on PC and tablet the smaller next-unlock line goes first if the two will not fit together. A
-- compact phone shows the objective alone, on one line.
local goalFitKey = ""
setGoalText = function(main: string)
	local label = els.goalText
	if not label then
		return
	end
	lastGoalMain = main
	local base: number = els.goalBaseSize or label.TextSize
	local barOn = els.goalBar ~= nil and els.goalBar.frame.Visible
	if not compactNow() then
		-- tablet and PC: the line sits above its bar (centred on the whole card, the bar cut the tails off g and y)
		label.Size = UDim2.new(label.Size.X.Scale, label.Size.X.Offset, 1, if barOn then -16 else -6)
	end
	local key = table.concat({ main, nextUnlockLine or "", tostring(base), tostring(compactNow()), tostring(label.AbsoluteSize.X), tostring(label.AbsoluteSize.Y), tostring(goalRewardOn), tostring(barOn) }, "|")
	if key == goalFitKey then
		return
	end
	goalFitKey = key
	local compact = compactNow()
	local minSize = if compact then math.max(9, math.floor(base * 0.6)) else 12
	local withLine = not compact and not goalRewardOn and not barOn
	if compact then
		label.TextWrapped = false -- one line while it stays readable; the second pass below wraps to two
	end
	for pass = 1, 2 do
		local size = base
		local floorSize = if compact and pass == 1 then HudFit.compactOneLineMin(base) else minSize
		while true do
			label.TextSize = size
			label.Text = if withLine then cardText(main) else richEscape(main)
			if label.TextFits or size <= floorSize then
				break
			end
			size -= 1
		end
		if compact and pass == 1 and not label.TextFits then
			label.TextWrapped = true
			continue
		end
		if label.TextFits or not withLine or not nextUnlockLine then
			break
		end
		withLine = false -- the objective matters more than the next-unlock hint
	end
	goalLineShown = withLine and nextUnlockLine ~= nil and nextUnlockLine ~= "" and not FeatureGateClient.wordless()
	refitGoal()
end

-- pass 11 (docs/ftue11.md): during the wordless tutorial the goal card keeps its icon tile, bar and numbers only
-- ("3/5", "120/250"): the words come back the moment the tutorial ends (FeatureGate.tutorialDone).
local TutorialText = require(script.Parent.TutorialText)
local numbersOnly = TutorialText.numbersOnly
local goalWords: (Goals.Goal) -> string
goalTextFor = function(g: Goals.Goal): string
	local text = goalWords(g)
	if FeatureGateClient.wordless() then -- pass 11 QA3: through stage 3 ("Claim your milestone" was a sentence)
		local n = numbersOnly(text)
		-- 22 Dec: a padlock and a bare "640" told nobody it was the gate's price
		if n ~= "" and g.id == "UnlockReady" then
			return Copy.render(Copy.goals.GateOpenShort, { coins = n })
		elseif n ~= "" and g.id == "SaveFor" then
			return Copy.render(Copy.goals.GateSaveShort, { coins = n })
		end
		return n
	end
	return text
end
goalWords = function(g: Goals.Goal): string
	if (g :: any).text then
		return (g :: any).text
	end
	local template = (Copy.goals :: any)[g.id] or ""
	local params = g.params
	if g.id == "BuyUpgrade" then
		params = table.clone(params or {})
		params.where = (Copy.standWhere :: any)[goalWhere] or Copy.standWhere.hub
	end
	return Copy.render(template, params, function(_: string, v: any): string
		if type(v) == "number" then
			return Format.coins(v)
		end
		return tostring(v)
	end)
end

-- Icon tile, accent strip, text and progress for a goal.
local function applyGoalVisuals(g: Goals.Goal)
	local style = HudModel.goalStyle(g.id)
	local accent = (Theme.grad :: any)[style.accent]
	local old = els.goalTile:FindFirstChild("Icon")
	if old then
		old:Destroy()
	end
	local icon = Ui.icon(style.icon, 34, accent.top, els.goalTile)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.ZIndex = 5
	els.goalAccent.BackgroundColor3 = Ui.rgb(accent.top)
	paintGoalReward()
	if g.progress ~= nil then
		els.goalBar.frame.Visible = true
		els.goalBar.set(math.clamp(g.progress, 0, 1), false)
	else
		els.goalBar.frame.Visible = false
	end
	setGoalText(goalTextFor(g)) -- after the bar and the tail: they decide whether the next-unlock line fits
	refitGoal()
	local check = els.goalTile:FindFirstChild("Check")
	if check then
		check:Destroy()
	end
end

-- The old goal was finished: flash the bar, pop a check over the tile, burst confetti, then slide the card out
-- to the left and the new goal in.
local goalAnimStarted = 0
local function playGoalComplete()
	goalAnimating = true
	goalAnimStarted = os.clock()
	els.goalBlock.movedAt = os.clock() + 1.2
	local bar = els.goalBar
	if bar.frame.Visible then
		bar.set(1, true)
		bar.flashSegment(1)
	end
	local check = Ui.icon("check", 34, C.good, els.goalTile)
	check.Name = "Check"
	check.AnchorPoint = Vector2.new(0.5, 0.5)
	check.Position = UDim2.fromScale(0.5, 0.5)
	check.ZIndex = 8
	Motion.pop(check)
	Motion.confetti(screenCentre(els.goalFace), 14, { Theme.grad.good.top, Theme.grad.gold.top, C.white })
	Audio.play("goalDone", 0.6)
	task.delay(0.6, function()
		local group = els.goalBlock.group
		local dist = hudRects.goal.w + 40
		Motion.slideOut(group, "left", function()
			group.Position = els.goalBlock.base
			applyGoalVisuals(goal)
			Motion.slideIn(group, "left", { distance = dist, dur = 0.32 })
			goalAnimating = false
			refitGoal()
		end, { distance = dist, dur = 0.22 })
	end)
end

local function refreshGoal()
	local state = ClientState.get()
	if not state then
		return
	end
	local next = goalOverride or Goals.current(state, goalCtx())
	local changed = not goalInitialised or next.id ~= goal.id or (next.stageId ~= goal.stageId)
	goal = next
	if changed then
		local firstShow = not goalInitialised
		goalInitialised = true
		goalShownAt = os.clock()
		expandGoal() -- compact phones: a new objective opens the pill for a few seconds
		if firstShow or goalAnimating or not els.goalBlock.group.Visible then
			if not goalAnimating then
				applyGoalVisuals(goal)
			end
		else
			playGoalComplete()
		end
		Hud.setBadge("pets", goal.id == "EquipPet") -- the dot on Pets while the first-pet goal is up
		for _, fn in goalListeners do
			fn(goal)
		end
	elseif not goalAnimating then
		goalInitialised = true
		paintGoalReward()
		if goal.progress ~= nil then
			els.goalBar.frame.Visible = true
			els.goalBar.set(math.clamp(goal.progress, 0, 1), true)
		else
			els.goalBar.frame.Visible = false
		end
		setGoalText(goalTextFor(goal)) -- refits the card (after the bar and the tail, which decide the second line)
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

refreshGoalFn = refreshGoal

-- Retention: a goal that outranks the stage goals ({ id, text, progress?, panelId? }; id picks the icon from
-- HudModel.goalStyles), or nil to hand back to Goals.current. A change animates like a finished goal.
function Hud.setGoalOverride(g: Goals.Goal?)
	local same = (g == nil and goalOverride == nil)
		or (g ~= nil and goalOverride ~= nil and g.id == goalOverride.id and (g :: any).text == (goalOverride :: any).text and g.progress == goalOverride.progress)
	if same then
		return
	end
	goalOverride = g
	refreshGoalFn()
end

-- The goal the stage rules pick, ignoring the retention override (Client/Retention ranks its own goals against it).
function Hud.baseGoal(): Goals.Goal?
	local state = ClientState.get()
	return if state then Goals.current(state, goalCtx()) else nil
end

-- Retention: the second, smaller line on the goal card ("Fusion unlocks at Bramble Maze"); nil hides it.
function Hud.setNextUnlockLine(text: string?)
	if text == nextUnlockLine then
		return
	end
	nextUnlockLine = text
	if goalInitialised and not goalAnimating then
		setGoalText(goalTextFor(goal))
	end
end

------------------------------------------------------------------------ chips
local function setPenPulse(on: boolean)
	if on and not penPulse then
		els.penPulseOverlay.BackgroundTransparency = 0.75
		penPulse = Motion.loop(els.penPulseOverlay, 0.5, "sine", { BackgroundTransparency = 0.45 }, true)
	elseif not on and penPulse then
		penPulse:cancel(false)
		penPulse = nil
		els.penPulseOverlay.BackgroundTransparency = 1
	end
end

-- Retention (pass 4): the away-earnings hint ("Earns 2h while away") takes turns with the pen count on the chip.
local penHint: string? = nil
local penHintShowing = false

local function refreshPen()
	local state = ClientState.get()
	if not state then
		return
	end
	local v = HudModel.pen(#state.pen, state.penCapacity or 0, PenRest.get(state).count)
	-- over capacity: say how many creatures are resting (not earning) instead of just "Pen full"
	els.penText.Text = if v.resting > 0 then Copy.render(Copy.hud.penResting, { n = v.resting })
		elseif v.full then Copy.render(Copy.hud.pen, { count = v.count, cap = v.cap }) -- wordless: "14/14" + the full icon
		elseif penHint and penHintShowing then penHint
		else Copy.render(Copy.hud.pen, { count = v.count, cap = v.cap })
	els.penBar.set(v.ratio, true)
	if els.penFull ~= v.full then
		Ui.setVariant(els.penFace, if v.full then "bad" else "surface", 0.2)
		-- the chip's icon turns into the overflowing pen while it is full
		local penIcon = els.penFace:FindFirstChild("Icon", true)
		local penArt = Assets.get(if v.full then "pen_full" else "pen")
		if penIcon and penIcon:IsA("ImageLabel") and penArt and Assets.isReal(penArt.id) then
			penIcon.Image = penArt.id
		end
		els.penBar.setVariant(if v.full then "bad" else "buttonAlt")
		setPenPulse(v.full)
		penShakeAt = os.clock()
		if v.full and els.penFull ~= nil then
			els.penFlash.BackgroundTransparency = 0.25
			Motion.tween(els.penFlash, 0.45, "exit", { BackgroundTransparency = 1 })
			Motion.punch(els.penHolder, 0.08)
		end
	end
	els.penFull = v.full
	if lastPenCount ~= nil and v.count > lastPenCount then
		Motion.punch(els.penHolder, 0.1)
		if not els.penBlock.off then -- onb2: the pen chip is retired; its "+1" floated half off the screen's right edge
			hudFloat(screenCentre(els.penHolder), "+1", Theme.grad.good.top)
		end
	end
	lastPenCount = v.count
end

function Hud.setPenHint(text: string?)
	penHint = text
	refreshPen()
end

function Hud.setFlock(phase: string, phaseEndsAt: number, nextFlockAt: number)
	flock.phase, flock.phaseEndsAt, flock.nextFlockAt = phase, phaseEndsAt, nextFlockAt
end

-- Pass 9: the Golden Flock's clock for the event line's "Golden Flock in 2:10" (Retention's Sessions client).
function Hud.flockInfo(): (string?, number, number)
	return flock.phase, flock.phaseEndsAt, flock.nextFlockAt
end

local function setFlockMode(mode: string)
	if mode == flockMode then
		return
	end
	local was = flockMode
	flockMode = mode
	local face = els.flockFace
	if flockShine then
		flockShine:cancel(false)
		flockShine = nil
	end
	els.flockBar.frame.Visible = mode == "Active"
	if mode == "Active" then
		Ui.setVariant(face, "flock")
		Ui.tintIcon(els.flockIcon, C.inkText)
		flockTotal = 0
		flockShine = Motion.shine(face, { period = 2 })
		Motion.pop(els.flockHolder)
		Motion.confetti(screenCentre(els.flockHolder), 20, { Theme.grad.flock.top, Theme.grad.gold.top, C.white })
	elseif mode == "Warning" then
		flockWarnPhase = -1
		Ui.tintIcon(els.flockIcon, C.white)
	else
		Ui.setVariant(face, "surface")
		Ui.tintIcon(els.flockIcon, C.flock)
		els.flockText.TextColor3 = Ui.rgb(C.flock)
		local st = els.flockText:FindFirstChildOfClass("UIStroke")
		if st then
			st.Enabled = true
		end
		if was == "Active" then
			Motion.punch(els.flockHolder, 0.1)
		end
	end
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
	setFlockMode(v.mode)
	-- pass 7: no standing flock chip; the warning and the flock itself take over the gate chip
	StageStrip.setFlock(if v.mode == "Active" or v.mode == "Warning" then text else nil)
	if v.mode == "Active" then
		flockTotal = math.max(flockTotal, v.seconds)
		els.flockBar.set(HudModel.flockRatio(v.seconds, flockTotal), false)
	elseif v.mode == "Warning" then
		-- a shake and a tick every second of the last ten
		if v.seconds ~= flockSecondsShown then
			Motion.shake(els.flockIcon, { amplitude = 3, flash = false })
			Audio.play("flockTick", 0.5)
		end
	end
	flockSecondsShown = v.seconds
end

------------------------------------------------------------------------ coin burst
-- Coins fly from a screen fraction (default centre), or from a screen pixel position when the caller knows it (the
-- tamed creature), to the coin icon. Each arrival wobbles the icon.
function Hud.coinBurst(count: number, fromFraction: Vector2?, fromScreenPos: Vector2?)
	if not layoutInfo then
		return
	end
	local from = fromScreenPos
	if not from then
		local f = fromFraction or Vector2.new(0.5, 0.5)
		from = Vector2.new(layoutInfo.viewW * layoutInfo.scale * f.X, layoutInfo.viewH * layoutInfo.scale * f.Y)
	end
	Motion.flyTo(from :: Vector2, els.coinIcon, "coin", count, {
		onArrive = function()
			local sc = Motion.scaleOf(els.coinIcon)
			sc.Scale = 1.25
			Motion.spring(sc, "Scale", 1, "wobble")
		end,
	})
	Audio.play("coinBurst", 0.9)
end

------------------------------------------------------------------------ per-frame
local acc = 0

local function flashAmount(hex: number)
	if els.amountGradient then els.amountGradient.Enabled = false end
	els.amount.TextColor3 = Ui.rgb(hex)
	task.delay(0.15, function()
		els.amount.TextColor3 = Ui.rgb(Theme7.accent.gold.base)
	end)
end

local function startRoll(kind: string, target: number)
	if rolling then
		rolling:cancel(false)
	end
	local from = coinDisplay.shown
	if kind == "spend" then
		flashAmount(Theme.grad.bad.top)
		hudFloat(belowCoins(), "-" .. Format.coins(from - target), Theme.grad.bad.top, true)
	end
	if kind == "gain" then
		-- a big haul also kicks the coin icon; a huge one floats the amount too
		local tier = HudModel.gainTier(target - from, from)
		if tier ~= "small" then
			local sc = Motion.scaleOf(els.coinIcon)
			sc.Scale = if tier == "huge" then 1.45 else 1.28
			Motion.spring(sc, "Scale", 1, "wobble")
			hudFloat(belowCoins(), "+" .. Format.coins(target - from), Theme.grad.coin.top, true)
		end
	end
	local h = Motion.countTo(els.amount, from, target, if kind == "spend" then 0.35 else nil, Format.coins)
	rolling = h
	h:onDone(function()
		if rolling == h then
			rolling = nil
			coinDisplay.shown = ClientState.coinsNow()
			lastCoinText = els.amount.Text
		end
	end)
end

local function updateCoins(dt: number)
	local target = ClientState.coinsNow()
	if not hudReady then
		if not ClientState.isReady() then
			return
		end
		hudReady = true
		coinDisplay.shown = target
		prevCoinTarget = target
	end
	local st = ClientState.get()
	local rate = if st then (st.incomePerSecond or 0) else 0
	local before = prevCoinTarget or target
	local change = HudModel.classifyCoinChange(before, target, dt, rate)
	prevCoinTarget = target
	if change == "tick" or change == "none" then
		-- passive pen income: gather the ticks and float a small "+N" over the pill every few seconds
		local n = HudModel.stepIncomeFloat(incomeFloat, math.max(target - before, 0), dt, 3)
		if n and not hudHidden and not rolling then
			hudFloat(belowCoins(), "+" .. Format.coins(n), Theme.grad.good.top, true)
		end
	end
	if change == "gain" or change == "spend" then
		startRoll(change, target)
	end
	if rolling then
		return
	end
	local shown = HudModel.stepCoins(coinDisplay, target, dt)
	local text = Format.coins(shown)
	-- live1: passive pen income ticks up silently. Coin sounds belong to player-triggered gains only
	-- (HudModel.coinSoundFor); the old soft tick here fired every couple of seconds for as long as a pen earned.
	lastShown = shown
	if text ~= lastCoinText then
		lastCoinText = text
		els.amount.Text = text
	end
end

local function showMeter(on: boolean)
	local g = els.meterBlock.group
	if on == els.meterShown then
		return
	end
	els.meterShown = on
	if on then
		g.Visible = true
		Motion.slideIn(g, "bottom", { distance = 12, dur = 0.18 })
	else
		Motion.tween(g, 0.2, "exit", { GroupTransparency = 1 }):onDone(function()
			if not els.meterShown then
				g.Visible = false
			end
		end)
	end
end

-- Pass 4: combat draws the paint ring on the creature itself (Blaster/HealthRing), so this stays off.
-- The creature's head billboard shows paint progress, so the HUD bar (which sat across the avatar's torso, QA 10 Dec
-- issue 6) is retired. The block stays built, hidden, so the layout and tests keep their shape.
Hud.PAINT_METER = false

local function updateMeter(dt: number)
	if not Hud.PAINT_METER then
		if els.meterShown then
			showMeter(false)
		end
		els.meterBlock.group.Visible = false
		els.meterTarget = nil
		return
	end
	local target = BlasterLink.getAimTarget()
	local paint: number? = nil
	if target then
		local p = target:GetAttribute(Deps.World.CreatureAttributes.Paint)
		paint = if type(p) == "number" then p else 0
	end
	HudModel.stepMeter(meter, paint, dt)
	showMeter(meter.visible and not hudHidden)
	if not meter.visible then
		els.meterTarget = nil
		return
	end
	if target then
		if els.meterTarget ~= target then
			-- a new creature: set its name, tier colours and segments without any hit flash
			els.meterTarget = target
			local rarity = target:GetAttribute(Deps.World.CreatureAttributes.Rarity)
			local rid = if type(rarity) == "string" and (Theme.rarity :: any)[rarity] then rarity else "Common"
			local cid = target:GetAttribute(Deps.World.CreatureAttributes.CreatureId)
			local def = if type(cid) == "string" then Config.CreatureById[cid] else nil
			local rdef = Config.RarityById[rid]
			els.meterName.Text = if def then def.displayName else ""
			els.meterTier.Text = if rdef then rdef.displayName else rid
			els.meterTier.TextColor3 = Ui.rgb(Theme.rarityText(rid))
			Ui.setVariant(els.meterChipFace, "rarityDeep:" .. rid)
			els.meterTier.TextColor3 = Ui.rgb(Theme.rarityText(rid)) -- setVariant recolours the label for contrast: put the tier colour back
			els.meterBar.setVariant("rarity:" .. rid)
			-- combat pass 4: a creature's toughness is its MaxHp attribute (stage-scaled), not the rarity's hitsToTame
			local maxHp = target:GetAttribute("MaxHp")
			els.meterSegments = HudModel.segments(if type(maxHp) == "number" then maxHp elseif rdef then rdef.hitsToTame else 1)
			els.meterBar.setSegments(els.meterSegments)
			els.meterFilled = HudModel.filledSegments(meter.fill, els.meterSegments)
		end
		local filled = HudModel.filledSegments(paint or 0, els.meterSegments)
		if filled > els.meterFilled then
			for i = els.meterFilled + 1, filled do
				els.meterBar.flashSegment(i)
			end
			Motion.punch(els.meterBlock.inner, 0.06)
			if filled >= els.meterSegments then
				els.meterBar.flashSegment(els.meterSegments) -- full: the bar flashes white
			end
		end
		els.meterFilled = filled
	end
	els.meterBar.set(meter.fill, false)
end

-- QA ui7b N3: the objective plate's face was found 7 pt off the left edge on PC and tablet, and the stage strip 1 pt
-- above the top on phone, at rest. Whatever motion left them there (a slide or a pop cut short by a hide, a panel or a
-- re-layout), a block that Hud has not moved for a while is put back exactly at its base, at scale 1, and a goal
-- animation that never finished is closed. Compact phones also fold the objective and the fan here and keep the
-- "more" badge in step with the tiles inside it.
local function settleBlocks()
	local now = os.clock()
	if goalAnimating and now - goalAnimStarted > 3 then
		goalAnimating = false
		applyGoalVisuals(goal)
	end
	if not hudHidden and entrancePlayed then
		for _, blk in blocks do
			if not blk.off and blk ~= els.meterBlock and now - (blk.movedAt or 0) > 1.5 and not (blk == els.coinsBlock and plateSpot) then
				local g = blk.group
				if g.Position ~= blk.base then
					g.Position = blk.base
				end
				local sc = g:FindFirstChild("MotionScale")
				if sc and sc:IsA("UIScale") and sc.Scale ~= 1 then
					sc.Scale = 1
				end
			end
		end
		if hudRects and els.goalHolder and not goalAnimating and now - (els.goalBlock.movedAt or 0) > 1.5 then
			local x, y, w, h = goalShape(goalCollapsed)
			local want = UDim2.fromOffset(x + w / 2, y + h / 2)
			if els.goalHolder.Position ~= want and now - goalFoldAt > 0.8 then
				els.goalHolder.Position = want
				els.goalHolder.Size = UDim2.fromOffset(w, h)
				els.goalContent.Visible = not goalCollapsed
			end
		end
	end
	applyFirstMinutes()
	if compactNow() then
		if entrancePlayed and not hudHidden and not centreBusy and els.moreBlock and not els.moreBlock.off then
			showCaption("more", hudRects.more, Copy.ui7Hud.moreCaption)
		end
		if not goalCollapsed and not goalAnimating and now > goalExpandUntil and FeatureGateClient.isUnlocked("tutorial") then
			applyGoalFold(true)
		end
		local n = 0
		for _, sl in HudSlots.list() do
			if sl.group ~= "main" then
				n += HudSlots.badgeCount(sl.id)
			end
		end
		if n ~= moreBadgeN and els.moreBadge then
			moreBadgeN = n
			if n > 0 then
				els.moreBadge.set(n) -- QA ui7c m9: the count, never an empty dot
			else
				els.moreBadge.show(false)
			end
		end
	end
end

local function frame(dt: number)
	updateCoins(dt)
	updateMeter(dt)

	-- flock warning: alternate bad and gold at 2 Hz
	if flockMode == "Warning" then
		local phase = HudModel.warningPhase(os.clock())
		if phase ~= flockWarnPhase then
			flockWarnPhase = phase
			Ui.setVariant(els.flockFace, if phase == 1 then "bad" else "gold")
		end
	end
	-- pen full: the icon shakes once every 4 s
	if els.penFull and os.clock() - penShakeAt >= 4 then
		penShakeAt = os.clock()
		Motion.shake(els.penIcon, { amplitude = 4, flash = false })
	end

	acc += dt
	if acc >= 0.25 then
		acc = 0
		settleBlocks()
		refreshFlock()
		refreshGoal()
		refreshRebirthButton()
		StageStrip.refresh()
	end
end

function Hud.init(root: Instance)
	els.captionLayer = Ui.make("Frame", { Name = "Captions", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 8, Active = false }, root)
	buildCoins(root)
	buildGoal(root)
	buildChips(root)
	buildStrip(root)
	buildMeter(root)
	buildSide(root)
	local questBlk = newBlock("Quests", root, 20, 2) -- 20: room for the claim punch and the pointer pulse
	els.questBlock = questBlk
	-- boardq2: the tracker widens to its content (live1) but the block is a CanvasGroup that clips to its own bounds,
	-- so the block widens with it or the counters and bar ends are cut at the old column edge
	QuestChip.setOnWidth(function(w: number)
		local r = els.questRect
		if r and r.h > 0 then
			setBlock(questBlk, Layout.questBlockRect(r, w))
		end
	end)
	QuestChip.build(questBlk.inner, function()
		local h = buttonHandlers.quests
		if h then
			h()
		end
	end)
	-- XP bar block (pass 4): a Hud block, so it hides with the HUD during cinematics and pops in with the entrance
	local xpBlk = newBlock("Xp", root, 8, 3)
	els.xpBlock = xpBlk
	els.xpHost = Ui.make("Frame", { Name = "Host", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, xpBlk.inner)
	task.spawn(function()
		local client = script.Parent.Parent
		local folder = client:WaitForChild("StatTree", 20)
		local mod = folder and folder:WaitForChild("XpBar", 10)
		if not mod then
			return
		end
		local ok, XpBar = pcall(require, mod)
		if not ok or type(XpBar) ~= "table" then
			return
		end
		local x: any = XpBar
		x.start() -- idempotent: builds the widget if StatTree.client has not yet
		x.mount(els.xpHost)
		applyXpScale()
	end)
	-- QA B5: the quest chip (progress and "Claim reward") stays out of sight until Quests has had its unlock moment
	task.spawn(function()
		while true do
			-- first10: and through the first stages, when three lines of reading would cover a quarter of a phone;
			-- the Quests button (with its badge) is there from the first gate
			local on = Retention4.announced(Config.Unlocks, "Quests", ClientState.get()) and not FeatureGateClient.wordless()
			if questBlk.inner.Visible ~= on then
				questBlk.inner.Visible = on
				if on then
					Motion.popIn(questBlk.inner)
				end
			end
			task.wait(0.5)
		end
	end)
	local boostBlk = newBlock("Boosts", root, 12, 3)
	els.boostBlock = boostBlk
	BoostChip.build(boostBlk.inner, function()
		local h = buttonHandlers.settings
		if h then
			h()
		end
	end)
	local buffBlk = newBlock("Buffs", root, 12, 3)
	els.buffBlock = buffBlk
	BuffChip.build(buffBlk.inner, function()
		local h = buttonHandlers.pets
		if h then
			h()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(4)
			if penHint then
				penHintShowing = not penHintShowing
				refreshPen()
				Motion.punch(els.penHolder, 0.06)
			elseif penHintShowing then
				penHintShowing = false
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(3.5)
			goalRewardAlt = not goalRewardAlt
			if goalInitialised and not goalAnimating then
				paintGoalReward()
				setGoalText(lastGoalMain) -- the tail may have come or gone: the second line follows (clean11)
			end
		end
	end)

	-- permanent slow shine on the premium entry point; it never breathes, so it does not compete with Daily
	Motion.shine(els.buttons.shop.button, { period = 5 })

	local function onState()
		local state = ClientState.get()
		if not state then
			return
		end
		local rate = state.incomePerSecond or 0
		if els.incomeHolder.Visible ~= (rate > 0) then
			els.incomeHolder.Visible = rate > 0
			hugPlate()
		end
		if rate > 0 then
			els.income.Text = Copy.render(Copy.hud.incomeShort, { rate = Format.rate(rate) })
		end
		if rate > lastIncome and lastIncome > 0 then
			Motion.punch(els.incomeHolder, 0.12)
			hudFloat(belowCoins(0.82), Copy.render(Copy.hud.incomeShort, { rate = Format.rate(rate - lastIncome) }), Theme.grad.good.top, true)
		end
		lastIncome = rate
	end
	ClientState.onChanged("incomePerSecond", onState)
	ClientState.onChanged("index", refreshIndexBadge)
	ClientState.onChanged("indexRewards", refreshIndexBadge)
	ClientState.onChanged("pen", refreshPen)
	ClientState.onChanged("penCapacity", refreshPen)
	for _, path in { "stats", "upgrades", "islands", "stages", "stageVisited", "index", "rebirths", "pen", "pets" } do
		ClientState.onChanged(path, refreshGoal)
	end
	StageStrip.init()
	task.spawn(function()
		ClientState.waitForReady()
		onState()
		refreshIndexBadge()
		refreshPen()
		refreshGoal()
		refreshFlock()
	end)
	refreshFlock()
	RunService.RenderStepped:Connect(frame)
end

return Hud
