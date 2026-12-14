--!strict
-- Rebirth: before and after hero, the perk tiles, a labelled coins bar, a hold-to-confirm button (1.2 s,
-- PanelModels.holdProgress), then what you keep and what resets as two icon lists. Row heights come from
-- PanelModels.rebirthLayout fitted by RebirthFit.
local UserInputService = game:GetService("UserInputService")

local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)
local Blocks7 = require(script.Parent.Parent.Blocks7)
local Theme7 = require(script.Parent.Parent.Theme7)
local RebirthFit = require(script.Parent.Parent.RebirthFit)
-- Required lazily: Celebrations pulls in the HUD, which pulls in the panels.
local function celebrations(): any
	return require(script.Parent.Parent.Celebrations)
end

local T = Theme7
-- pass 7 Paintbox: text on the paper body is ink; keep and reset use the green and red onLight tones
local INK, INK_SOFT = T.colours.ink, T.colours.inkSoft

-- What the server really does (Engine.rebirth, 12 Dec): coins and upgrade levels reset, except the upgrades in
-- Economy.rebirth.keepUpgrades (Pen Space); stages, creatures, pets and the Index stay. The words live in Copy
-- (rebirthKeepShort / rebirthLoseShort under the icons; rebirthKeep / rebirthLose are the long forms).

-- The perk the player tapped; kept between renders (a coin tick rebuilds the panel). Reset when the panel opens fresh.
local picked: string? = nil

local function perkEffect(row: PanelModels.PerkRow, amountOf: number): string
	local amount = if row.id == "Pen" then amountOf else math.floor(amountOf * 100 + 0.5)
	return Copy.render((Copy.panels :: any).rebirthPerkEffect[row.id] or "+{amount}", { amount = amount })
end

-- 3D icon per perk (assets/ui7/icons): what each perk grows.
local PERK_ICON = { Income = "stat_coins", Luck = "stat_luck", Paint = "stat_paint", Pen = "pen" } :: { [string]: string }

-- One perk tile (QA ui7 N12: Paintbox tiles with icons, not form buttons). Picked: white face inside a 4 px blue ring
-- with a white gap and a blue check badge (brand book 2.3: blue is selection, gold is money). Maxed: grey, no tap.
local function perkTile(row: Instance, api: any, p: PanelModels.PerkRow, on: boolean, x: number, w: number, h: number)
	local y = RebirthFit.tileY()
	if on then
		-- the halo's white fill shows as a 2 px gap outside the tile's ink outline; its 4 px blue stroke is drawn outside it
		local gap = T.outline.normal + 2
		local stroke = RebirthFit.RING - gap
		local halo = Ui.make("Frame", { Name = "SelectRing", BackgroundColor3 = Ui.rgb(T.colours.white), BorderSizePixel = 0,
			Position = UDim2.fromOffset(x - gap, y - gap), Size = UDim2.fromOffset(w + gap * 2, h + T.component.button.edge + gap * 2), ZIndex = 2 }, row)
		Ui.corner(halo, T.radius.button + gap)
		Ui.make("UIStroke", { Color = Ui.rgb(T.accent.blue.base), Thickness = stroke, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, halo)
	end
	local holder, face = Blocks7.block(row, {
		ramp = if p.maxed then "grey" else "paper", radius = T.radius.button, outline = T.outline.normal,
		edge = T.component.button.edge, edgeColour = if on then T.accent.blue.edge else nil, className = "TextButton",
		Size = UDim2.fromOffset(w, h + T.component.button.edge), Position = UDim2.fromOffset(x, y), ZIndex = 3, Name = "Perk_" .. p.id,
	})
	-- QA ui7 m8: the icon is about 40 percent of the tile. A wide tile (PC) puts it on the left at most of the tile's
	-- height with the name beside it; a narrow one (phone) stacks the icon over the name.
	local wide = w >= h * 2
	local iconS = if wide then math.floor(math.min(h - 10, w * 0.4)) else math.floor(math.min(h * 0.6, w * 0.5))
	local ic = Blocks7.icon(PERK_ICON[p.id] or "rebirth", iconS, face)
	if wide then
		ic.AnchorPoint = Vector2.new(0, 0.5)
		ic.Position = UDim2.new(0, 10, 0.5, 0)
	else
		ic.AnchorPoint = Vector2.new(0.5, 0)
		ic.Position = UDim2.new(0.5, 0, 0, 3)
	end
	ic.ZIndex = 5
	if p.maxed and ic:IsA("ImageLabel") then
		ic.ImageTransparency = 0.35
	end
	local name = (Copy.panels :: any).rebirthPerkNames[p.id] or p.id
	local nameColour = if p.maxed then T.colours.white elseif on then T.accent.blue.onLight else INK
	if wide then
		local tx = iconS + 18
		Blocks7.text(face, { text = if p.maxed then Copy.panels.rebirthPerkMaxed else name, token = "heading", form = api.form, colour = nameColour,
			onColour = p.maxed, align = Enum.TextXAlignment.Left, Size = UDim2.new(1, -tx - 8, 0.5, -4), Position = UDim2.new(0, tx, 0, 6), ZIndex = 5, fit = true })
		Blocks7.text(face, { text = Copy.render(Copy.panels.rebirthPerkLevel, { level = p.level, max = p.maxLevel }), token = "label", form = api.form,
			colour = if p.maxed then T.colours.white else INK_SOFT, onColour = p.maxed, align = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -tx - 8, 0.5, -8), Position = UDim2.new(0, tx, 0.5, 2), ZIndex = 5, fit = true })
	else
		Blocks7.text(face, { text = if p.maxed then Copy.panels.rebirthPerkMaxed else name, token = "label", form = api.form,
			colour = nameColour, onColour = p.maxed,
			Size = UDim2.new(1, -8, 0, math.max(14, h - iconS - 6)), Position = UDim2.fromOffset(4, iconS + 3), ZIndex = 5, fit = true })
	end
	if on then
		local badge = Blocks7.icon("check", 22, holder)
		badge.AnchorPoint = Vector2.new(0.5, 0.5)
		badge.Position = UDim2.new(1, -4, 0, 4)
		badge.ZIndex = 8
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
		btn.AutoButtonColor = false
	end
end

-- The perk picker: one tile per perk and a line under them for the picked perk: its level and what the next adds.
local function perkRow(content: Instance, api: any, rows: { PanelModels.PerkRow }, chosen: string?, r: RebirthFit.Fit, order: number): GuiObject
	local row = Kit.row(content, r.perks, order)
	if #rows == 0 then
		return row
	end
	local ring = RebirthFit.RING
	local W = api.contentW - ring * 2
	local gap = 4 + ring
	local cw = math.floor((W - gap * (#rows - 1)) / #rows)
	for i, p in rows do
		perkTile(row, api, p, p.id == chosen, ring + (i - 1) * (cw + gap), cw, r.chip)
	end
	if not r.perkInfo then
		return row
	end
	local info: string
	local sel: PanelModels.PerkRow? = nil
	for _, p in rows do
		if p.id == chosen then
			sel = p
		end
	end
	if sel then
		info = ((Copy.panels :: any).rebirthPerkNames[sel.id] or sel.id) .. ": " .. Copy.render(Copy.panels.rebirthPerkLevel, { level = sel.level, max = sel.maxLevel })
			.. ". " .. Copy.render(Copy.panels.rebirthPerkNext, { effect = perkEffect(sel, sel.next) })
	else
		info = Copy.panels.rebirthAllMaxed
	end
	-- under the tiles' faces, their block edge AND the selection ring (QA ui7 M6: it overlapped the buttons)
	Blocks7.text(row, { text = info, token = "label", form = api.form, colour = INK_SOFT, Size = UDim2.new(1, 0, 0, RebirthFit.LINE),
		Position = UDim2.fromOffset(0, RebirthFit.perkLineY(r, T.component.button.edge)), fit = true })
	return row
end

-- The coins progress bar (QA ui7 N12: a visible fill and a label): a sunk track, a teal fill (green once you can
-- afford it) that never shrinks below a sliver, the coin icon and "have / cost" on the bar itself.
local function progressBar(parent: Instance, api: any, v: any, coins: number, h: number)
	local track = Blocks7.well(parent, { Size = UDim2.new(1, -8, 0, h), Position = UDim2.fromOffset(4, 0), ZIndex = 3, Name = "Progress", radius = 999 })
	local ratio = math.clamp(v.ratio or 0, 0, 1)
	local ramp = if v.canAfford then T.accent.green else T.accent.teal
	local fill = Ui.make("Frame", { Name = "Fill", BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 4,
		Size = UDim2.new(ratio, 0, 1, 0) }, track)
	Ui.make("UISizeConstraint", { MinSize = Vector2.new(if ratio > 0 then h else 0, 0) }, fill)
	Ui.corner(fill, 999)
	Ui.make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Ui.rgb(ramp.top), Ui.rgb(ramp.bottom)) }, fill)
	Ui.make("UIStroke", { Color = Ui.rgb(ramp.edge), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, fill)
	local coin = Blocks7.icon("coin", h + 6, track)
	coin.AnchorPoint = Vector2.new(0.5, 0.5)
	coin.Position = UDim2.new(0, 4, 0.5, 0)
	coin.ZIndex = 6
	local text = if v.canAfford then Copy.panels.rebirthReady .. "  " .. Copy.render(Copy.panels.rebirthProgress, { have = Format.coins(coins), cost = Format.coins(v.cost) })
		else Copy.render(Copy.panels.rebirthProgress, { have = Format.coins(coins), cost = Format.coins(v.cost) })
	Blocks7.text(track, { text = text, size = math.max(12, math.min(T.type("body", api.form), h - 6)), colour = INK,
		Size = UDim2.new(1, -(h + 12), 1, 0), Position = UDim2.fromOffset(h + 4, 0), ZIndex = 6, fit = true })
end

-- Now (paper block) and after rebirth (teal block): a now-to-next pair, brand book 5 (Rebirth is teal).
-- `bonus` (after card only): the picked perk's gain from this rebirth as a chip at the foot ("+25% income"), when the card
-- is tall enough; it lives inside the hero, so it never moves the hold button.
local function heroCard(parent: Instance, x: number, w: number, h: number, title: string, value: string, after: boolean, api: any,
	bonus: { text: string, icon: string }?): GuiObject
	local holder, face = Blocks7.block(parent, {
		ramp = if after then "teal" else "paper", radius = T.radius.card, outline = T.outline.thick, edge = T.edge.card,
		Size = UDim2.fromOffset(w, h), Position = UDim2.fromOffset(x, 0), ZIndex = 3, Name = if after then "After" else "Now",
	})
	Blocks7.text(face, { text = title, token = "label", form = api.form, colour = if after then T.colours.white else INK_SOFT, onColour = after,
		Size = UDim2.new(1, -12, 0, 20), Position = UDim2.fromOffset(6, 8), ZIndex = 6, fit = true })
	local chipH = T.pick(T.component.chip.height, api.form)
	local withBonus = bonus ~= nil and h >= 104
	Blocks7.text(face, { text = value, token = "hero", form = api.form, colour = if after then T.accent.gold.top else INK, onColour = after,
		Size = UDim2.new(1, -12, 1, if withBonus then -(36 + chipH + 8) else -36), Position = UDim2.fromOffset(6, 30), ZIndex = 6, fit = true })
	if withBonus and bonus then
		Blocks7.chip(face, { text = bonus.text, icon = bonus.icon, ramp = "paper", form = api.form,
			Position = UDim2.new(0.5, 0, 1, -(chipH + 10)), AnchorPoint = Vector2.new(0.5, 0), ZIndex = 7, Name = "Bonus" })
	end
	return holder
end

-- Keep and reset as two icon lists (QA ui7 N12, not a sentence): each a paper card with a green check or red cross
-- title, then one 3D icon per item with a short caption under it (always captioned, QA ui7 m8).
local KEEP_ICONS = { "pets", "index", "map", "pen" }
local LOSE_ICONS = { "coin", "upgrade" }

local function iconList(parent: Instance, api: any, x: number, w: number, h: number, good: boolean, tier: string)
	local holder, face = Blocks7.block(parent, {
		ramp = "paper", radius = T.radius.card, outline = T.outline.normal, edge = 4, bevel = false,
		Size = UDim2.fromOffset(w, h), Position = UDim2.fromOffset(x, 0), ZIndex = 3, Name = if good then "Keep" else "Lose",
	})
	local colour = if good then T.accent.green.onLight else T.accent.red.onLight
	local icons = if good then KEEP_ICONS else LOSE_ICONS
	local words: { string } = if good then (Copy.panels :: any).rebirthKeepShort else (Copy.panels :: any).rebirthLoseShort
	local title = if good then Copy.panels.rebirthKeepTitle else Copy.panels.rebirthLoseTitle
	local faceH = h - 4
	-- title: a check or cross and the word, across the top; then one icon per item with its caption under it (QA ui7
	-- m8: every icon is labelled, on every screen)
	local titleH = if tier == "compact" then 20 else 26
	local mark = Blocks7.icon(if good then "check" else "close", math.min(22, titleH), face)
	mark.AnchorPoint = Vector2.new(0, 0.5)
	mark.Position = UDim2.fromOffset(6, math.floor(titleH / 2) + 2)
	mark.ZIndex = 5
	Blocks7.text(face, { text = title, token = if tier == "full" then "heading" else "body", form = api.form, colour = colour, align = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(w - 40, titleH), Position = UDim2.fromOffset(32, 2), ZIndex = 5, fit = true })
	local x0, y0 = 4, titleH + 4
	local slotW = math.floor((w - x0 - 4) / #icons)
	local slotH = faceH - y0
	local capH = math.max(14, math.min(20, math.floor(slotH * 0.3)))
	local iconS = math.max(18, math.min(slotH - capH - 4, slotW - 8, 64))
	for i, key in icons do
		local sx = x0 + (i - 1) * slotW
		local ic = Blocks7.icon(key, iconS, face)
		ic.AnchorPoint = Vector2.new(0.5, 0)
		ic.Position = UDim2.fromOffset(sx + math.floor(slotW / 2), y0 + 1)
		ic.ZIndex = 5
		Blocks7.text(face, { text = words[i] or "", size = math.max(12, capH - 2), colour = INK, Size = UDim2.fromOffset(slotW - 2, capH),
			Position = UDim2.fromOffset(sx + 1, y0 + iconS + 2), ZIndex = 5, fit = true })
	end
	return holder
end

return {
	title = Copy.panels.rebirthTitle,
	accent = "buttonAlt",
	feature = "rebirth",
	icon = "rebirth",
	watch = { "coins", "rebirths", "rebirthPerks" },
	onClose = function()
		picked = nil
	end,
	render = function(content: Instance, api: any, _args: any)
		local state = api.state()
		local v = PanelModels.rebirth(state, api.config.Economy, api.rebirthCosts)
		local perkRows = PanelModels.rebirthPerks(state, api.config.Economy)
		local chosen = PanelModels.chosenPerk(perkRows, picked, api.config.Economy.rebirth.defaultPerk)
		-- the decision (before/after, perk, cost, the hold button) always fits above the fold; keep/reset reads below
		-- it (QA ui7 M6: the button was clipped under the fold on phones)
		local listGap = 10 -- the panel content list's padding
		local avail = (api.contentH or 300) - 14
		local base = PanelModels.rebirthLayout(avail, api.minTouch, #perkRows > 0)
		local r = RebirthFit.fit(base, avail, api.minTouch, listGap, T.component.button.edge, #perkRows > 0)
		local W = api.contentW
		local items: { GuiObject } = {}

		-- before and after hero
		local heroRow = Kit.row(content, r.hero + 4, 1)
		local gapW = 44
		local cw = math.floor((W - gapW) / 2)
		local now = heroCard(heroRow, 0, cw, r.hero, Copy.panels.rebirthNowLabel, Copy.render(Copy.panels.rebirthTimes, { value = Format.value(v.multiplier) }), false, api)
		-- the next-rebirth bonus preview: what the picked perk gains from this rebirth
		local bonus: { text: string, icon: string }? = nil
		for _, p in perkRows do
			if p.id == chosen and not p.maxed then
				bonus = { text = perkEffect(p, p.perLevel), icon = PERK_ICON[p.id] or "rebirth" }
			end
		end
		local after = heroCard(heroRow, cw + gapW, cw, r.hero, Copy.panels.rebirthAfterLabel, Copy.render(Copy.panels.rebirthTimes, { value = Format.value(v.nextMultiplier) }), true, api, bonus)
		-- rays sit on the card face inside a clipping frame, so they never spill past the card or the panel (QA 10 Dec issue 13)
		local afterFace = after:FindFirstChild("Face") or after
		local rayClip = Ui.make("Frame", { Name = "RayClip", BackgroundTransparency = 1, ClipsDescendants = true, Size = UDim2.fromScale(1, 1), ZIndex = 3, Active = false }, afterFace)
		Ui.corner(rayClip, T.radius.card)
		Motion.rays(rayClip, T.accent.gold.top)
		Motion.shine(after, { period = 3 })
		local arrow = Ui.icon("arrow_right", 40, T.colours.ink, heroRow)
		arrow.AnchorPoint = Vector2.new(0.5, 0.5)
		arrow.Position = UDim2.fromOffset(cw + gapW / 2 - 3, r.hero / 2)
		arrow.ZIndex = 5
		if not Motion.isReduced() then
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
		table.insert(items, heroRow)

		if r.count > 0 then
			local count = Kit.row(content, r.count, 7)
			Blocks7.text(count, { text = Copy.render(Copy.panels.rebirthCount, { count = v.count }), token = "body", form = api.form, colour = INK_SOFT, fit = true })
			table.insert(items, count)
		end

		-- what you keep and what resets: two icon lists, the keep card wider (it has twice the items)
		local lists = Kit.row(content, r.lists, 6)
		local keepW = math.floor((W - 12) * 0.62)
		iconList(lists, api, 0, keepW, r.lists, true, r.tier)
		iconList(lists, api, keepW + 12, W - keepW - 12, r.lists, false, r.tier)
		table.insert(items, lists)

		-- perk picker: which perk this rebirth levels
		if r.perks > 0 then
			table.insert(items, perkRow(content, api, perkRows, chosen, r, 2))
		end

		-- the cost lives on the progress bar: fill and "have / cost" (QA ui7 N12)
		local barRow = Kit.row(content, r.bar, 4)
		progressBar(barRow, api, v, state.coins or 0, r.bar)
		table.insert(items, barRow)

		-- confirm
		local btnRow = Kit.row(content, r.button, 5)
		local btnH = r.button - T.component.button.edge - 4
		local bw = math.min(320, W)
		if not v.canAfford then
			Kit.action(btnRow, api, Copy.render(Copy.panels.rebirthNeed, { coins = Format.coins(PanelModels.rebirthNeed(v.cost, state.coins or 0)) }), false, function() end, {
				width = bw, height = btnH, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), size = Kit.type("heading"),
			})
		else
			local btn = Kit.action(btnRow, api, Copy.panels.rebirthHold, true, function() end, {
				variant = "gold", width = bw, height = btnH, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0),
				size = Kit.type("heading"), breathe = true, quiet = true,
				-- the glow ring stays inside the 10 px list gap above the button, so it never lies over the progress bar
				glowScale = PanelModels.ringScale(btnH, 10, 6, 1.06),
			})
			-- white fill that sweeps left to right while held; drains in 0.2 s on an early release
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
		table.insert(items, btnRow)
		Kit.enter(items, api)
	end,
}
