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
local T7 = require(script.Parent.Parent.Theme7)
local PetCard = require(script.Parent.Parent.PetsUi.PetCard)
local Silhouette = require(script.Parent.Parent.Silhouette)
local Icons7: any = (require(script.Parent.Parent.Blocks7) :: any).Icons7 -- QA ui7 m4: an icon per island tab
local seen: { [string]: boolean } = {} -- ids the player has looked at this session
local loadedAt = os.time() - 5

local function groupsFor(api: any): { PanelModels.IndexGroup }
	return PanelModels.index(api.state(), api.config.Creatures, api.config.Islands, api.config.RarityById)
end

local function island(api: any, id: string): any
	return api.config.IslandById[id]
end

-- Set completion: a striped bar in the island's own colours (Theme7.island through the "island:<Id>" variant).
local function paletteBar(parent: Instance, ratio: number, islandId: string, size: UDim2, pos: UDim2): Frame
	local bar = Ui.progress(parent, { ratio = ratio, variant = if T7.island[islandId] then "island:" .. islandId else "blue", height = size.Y.Offset, stripes = ratio < 1 })
	bar.frame.Name = "SetBar"
	bar.frame.Size = size
	bar.frame.Position = pos
	bar.frame.ZIndex = 5
	return bar.frame
end

local function lockLabel(parent: Instance, text: string, size: UDim2, pos: UDim2, minTouch: number)
	local tag = Ui.make("Frame", { Name = "LockedLabel", BackgroundTransparency = 1, Size = size, Position = pos }, parent)
	local ic = Ui.icon("lock", 22, T7.colours.inkFaint, tag)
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
	local barH = T7.pick(T7.component.progress.height, api.form)
	paletteBar(card, prog.ratio, g.id, UDim2.fromOffset(leftW, barH), UDim2.fromOffset(14, cardH - barH - 12))

	if prog.state == "none" then
		return Kit.holder(card)
	end
	local pill = Ui.chip({ text = Copy.render(Copy.panels.indexBoostEach, { percent = Format.percent(each) }), variant = "green", width = rightW, height = 24 }, card)
	pill.Position = UDim2.fromOffset(rx, 6)
	local by = 34
	if prog.state == "locked" then
		lockLabel(card, Copy.render(Copy.panels.indexFindAll, { n = prog.needed }), UDim2.fromOffset(rightW, api.minTouch), UDim2.fromOffset(rx, by), api.minTouch)
	elseif prog.state == "claimed" then
		local chip = Ui.chip({ text = Copy.panels.indexClaimed, icon = "check", variant = "green", width = rightW, height = 36 }, card)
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
			local chip = Ui.chip({ text = Copy.panels.indexClaimed, icon = "check", variant = "green", width = rightW, height = 36 }, card)
			chip.Position = UDim2.fromOffset(rx, by + math.floor((api.minTouch - 36) / 2))
			Motion.pop(chip)
			Motion.confetti(at, 30, { p1 or 0xFFC93C, p2 or 0xFFFFFF, 0xFFFFFF, C.coin }, {})
			Motion.floatText(at, Copy.render(Copy.panels.indexBoostEach, { percent = Format.percent(each) }), C.good, {})
			api.toasts.show("IndexRewardClaimed")
		end, { variant = "gold", width = rightW, height = api.minTouch, size = Kit.type("label"), Position = UDim2.fromOffset(rx, by), breathe = true, shine = true })
	end
	return Kit.holder(card)
end

-- The rewards card: one row of Paintbox reward chips (PanelModels.rewardChips). The island's chests come first,
-- then the Index milestones (the last one reached and the next few). A milestone is granted automatically on the
-- tame that reaches it, so its claim state is a green tick or a count toward it, never a button.
type RewardChip = { icon: string, label: string, have: number, need: number, done: boolean }

local function rewardChip(parent: Instance, api: any, r: { x: number, y: number, w: number, h: number }, c: RewardChip)
	local _, face = Ui.surface({
		Name = "RewardChip", Position = UDim2.fromOffset(r.x, r.y), Size = UDim2.fromOffset(r.w, r.h - T7.edge.chip),
		fill = "well", radius = T7.radius.button, elevation = 1, edge = T7.edge.chip, stroke = T7.outline.thin, ZIndex = 5,
	}, parent)
	local iconSize = math.min(32, r.h - 20)
	local ic = Ui.icon(c.icon, iconSize, nil, face)
	ic.AnchorPoint = Vector2.new(0, 0.5)
	ic.Position = UDim2.new(0, 8, 0.5, 0)
	ic.ZIndex = 6
	local x = 8 + iconSize + 8
	local tw = r.w - x - 8
	Kit.fit(face, c.label, Kit.type("label"), T7.colours.ink, Enum.TextXAlignment.Left, UDim2.fromOffset(tw, 18), UDim2.fromOffset(x, 5)).ZIndex = 6
	local stateW = if c.done then 20 else 44
	local bar = Ui.progress(face, { ratio = if c.need > 0 then math.clamp(c.have / c.need, 0, 1) else 0, variant = if c.done then "green" else "gold", height = 10, stroke = 0 })
	bar.frame.Position = UDim2.fromOffset(x, r.h - T7.edge.chip - 20)
	bar.frame.Size = UDim2.fromOffset(math.max(20, tw - stateW - 6), 10)
	bar.frame.ZIndex = 6
	if c.done then
		local tick = Ui.icon("check", 18, nil, face)
		tick.Name = "Done"
		tick.AnchorPoint = Vector2.new(1, 0.5)
		tick.Position = UDim2.new(1, -8, 0, r.h - T7.edge.chip - 15)
		tick.ZIndex = 7
	else
		Kit.fit(face, Copy.render(Copy.panels.indexChipCount, { have = math.min(c.have, c.need), need = c.need }), Kit.type("micro"), T7.colours.inkSoft,
			Enum.TextXAlignment.Right, UDim2.fromOffset(stateW, 14), UDim2.fromOffset(r.w - 8 - stateW, r.h - T7.edge.chip - 22)).ZIndex = 6
	end
end

local function rewardsCard(content: Instance, api: any, g: PanelModels.IndexGroup, order: number): GuiObject
	local chips: { RewardChip } = {}
	local counts = RewardAdapter.chestCounts()[g.id]
	if counts then
		local _, nextCoins = RewardAdapter.nextChest(g.id)
		local done = counts.total > 0 and counts.opened >= counts.total
		table.insert(chips, {
			icon = PanelModels.rewardIcon("Chest"), have = counts.opened, need = counts.total, done = done,
			label = if done then Copy.panels.indexChestsAll elseif nextCoins > 0 then Copy.render(Copy.panels.indexChestChipNext, { coins = Format.coins(nextCoins) }) else Copy.panels.indexChestChip,
		})
	end
	local list = RewardAdapter.milestoneWindow(if counts then 3 else 4)
	for _, m in list or {} do
		table.insert(chips, { icon = PanelModels.rewardIcon(m.kind), label = m.label or m.id, have = m.have, need = m.need, done = m.done })
	end
	local W = api.contentW
	local rects, rowsH = PanelModels.rewardChips(W - 28, #chips, api.form)
	local card = Kit.card(content, 40 + math.max(rowsH, 24) + 12, nil, order)
	Kit.fit(card, Copy.panels.indexRewardsTitle, Kit.type("body"), T7.colours.ink, Enum.TextXAlignment.Left, UDim2.fromOffset(W - 28, 22), UDim2.fromOffset(14, 8)).ZIndex = 5
	if #chips == 0 then
		Kit.fit(card, Copy.panels.indexMilestonesSoon, Kit.type("micro"), T7.colours.inkSoft, Enum.TextXAlignment.Left, UDim2.fromOffset(W - 28, 24), UDim2.fromOffset(14, 36)).ZIndex = 5
		return Kit.holder(card)
	end
	local row = Ui.make("Frame", { Name = "Chips", BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 38), Size = UDim2.fromOffset(W - 28, rowsH), ZIndex = 5 }, card)
	for i, c in chips do
		rewardChip(row, api, rects[i], c)
	end
	local status = RewardAdapter.indexStatus()
	if status and status.nextAt == nil then
		Kit.fit(card, Copy.panels.indexMilestoneAll, Kit.type("micro"), T7.accent.green.onLight, Enum.TextXAlignment.Right, UDim2.fromOffset(W - 140, 22), UDim2.fromOffset(126, 8)).ZIndex = 5
	end
	return Kit.holder(card)
end

-- A species as the shared rarity block (PetCard.block); an undiscovered one is the grey lock tile with "?".
local function buildCell(grid: Instance, api: any, e: PanelModels.IndexEntry, i: number, _metrics: any, isNew: boolean, rank: number): GuiObject
	local holder = Ui.make("Frame", { Name = "Cell", BackgroundTransparency = 1, LayoutOrder = i }, grid)
	local b = PetCard.block(holder, api, {
		creatureId = e.id, rarity = e.rarity, name = CreatureIcon.tileName(e.found, e.name, Copy.panels.indexUnknown), found = e.found,
		corner = if e.found then Copy.render(Copy.panels.indexSeen, { count = e.count }) else nil, isNew = isNew, z = 2,
	})
	if e.found and rank >= 5 and api.firstRender then
		Motion.shine(b.face, { once = true })
	end
	if not e.found then
		-- the real creature as a dark silhouette on the grey lock tile, not a "?" (QA ui7 N23: locked is a promise)
		local def = api.config.CreatureById[e.id]
		local sil = Silhouette.draw(b.face, api.config.Icons, def, {
			Size = UDim2.fromScale(0.82, 0.72), Position = UDim2.fromScale(0.5, 0.06), AnchorPoint = Vector2.new(0.5, 0), ZIndex = 5,
		})
		local q = b.face:FindFirstChild("Unknown")
		if sil and q and q:IsA("GuiObject") then
			q.Visible = false
		end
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
		Name = "DetailBackdrop", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(T7.colours.scrim), BackgroundTransparency = 1,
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
		fill = "card", radius = T7.component.card.radius, elevation = 3, edge = T7.edge.card, stroke = T7.outline.thick, gloss = false, ZIndex = 2,
	}, backdrop)
	-- a tap on the card closes too (the card must not let the tap fall through to the content below)
	local sink = Ui.make("TextButton", { Name = "Sink", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 20 }, face)
	sink.Activated:Connect(function()
		closeDetail(api, backdrop, holder)
	end)
	backdrop.Activated:Connect(function()
		closeDetail(api, backdrop, holder)
	end)

	-- the creature as the shared rarity block (the grey lock tile with "?" while undiscovered)
	local tile = Ui.make("Frame", { Name = "Tile", BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(iconSize, iconSize), ZIndex = 3 }, face)
	PetCard.block(tile, api, { creatureId = e.id, rarity = rid, name = "", found = d.found, z = 3 })

	-- tier word (rarity gradient) and name beside the icon
	local textX = 14 + iconSize + 12
	local textW = W - textX - 12
	if d.found then
		-- the tier as a rarity chip: a rarity gradient as text does not read on a white card
		local tierName: string = if rdef then rdef.displayName else rid
		local tier = Ui.chip({
			Name = "Tier", text = tierName, variant = "rarity:" .. rid, width = math.min(textW, math.max(84, #tierName * 11 + 24)),
			height = T7.pick(T7.component.chip.height, api.form), Position = UDim2.fromOffset(textX, 18), ZIndex = 6,
		}, face)
		tier.Name = "Tier"
	end
	Kit.fit(face, d.title, Kit.type("title"), C.white, Enum.TextXAlignment.Left, UDim2.fromOffset(textW, 34), UDim2.fromOffset(textX, if d.found then 52 else 18)).ZIndex = 6
	if d.hint then
		local hint = Ui.text({
			text = d.hint, size = Kit.type("body"), colour = T7.colours.inkSoft, wrapped = true, align = Enum.TextXAlignment.Left,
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
	feature = "index",
	accent = "blue",
	icon = "index",
	watch = { "index", "indexRewards", "chests", "indexMilestone", "highestStage" },
	-- island tabs wear their island's colours; the rares tab is gold
	tabs = function(api: any): { any }
		local tabs = PanelModels.indexTabs(groupsFor(api), Copy.panels.indexTabRares)
		local out: { any } = {}
		for _, t in tabs do
			table.insert(out, { label = t.label, icon = if t.id == "Special" then "star" else Icons7.key("island", t.id, "island"), accent = if T7.island[t.id] then "island:" .. t.id else "gold" })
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
		-- Owner's Studio capture: the creature grid, which is what the panel is for, sat below three cards with only
		-- its top edge showing. The grid is first now (two full rows on a PC), then the island's progress card, then
		-- the rewards row.
		-- Rares (QA ui7 round 3, m7): that tab has no island progress to show and a long grid, so its rewards row sat
		-- below the fold. There the rewards row leads and the grid follows.
		local rares = g.id == "Special"
		table.insert(items, setCard(content, api, g, if rares then 3 else 2))
		table.insert(items, rewardsCard(content, api, g, if rares then 1 else 3))
		local metrics = table.clone(PanelModels.indexCell(api.form))
		metrics.w = PanelModels.indexGrid(api.contentW - 4, api.form).cellW -- left-aligned and filling the row
		local grid = Ui.make("Frame", { Name = "Grid", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = if rares then 2 else 1 }, content)
		Ui.make("UIGridLayout", {
			CellSize = UDim2.fromOffset(metrics.w, metrics.h), CellPadding = UDim2.fromOffset(metrics.pad, metrics.pad),
			SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Left,
		}, grid)
		local fresh = PanelModels.newlyFound(seen, g, loadedAt)
		for i, e in g.entries do
			table.insert(items, cell(grid, api, e, i, metrics, fresh[e.id] == true, (api.config.RarityById[e.rarity] or { rank = 1 }).rank))
		end
		Kit.enter(items, api)
	end,
}
