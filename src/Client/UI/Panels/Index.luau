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
	local leftW = W - rightW - 28

	Kit.fit(card, g.name, Kit.type("heading"), C.white, Enum.TextXAlignment.Left, UDim2.fromOffset(leftW, 28), UDim2.fromOffset(14, 8))
	local found = Copy.render(Copy.panels.indexSetFound, { found = prog.found, total = prog.total })
	Kit.fit(card, found, Kit.type("body"), C.muted, Enum.TextXAlignment.Left, UDim2.fromOffset(leftW, 22), UDim2.fromOffset(14, 38))
	paletteBar(card, prog.ratio, p1, p2, UDim2.fromOffset(leftW, 14), UDim2.fromOffset(14, cardH - 14 - 14))

	if prog.state == "none" then
		return Kit.holder(card)
	end
	local rx = W - rightW - 12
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

local function cell(grid: Instance, api: any, e: PanelModels.IndexEntry, i: number, metrics: any, isNew: boolean, rank: number): GuiObject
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
		local nf = Ui.chip({ text = Copy.panels.indexNew, variant = "bad", width = 40, height = 18 }, holder)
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

return {
	title = Copy.panels.indexTitle,
	accent = "button",
	icon = "index",
	watch = { "index", "indexRewards" },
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
		local metrics = PanelModels.indexCell(api.form)
		local grid = Ui.make("Frame", { Name = "Grid", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 }, content)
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
