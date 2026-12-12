--!strict
-- Creature Index: one tab per island plus Rares. Set progress card with the set-bonus claim, then a grid of rarity-framed
-- cells (found, new, undiscovered). Pure grouping and NEW logic is PanelModels.
local Assets = require(script.Parent.Parent.Assets)
local CreatureIcon = require(script.Parent.Parent.CreatureIcon)
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local RewardAdapter = require(script.Parent.Parent.RewardAdapter)
local Ui: any = require(script.Parent.Parent.UiKit)

local C = Theme.colours :: any
local seen: { [string]: boolean } = {} -- ids the player has looked at this session
local loadedAt = os.time() - 5

local function groupsFor(api: any): { PanelModels.IndexGroup }
	return PanelModels.index(api.state(), api.config.Creatures, api.config.Islands, api.config.RarityById)
end

local function island(api: any, id: string): any
	return api.config.IslandById[id]
end

-- Island-palette bar (palette[1] to palette[2]); UiKit's progress only knows Theme variants.
local function paletteBar(parent: Instance, ratio: number, top: number, bottom: number, size: UDim2, pos: UDim2): Frame
	local track = Ui.frame({ Name = "SetBar", Size = size, Position = pos, BackgroundColor3 = Ui.rgb(C.sunk) }, parent)
	Ui.pill(track)
	Ui.stroke(track, Theme.stroke.normal, C.ink).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	if ratio > 0 then
		local fill = Ui.frame({ Name = "Fill", Size = UDim2.fromScale(math.clamp(ratio, 0.04, 1), 1), BackgroundColor3 = Ui.rgb(bottom) }, track)
		Ui.pill(fill)
		Ui.make("UIGradient", { Color = ColorSequence.new(Ui.rgb(top), Ui.rgb(bottom)), Rotation = 90 }, fill)
		fill.BackgroundColor3 = Color3.new(1, 1, 1) -- a gradient multiplies the fill colour, so the fill must be white
	end
	return track
end

local function lockLabel(parent: Instance, text: string, size: UDim2, pos: UDim2, minTouch: number)
	local tag = Ui.make("Frame", { Name = "LockedLabel", BackgroundTransparency = 1, Size = size, Position = pos }, parent)
	local ic = Ui.icon("lock", 22, C.faint, tag)
	ic.AnchorPoint = Vector2.new(0, 0.5)
	ic.Position = UDim2.new(0, 4, 0.5, 0)
	Kit.fit(tag, text, 16, C.faint, Enum.TextXAlignment.Left, UDim2.new(1, -34, 1, 0), UDim2.fromOffset(32, 0))
end

local function setCard(content: Instance, api: any, g: PanelModels.IndexGroup, order: number): GuiObject
	local isl = island(api, g.id)
	local p1, p2 = PanelModels.islandHeader(isl)
	p1, p2 = p1 or Kit.grad("button").top, p2 or Kit.grad("button").bottom
	local prog = PanelModels.setProgress(g)
	local each = api.config.Economy.indexSetBoost or 0
	local W = api.contentW
	local cardH = math.max(88, 32 + api.minTouch + 8)
	local card = Kit.card(content, cardH, nil, order)
	local rightW = if prog.state == "none" then 0 else math.min(170, math.floor(W * 0.44))
	local leftW, rx = PanelModels.setCardColumns(W, rightW)

	Kit.fit(card, g.name, Kit.type("heading"), C.white, Enum.TextXAlignment.Left, UDim2.fromOffset(leftW, 28), UDim2.fromOffset(14, 8))
	local found = Copy.render(Copy.panels.indexSetFound, { found = prog.found, total = prog.total })
	Kit.fit(card, found, Kit.type("body"), C.muted, Enum.TextXAlignment.Left, UDim2.fromOffset(leftW, 22), UDim2.fromOffset(14, 38))
	paletteBar(card, prog.ratio, p1, p2, UDim2.fromOffset(leftW, 14), UDim2.fromOffset(14, cardH - 14 - 14))

	if prog.state == "none" then
		return Kit.holder(card)
	end
	local pill = Ui.chip({ text = Copy.render(Copy.panels.indexBoostEach, { percent = Format.percent(each) }), variant = "good", width = rightW, height = 24 }, card)
	pill.Position = UDim2.fromOffset(rx, 6)
	local by = 34
	if prog.state == "locked" then
		lockLabel(card, Copy.render(Copy.panels.indexFindAll, { n = prog.needed }), UDim2.fromOffset(rightW, api.minTouch), UDim2.fromOffset(rx, by), api.minTouch)
	elseif prog.state == "claimed" then
		local chip = Ui.chip({ text = Copy.panels.indexClaimed, icon = "check", variant = "good", width = rightW, height = 36 }, card)
		chip.Position = UDim2.fromOffset(rx, by + math.floor((api.minTouch - 36) / 2))
	else
		local busy = false
		local btn: any
		btn = Kit.action(card, api, Copy.panels.indexClaim, true, function()
			if busy then
				return
			end
			busy = true
			local res = api.net.invoke("ClaimIndexReward", g.id)
			if not res.ok then
				busy = false
				api.toasts.showCode(res.code)
				return
			end
			-- celebration: the button becomes the claimed chip, confetti in the island palette, a float text
			api.pauseRender(1.4)
			pill.Visible = false -- the float below says the same thing and would draw over it
			local holder = Kit.holder(btn)
			local at = Kit.centre(holder)
			holder:Destroy()
			local chip = Ui.chip({ text = Copy.panels.indexClaimed, icon = "check", variant = "good", width = rightW, height = 36 }, card)
			chip.Position = UDim2.fromOffset(rx, by + math.floor((api.minTouch - 36) / 2))
			Motion.pop(chip)
			Motion.confetti(at, 30, { p1 or 0xFFC93C, p2 or 0xFFFFFF, 0xFFFFFF, C.coin }, {})
			Motion.floatText(at, Copy.render(Copy.panels.indexBoostEach, { percent = Format.percent(each) }), C.good, {})
			api.toasts.show("IndexRewardClaimed")
		end, { variant = "gold", width = rightW, height = api.minTouch, size = Kit.type("label"), Position = UDim2.fromOffset(rx, by), breathe = true, shine = true })
	end
	return Kit.holder(card)
end

-- Chests opened on this island (Progress.chestCounts through RewardAdapter) and what the next one pays, with a bar in
-- the island palette. Island tabs only.
local function chestCard(content: Instance, api: any, g: PanelModels.IndexGroup, order: number): GuiObject?
	local counts = RewardAdapter.chestCounts()[g.id]
	if not counts then
		return nil
	end
	local isl = island(api, g.id)
	local p1, p2 = PanelModels.islandHeader(isl)
	p1, p2 = p1 or Kit.grad("button").top, p2 or Kit.grad("button").bottom
	local W = api.contentW
	local card = Kit.card(content, 64, nil, order)
	local done = counts.total > 0 and counts.opened >= counts.total
	local _, nextCoins = RewardAdapter.nextChest(g.id)
	local text = if done then Copy.panels.indexChestsAll
		elseif nextCoins > 0 then Copy.render(Copy.panels.indexChestsNext, { opened = counts.opened, total = counts.total, coins = Format.coins(nextCoins) })
		else Copy.render(Copy.panels.indexChests, { opened = counts.opened, total = counts.total })
	local ic = Ui.icon("chest_daily", 30, C.coin, card)
	ic.AnchorPoint = Vector2.new(0, 0.5)
	ic.Position = UDim2.new(0, 14, 0.5, -6)
	ic.ZIndex = 5
	Kit.fit(card, text, Kit.type("body"), C.white, Enum.TextXAlignment.Left, UDim2.fromOffset(W - 70, 22), UDim2.fromOffset(54, 8)).ZIndex = 5
	paletteBar(card, if counts.total > 0 then counts.opened / counts.total else 0, p1, p2, UDim2.fromOffset(W - 70, 12), UDim2.fromOffset(54, 38))
	return Kit.holder(card)
end

-- Index milestones (Progress.milestoneList through RewardAdapter): the last one reached and the next few, each with its
-- reward. A first catch of any species is paid on the tame; a milestone is granted automatically on the tame that
-- reaches it. Falls back to one quiet line only if the data cannot be read.
local function milestoneCard(content: Instance, api: any, order: number): GuiObject
	local list = RewardAdapter.milestoneWindow(4)
	local status = RewardAdapter.indexStatus()
	local rowH = 24
	local n = if list then #list else 0
	local card = Kit.card(content, 40 + math.max(n, 1) * rowH, nil, order)
	local W = api.contentW
	Kit.fit(card, Copy.panels.indexMilestonesTitle, Kit.type("body"), C.white, Enum.TextXAlignment.Left, UDim2.fromOffset(W - 28, 22), UDim2.fromOffset(14, 8)).ZIndex = 5
	if not list or n == 0 then
		Kit.fit(card, Copy.panels.indexMilestonesSoon, Kit.type("micro"), C.faint, Enum.TextXAlignment.Left, UDim2.fromOffset(W - 28, rowH), UDim2.fromOffset(14, 34)).ZIndex = 5
		return Kit.holder(card)
	end
	for i = 1, n do
		local m = list[i]
		local label = m.label or m.id
		local line = if m.done then Copy.render(Copy.panels.indexMilestoneDone, { need = m.need, label = label })
			else Copy.render(Copy.panels.indexMilestone, { label = label, have = math.min(m.have, m.need), need = m.need })
		local colour = if m.done then C.good else C.muted
		Kit.fit(card, line, Kit.type("micro"), colour, Enum.TextXAlignment.Left, UDim2.fromOffset(W - 28, rowH), UDim2.fromOffset(14, 32 + (i - 1) * rowH)).ZIndex = 5
	end
	if status and status.nextAt == nil then
		Kit.fit(card, Copy.panels.indexMilestoneAll, Kit.type("micro"), C.good, Enum.TextXAlignment.Right, UDim2.fromOffset(W - 28, 22), UDim2.fromOffset(14, 8)).ZIndex = 5
	end
	return Kit.holder(card)
end

local function buildCell(grid: Instance, api: any, e: PanelModels.IndexEntry, i: number, metrics: any, isNew: boolean, rank: number): GuiObject
	local cfg = api.config
	local holder = Ui.make("Frame", { Name = "Cell", BackgroundTransparency = 1, LayoutOrder = i }, grid)
	local radius = Theme.radius.large
	if not e.found then
		-- undiscovered: a deep well with a plain thin frame, the silhouette, "???"
		local f = Ui.frame({ Name = "Frame", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(C.sunkDeep) }, holder)
		Ui.corner(f, radius)
		Ui.stroke(f, Theme.stroke.thin, C.faint).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		local ic = Ui.creatureIcon(f, cfg.Icons, e.id, false, { Size = UDim2.fromOffset(metrics.icon, metrics.icon), Position = UDim2.new(0.5, 0, 0.5, -6), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 2 })
		if ic then
			ic.ImageTransparency = 0.2
		end
		local n = Kit.fit(f, Copy.panels.indexUnknown, Kit.type("label"), C.faint, Enum.TextXAlignment.Center, UDim2.new(1, -8, 0, metrics.strip), UDim2.new(0, 4, 1, -metrics.strip - 2))
		n.ZIndex = 3
		return holder
	end
	local rid = e.rarity
	local outer = Ui.frame({ Name = "Frame", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(e.colour) }, holder)
	Ui.corner(outer, radius)
	Ui.stroke(outer, Theme.stroke.normal, C.ink).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	Ui.gradientFor(outer, "rarity:" .. rid) -- Mythic and Secret animate
	-- real art: the 9-slice rarity frame (Mythic and Secret have their own) takes over from the flat gradient border
	local frameKey = if rid == "Mythic" then "rarity_frame_mythic" elseif rid == "Secret" then "rarity_frame_secret" else "rarity_frame_9s"
	local frameArt = Ui.slice(frameKey, { Name = "RarityFrame", Size = UDim2.fromScale(1, 1), ZIndex = 8 }, outer)
	if frameArt then
		Ui.gradientFor(frameArt, "rarity:" .. rid)
		outer.BackgroundTransparency = 1
		for _, d in outer:GetChildren() do
			if d:IsA("UIGradient") or d:IsA("UIStroke") then
				d:Destroy()
			end
		end
	end
	local inner = Ui.frame({ Name = "Well", Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -8), BackgroundColor3 = Ui.rgb(C.sunk), ZIndex = 2 }, outer)
	Ui.corner(inner, radius - 4)
	-- a soft rarity-tinted disc behind the icon stands in for the radial cell background
	local glowSize = UDim2.fromOffset(metrics.icon + 14, metrics.icon + 14)
	local glow = Ui.slice("cell_bg_radial", {
		Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -6), Size = glowSize,
		ImageColor3 = Ui.rgb((Theme.rarity :: any)[rid].glow), ImageTransparency = 0.55, ZIndex = 3,
	}, inner)
	if not glow then
		glow = Ui.frame({ Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -6), Size = UDim2.fromOffset(metrics.icon - 6, metrics.icon - 6), BackgroundColor3 = Ui.rgb((Theme.rarity :: any)[rid].glow), BackgroundTransparency = 0.82, ZIndex = 3 }, inner)
		Ui.pill(glow)
	end
	Ui.creatureIcon(inner, cfg.Icons, e.id, true, { Size = UDim2.fromOffset(metrics.icon, metrics.icon), Position = UDim2.new(0.5, 0, 0.5, -6), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 4 })
	-- name strip along the bottom
	local strip = Ui.frame({ Name = "NameStrip", BackgroundColor3 = Ui.rgb(C.ink), BackgroundTransparency = 0.25, Size = UDim2.new(1, 0, 0, metrics.strip), Position = UDim2.new(0, 0, 1, -metrics.strip), ZIndex = 5 }, inner)
	Ui.corner(strip, radius - 4)
	Kit.fit(strip, CreatureIcon.tileName(true, e.name, Copy.panels.indexUnknown), Kit.type("label"), C.white, Enum.TextXAlignment.Center, UDim2.new(1, -8, 1, 0), UDim2.fromOffset(4, 0)).ZIndex = 6
	-- count chip top-right, rarity pip top-left
	local count = Ui.frame({ Name = "Count", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -4, 0, 4), Size = UDim2.fromOffset(34, 18), BackgroundColor3 = Ui.rgb(C.sunk), ZIndex = 6 }, inner)
	Ui.pill(count)
	Ui.stroke(count, Theme.stroke.thin, C.ink)
	Kit.fit(count, Copy.render(Copy.panels.indexSeen, { count = e.count }), Kit.type("micro"), C.white, Enum.TextXAlignment.Center, UDim2.new(1, -4, 1, 0), UDim2.fromOffset(2, 0)).ZIndex = 7
	local pip = Ui.frame({ Name = "Pip", Position = UDim2.fromOffset(6, 7), Size = UDim2.fromOffset(10, 10), BackgroundColor3 = Ui.rgb(if rid == "Secret" then Theme.rarityText(rid) else e.colour), ZIndex = 6 }, inner)
	Ui.pill(pip)
	Ui.stroke(pip, 2, C.ink)
	if isNew then
		local nf = Ui.chip({ text = Copy.panels.indexNew, variant = "bad", width = 48, height = 20, pad = 5, size = 12 }, holder)
		nf.Position = UDim2.fromOffset(-4, -6)
		nf.ZIndex = 10
		if api.firstRender then
			Motion.pop(nf, { delay = 0.15 })
		end
	end
	if rank >= 5 and api.firstRender then
		Motion.shine(outer, { once = true })
	end
	return holder
end

------------------------------------------------------------------------ detail popover
-- Tap a cell: a card pops from it with the big icon, tier word, island, times caught, first-caught date and income.
-- An undiscovered creature shows its silhouette and a hint. A tap anywhere closes it. Lives in the host overlay.
local function closeDetail(api: any, backdrop: GuiObject, holder: GuiObject)
	if backdrop:GetAttribute("Closing") then
		return
	end
	backdrop:SetAttribute("Closing", true)
	Motion.tween(Motion.scaleOf(holder), 0.12, "exit", { Scale = 0.9 })
	Motion.tween(backdrop, 0.12, "exit", { BackgroundTransparency = 1 }):onDone(function()
		backdrop:Destroy()
	end)
	api.audio.play("uiClose", 0.4)
end

local function openDetail(api: any, e: PanelModels.IndexEntry)
	local overlay: Frame = api.overlay()
	api.clearOverlay()
	local cfg = api.config
	local isl = if e.island then cfg.IslandById[e.island] else nil
	local labels: PanelModels.DetailLabels = {
		island = Copy.panels.indexDetailIsland, caught = Copy.panels.indexDetailCaught, first = Copy.panels.indexDetailFirst,
		income = Copy.panels.indexDetailIncome, anyIsland = Copy.panels.indexDetailAnyIsland, hintIsland = Copy.panels.indexHintIsland,
		hintAny = Copy.panels.indexHintAny, unknown = Copy.panels.indexUnknown,
	}
	local d = PanelModels.indexDetail(e, if isl then isl.displayName else nil, labels, function(n: number): string
		return Format.rate(n) .. "/s"
	end, Copy.render)
	local rid = e.rarity
	local rdef = cfg.RarityById[rid]

	local backdrop = Ui.make("TextButton", {
		Name = "DetailBackdrop", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(C.scrim), BackgroundTransparency = 1,
		Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 1,
	}, overlay)
	Motion.tween(backdrop, 0.15, "standard", { BackgroundTransparency = 0.45 })

	local W = math.min(280, api.windowW - 32)
	local rowH = 24
	local rowsH = #d.rows * rowH
	local iconSize = if api.windowH < 330 then 96 else 120
	local H = math.min(api.windowH - 24, 28 + iconSize + (if d.found then rowsH + 16 else 64))
	local holder, face = Ui.surface({
		Name = "Detail", Size = UDim2.fromOffset(W, H), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		fill = "card", radius = Theme.radius.large, elevation = 3, stroke = Theme.stroke.heavy, ZIndex = 2,
	}, backdrop)
	-- a tap on the card closes too (the card must not let the tap fall through to the content below)
	local sink = Ui.make("TextButton", { Name = "Sink", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 20 }, face)
	sink.Activated:Connect(function()
		closeDetail(api, backdrop, holder)
	end)
	backdrop.Activated:Connect(function()
		closeDetail(api, backdrop, holder)
	end)

	-- icon tile with a rarity glow (or a dark well for an undiscovered creature)
	local tile = Ui.frame({
		Name = "Tile", Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(iconSize, iconSize),
		BackgroundColor3 = Ui.rgb(if d.found then C.sunk else C.sunkDeep), ZIndex = 3,
	}, face)
	Ui.corner(tile, Theme.radius.large)
	Ui.stroke(tile, Theme.stroke.normal, if d.found then C.ink else C.faint).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	if d.found then
		local glow = Ui.slice("cell_bg_radial", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1),
			ImageColor3 = Ui.rgb((Theme.rarity :: any)[rid].glow), ImageTransparency = 0.45, ZIndex = 3,
		}, tile)
		if not glow then
			local disc = Ui.frame({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.8, 0.8), BackgroundColor3 = Ui.rgb((Theme.rarity :: any)[rid].glow), BackgroundTransparency = 0.8, ZIndex = 3 }, tile)
			Ui.pill(disc)
		end
	end
	local ic = Ui.creatureIcon(tile, cfg.Icons, e.id, d.found, {
		Size = UDim2.fromScale(0.86, 0.86), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 4,
	})
	if ic and not d.found then
		ic.ImageTransparency = 0.2
	end

	-- tier word (rarity gradient) and name beside the icon
	local textX = 14 + iconSize + 12
	local textW = W - textX - 12
	if d.found then
		local tier = Ui.text({
			text = if rdef then rdef.displayName else rid, size = Kit.type("heading"), font = "display", colour = C.white, fit = true,
			align = Enum.TextXAlignment.Left, Size = UDim2.fromOffset(textW, 30), Position = UDim2.fromOffset(textX, 18), ZIndex = 6,
		}, face)
		Ui.textGradient(tier, "rarity:" .. rid)
	end
	Kit.fit(face, d.title, Kit.type("title"), C.white, Enum.TextXAlignment.Left, UDim2.fromOffset(textW, 34), UDim2.fromOffset(textX, if d.found then 52 else 18)).ZIndex = 6
	if d.hint then
		local hint = Ui.text({
			text = d.hint, size = Kit.type("body"), colour = C.muted, outline = false, wrapped = true, align = Enum.TextXAlignment.Left,
			alignY = Enum.TextYAlignment.Top, Size = UDim2.fromOffset(textW, iconSize - 36), Position = UDim2.fromOffset(textX, 56), ZIndex = 6,
		}, face)
		hint.TextTruncate = Enum.TextTruncate.AtEnd
	end
	-- label / value rows
	for i, row in d.rows do
		local y = 14 + iconSize + 10 + (i - 1) * rowH
		Kit.fit(face, row.label, Kit.type("body"), C.muted, Enum.TextXAlignment.Left, UDim2.fromOffset(math.floor(W * 0.42), rowH), UDim2.fromOffset(16, y)).ZIndex = 6
		Kit.fit(face, row.value, Kit.type("body"), C.white, Enum.TextXAlignment.Right, UDim2.fromOffset(math.floor(W * 0.5) - 8, rowH), UDim2.fromOffset(W - 16 - (math.floor(W * 0.5) - 8), y)).ZIndex = 6
	end
	Motion.pop(holder, { peak = 1.06 })
end

local function cell(grid: Instance, api: any, e: PanelModels.IndexEntry, i: number, metrics: any, isNew: boolean, rank: number): GuiObject
	local holder = buildCell(grid, api, e, i, metrics, isNew, rank)
	-- the whole cell is the hit area (cells are 92 to 104 px, well above the touch minimum)
	local hit = Ui.make("TextButton", { Name = "Hit", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 12 }, holder)
	hit.Activated:Connect(function()
		api.audio.play("uiClick", 0.5)
		openDetail(api, e)
	end)
	return holder
end

return {
	title = Copy.panels.indexTitle,
	accent = "button",
	icon = "index",
	watch = { "index", "indexRewards", "chests", "indexMilestone", "highestStage" },
	tabs = function(api: any): { string }
		local tabs = PanelModels.indexTabs(groupsFor(api), Copy.panels.indexTabRares)
		local out = {}
		for _, t in tabs do
			table.insert(out, t.label)
		end
		return out
	end,
	onClose = function(api: any)
		PanelModels.markSeen(seen, groupsFor(api))
	end,
	render = function(content: Instance, api: any, _args: any)
		local groups = groupsFor(api)
		local g = groups[math.clamp(api.tab or 1, 1, #groups)]
		local items: { GuiObject } = {}
		table.insert(items, setCard(content, api, g, 1))
		local chests = chestCard(content, api, g, 2)
		if chests then
			table.insert(items, chests)
		end
		table.insert(items, milestoneCard(content, api, 3))
		local metrics = PanelModels.indexCell(api.form)
		local grid = Ui.make("Frame", { Name = "Grid", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4 }, content)
		Ui.make("UIGridLayout", {
			CellSize = UDim2.fromOffset(metrics.w, metrics.h), CellPadding = UDim2.fromOffset(metrics.pad, metrics.pad),
			SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		}, grid)
		local fresh = PanelModels.newlyFound(seen, g, loadedAt)
		for i, e in g.entries do
			table.insert(items, cell(grid, api, e, i, metrics, fresh[e.id] == true, (api.config.RarityById[e.rarity] or { rank = 1 }).rank))
		end
		Kit.enter(items, api)
	end,
}
