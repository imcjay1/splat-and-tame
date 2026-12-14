--!strict
-- Stage HUD strip: current stage, a 20-pip progress strip for its island and the "Next gate" chip that glows when the
-- gate can be opened. At Home it turns into Continue (one tap to the highest stage reached) plus a Map button.
-- Tapping the card anywhere else opens the travel map. Built inside a Hud block; Hud owns hiding and layout rects.
-- Roblox runtime. The maths is StageModel (Lune-tested).

local Players = game:GetService("Players")

local ClientState = require(script.Parent.ClientState)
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
local hooks: { openMap: () -> (), continue: () -> () } = { openMap = function() end, continue = function() end }
local layoutW, layoutH = 340, 56
local lastKey = ""
local readyLoops: { any } = {}
local homeMode = false
local gateReady: boolean? = nil
local showCountdown = false -- the chip's reward tail alternates between "what it gives" and "next pet slot in N"
local flockText: string? = nil -- pass 7: during a golden flock the gate chip turns orange and counts it down

local function currentStageId(): string?
	local v = player:GetAttribute(Deps.World.PlayerAttributes.CurrentStage)
	return if type(v) == "string" and v ~= "Home" and idx.byId[v] then v else nil
end

function StageStrip.build(parent: Instance, h: { openMap: () -> (), continue: () -> () })
	hooks = h
	local card = Ui.button({
		Name = "Card", label = "", variant = "plate", width = 100, height = 56, minSize = 40, radius = Theme7.component.hudPlate.radius,
		elevation = 2, stroke = Theme7.component.hudPlate.outline, ZIndex = 2, sound = false, onClick = function()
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

	-- Home mode: gold Continue visual on the left, Map hint on the right. The Continue hit area is a transparent button over
	-- the whole left part of the card so the touch target stays large.
	local cHolder, cFace = Ui.surface({ Name = "ContinueVisual", radius = Theme.radius.normal, elevation = 1, fill = "gold", stroke = Theme.stroke.normal, ZIndex = 8 }, card)
	els.contHolder, els.contFace = cHolder, cFace
	els.contLabel = Ui.text({ Name = "Label", text = Copy.buttons.continue, font = "display", size = 20, fit = true, minSize = 12, colour = C.inkText, Size = UDim2.new(1, -10, 0, 22), Position = UDim2.fromOffset(5, 3), ZIndex = 9 }, cFace)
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
	local chip, label = Ui.chip({ Name = "GateChip", text = "", width = 150, height = 28, variant = "gold", stroke = Theme7.outline.normal, ZIndex = 6, icon = "lock", iconSize = 18 }, parent)
	els.chip, els.chipLabel = chip, label
	Ui.fitLine(label, 10, 16, "bodyBold") -- QA ui7 B5: a long gate line shrinks to the chip, never runs off the screen
	els.chipFace = chip:FindFirstChild("Face")
	chip.AnchorPoint = Vector2.new(0, 0)
	chip.ZIndex = 6
	label.TextColor3 = Ui.rgb(Theme7.colours.ink)
end

-- rect: the whole strip block (card plus overhang), design px.
function StageStrip.applyLayout(info: Layout.Info, rect: Layout.Rect, cardH: number)
	layoutW, layoutH = rect.w, cardH
	els.cardHolder.Position = UDim2.fromOffset(0, 0)
	els.cardHolder.Size = UDim2.fromOffset(rect.w, cardH)
	local textW = rect.w - 54 - 12
	els.title.Size = UDim2.fromOffset(textW, 22)
	els.sub.Size = UDim2.fromOffset(textW, 16)
	Ui.setFitMax(els.title, if info.form == "phone" then 19 else 21)
	-- pips
	local gap = 2
	local pw = math.max(4, math.floor((textW - (PIPS - 1) * gap) / PIPS))
	els.pipRow.Size = UDim2.fromOffset(PIPS * pw + (PIPS - 1) * gap, 14)
	els.pipRow.Position = UDim2.fromOffset(54, cardH - 14 - 9)
	for i, pip in els.pips do
		pip.Position = UDim2.fromOffset((i - 1) * (pw + gap), 3)
		pip.Size = UDim2.fromOffset(pw, 8)
	end
	-- Home mode pieces
	local contW = math.floor(rect.w * 0.56)
	els.contHolder.Position = UDim2.fromOffset(52, 6)
	els.contHolder.Size = UDim2.fromOffset(contW - 52 - 2, cardH - 12)
	els.contHit.Position = UDim2.fromOffset(0, 0)
	els.contHit.Size = UDim2.fromOffset(contW, cardH)
	els.mapHint.Position = UDim2.fromOffset(contW + 34, 0)
	els.mapHint.Size = UDim2.fromOffset(rect.w - contW - 34 - 8, cardH)
	els.mapIcon.Position = UDim2.fromOffset(contW + 6, math.floor((cardH - 22) / 2))
	-- chip: the full width of the strip, under the plate
	local chipH = math.max(20, rect.h - cardH - 4)
	els.chip.Size = UDim2.fromOffset(rect.w, chipH)
	els.chip.Position = UDim2.fromOffset(0, rect.h - chipH)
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

function StageStrip.refresh()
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
		-- what this gate gives, or the next pet slot, as a short tail so the player sees the prize
		local tail = RewardAdapter.tail(nextStage.id, showCountdown)
		if tail then
			chipText ..= "  -  " .. tail
		end
	else
		chipText = Copy.stage.allOpen
	end
	-- a golden flock takes the chip over (orange, counting down)
	local wantVariant = if flockText then "orange" else "gold"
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
		chipText = flockText
		ready = false
	end
	if els.chipLabel.Text ~= chipText then
		els.chipLabel.Text = chipText
	end
	els.chip.Visible = true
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
	els.pipRow.Visible = not homeMode
	els.sub.Visible = false
	els.contHolder.Visible = homeMode
	els.contHit.Visible = homeMode
	els.mapHint.Visible = homeMode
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
		els.contSub.Text = sub
		els.contLabel.Text = Copy.buttons.continue
		Motion.cancelAll(els.contHolder)
		Motion.breathe(els.contHolder, { glow = C.gold, peak = 1.04 })
		Motion.shine(els.contFace, { period = 3.3 })
		return
	end
	Motion.cancelAll(els.contHolder)
	local st = stage :: any
	els.title.Text = st.displayName
	els.badgeNum.Text = tostring(st.index)
	local col = islandColour(st.island)
	Ui.setVariant(els.badgeFace, "island:" .. tostring(st.island))
	local pips = Model.pips(state, idx, st.island, st.id)
	for i, p in pips do
		local pip = els.pips[i]
		if pip then
			local stroke = pip:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke:Destroy()
			end
			pip.Size = UDim2.fromOffset(pip.Size.X.Offset, 8)
			pip.Position = UDim2.fromOffset(pip.Position.X.Offset, 3)
			if p.state == "current" then
				pip.BackgroundColor3 = Ui.rgb(Theme7.accent.gold.base)
				pip.Size = UDim2.fromOffset(pip.Size.X.Offset, 12)
				pip.Position = UDim2.fromOffset(pip.Position.X.Offset, 1)
				Ui.stroke(pip, 2, C.ink)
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

function StageStrip.init()
	task.spawn(function()
		while true do
			task.wait(3.5)
			showCountdown = not showCountdown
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

function StageStrip.holder(): GuiObject
	return els.cardHolder
end

return StageStrip
