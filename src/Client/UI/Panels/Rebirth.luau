--!strict
-- Rebirth (UI polish 8, mock ui8_mock_rebirth.png). One fixed page laid out by RebirthFit (pure, Lune-tested):
--   the deal card: a teal burst tile with "x1 -> x2" (the largest text on the panel) and one line; the cost; income
--     per second and the perk, now to after; then ONE progress button (the kit's Ui.stateButton): grey, filling teal
--     with "3.1M / 10B coins", which becomes the green "Hold to rebirth" at 100 percent (1.2 s hold,
--     PanelModels.holdProgress). No grey "Need 10B more" slab and no separate bar.
--   "Pick a perk": a 2 x 2 choice grid (washed icon tile, name, effect in green, level); the pick has the blue outline
--     and the check badge (blue is selection, gold is money).
--   "You keep" and "Resets" as two wells of equal tiles (40 pt icons, a label under each).
-- The HUD coin plate docks in this panel's header (UI.client COIN_DOCK), so one coin count shows. Roblox runtime.
local UserInputService = game:GetService("UserInputService")

local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)
local Kit7 = require(script.Parent.Parent.Kit7)
local Blocks7 = require(script.Parent.Parent.Blocks7)
local Theme7 = require(script.Parent.Parent.Theme7)
local RebirthFit = require(script.Parent.Parent.RebirthFit)
-- Required lazily: Celebrations pulls in the HUD, which pulls in the panels.
local function celebrations(): any
	return require(script.Parent.Parent.Celebrations)
end

local T = Theme7
local INK, INK_SOFT = T.colours.ink, T.colours.inkSoft
local P = Copy.panels :: any

-- What the server really does (Engine.rebirth, 12 Dec): coins and upgrade levels reset, except the upgrades in
-- Economy.rebirth.keepUpgrades (Pen Space); stages, creatures, pets and the Index stay. The words live in Copy
-- (rebirthKeepShort / rebirthLoseShort under the icons; rebirthKeep / rebirthLose are the long forms).
local KEEP_ICONS = { "pets", "index", "map", "pen" }
local LOSE_ICONS = { "coin", "upgrade" }

-- 3D icon per perk (assets/ui7/icons) and its tile wash (A5: the item's colour at 25 percent).
local PERK_ICON = { Income = "stat_coins", Luck = "stat_luck", Paint = "stat_paint", Pen = "pen" } :: { [string]: string }
local PERK_WASH = { Income = 0xFFF1C4, Luck = 0xDDF7D0, Paint = 0xFFE0EF, Pen = 0xF3E7CE } :: { [string]: number }

-- The perk the player tapped; kept between renders (a coin tick rebuilds the panel). Reset when the panel closes.
local picked: string? = nil

local function perkEffect(row: PanelModels.PerkRow, amountOf: number): string
	local amount = if row.id == "Pen" then amountOf else math.floor(amountOf * 100 + 0.5)
	return Copy.render(P.rebirthPerkEffect[row.id] or "+{amount}", { amount = amount })
end

local function at(rr: RebirthFit.Rect, ox: number?, oy: number?): (UDim2, UDim2)
	return UDim2.fromOffset((ox or 0) + rr.x, (oy or 0) + rr.y), UDim2.fromOffset(rr.w, rr.h)
end

local function text(parent: Instance, rr: RebirthFit.Rect, s: string, token: string, api: any, colour: number, align: Enum.TextXAlignment?, onColour: boolean?): TextLabel
	local pos, size = at(rr)
	return Blocks7.text(parent, { text = s, token = token, form = api.form, colour = colour, onColour = onColour, align = align or Enum.TextXAlignment.Left,
		Size = size, Position = pos, ZIndex = 6, fit = true })
end

------------------------------------------------------------------------ the deal card
local function dealTile(face: Instance, api: any, L: RebirthFit.Layout, v: any)
	local hp, hs = at(L.hero)
	local tile = Blocks7.artTile(face, "teal", { Size = hs, Position = hp, ZIndex = 4 })
	local d = L.deal
	if d.caption then
		text(tile, d.caption, string.upper(P.rebirthMultTitle), "label", api, T.colours.white, Enum.TextXAlignment.Center, true)
	end
	-- now: a paper chip; after: the big gold number with the ink outline (white or gold text on a colour face is stroked)
	local np, ns = at(d.now)
	local _, nowFace = Blocks7.block(tile, { ramp = "paper", radius = T.radius.button, outline = T.outline.normal, edge = 4, bevel = false,
		Size = ns, Position = np, ZIndex = 6, Name = "Now" })
	Blocks7.text(nowFace, { text = Copy.render(P.rebirthTimes, { value = Format.value(v.multiplier) }), size = math.floor(d.now.h * 0.62), token = "hero",
		colour = INK, Size = UDim2.fromScale(1, 1), ZIndex = 7, fit = true })
	local arrow = Blocks7.icon("arrow_right", d.arrow.w, tile)
	arrow.Position = UDim2.fromOffset(d.arrow.x, d.arrow.y)
	arrow.ZIndex = 7
	local ap, as = at(d.after)
	local after = Blocks7.text(tile, { text = Copy.render(P.rebirthTimes, { value = Format.value(v.nextMultiplier) }), size = d.dealSize, token = "hero",
		colour = T.accent.gold.top, onColour = true, Size = as, Position = ap, ZIndex = 7, fit = true })
	if not Motion.isReduced() then
		Motion.shine(after, { period = 3 })
		-- the arrow nudges right 6 px and back every 1.2 s
		task.spawn(function()
			local base = arrow.Position
			while arrow.Parent do
				Motion.tween(arrow, 0.6, "sine", { Position = base + UDim2.fromOffset(6, 0) })
				task.wait(0.6)
				if not arrow.Parent then
					break
				end
				Motion.tween(arrow, 0.6, "sine", { Position = base })
				task.wait(0.6)
			end
		end)
	end
	if d.line then
		local ratio = if v.multiplier > 0 then v.nextMultiplier / v.multiplier else 2
		local line = if math.abs(ratio - 2) < 1e-6 then P.rebirthMultDoubled else Copy.render(P.rebirthMultTimes, { ratio = Format.value(ratio) })
		text(tile, d.line, line, "bodyL", api, T.colours.white, Enum.TextXAlignment.Center, true)
	end
end

-- A now-to-after row in a well: label left, "now [arrow] after" right (after in green).
local function nowAfter(parent: Instance, api: any, rr: RebirthFit.Rect, label: string, now: string, after: string)
	local pos, size = at(rr)
	local well = Blocks7.well(parent, { Size = size, Position = pos, ZIndex = 4, Name = "Row_" .. label, radius = 10 })
	Blocks7.text(well, { text = label, token = "label", form = api.form, colour = INK_SOFT, align = Enum.TextXAlignment.Left,
		Size = UDim2.new(0.34, -12, 1, 0), Position = UDim2.fromOffset(12, 0), ZIndex = 6, fit = true })
	local box = Ui.make("Frame", { Name = "Values", BackgroundTransparency = 1, Size = UDim2.new(0.66, -12, 1, 0), Position = UDim2.fromScale(0.34, 0), ZIndex = 6 }, well)
	Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, box)
	local a = Blocks7.text(box, { text = now, token = "label", form = api.form, colour = INK, ZIndex = 7 })
	a.AutomaticSize = Enum.AutomaticSize.X
	a.Size = UDim2.fromScale(0, 1)
	a.LayoutOrder = 1
	local ic = Blocks7.icon("arrow_right", math.min(20, rr.h - 6), box)
	ic.LayoutOrder = 2
	local b = Blocks7.text(box, { text = after, token = "label", form = api.form, colour = T.accent.green.onLight, ZIndex = 7 })
	b.AutomaticSize = Enum.AutomaticSize.X
	b.Size = UDim2.fromScale(0, 1)
	b.LayoutOrder = 3
end

-- The hold-to-rebirth behaviour on a green button face: a white fill sweeps across while held (1.2 s), drains on an
-- early release, and the Rebirth remote goes out when it completes.
local function bindHold(btn: GuiObject, api: any, chosen: string?)
	local overlay = Ui.frame({ Name = "HoldFill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = Ui.rgb(T.colours.white), BackgroundTransparency = 0.45, ZIndex = 12, Active = false }, btn)
	Ui.corner(overlay, T.radius.button)
	local startedAt: number? = nil
	local holdId = 0
	local finished = false
	local function drain()
		Motion.tween(overlay, PanelModels.HOLD_DRAIN, "exit", { Size = UDim2.fromScale(0, 1) })
	end
	local function release()
		if startedAt == nil or finished then
			return
		end
		startedAt = nil
		holdId += 1
		local id = holdId
		drain()
		-- rebuilding now would snap the fill to 0 and hide the drain: wait for it, unless a new hold began
		task.delay(PanelModels.HOLD_DRAIN + 0.05, function()
			if holdId == id and startedAt == nil then
				api.resumeRender()
			end
		end)
	end
	local function complete()
		finished = true
		startedAt = nil
		celebrations().rebirthStarting()
		local res = if chosen ~= nil then api.net.invoke("Rebirth", chosen) else api.net.invoke("Rebirth")
		if res.ok then
			local d = res.data or {}
			api.toasts.show("RebirthDone", { rebirths = d.rebirths or "", multiplier = Format.value(d.multiplier or 0) })
			api.close()
		else
			finished = false
			celebrations().rebirthFailed()
			local failKey = PanelModels.rebirthFailKey(res.code)
			if failKey then
				api.toasts.show(failKey)
			else
				api.toasts.showCode(res.code)
			end
			drain()
			task.delay(PanelModels.HOLD_DRAIN + 0.05, function()
				if startedAt == nil then
					api.resumeRender()
				end
			end)
		end
	end
	local function start()
		if startedAt ~= nil or finished then
			return
		end
		holdId += 1
		local id = holdId
		startedAt = os.clock()
		api.pauseRender(PanelModels.HOLD_SECONDS + 2) -- coin ticks must not rebuild the button under the thumb
		overlay.Size = UDim2.fromScale(0, 1)
		Motion.tween(overlay, PanelModels.HOLD_SECONDS, "linear", { Size = UDim2.fromScale(1, 1) })
		for _, tick in PanelModels.holdTicks() do
			task.delay(tick.at, function()
				if holdId == id and startedAt then
					api.audio.play("coinTick", tick.volume)
				end
			end)
		end
		task.delay(PanelModels.HOLD_SECONDS + 0.03, function()
			if holdId == id and startedAt then
				local _, done = PanelModels.holdProgress(startedAt, os.clock())
				if done then
					complete()
				end
			end
		end)
	end
	btn.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			start()
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					release()
				end
			end)
		end
	end)
	btn.MouseLeave:Connect(function()
		-- a mouse that slides off the button cancels; a touch keeps its own input object
		if UserInputService.MouseEnabled and not UserInputService.TouchEnabled then
			release()
		end
	end)
end

-- ONE progress button (A4): grey filling teal with the coins until the cost is met, then green "Hold to rebirth".
local function rebirthButton(face: Instance, api: any, L: RebirthFit.Layout, v: any, coins: number, chosen: string?)
	local b = L.button
	local sb = Ui.stateButton(face, {
		state = "progress", ramp = "teal", size = "large", width = b.w, height = b.h, Name = "Rebirth",
		ratio = if v.canAfford then 1 else v.ratio,
		text = if v.canAfford then P.rebirthHold else Copy.render(P.rebirthProgressCoins, { have = Format.coins(coins), cost = Format.coins(v.cost) }),
		Position = UDim2.fromOffset(b.x, b.y), ZIndex = 6,
		onClick = function(done: boolean)
			if not done then
				api.audio.play("denied", 0.5)
			end
		end,
	})
	if not v.canAfford then
		-- A3: the count is plain ink on the light grey and teal faces, never outlined
		local label = sb.face:FindFirstChild("Label")
		if label and label:IsA("TextLabel") then
			label.TextColor3 = Ui.rgb(INK)
			local st = label:FindFirstChildOfClass("UIStroke")
			if st then
				st.Enabled = false
			end
		end
		return
	end
	bindHold(sb.face, api, chosen)
	if not Motion.isReduced() then
		-- it grows from its middle (from its corner it swelled out to the right, off the card's centre line)
		local h = sb.holder :: GuiObject
		h.Position += UDim2.fromOffset((0.5 - h.AnchorPoint.X) * b.w, (0.5 - h.AnchorPoint.Y) * b.h)
		h.AnchorPoint = Vector2.new(0.5, 0.5)
		Motion.breathe(sb.holder)
	end
end

------------------------------------------------------------------------ the right column
local function perkCard(parent: Instance, api: any, p: PanelModels.PerkRow, rect: any, on: boolean)
	local pos, size = at(rect.card)
	local holder, face = Blocks7.block(parent, {
		ramp = if p.maxed then "grey" else nil, top = if p.maxed then nil else T.colours.card, bottom = if p.maxed then nil else T.colours.card,
		radius = T.radius.card, outline = if on then T.outline.thick else T.outline.normal, edge = T.edge.card, bevel = false, className = "TextButton",
		Size = size, Position = pos, ZIndex = 4, Name = "Perk_" .. p.id,
	})
	if on then
		-- the selection: a blue outline and the check badge (blue is selection, gold is money)
		local st = holder:FindFirstChildOfClass("UIStroke")
		if st then
			st.Color = Ui.rgb(T.accent.blue.base)
		end
		local badge = Blocks7.icon("check", 24, holder)
		badge.AnchorPoint = Vector2.new(1, 0)
		badge.Position = UDim2.new(1, -6, 0, 6)
		badge.ZIndex = 9
	end
	local tp, ts = at(rect.tile)
	local _, tile = Blocks7.block(face, { top = PERK_WASH[p.id] or T.colours.paperWell, bottom = PERK_WASH[p.id] or T.colours.paperWell, radius = 12,
		outline = T.outline.thin, edge = 0, bevel = false, Size = ts, Position = tp, ZIndex = 5, Name = "IconTile" })
	local ic = Blocks7.icon(PERK_ICON[p.id] or "rebirth", math.floor(rect.tile.w * 0.75), tile)
	ic.AnchorPoint = Vector2.new(0.5, 0.5)
	ic.Position = UDim2.fromScale(0.5, 0.5)
	ic.ZIndex = 6
	local onColour = p.maxed
	text(face, rect.name, P.rebirthPerkNames[p.id] or p.id, "heading", api, if p.maxed then T.colours.white else INK, nil, onColour)
	text(face, rect.effect, if p.maxed then P.rebirthPerkMaxed else perkEffect(p, p.perLevel), "label", api,
		if p.maxed then T.colours.white else T.accent.green.onLight, nil, onColour)
	if rect.level then
		text(face, rect.level, Copy.render(P.rebirthPerkLevelOf, { level = p.level, max = p.maxLevel }), "label", api, if p.maxed then T.colours.white else INK_SOFT, nil, onColour)
	end
	local btn = face :: any
	if not p.maxed then
		Blocks7.pressable(btn, face)
		btn.Activated:Connect(function()
			if picked ~= p.id then
				picked = p.id
				api.audio.play("uiClick", 0.6)
				api.refresh()
			end
		end)
	else
		btn.Active = false
	end
end

local function itemWell(parent: Instance, api: any, w: RebirthFit.Well, good: boolean)
	local pos, size = at(w.rect)
	local well = Blocks7.well(parent, { Size = size, Position = pos, ZIndex = 4, Name = if good then "Keep" else "Resets" })
	local mark = Blocks7.icon(if good then "check" else "close", w.mark.h, well)
	mark.Position = UDim2.fromOffset(w.mark.x, w.mark.y)
	mark.ZIndex = 6
	text(well, w.title, if good then P.rebirthKeepTitle else P.rebirthLoseTitle, "heading", api, if good then T.accent.green.onLight else T.accent.red.onLight)
	local icons = if good then KEEP_ICONS else LOSE_ICONS
	local words: { string } = if good then P.rebirthKeepShort else P.rebirthLoseShort
	for i, key in icons do
		local tr = w.tiles[i]
		local tp, ts = at(tr)
		local _, tile = Blocks7.block(well, { top = T.colours.card, bottom = T.colours.card, radius = 12, outline = T.outline.thin, edge = 0, bevel = false,
			Size = ts, Position = tp, ZIndex = 5, Name = "Item_" .. key })
		local ic = Blocks7.icon(key, RebirthFit.KEEP_ICON, tile)
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.fromScale(0.5, 0.5)
		ic.ZIndex = 6
		local lr = w.labels[i]
		local lp, ls = at(lr)
		Blocks7.text(well, { text = words[i] or "", size = 14, colour = INK, Size = ls, Position = lp, ZIndex = 6, fit = true })
	end
end

return {
	title = Copy.panels.rebirthTitle,
	accent = "buttonAlt",
	feature = "rebirth",
	icon = "rebirth",
	watch = { "coins", "rebirths", "rebirthPerks" },
	fixed = true,
	dockCoins = true, -- the HUD coin plate rides in this header (UI.client COIN_DOCK), so the window need not clear it
	onClose = function()
		picked = nil
	end,
	render = function(body: Instance, api: any, _args: any)
		local state = api.state()
		local v = PanelModels.rebirth(state, api.config.Economy, api.rebirthCosts)
		local perkRows = PanelModels.rebirthPerks(state, api.config.Economy)
		local chosen = PanelModels.chosenPerk(perkRows, picked, api.config.Economy.rebirth.defaultPerk)
		local L = RebirthFit.layout(api.contentW, api.contentH, api.form, api.minTouch, T.component.button.edge, T.edge.card)
		local coins = state.coins or 0
		local items: { GuiObject } = {}

		-- the deal card
		local lp, ls = at(L.left)
		local leftHolder, left = Blocks7.block(body, { top = T.colours.card, bottom = T.colours.card, edgeColour = T.colours.cardEdge, radius = T.radius.card,
			outline = T.outline.normal, edge = T.edge.card, bevel = false, Size = ls, Position = lp, ZIndex = 3, Name = "Deal" })
		table.insert(items, leftHolder)
		dealTile(left, api, L, v)
		text(left, { x = L.cost.x, y = L.cost.y, w = math.floor(L.cost.w * 0.4), h = L.cost.h }, P.rebirthCostLabel, "bodyL", api, INK_SOFT)
		local costBox = Ui.make("Frame", { Name = "Cost", BackgroundTransparency = 1, Position = UDim2.fromOffset(L.cost.x + math.floor(L.cost.w * 0.4), L.cost.y),
			Size = UDim2.fromOffset(L.cost.w - math.floor(L.cost.w * 0.4), L.cost.h), ZIndex = 6 }, left)
		Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, costBox)
		Blocks7.icon("coin", L.cost.h, costBox).LayoutOrder = 1
		local cv = Blocks7.text(costBox, { text = Format.coins(v.cost), token = "hero", size = L.cost.h - 2, colour = INK, ZIndex = 7 })
		cv.AutomaticSize = Enum.AutomaticSize.X
		cv.Size = UDim2.fromScale(0, 1)
		cv.LayoutOrder = 2

		-- the right column (phones: it scrolls below the perks)
		local right = L.right
		local rp, rs = at(right)
		local scrolls = L.rightContentH > right.h
		-- a kit scroll area: the perk cards fill the column's width and keep their outlines
		local col = Ui.scrollArea({
			Name = "Perks", BackgroundTransparency = 1, BorderSizePixel = 0, Position = rp, Size = rs, CanvasSize = UDim2.fromOffset(0, L.rightContentH),
			AutomaticCanvasSize = Enum.AutomaticSize.None, ScrollBarThickness = if scrolls then 6 else 0, ScrollingEnabled = scrolls,
			ScrollBarImageColor3 = Ui.rgb(T.colours.inkFaint), ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 3,
		}, body, Kit7.SCROLL_PAD)
		table.insert(items, col)

		-- income per second and the perk, now to after (in the deal card; on phones under the perks)
		local rowsParent: Instance = if L.rowsRight then col else left
		local rate = state.incomePerSecond or 0
		local ratio = if v.multiplier > 0 then v.nextMultiplier / v.multiplier else 1
		if L.rows[1] then
			nowAfter(rowsParent, api, L.rows[1], P.rebirthIncomeRow, Copy.render(P.rebirthRate, { rate = Format.rate(rate) }),
				Copy.render(P.rebirthRate, { rate = Format.rate(rate * ratio) }))
		end
		if L.rows[2] then
			local sel: PanelModels.PerkRow? = nil
			for _, p in perkRows do
				if p.id == chosen then
					sel = p
				end
			end
			if sel then
				local name = P.rebirthPerkNames[sel.id] or sel.id
				nowAfter(rowsParent, api, L.rows[2], P.rebirthPerkRow, Copy.render(P.rebirthPerkFrom, { perk = name, level = sel.level }),
					Copy.render(P.rebirthPerkTo, { level = sel.level + 1, effect = perkEffect(sel, sel.perLevel) }))
			else
				nowAfter(rowsParent, api, L.rows[2], P.rebirthPerkRow, P.rebirthPerkMaxed, P.rebirthAllMaxed)
			end
		end
		rebirthButton(left, api, L, v, coins, chosen)
		if L.caption then
			text(left, L.caption, P.rebirthFills, "label", api, INK_SOFT, Enum.TextXAlignment.Center)
		end

		text(col, L.heading, P.rebirthPerkTitle, "title", api, INK)
		if L.headCaption then
			text(col, L.headCaption, P.rebirthPerkCaption, "label", api, INK_SOFT, Enum.TextXAlignment.Right)
		end
		for i, p in perkRows do
			local rect = L.perks[i]
			if rect then
				perkCard(col, api, p, rect, p.id == chosen)
			end
		end
		itemWell(col, api, L.keep, true)
		itemWell(col, api, L.resets, false)
		Kit.enter(items, api)
	end,
}
