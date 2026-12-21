--!strict
-- Stage HUD strip: current stage, a 20-pip progress strip for its island and the "Next gate" chip that glows when the
-- gate can be opened. At Home it turns into Continue (one tap to the highest stage reached) plus a Map button.
-- Tapping the card anywhere else opens the travel map. Built inside a Hud block; Hud owns hiding and layout rects.
-- Roblox runtime. The maths is StageModel (Lune-tested).

local Players = game:GetService("Players")

local ClientState = require(script.Parent.ClientState)
local FeatureGateClient = require(script.Parent.FeatureGateClient)
local HudFit = require(script.Parent.HudFit)
local TutorialText = require(script.Parent.TutorialText)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local Layout = require(script.Parent.Layout)
local Motion = require(script.Parent.Motion)
local RewardAdapter = require(script.Parent.RewardAdapter)
local Theme = require(script.Parent.Theme)
local Theme7 = require(script.Parent.Theme7)
local Ui = require(script.Parent.UiKit)

local StageStrip = {}

local C = Theme.colours
local Config = Deps.Config
local Model = Deps.StageModel
local idx = Deps.stages
local player = Players.LocalPlayer
local PIPS = 20

local els: any = {}
type Hooks = { openMap: () -> (), continue: () -> (), onDetail: ((boolean) -> ())? }
local hooks: Hooks = { openMap = function() end, continue = function() end }
local layoutW, layoutH = 340, 56
local lastKey = ""
local readyLoops: { any } = {}
local homeMode = false
local gateReady: boolean? = nil
local showCountdown = false -- the chip's reward tail alternates between "what it gives" and "next pet slot in N"
local flockText: string? = nil -- pass 7: during a golden flock the gate chip turns orange and counts it down
-- Pass 9: a server event (running, or the next one a few minutes away) takes turns with the gate line in the chip.
-- The golden flock wins over it. Compact phones show it only while a pulse lasts (Sessions client: at the moments
-- Logic/Sessions9.chipPulseKey names), so the standing HUD stays as small as before.
local eventText: string? = nil
local eventIcon = "clock"
local eventVariant = "teal"
local eventPulseUntil = 0
local eventTurn = false
-- Compact phones (owner, 14 Dec): the strip is one pill (badge, short name, thin pip bar) and the gate chip is a detail
-- that drops under it for a few seconds on a tap; a second tap while it shows opens the map.
local compact = false
local detailUntil = 0
local DETAIL_SECONDS = 4
local chipPhase = 0 -- QA ui7b N6: the chip cycles gate line, what it gives, next reward instead of one cut-off line

local function currentStageId(): string?
	local v = player:GetAttribute(Deps.World.PlayerAttributes.CurrentStage)
	return if type(v) == "string" and v ~= "Home" and idx.byId[v] then v else nil
end

-- ui8 HUD phone 2: on the compact pill the name shrinks to 14 pt at most; a name that still will not fit shows its
-- short form from Copy (never an ellipsis). Re-checked when the label is resized.
local titleFull = ""
local function fitTitle()
	local label = els.title
	if not label then
		return
	end
	if label.Text ~= titleFull then
		label.Text = titleFull
	end
	if not compact or titleFull == "" then
		return
	end
	local w = label.AbsoluteSize.X
	if w > 1 and label.TextBounds.X > w + 1 then
		label.Text = Copy.shortStageName(titleFull)
	end
end

local function setTitle(name: string)
	-- pass 11 QA1: the stage badge number and pips say where you are during the tutorial; the name comes after
	titleFull = TutorialText.forTutorial(FeatureGateClient.wordless(), name)
	fitTitle()
end

local function detailShowing(): boolean
	return compact and os.clock() < detailUntil
end

-- The gate chip's visibility on a compact phone: up while the detail is open or a golden flock counts down.
local function applyDetail()
	if not els.chip then
		return
	end
	if not compact then
		els.chip.Visible = true
		return
	end
	local on = detailShowing() or flockText ~= nil or (eventText ~= nil and os.clock() < eventPulseUntil)
	if els.chip.Visible ~= on then
		els.chip.Visible = on
		if on then
			Motion.popIn(els.chip)
		end
		local cb = hooks.onDetail
		if cb then
			cb(on)
		end
	end
end

-- Compact phones: drop the gate detail under the pill for a few seconds.
function StageStrip.showDetail(seconds: number?)
	if not compact then
		return
	end
	detailUntil = os.clock() + (seconds or DETAIL_SECONDS)
	applyDetail()
	task.delay((seconds or DETAIL_SECONDS) + 0.05, applyDetail)
end

-- Is the compact gate detail (a tap-only drop-down) open?
function StageStrip.detailShown(): boolean
	return detailShowing()
end

function StageStrip.hideDetail()
	detailUntil = 0
	applyDetail()
end

function StageStrip.build(parent: Instance, h: Hooks)
	hooks = h
	local card = Ui.button({
		Name = "Card", label = "", variant = "plate", width = 100, height = 56, minSize = 40, radius = Theme7.component.hudPlate.radius,
		elevation = 2, stroke = Theme7.component.hudPlate.outline, ZIndex = 2, sound = false, onClick = function()
			if compact and not homeMode and not detailShowing() then
				StageStrip.showDetail()
				return
			end
			hooks.openMap()
		end,
	}, parent)
	els.card = card
	els.cardHolder = card.Parent
	els.cardHolder.AnchorPoint = Vector2.new(0, 0)

	-- stage number badge (island colour); at Home it shows the island glyph
	local bHolder, bFace = Ui.surface({ Name = "Badge", Size = UDim2.fromOffset(38, 38), radius = Theme7.radius.chip, elevation = 1, fill = "island:Meadow", stroke = Theme7.outline.normal, ZIndex = 5 }, card)
	bHolder.AnchorPoint = Vector2.new(0, 0.5)
	bHolder.Position = UDim2.new(0, 8, 0.5, -1)
	els.badgeHolder, els.badgeFace = bHolder, bFace
	els.badgeNum = Ui.text({ Name = "Num", text = "1", font = "hero", size = 24, fit = true, minSize = 12, Size = UDim2.new(1, -6, 1, -4), Position = UDim2.fromOffset(3, 0), ZIndex = 7 }, bFace)
	els.badgeIcon = Ui.icon("island", 24, C.white, bFace)
	els.badgeIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	els.badgeIcon.Position = UDim2.fromScale(0.5, 0.5)
	els.badgeIcon.ZIndex = 7

	els.title = Ui.text({ Name = "Title", text = "", font = "display", size = 20, fit = true, minSize = 12, align = Enum.TextXAlignment.Left, ZIndex = 6,
		Size = UDim2.fromOffset(100, 22), Position = UDim2.fromOffset(54, 5) }, card)
	els.title:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitTitle)
	els.sub = Ui.text({ Name = "Sub", text = "", font = "heavy", size = 13, fit = true, minSize = 11, colour = Theme7.accent.grey.top, align = Enum.TextXAlignment.Left, outline = false, ZIndex = 6,
		Size = UDim2.fromOffset(100, 16), Position = UDim2.fromOffset(54, 28) }, card)

	-- 20 pips
	els.pipRow = Ui.make("Frame", { Name = "Pips", BackgroundTransparency = 1, Position = UDim2.fromOffset(54, 32), Size = UDim2.fromOffset(100, 14), ZIndex = 6, Active = false }, card)
	els.pips = {}
	for i = 1, PIPS do
		local pip = Ui.make("Frame", { Name = "Pip" .. i, BorderSizePixel = 0, BackgroundColor3 = Ui.rgb(Theme7.colours.plateTop), Size = UDim2.fromOffset(8, 8), ZIndex = 7, Active = false }, els.pipRow)
		Ui.corner(pip, 3)
		els.pips[i] = pip
	end

	-- onb2 (Cameron 21 Dec: "the progress looks bad, you can barely see it"): a phone's 20 pips were 4 px dots. A
	-- compact pill draws one thick gold bar with "3/20" on it instead.
	els.bar = Ui.progress(card, { height = 18, variant = "gold", ratio = 0, onPlate = true })
	els.bar.frame.ZIndex = 7
	els.bar.frame.Visible = false
	els.barText = Ui.text({ Name = "BarText", text = "", font = "hero", size = 16, fit = true, minSize = 11, Size = UDim2.fromScale(1, 1), ZIndex = 12 }, els.bar.frame)

	-- Home mode: gold Continue visual on the left, Map hint on the right. The Continue hit area is a transparent button over
	-- the whole left part of the card so the touch target stays large.
	local cHolder, cFace = Ui.surface({ Name = "ContinueVisual", radius = Theme.radius.normal, elevation = 1, fill = "gold", stroke = Theme.stroke.normal, ZIndex = 8 }, card)
	els.contHolder, els.contFace = cHolder, cFace
	els.contLabel = Ui.text({ Name = "Label", text = Copy.buttons.continue, font = "display", size = 20, fit = true, minSize = 12, colour = C.inkText, Size = UDim2.new(1, -10, 0, 22), Position = UDim2.fromOffset(5, 3), ZIndex = 9 }, cFace)
	-- pass 11 QA1: during the wordless tutorial the Continue button is an arrow, no words
	els.contArrow = Ui.icon("arrow_right", 26, nil, cFace)
	els.contArrow.Name = "Arrow"
	els.contArrow.AnchorPoint = Vector2.new(0.5, 0.5)
	els.contArrow.Position = UDim2.fromScale(0.5, 0.5)
	els.contArrow.ZIndex = 9
	els.contArrow.Visible = false
	els.contSub = Ui.text({ Name = "Sub", text = "", font = "heavy", size = 12, fit = true, minSize = 11, colour = C.inkText, outline = false, Size = UDim2.new(1, -10, 0, 14), Position = UDim2.fromOffset(5, 25), ZIndex = 9 }, cFace)
	local hit = Ui.make("TextButton", { Name = "ContinueHit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 12, Active = true }, card)
	els.contHit = hit
	hit.Activated:Connect(function()
		hooks.continue()
	end)
	Motion.press(hit, { face = cHolder })
	els.mapHint = Ui.text({ Name = "MapHint", text = Copy.buttons.map, font = "heavy", size = 14, fit = true, minSize = 11, colour = C.white, ZIndex = 9, Active = false }, card)
	els.mapIcon = Ui.icon("island", 22, C.white, card)
	els.mapIcon.ZIndex = 9

	-- the next-gate chip hangs off the bottom edge
	-- pass 7: the gold next-gate chip sits under the plate (its own rect, Layout.hud().gateChip)
	local chip, label = Ui.chip({ Name = "GateChip", text = "", width = 150, height = 28, variant = "gold", stroke = Theme7.outline.normal, ZIndex = 6, icon = "gate", iconSize = 18 }, parent)
	els.chip, els.chipLabel = chip, label
	Ui.fitLine(label, 10, 16, "bodyBold") -- QA ui7 B5: a long gate line shrinks to the chip, never runs off the screen
	els.chipFace = chip:FindFirstChild("Face")
	els.chipIcon = els.chipFace and els.chipFace:FindFirstChild("Icon")
	els.chipIconKey = "gate"
	chip.AnchorPoint = Vector2.new(0, 0)
	chip.ZIndex = 6
	label.TextColor3 = Ui.rgb(Theme7.colours.ink)
	-- clean11: the gate line's invisible twin at its cap size, so the chip hugs "640" (fitStrip)
	els.chipMeasure = Ui.make("TextLabel", {
		Name = "ChipMeasure", BackgroundTransparency = 1, TextTransparency = 1, FontFace = label.FontFace, TextSize = 16,
		Text = "", Size = UDim2.fromOffset(2000, 10), Position = UDim2.fromOffset(-4000, 0), Active = false,
	}, parent)
end

-- clean11 (Cameron 21 Dec: the top-right card was two arrows and a long empty bar, the "640" chip a long gold bar):
-- the card and the gate chip hug what they show and keep the right edge (HudFit). The wordless Home card is the
-- island badge, the gold Continue arrow and the map glyph; with words (after the tutorial) it takes its full slot.
local function fitStrip()
	local r = els.cardRect
	if not els.card or not r then
		return
	end
	local wordlessHome = homeMode and not compact and els.contLabel.Text == ""
	local w = if wordlessHome then math.min(r.w, HudFit.homeCardW(r.h)) else r.w
	els.cardHolder.Position = UDim2.fromOffset(r.x + r.w - w, r.y)
	els.cardHolder.Size = UDim2.fromOffset(w, r.h)
	if not compact then
		local h = r.h
		if wordlessHome then
			local cw = HudFit.contW(h)
			els.contHolder.Position = UDim2.fromOffset(52, 6)
			els.contHolder.Size = UDim2.fromOffset(cw, h - 12)
			els.contHit.Size = UDim2.fromOffset(52 + cw, h)
			els.mapIcon.Position = UDim2.fromOffset(52 + cw + 8, math.floor((h - 22) / 2))
		else
			local contW = math.floor(r.w * 0.56)
			els.contHolder.Position = UDim2.fromOffset(52, 6)
			els.contHolder.Size = UDim2.fromOffset(contW - 52 - 2, h - 12)
			els.contHit.Size = UDim2.fromOffset(contW, h)
			els.mapIcon.Position = UDim2.fromOffset(contW + 6, math.floor((h - 22) / 2))
		end
	end
	local c = els.chipRect
	if c and els.chip then
		local m = els.chipMeasure
		local text: string = els.chipLabel.Text
		local scale = math.max(els.hudScale or 1, 0.01)
		local textW = 0
		if text ~= "" then
			m.Text = text
			textW = m.TextBounds.X / scale
			if textW <= 0 then
				textW = HudFit.estimate(text, 16)
			end
		end
		local iconW = if els.chipNoIcon then 0 else (els.chipIconSize or 18)
		local cw = math.min(c.w, HudFit.chipW(c.h, iconW, textW))
		els.chip.Size = UDim2.fromOffset(cw, c.h)
		els.chip.Position = UDim2.fromOffset(c.x + c.w - cw, c.y)
	end
end

-- rect: the whole strip block (card plus overhang), design px. Compact phones pass opts: the card's and the gate
-- detail's rects inside the block (the block spans both so the detail is never clipped by its CanvasGroup).
function StageStrip.applyLayout(info: Layout.Info, rect: Layout.Rect, cardH: number, opts: { card: Layout.Rect, chip: Layout.Rect, compact: boolean?, noIcon: boolean? }?)
	compact = opts ~= nil and opts.compact == true
	local cardX, cardY, cardW = 0, 0, rect.w
	if opts then
		cardX, cardY, cardW = opts.card.x, opts.card.y, opts.card.w
	end
	layoutW, layoutH = cardW, cardH
	els.cardRect = { x = cardX, y = cardY, w = cardW, h = cardH }
	els.hudScale = info.scale
	els.cardHolder.Position = UDim2.fromOffset(cardX, cardY)
	els.cardHolder.Size = UDim2.fromOffset(cardW, cardH)
	-- the stage badge: 38 on the standing strip, the pill's height less a margin on a compact phone
	local badge = if compact then math.floor(cardH - 10) else 38
	els.badgeHolder.Size = UDim2.fromOffset(badge, badge)
	els.badgeHolder.Position = UDim2.new(0, if compact then 5 else 8, 0.5, -1)
	Ui.setFitMax(els.badgeNum, if compact then math.floor(badge * 0.62) else 24)
	local textX = (if compact then 5 else 8) + badge + (if compact then 6 else 8)
	local textW = cardW - textX - (if compact then 8 else 12)
	local titleH = if compact then math.floor(cardH * 0.5) else 22
	els.title.Position = UDim2.fromOffset(textX, if compact then 3 else 5)
	els.title.Size = UDim2.fromOffset(textW, titleH)
	-- QA ui7c M1 / ui8 HUD phone 2: the compact pill's name shrinks to 14 pt, then shows its short form (fitTitle);
	-- never truncated (a truncated line also under-reports its width to the fit). The strip keeps its floor
	els.title:SetAttribute("FitMin", if compact then math.ceil(14 / info.scale) else 12)
	els.title.TextTruncate = if compact then Enum.TextTruncate.None else Enum.TextTruncate.AtEnd
	els.sub.Position = UDim2.fromOffset(textX, 28)
	els.sub.Size = UDim2.fromOffset(textW, 16)
	Ui.setFitMax(els.title, if compact then math.floor(titleH * 0.9) elseif info.form == "phone" then 19 else 21)
	-- pips: a thin bar of 20 on a compact pill
	local gap = if compact then 1 else 2
	local ph = if compact then 5 else 8
	local pw = math.max(if compact then 2 else 4, math.floor((textW - (PIPS - 1) * gap) / PIPS))
	local rowH = ph + 6
	els.pipRow.Size = UDim2.fromOffset(PIPS * pw + (PIPS - 1) * gap, rowH)
	els.pipRow.Position = UDim2.fromOffset(textX, cardH - rowH - (if compact then 4 else 9))
	els.pipH = ph
	for i, pip in els.pips do
		pip.Position = UDim2.fromOffset((i - 1) * (pw + gap), 3)
		pip.Size = UDim2.fromOffset(pw, ph)
	end
	els.barBox = { x = textX, w = textW, h = cardH }
	-- Home mode pieces: on a compact pill Continue takes the card and the map glyph sits at its right end
	if compact then
		local mapW = cardH
		els.contHolder.Position = UDim2.fromOffset(4, 4)
		els.contHolder.Size = UDim2.fromOffset(cardW - mapW - 6, cardH - 8)
		els.contHit.Position = UDim2.fromOffset(0, 0)
		els.contHit.Size = UDim2.fromOffset(cardW - mapW, cardH)
		els.mapHint.Size = UDim2.fromOffset(0, 0)
		local ms = math.floor(cardH * 0.55)
		els.mapIcon.Size = UDim2.fromOffset(ms, ms)
		els.mapIcon.Position = UDim2.fromOffset(cardW - mapW + math.floor((mapW - ms) / 2), math.floor((cardH - ms) / 2))
		els.contLabel.Size = UDim2.new(1, -10, 1, -4)
		els.contLabel.Position = UDim2.fromOffset(5, 2)
		els.contSub.Size = UDim2.fromOffset(0, 0)
	else
		local contW = math.floor(rect.w * 0.56)
		els.contHolder.Position = UDim2.fromOffset(52, 6)
		els.contHolder.Size = UDim2.fromOffset(contW - 52 - 2, cardH - 12)
		els.contHit.Position = UDim2.fromOffset(0, 0)
		els.contHit.Size = UDim2.fromOffset(contW, cardH)
		els.mapHint.Position = UDim2.fromOffset(contW + 34, 0)
		els.mapHint.Size = UDim2.fromOffset(rect.w - contW - 34 - 8, cardH)
		els.mapIcon.Size = UDim2.fromOffset(22, 22)
		els.mapIcon.Position = UDim2.fromOffset(contW + 6, math.floor((cardH - 22) / 2))
		els.contLabel.Size = UDim2.new(1, -10, 0, 22)
		els.contLabel.Position = UDim2.fromOffset(5, 3)
		els.contSub.Size = UDim2.new(1, -10, 0, 14)
	end
	els.contSub:SetAttribute("FitMin", 9) -- QA ui7b N6: "To Sunflower Rows" shrinks a little rather than losing its end
	-- chip: the full width of the strip under the plate, or the compact detail rect
	local chipX, chipY, chipW, chipH = 0, 0, rect.w, math.max(20, rect.h - cardH - 4)
	if opts then
		chipX, chipY, chipW, chipH = opts.chip.x, opts.chip.y, opts.chip.w, opts.chip.h
	else
		chipY = rect.h - chipH
	end
	els.chip.Size = UDim2.fromOffset(chipW, chipH)
	els.chip.Position = UDim2.fromOffset(chipX, chipY)
	els.chipRect = { x = chipX, y = chipY, w = chipW, h = chipH }
	-- QA ui7b N20: the gate icon is at least 20 pt on screen (it measured 14)
	els.chipIconSize = math.min(math.ceil(21 / info.scale), chipH - 4)
	-- a chip narrowed clear of the touch tiles drops its icon so the line keeps its room (Layout gateIcon; QA pass 9)
	els.chipNoIcon = opts ~= nil and (opts :: any).noIcon == true
	if els.chipIcon then
		local is = els.chipIconSize
		els.chipIcon.Size = UDim2.fromOffset(is, is)
		els.chipIcon.Visible = not els.chipNoIcon
		local label = els.chipLabel
		local lead = if els.chipNoIcon then 6 else 10 + is + 6
		local tail = if els.chipNoIcon then 6 else 10
		label.Position = UDim2.fromOffset(lead, 0)
		label.Size = UDim2.new(1, -(lead + tail), 1, 0)
	end
	applyDetail()
	lastKey = "" -- force a repaint at the new size
	StageStrip.refresh()
end

local function stopReady()
	for _, h in readyLoops do
		h:cancel(false)
	end
	readyLoops = {}
end

local function setReady(on: boolean)
	if gateReady == on then
		return
	end
	gateReady = on
	stopReady()
	-- the chip is gold either way (brand book 11); a gate that can open now pops, breathes and shines
	if on then
		Motion.pop(els.chip)
		table.insert(readyLoops, Motion.breathe(els.chip, { glow = Theme7.accent.gold.base, peak = 1.06 }))
		table.insert(readyLoops, Motion.shine(els.chipFace, { period = 2.2 }))
	end
end

local function islandColour(islandId: string?): number
	local isl = if islandId then Config.IslandById[islandId] else nil
	return if isl and isl.palette[1] then isl.palette[1] else C.button
end

local function refreshStrip()
	if not els.card then
		return
	end
	local state = ClientState.get()
	if not state then
		return
	end
	local coins = ClientState.coinsNow()
	local currentId = currentStageId()
	local stage = if currentId then idx.byId[currentId] else nil
	homeMode = stage == nil

	-- gate chip
	local nextStage = Model.nextLocked(state, idx)
	local chipText: string
	local ready = false
	if nextStage then
		local gate = Model.gateView(state, nextStage, coins, { creatures = Config.Creatures, rarityById = Config.RarityById })
		local cost = Format.coins(gate.cost)
		if gate.ready then
			chipText = Copy.render(Copy.stage.gateReady, { cost = cost })
			ready = true
		elseif gate.affordable and not gate.othersOk then
			chipText = Copy.stage.gateNeeds
		else
			chipText = Copy.render(Copy.stage.nextGate, { cost = cost })
		end
		-- QA ui7b N6: "Next gate: 48B - Pet XP in 3..." was cut. The chip now takes turns: the gate line, then the
		-- first thing the gate gives, then the next pet slot or reward, each short enough for the chip.
		local tail: string? = nil
		if chipPhase == 1 then
			local lines = RewardAdapter.lines(nextStage.id)
			if lines[1] then
				tail = Copy.render(Copy.stage.givesTail, { what = lines[1] })
			end
		elseif chipPhase == 2 then
			tail = RewardAdapter.tail(nil, true)
		end
		if tail and not FeatureGateClient.wordless() then
			chipText = tail
		end
	else
		chipText = Copy.stage.allOpen
	end
	-- pass 11 QA1: the gate chip is the gate icon and the price ("640") until the tutorial ends
	local tutorialNow = FeatureGateClient.wordless() -- pass 11 QA3: the whole first-session phase
	chipText = TutorialText.forTutorial(tutorialNow, chipText)
	-- a server event takes every other turn of the chip (on a compact phone: all of a pulse)
	local showEvent = eventText ~= nil and flockText == nil
		and (if compact and os.clock() < eventPulseUntil then true else eventTurn)
	-- a golden flock takes the chip over (orange, counting down)
	local wantVariant = if flockText then "orange" elseif showEvent then eventVariant else "gold"
	if els.chipVariant ~= wantVariant then
		els.chipVariant = wantVariant
		Ui.setVariant(els.chipFace, wantVariant, 0.2)
		els.chipLabel.TextColor3 = Ui.rgb(Theme7.labelOn(wantVariant))
		local st = els.chipLabel:FindFirstChildOfClass("UIStroke")
		if st then
			st.Enabled = wantVariant ~= "gold"
		end
	end
	if flockText then
		chipText = TutorialText.forTutorial(tutorialNow, flockText)
		ready = false
	elseif showEvent then
		chipText = TutorialText.forTutorial(tutorialNow, eventText :: string)
	end
	-- QA ui7c m9: the golden flock wears the flock icon, the gate its own
	local wantIcon = if flockText then "flock" elseif showEvent then eventIcon else "gate"
	if els.chipIconKey ~= wantIcon and els.chipFace then
		els.chipIconKey = wantIcon
		local old = els.chipIcon
		local is: number = els.chipIconSize or 18
		local icon = Ui.icon(wantIcon, is, nil, els.chipFace)
		icon.Name = "Icon"
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 10, 0.5, 0)
		icon.ZIndex = 5
		icon.Visible = not els.chipNoIcon
		els.chipIcon = icon
		if old then
			old:Destroy()
		end
	end
	if els.chipLabel.Text ~= chipText then
		els.chipLabel.Text = chipText
	end
	applyDetail()
	-- compact phones: a gate that has just become ready shows its detail once
	if compact and ready and gateReady == false then
		StageStrip.showDetail()
	end
	setReady(ready)

	-- card content
	local target, ahead = Model.continueTarget(state, idx)
	local visited = 0
	for _ in state.stageVisited or {} do
		visited += 1
	end
	local key = table.concat({
		if stage then stage.id else "Home", if target then target.id else "", tostring(ahead),
		if nextStage then nextStage.id else "-", tostring(visited), tostring(layoutW),
	}, "|")
	if key == lastKey then
		return
	end
	lastKey = key

	els.title.Visible = true
	els.pipRow.Visible = not homeMode and not compact
	els.bar.frame.Visible = compact and not homeMode
	els.sub.Visible = false
	els.contHolder.Visible = homeMode
	els.contHit.Visible = homeMode
	-- the compact pill has no room for the Map word or the sub-line (they are 0 x 0 there): hidden, not cut to "..."
	-- (QA pass 9, phone: TEXT-DOTS on "Cross the bridge" and "Map")
	els.mapHint.Visible = homeMode and not compact
	els.contSub.Visible = not compact
	els.mapIcon.Visible = homeMode
	els.badgeNum.Visible = not homeMode
	els.badgeIcon.Visible = homeMode
	if homeMode then
		els.title.Visible = false
		els.pipRow.Visible = false
		Ui.setVariant(els.badgeFace, "grey")
		local sub = if target and state.stageVisited and state.stageVisited[target.id]
			then Copy.render(Copy.stage.continueTo, { stage = target.displayName })
			else Copy.stage.continueFresh
		local tut = FeatureGateClient.wordless() -- pass 11 QA3: "Continue / Cross the bridge" is an arrow to stage 3
		els.contSub.Text = if tut then "" else sub
		els.contLabel.Text = if tut then "" else Copy.buttons.continue
		els.contArrow.Visible = tut
		if tut then
			els.mapHint.Visible = false
		end
		Motion.cancelAll(els.contHolder)
		Motion.breathe(els.contHolder, { glow = C.gold, peak = 1.04 })
		Motion.shine(els.contFace, { period = 3.3 })
		return
	end
	Motion.cancelAll(els.contHolder)
	local st = stage :: any
	setTitle(st.displayName)
	els.badgeNum.Text = tostring(st.index)
	local col = islandColour(st.island)
	Ui.setVariant(els.badgeFace, "island:" .. tostring(st.island))
	if compact then
		local box = els.barBox
		local bare = els.title.Text == "" -- the wordless first minutes: the bar has the whole pill
		local bh = math.floor(box.h * (if bare then 0.5 else 0.38))
		els.bar.frame.Position = UDim2.fromOffset(box.x + 2, if bare then math.floor((box.h - bh) / 2) else box.h - bh - 6)
		els.bar.frame.Size = UDim2.fromOffset(box.w - 4, bh)
		els.bar.set(math.max(0.08, st.index / PIPS), false)
		Ui.setFitMax(els.barText, math.floor(bh * 0.95))
		els.barText.Text = tostring(st.index) .. "/" .. tostring(PIPS)
	end
	local pips = Model.pips(state, idx, st.island, st.id)
	for i, p in pips do
		local pip = els.pips[i]
		if pip then
			local stroke = pip:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke:Destroy()
			end
			local ph = els.pipH or 8
			pip.Size = UDim2.fromOffset(pip.Size.X.Offset, ph)
			pip.Position = UDim2.fromOffset(pip.Position.X.Offset, 3)
			if p.state == "current" then
				pip.BackgroundColor3 = Ui.rgb(Theme7.accent.gold.base)
				pip.Size = UDim2.fromOffset(pip.Size.X.Offset, ph + 4)
				pip.Position = UDim2.fromOffset(pip.Position.X.Offset, 1)
				Ui.stroke(pip, if compact then 1 else 2, C.ink)
			elseif p.state == "visited" then
				pip.BackgroundColor3 = Ui.rgb(col)
			elseif p.state == "open" then
				pip.BackgroundColor3 = Ui.rgb(Theme7.lerpHex(col, Theme7.colours.plateTop, 0.55))
			elseif p.state == "next" then
				pip.BackgroundColor3 = Ui.rgb(Theme7.colours.plateTop)
				Ui.stroke(pip, 2, Theme7.accent.gold.base)
			else
				pip.BackgroundColor3 = Ui.rgb(Theme7.colours.plateTop)
			end
		end
	end
end

function StageStrip.refresh()
	refreshStrip()
	fitStrip()
end

function StageStrip.init()
	task.spawn(function()
		while true do
			task.wait(3.5)
			showCountdown = not showCountdown
			eventTurn = not eventTurn
			if not eventTurn or eventText == nil then
				chipPhase = (chipPhase + 1) % 3 -- the gate's own lines advance on the gate's turns
			end
			StageStrip.refresh()
		end
	end)
	player:GetAttributeChangedSignal(Deps.World.PlayerAttributes.CurrentStage):Connect(function()
		lastKey = ""
		StageStrip.refresh()
	end)
	for _, path in { "stages", "stageVisited", "stats", "upgrades", "rebirths", "index" } do
		ClientState.onChanged(path, StageStrip.refresh)
	end
end

-- Pass 7: the golden flock shows in the gate chip ("Golden Flock 0:42"); nil hands the chip back to the gate.
function StageStrip.setFlock(text: string?)
	if text == flockText then
		return
	end
	flockText = text
	StageStrip.refresh()
end

-- Pass 9: the server event line ("Lucky Hour 4:12", "Golden Flock in 2:10"); nil hands the chip back to the gate.
-- icon: an Icons7 key; variant: a UiKit fill key for the chip face.
function StageStrip.setEvent(text: string?, icon: string?, variant: string?)
	local newIcon, newVariant = icon or "clock", variant or "teal"
	if text == eventText and newIcon == eventIcon and newVariant == eventVariant then
		return
	end
	eventText, eventIcon, eventVariant = text, newIcon, newVariant
	StageStrip.refresh()
end

-- Pass 9: show the event line now for `seconds` (compact phones drop the chip under the pill for it).
function StageStrip.pulseEvent(seconds: number?)
	local secs = seconds or DETAIL_SECONDS
	eventPulseUntil = os.clock() + secs
	StageStrip.refresh()
	task.delay(secs + 0.05, function()
		StageStrip.refresh()
	end)
end

function StageStrip.holder(): GuiObject
	return els.cardHolder
end

return StageStrip
