--!strict
-- Rebirth: before and after hero, what you keep and what resets, cost and progress, and a hold-to-confirm button
-- (1.2 s, PanelModels.holdProgress). Row heights come from PanelModels.rebirthLayout.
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
-- Economy.rebirth.keepUpgrades (Pen Space); stages, creatures, pets and the Index stay. The words live in Copy.
local KEEP = Copy.panels.rebirthKeep
local LOSE = Copy.panels.rebirthLose
local TIGHT = Copy.panels.rebirthTight

-- The perk the player tapped; kept between renders (a coin tick rebuilds the panel). Reset when the panel opens fresh.
local picked: string? = nil

local function perkEffect(row: PanelModels.PerkRow, amountOf: number): string
	local amount = if row.id == "Pen" then amountOf else math.floor(amountOf * 100 + 0.5)
	return Copy.render((Copy.panels :: any).rebirthPerkEffect[row.id] or "+{amount}", { amount = amount })
end

-- The perk picker: one chip per perk (gold when it is the one the next rebirth levels, disabled when maxed) and a
-- line under them for the picked perk: its level and what the next level adds.
local function perkRow(content: Instance, api: any, rows: { PanelModels.PerkRow }, chosen: string?, r: RebirthFit.Fit, order: number): GuiObject
	local row = Kit.row(content, r.perks, order)
	if #rows == 0 then
		return row
	end
	local W = api.contentW
	local gap = 6
	local cw = math.floor((W - gap * (#rows - 1)) / #rows)
	local chipH = r.chip
	for i, p in rows do
		local on = p.id == chosen
		Kit.action(row, api, (Copy.panels :: any).rebirthPerkNames[p.id] or p.id, not p.maxed, function()
			picked = p.id
			api.refresh()
		end, {
			variant = if on then "gold" elseif p.maxed then "disabled" else "buttonAlt", width = cw, height = chipH,
			Position = UDim2.fromOffset((i - 1) * (cw + gap), 0), size = Kit.type("label"), quiet = false,
		})
	end
	local info: string
	local sel: PanelModels.PerkRow? = nil
	for _, p in rows do
		if p.id == chosen then
			sel = p
		end
	end
	if sel then
		info = Copy.render(Copy.panels.rebirthPerkLevel, { level = sel.level, max = sel.maxLevel }) .. ". " .. Copy.render(Copy.panels.rebirthPerkNext, { effect = perkEffect(sel, sel.next) })
	else
		info = Copy.panels.rebirthAllMaxed
	end
	-- under the buttons' faces AND their block edge (QA ui7 M6: it overlapped the buttons); dropped when there is no room
	if not r.perkInfo then
		return row
	end
	Blocks7.text(row, { text = info, token = "label", form = api.form, colour = INK_SOFT, Size = UDim2.new(1, 0, 0, 20),
		Position = UDim2.fromOffset(0, RebirthFit.perkLineY(r, T.component.button.edge)), fit = true })
	return row
end

-- Now (paper block) and after rebirth (teal block): a now-to-next pair, brand book 5 (Rebirth is teal).
local function heroCard(parent: Instance, x: number, w: number, h: number, title: string, value: string, after: boolean, api: any): GuiObject
	local holder, face = Blocks7.block(parent, {
		ramp = if after then "teal" else "paper", radius = T.radius.card, outline = T.outline.thick, edge = T.edge.card,
		Size = UDim2.fromOffset(w, h), Position = UDim2.fromOffset(x, 0), ZIndex = 3, Name = if after then "After" else "Now",
	})
	Blocks7.text(face, { text = title, token = "label", form = api.form, colour = if after then T.colours.white else INK_SOFT, onColour = after,
		Size = UDim2.new(1, -12, 0, 20), Position = UDim2.fromOffset(6, 8), ZIndex = 6, fit = true })
	Blocks7.text(face, { text = value, token = "hero", form = api.form, colour = if after then T.accent.gold.top else INK, onColour = after,
		Size = UDim2.new(1, -12, 1, -36), Position = UDim2.fromOffset(6, 30), ZIndex = 6, fit = true })
	return holder
end

local function listColumn(parent: Instance, x: number, w: number, h: number, title: string, items: { string }, good: boolean, compact: boolean)
	local col = Ui.make("Frame", { Name = if good then "Keep" else "Lose", BackgroundTransparency = 1, Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(w, h) }, parent)
	local colour = if good then T.accent.green.onLight else T.accent.red.onLight
	local titleH = if compact then 20 else 24
	Blocks7.text(col, { text = title, token = if compact then "body" else "heading", colour = colour, align = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, titleH), ZIndex = 4, fit = true })
	local rowH = math.floor((h - titleH) / #items)
	for i, text in items do
		local y = titleH + (i - 1) * rowH
		local ic = Blocks7.icon(if good then "check" else "close", math.min(18, rowH - 2), col)
		ic.Position = UDim2.fromOffset(0, y + math.floor((rowH - math.min(16, rowH - 2)) / 2))
		Blocks7.text(col, { text = text, size = math.max(12, math.min(T.type("body"), rowH - 2)), colour = INK, align = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -22, 0, rowH), Position = UDim2.fromOffset(22, y), ZIndex = 4, fit = true })
	end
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
		local after = heroCard(heroRow, cw + gapW, cw, r.hero, Copy.panels.rebirthAfterLabel, Copy.render(Copy.panels.rebirthTimes, { value = Format.value(v.nextMultiplier) }), true, api)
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

		-- what you keep and what resets
		local lists = Kit.row(content, r.lists, 6)
		if r.tier == "tight" then
			Blocks7.text(lists, { text = TIGHT, token = "body", form = api.form, colour = INK_SOFT, wrap = true })
		else
			local colW = math.floor((W - 16) / 2)
			listColumn(lists, 4, colW, r.lists, Copy.panels.rebirthKeepTitle, KEEP, true, r.tier == "compact")
			listColumn(lists, colW + 16, colW, r.lists, Copy.panels.rebirthLoseTitle, LOSE, false, r.tier == "compact")
		end
		table.insert(items, lists)

		-- perk picker: which perk this rebirth levels
		if r.perks > 0 then
			table.insert(items, perkRow(content, api, perkRows, chosen, r, 2))
		end

		-- cost row: coin icon plus the cost, green when affordable and red when not
		if r.cost > 0 then
			local costRow = Kit.row(content, r.cost, 3)
			local inner = Ui.make("Frame", { Name = "Inner", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(0, r.cost), AutomaticSize = Enum.AutomaticSize.X }, costRow)
			Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Center, HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, inner)
			local coin = Blocks7.icon("coin", math.min(28, r.cost - 2), inner)
			coin.LayoutOrder = 1
			local ct = Blocks7.text(inner, { text = Copy.render(Copy.panels.rebirthCost, { cost = Format.coins(v.cost) }), size = math.min(T.type("heading", api.form), r.cost - 2),
				token = "heading", colour = if v.canAfford then T.accent.green.onLight else T.accent.red.onLight, Size = UDim2.fromOffset(0, r.cost) })
			ct.AutomaticSize = Enum.AutomaticSize.X
			ct.LayoutOrder = 2
			table.insert(items, costRow)
		end

		local barRow = Kit.row(content, r.bar, 4)
		Kit.bar(barRow, v.ratio, if v.canAfford then "good" else "gold", r.bar - 4)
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
