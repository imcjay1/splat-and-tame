--!strict
-- Pass 9 reward bundling (Cameron, 16 Dec: several centre pop-ups in a row after every door unlock or achievement).
-- Every reward moment (stage stamp, level up, achievement, quest or milestone claim, unlock) comes through
-- RewardCard.submit. Moments that land close together are collected (RewardBatchModel) and shown as ONE compact
-- "Rewards" card through Present: a row per item, the totals under them, one Continue (or tap anywhere). A moment that
-- arrives while the card is queued or open is appended to it live. In Compact mode (the default) minor items are a
-- toast chip that dismisses itself after 2.5 s; only level ups, unlocks and rare drops open the card. Settings has
-- "Full reward pop-ups" for everything on the card. Big beats (island unlock, Legendary tame, rebirth) keep their own
-- presenters; the card queues underneath them in Present and groups whatever lands with them.
-- Roblox runtime; rules in RewardBatchModel, sizes in RewardLook (both Lune-tested). Own ScreenGui at DisplayOrder 27.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Audio = require(script.Parent.Audio)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Format = require(script.Parent.Format)
local Layout = require(script.Parent.Layout)
local Motion = require(script.Parent.Motion)
local Present = require(script.Parent.Present)
local RewardBatchModel = require(script.Parent.RewardBatchModel)
local RewardLook = require(script.Parent.RewardLook)
local Theme7 = require(script.Parent.Theme7)
local Toasts = require(script.Parent.Toasts)
local Ui: any = require(script.Parent.UiKit)

local RewardCard = {}

export type Item = RewardBatchModel.Item

local TAP_GUARD = 0.6 -- a firing thumb cannot skip it
local player = Players.LocalPlayer
local state = RewardBatchModel.new()
local counter = 0
local gui: ScreenGui? = nil
local root: Frame? = nil
local scaleObj: UIScale? = nil
local redraw: (() -> ())? = nil -- set while a card is on screen: redraws it after an append
local kill: (() -> ())? = nil

local function ensure(): (ScreenGui, Frame)
	if gui and gui.Parent and root then
		return gui, root
	end
	local g = Ui.make("ScreenGui", {
		Name = "SplatRewards", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 27, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))
	gui = g
	root = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false, ZIndex = 1 }, g)
	scaleObj = Ui.make("UIScale", { Scale = 1 }, root)
	return g, root :: Frame
end

local function viewport(): (number, number, any)
	local g, r = ensure()
	local a = g.AbsoluteSize
	local info = Layout.compute(a.X, a.Y, UserInputService.TouchEnabled, nil)
	;(scaleObj :: UIScale).Scale = info.scale
	r.Size = UDim2.fromScale(1 / info.scale, 1 / info.scale)
	return info.viewW, info.viewH, info
end

local function mode(): string
	local s = ClientState.get()
	return RewardBatchModel.mode(if s then s.settings else nil)
end

local function totalsText(tot: { coins: number, gems: number }): string?
	local parts: { string } = {}
	if tot.coins > 0 then
		table.insert(parts, Copy.render(Copy.rewards.totalCoins, { coins = Format.coins(tot.coins) }))
	end
	if tot.gems > 0 then
		table.insert(parts, Copy.render(Copy.rewards.totalGems, { gems = Format.coins(tot.gems) }))
	end
	return if #parts > 0 then table.concat(parts, ", ") else nil
end

-- One short chip for items that do not open the card (several fold into "first and N more").
local function chips(items: { Item })
	local first = items[1]
	if not first then
		return
	end
	local text = if first.line and first.line ~= "" then first.title .. ": " .. first.line else first.title
	if #items > 1 then
		text = Copy.render(Copy.rewards.chipMore, { title = first.title, n = #items - 1 })
	end
	Toasts.showText("rw:" .. first.id, text, "good", RewardBatchModel.CHIP_SECONDS)
end

local function build(done: () -> ())
	local g, r = ensure()
	local shownAt = os.clock()
	local closing = false

	local scrim = Ui.make("TextButton", {
		Name = "Scrim", Text = "", AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.rgb(Theme7.colours.scrim), BackgroundTransparency = 1, ZIndex = 0,
	}, g)
	Motion.tween(scrim, 0.15, "standard", { BackgroundTransparency = 0.6 })

	local holder, face = Ui.surface({
		Name = "RewardCard", Size = UDim2.fromOffset(RewardLook.cardWidth(400), 200), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), fill = "card", radius = Theme7.component.card.radius, elevation = 3,
		edge = Theme7.edge.card, stroke = Theme7.outline.thick, ZIndex = 2,
	}, r)

	local function close()
		if closing then
			return
		end
		closing = true
		redraw = nil
		RewardBatchModel.close(state)
		Motion.tween(scrim, 0.15, "exit", { BackgroundTransparency = 1 })
		Motion.tween(Motion.scaleOf(holder), 0.15, "backIn", { Scale = 0.92 })
		Motion.tween(holder, 0.15, "exit", { Position = UDim2.new(0.5, 0, 0.5, 12) }):onDone(function()
			kill = nil
			holder:Destroy()
			scrim:Destroy()
			done()
		end)
	end
	kill = function()
		closing = true
		redraw = nil
		kill = nil
		RewardBatchModel.close(state)
		holder:Destroy()
		scrim:Destroy()
	end
	local function tapClose()
		if os.clock() - shownAt >= TAP_GUARD then
			close()
		end
	end
	scrim.Activated:Connect(tapClose)

	local content: Frame? = nil
	local lastCount = 0
	local function render()
		if closing then
			return
		end
		local viewW, viewH, info = viewport()
		if content then
			content:Destroy()
		end
		local view = RewardBatchModel.view(state)
		local tot = totalsText(view.totals)
		-- clear of the HUD: never more than 72 % of the height, so the top plate and the bottom controls stay free
		local lay = RewardLook.layout(viewW, math.floor(viewH * 0.72), info.form, #view.rows, view.more, tot ~= nil)
		holder.Size = UDim2.fromOffset(lay.card.w, lay.card.h)
		local c = Ui.make("Frame", { Name = "Content", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Active = false }, face)
		content = c

		Ui.text({
			Name = "Title", text = Copy.rewards.title, type = "title", font = "hero", ink = true, fit = true, minSize = 14,
			Size = UDim2.fromOffset(lay.head.w, lay.head.h), Position = UDim2.fromOffset(lay.head.x, lay.head.y), align = Enum.TextXAlignment.Left, ZIndex = 4,
		}, c)

		local scroll = Ui.make("ScrollingFrame", {
			Name = "Rows", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromOffset(lay.rows.w, lay.rows.h),
			Position = UDim2.fromOffset(lay.rows.x, lay.rows.y), ScrollBarThickness = if lay.scrolls then 4 else 0,
			CanvasSize = UDim2.fromOffset(0, #view.rows * (RewardLook.ROW_H + RewardLook.GAP)), ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 4,
			ClipsDescendants = true,
		}, c)
		local inset = 4 -- the rows' ink outline stays inside the scroller
		local icon = RewardLook.rowIcon(RewardLook.ROW_H)
		for i, it in view.rows do
			local rowHolder, rowFace = Ui.surface({
				Name = "Row" .. i, Position = UDim2.fromOffset(inset, inset + (i - 1) * (RewardLook.ROW_H + RewardLook.GAP)),
				Size = UDim2.fromOffset(lay.rows.w - 2 * inset - (if lay.scrolls then 6 else 0), RewardLook.ROW_H - 2 * inset),
				fill = "well", radius = Theme7.radius.button, elevation = 0, stroke = Theme7.outline.thin, ZIndex = 5,
			}, scroll)
			local rowW = lay.rows.w - 2 * inset - (if lay.scrolls then 6 else 0)
			local rowH = RewardLook.ROW_H - 2 * inset
			local amount = if (it.coins or 0) > 0 then "+" .. Format.coins(it.coins :: number) elseif (it.gems or 0) > 0 then "+" .. Format.coins(it.gems :: number) else nil
			local amountW = if amount then 74 else 0
			local ic = Ui.icon(it.icon or "medal", math.min(icon - 8, rowH - 6), nil, rowFace)
			ic.AnchorPoint = Vector2.new(0, 0.5)
			ic.Position = UDim2.new(0, 6, 0.5, 0)
			ic.ZIndex = 6
			local textX = 6 + (icon - 8) + 8
			local textW = rowW - textX - amountW - 8
			local hasLine = it.line ~= nil and it.line ~= ""
			Ui.text({
				Name = "Name", text = it.title, type = "label", ink = true, fit = true, minSize = 10, align = Enum.TextXAlignment.Left,
				Size = UDim2.fromOffset(textW, if hasLine then math.floor(rowH * 0.5) else rowH), Position = UDim2.fromOffset(textX, 0), ZIndex = 6,
			}, rowFace)
			if hasLine then
				Ui.text({
					Name = "Line", text = it.line :: string, type = "micro", ink = "soft", fit = true, minSize = 9, align = Enum.TextXAlignment.Left,
					Size = UDim2.fromOffset(textW, math.floor(rowH * 0.5)), Position = UDim2.fromOffset(textX, math.floor(rowH * 0.5)), ZIndex = 6,
				}, rowFace)
			end
			if amount then
				Ui.text({
					Name = "Amount", text = amount, type = "label", ink = true, fit = true, minSize = 10, align = Enum.TextXAlignment.Right,
					Size = UDim2.fromOffset(amountW, rowH), Position = UDim2.new(1, -(amountW + 8), 0, 0), ZIndex = 6,
				}, rowFace)
			end
			if i > lastCount and lastCount > 0 then
				Motion.popIn(rowHolder, { from = 0.8 }) -- a row that arrived while the card was open
			end
		end
		if lay.scrolls and lastCount > 0 and #view.rows > lastCount then
			scroll.CanvasPosition = Vector2.new(0, math.max(0, scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteSize.Y))
		end
		lastCount = #view.rows

		if lay.more then
			local mh, mf = Ui.surface({
				Name = "More", Position = UDim2.fromOffset(lay.more.x, lay.more.y), Size = UDim2.fromOffset(lay.more.w, lay.more.h),
				fill = "well", radius = Theme7.radius.button, elevation = 0, stroke = Theme7.outline.thin, ZIndex = 4,
			}, c)
			Ui.text({
				text = Copy.render(Copy.rewards.more, { n = view.more }), type = "label", ink = true, fit = true, minSize = 10,
				Size = UDim2.fromScale(1, 1), ZIndex = 5,
			}, mf)
			local hit = Ui.make("TextButton", { Name = "Hit", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 8 }, mf)
			hit.Activated:Connect(function()
				state.expanded = true
				render()
			end)
			local _ = mh
		end
		if lay.totals and tot then
			Ui.text({
				Name = "Totals", text = tot, type = "heading", ink = true, fit = true, minSize = 11,
				Size = UDim2.fromOffset(lay.totals.w, lay.totals.h), Position = UDim2.fromOffset(lay.totals.x, lay.totals.y), ZIndex = 4,
			}, c)
		end
		Ui.button({
			Name = "Continue", label = Copy.rewards.continue, variant = "green", width = lay.button.w, height = lay.button.h,
			minSize = math.min(48, lay.button.h), Position = UDim2.fromOffset(lay.button.x, lay.button.y), ZIndex = 6, onClick = close,
		}, c)
		local hit = Ui.make("TextButton", { Name = "Hit", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, c)
		hit.Activated:Connect(tapClose)
	end

	render()
	redraw = render
	Motion.popIn(holder, { from = 0.7 })
	Audio.play("uiOpen", 0.5)
	for _, it in state.items do
		if it.kind == "level" then
			Audio.play("levelUpFanfare", 0.7) -- the player's own fanfare (ducks the music), once however many levels
			break
		end
	end
end

-- Pass 11 summary11: each reward as tiles on the one unlock summary panel (UnlockSummaryModel.Tile): an icon and a
-- number. Repeats stack (stamps, quests, coins); the level tile keeps the highest level.
local KIND_TILE: { [string]: { icon: string, stack: boolean? } } = {
	level = { icon = "level_up" }, stamp = { icon = "medal", stack = true }, quest = { icon = "quests", stack = true },
	badge = { icon = "medal" }, achievement = { icon = "medal" }, milestone = { icon = "medal" }, unlock = { icon = "unlock" },
	skillpoint = { icon = "skillpoint", stack = true }, rare = { icon = "rare" },
}
function RewardCard.tilesFor(items: { Item }): { any }
	local out: { any } = {}
	for _, it in items do
		local look = KIND_TILE[it.kind] or { icon = "medal" }
		local icon = it.icon or look.icon
		if it.kind == "level" then
			table.insert(out, { key = "level", kind = "level", icon = "level_up", count = it.value, countPrefix = "Lv", value = it.value or 0 })
		elseif look.stack then
			table.insert(out, { key = it.kind, kind = it.kind, icon = look.icon, count = 1 })
		elseif it.kind == "unlock" then
			table.insert(out, { key = it.id, kind = "unlock", icon = icon, count = 1, countPrefix = "+" })
		else
			table.insert(out, { key = it.id, kind = it.kind, icon = icon, label = if it.kind == "achievement" then it.title else nil })
		end
		if (it.coins or 0) > 0 then
			table.insert(out, { key = "coins", kind = "coins", icon = "coin", count = it.coins })
		end
		if (it.gems or 0) > 0 then
			table.insert(out, { key = "gems", kind = "gems", icon = "robux", count = it.gems })
		end
		for _, t in it.tiles or {} do
			table.insert(out, t)
		end
	end
	return out
end

local function openCard(items: { Item })
	counter += 1
	local id = "rewards:" .. counter
	if Present.hasCollector() then
		-- the batch becomes tiles on the one summary panel; this batch is done (later rewards start a new batch, which
		-- the open summary takes in too)
		local tiles = RewardCard.tilesFor(items)
		RewardBatchModel.close(state)
		Present.enqueue({ id = id, priority = Present.priority.normal, summary = tiles, show = function(done: () -> ())
			done() -- never shown: the summary took it
		end })
		return
	end
	local function showChips()
		RewardBatchModel.close(state)
		chips(items)
	end
	Present.enqueue({
		id = id,
		priority = Present.priority.normal,
		ttl = 120,
		maxSeconds = 60,
		show = function(done: () -> ())
			local ok, err = pcall(build, done)
			if not ok then
				warn("RewardCard: " .. tostring(err))
				RewardBatchModel.close(state)
				done()
			end
		end,
		hide = function()
			local k = kill
			if k then
				k()
			end
		end,
		onDropped = showChips,
		-- R1 first-session budget: in a first session's first ten minutes it is a chip
		downgrade = showChips,
	})
end

local function tryFlush()
	local now = os.clock()
	if not RewardBatchModel.due(state, now) then
		return
	end
	local how, items = RewardBatchModel.flush(state, mode())
	if how == "card" then
		openCard(state.items)
	elseif how == "chip" then
		chips(items)
	end
end

-- The one door. Returns what the batch did with it ("pending", "append", "dup" or "separate").
function RewardCard.submit(item: Item): string
	local now = os.clock()
	local verdict = RewardBatchModel.submit(state, item, now)
	if verdict == "append" then
		local r = redraw
		if r then
			r()
		end
	elseif verdict == "pending" or verdict == "separate" then
		local left = RewardBatchModel.waitLeft(state, now)
		if left then
			task.delay(left + 0.03, tryFlush)
		end
	end
	return verdict
end

-- A big beat (island unlock, Legendary tame, rebirth) is on its way: whatever lands with it groups into one card.
function RewardCard.beat()
	RewardCard.submit({ id = "beat", kind = "rare", title = "", separate = true })
end

return RewardCard
