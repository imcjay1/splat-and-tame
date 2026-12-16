--!strict
-- A pod's drop table (pass 9), opened from the Odds button on a pod card: every rarity it can give with its chance,
-- the species of each (silhouettes for the ones not found yet), the best pet you can get, and Open 1, Open 3 and
-- Open all (Epic and better shown one by one), plus the Auto open switch. Drawn in the panel overlay, Paintbox
-- style; geometry is HatchModel.oddsLayout (pure, Lune-tested). The server rolls every pod; this only shows odds
-- it sent (EggShopState slot "odds").

local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Blocks7 = require(script.Parent.Blocks7)
local ClientEvents = require(script.Parent.ClientEvents)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local HatchCopy = require(script.Parent.HatchCopy)
local HatchModel = require(script.Parent.HatchModel)
local Motion = require(script.Parent.Motion)
local PadNavModel = require(script.Parent.PadNavModel)
local Silhouette = require(script.Parent.Silhouette)
local Theme7 = require(script.Parent.Theme7)
local TierWord = require(script.Parent.TierWord)
local Ui = require(script.Parent.UiKit)

local DropTable = {}

local T = Theme7
local Config = Deps.Config
local ICONS = 4 -- species per row; the rest are "+n"

local function rankOf(rarity: string): number
	local r = Config.RarityById[rarity]
	return if r then r.rank else 1
end

local function at(r: HatchModel.Rect): (UDim2, UDim2)
	return UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
end

-- One species: its own picture once found, else the black silhouette (the promise), on a small paper tile.
local function speciesTile(parent: Instance, id: string, found: boolean, size: number, x: number, y: number, z: number)
	local tile = Instance.new("Frame")
	tile.Name = "Species_" .. id
	tile.BackgroundColor3 = Ui.rgb(T.colours.paperWell)
	tile.BorderSizePixel = 0
	tile.Position = UDim2.fromOffset(x, y)
	tile.Size = UDim2.fromOffset(size, size)
	tile.ZIndex = z
	tile.Parent = parent
	Ui.corner(tile, 8)
	Ui.stroke(tile, T.outline.thin, T.colours.inkSoft)
	local def = Config.CreatureById[id]
	local art = Silhouette.draw(tile, Config.Icons, def, { Size = UDim2.fromScale(0.86, 0.86), Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = z + 1, lit = found })
	if not art then
		Blocks7.text(tile, { text = "?", token = "label", Size = UDim2.fromScale(1, 1), ZIndex = z + 1, colour = T.colours.inkSoft })
	end
end

-- row: a PanelModels pod row (merged; slot is the slot the server buys from first). buy(count, mode) and
-- autoOpen() are PodBuy's.
function DropTable.open(api: any, row: any, buy: (number, string) -> (), autoOpen: () -> (), nestIt: (() -> ())?)
	local overlay: Frame = api.overlay()
	api.clearOverlay()
	local form = api.form
	local state = api.state()
	local shop = api.eggShop()
	local slot = (shop.slots or {})[row.slot] or {}
	local index = state.index or {}
	local drop = HatchModel.dropRows(slot.odds, rankOf, function(id: string): boolean
		return index[id] ~= nil
	end, function(id: string): string
		local def = Config.CreatureById[id]
		return if def then def.displayName else id
	end, ICONS)
	Deps.Net.send("ClientEvent", "PodOddsOpened", ClientEvents.podOddsOpened(drop.bestRank, row.eggId or ""))
	local sz: HatchModel.Sizes = {
		heading = T.type("heading", form), label = T.type("label", form), chip = T.pick(T.component.chip.height, form),
		button = T.pick(T.component.button.height.medium, form), touch = api.minTouch,
	}
	local L = HatchModel.oddsLayout(api.windowW, api.windowH, sz)
	local dim = Instance.new("TextButton")
	dim.Name = "OddsDim"
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.BorderSizePixel = 0
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Ui.rgb(T.colours.scrim)
	dim.BackgroundTransparency = 0.45
	dim.ZIndex = 20
	dim.Parent = overlay
	local function close()
		api.clearOverlay()
	end
	dim.Activated:Connect(close)
	local cp, cs = at(L.card)
	local _, card = Blocks7.block(dim, { ramp = "paper", radius = T.radius.card, outline = T.outline.thick, edge = T.edge.card, bevel = false,
		className = "TextButton", Size = UDim2.fromOffset(L.card.w, L.card.h + T.edge.card), Position = cp, ZIndex = 22, Name = "Odds" })
	local _ = cs
	local z = 24
	local tp, ts = at(L.title)
	Blocks7.text(card, { text = HatchCopy.render(HatchCopy.oddsTitle, { pod = row.name }), token = "heading", form = form, align = Enum.TextXAlignment.Left,
		Size = ts, Position = tp, ZIndex = z, fit = true })
	-- Auto open: a real switch with its name; the name is part of the hit area so the target is big enough
	local ap, as = at(L.autoLabel)
	Blocks7.text(card, { text = HatchCopy.autoOpen, token = "label", form = form, align = Enum.TextXAlignment.Right, Size = as, Position = ap, ZIndex = z, fit = true })
	local canBuy = (row.canAfford == true) and not row.soldOut
	local tog = Ui.toggle(card, { on = false, onChange = function(on: boolean)
		if on then
			close()
			autoOpen()
		end
	end })
	tog.frame.Position = UDim2.fromOffset(L.auto.x, L.auto.y)
	tog.frame.ZIndex = z + 2
	local autoHit = Ui.make("TextButton", { Name = "AutoHit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = z + 3,
		Position = UDim2.fromOffset(L.autoLabel.x, math.min(L.auto.y, L.close.y)), Size = UDim2.fromOffset(L.auto.x + L.auto.w - L.autoLabel.x, math.max(L.auto.h, sz.touch)) }, card)
	autoHit.Activated:Connect(function()
		if not canBuy then
			api.toasts.showCode(if row.soldOut then "OutOfStock" else "NotEnoughCoins")
			return
		end
		tog.set(true, true)
		api.audio.play("uiClick", 0.6)
		task.delay(0.18, function()
			close()
			autoOpen()
		end)
	end)
	-- R9: "Nest it" opens the tier chooser (Quick, Nap, Overnight)
	if nestIt then
		local np, ns = at(L.nest)
		Blocks7.button(card, { variant = if canBuy then "secondary" else "locked", text = HatchCopy.nest.nestIt, icon = "clock", token = "label", form = form,
			Size = ns, Position = np, ZIndex = z, audio = api.audio, Name = "NestIt",
			onClick = function()
				nestIt()
			end,
			onRefused = function()
				api.toasts.showCode(if row.soldOut then "OutOfStock" else "NotEnoughCoins")
			end })
	end
	local _, closeBtn = Blocks7.button(card, { variant = "quiet", text = "", icon = "close", form = form, Size = UDim2.fromOffset(L.close.w, L.close.h),
		Position = UDim2.fromOffset(L.close.x, L.close.y), ZIndex = z, audio = api.audio, onClick = close, Name = "Close" })

	-- the rarity rows (scroll when there are more than fit)
	local lp, ls = at(L.list)
	local well = Blocks7.well(card, { Size = ls, Position = lp, ZIndex = z, Name = "Rows" })
	-- a kit scroll area inside the well (rows sit 8 px in; it grows only down the scroll)
	local scroll = Ui.scrollArea({ Name = "List", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
		ScrollBarThickness = 6, ScrollBarImageColor3 = Ui.rgb(T.colours.inkFaint), ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = z + 1 }, well, { x = 0, y = 0 })
	local rowH = L.rowH
	local inner = L.list.w - 16
	local chipW = math.min(120, math.floor(inner * 0.32))
	local oddsW = math.min(96, math.floor(inner * 0.24))
	local icon = math.min(rowH - 12, 36)
	for i, dr in drop.rows do
		local y = 8 + (i - 1) * (rowH + 8)
		TierWord.build(scroll, { Name = "Rarity_" .. dr.rarity, Size = UDim2.fromOffset(chipW, sz.chip), Position = UDim2.fromOffset(8, y + (rowH - sz.chip) / 2),
			ZIndex = z + 2, size = T.type("label", form), text = string.upper((Config.RarityById[dr.rarity] or { displayName = dr.rarity }).displayName), rarity = dr.rarity })
		Blocks7.text(scroll, { text = dr.text, token = "value", form = form, align = Enum.TextXAlignment.Left, Size = UDim2.fromOffset(oddsW, rowH),
			Position = UDim2.fromOffset(8 + chipW + 14, y), ZIndex = z + 2, fit = true })
		local x = 8 + chipW + 14 + oddsW + 10
		for _, sp in dr.species do
			if x + icon > inner then
				break
			end
			speciesTile(scroll, sp.id, sp.found, icon, x, y + (rowH - icon) / 2, z + 2)
			x += icon + 10
		end
		if dr.more > 0 and x + 30 <= inner + 8 then
			Blocks7.text(scroll, { text = HatchCopy.render(HatchCopy.more, { n = dr.more }), token = "label", form = form, colour = T.colours.inkSoft,
				Size = UDim2.fromOffset(34, rowH), Position = UDim2.fromOffset(x, y), ZIndex = z + 2, fit = true })
		end
	end
	Ui.setCanvasHeight(scroll, 8 + #drop.rows * (rowH + 8))

	-- the best pet you can get: highlighted in its rarity's colours
	if drop.best then
		local b = drop.best
		local brow = (T.rarity :: any)[b.rarity] or T.rarity.Common
		local bp, bs = at(L.best)
		local bh, bface = Blocks7.block(card, { ramp = "paper", radius = T.radius.card, outline = T.outline.normal, edge = 0, bevel = false,
			Size = bs, Position = bp, ZIndex = z, Name = "Best" })
		local st = bh:FindFirstChildWhichIsA("UIStroke", true)
		if st then
			st.Color = Ui.rgb(brow.edge)
		end
		local function local_(r: HatchModel.Rect): (UDim2, UDim2)
			return UDim2.fromOffset(r.x - L.best.x, r.y - L.best.y), UDim2.fromOffset(r.w, r.h)
		end
		local p1, s1 = local_(L.bestLabel)
		Blocks7.text(bface, { text = HatchCopy.best, token = "label", form = form, colour = T.colours.inkSoft, align = if L.compact then Enum.TextXAlignment.Left else nil,
			Size = s1, Position = p1, ZIndex = z + 2, fit = true })
		local p2, s2 = local_(L.bestIcon)
		local holder = Ui.make("Frame", { Name = "BestArt", BackgroundTransparency = 1, Position = p2, Size = s2, ZIndex = z + 2 }, bface)
		if not Motion.isReduced() and Motion.effects().loops then
			Motion.rays(holder, brow.glow)
		end
		Silhouette.draw(holder, Config.Icons, Config.CreatureById[b.id], { Size = UDim2.fromScale(1, 1), ZIndex = z + 3, lit = b.found })
		local p3, s3 = local_(L.bestName)
		Blocks7.text(bface, { text = if b.found then b.name else HatchCopy.unknownName, token = "heading", form = form,
			align = if L.compact then Enum.TextXAlignment.Left else nil, Size = s3, Position = p3, ZIndex = z + 2, fit = true })
		local p4, s4 = local_(L.bestChip)
		TierWord.build(bface, { Name = "BestRarity", Size = s4, Position = p4, ZIndex = z + 2, size = T.type("label", form),
			text = string.upper(b.rarity) .. "  " .. HatchModel.oddsText(b.chance), rarity = b.rarity })
	end

	-- open buttons: green when the player can pay, grey otherwise (a grey tap says why)
	local cfg = Config.Eggs.Hatch or { multiCount = 3, maxPerBuy = 10 }
	local can = HatchModel.affordable(shop.slots or {}, row.eggId, api.coins(), cfg.maxPerBuy)
	local function openBtn(r: HatchModel.Rect, text: string, need: number, count: number, mode: string, name: string)
		local ok = can >= need
		Blocks7.button(card, { variant = if ok then "coin" else "locked", text = text, token = "label", form = form, Size = UDim2.fromOffset(r.w, r.h),
			Position = UDim2.fromOffset(r.x, r.y), ZIndex = z, audio = api.audio, Name = name,
			onClick = function()
				close()
				buy(count, mode)
			end,
			onRefused = function()
				api.toasts.showCode(if row.soldOut or (row.stock or 0) < need then "OutOfStock" else "NotEnoughCoins")
			end })
	end
	openBtn(L.one, HatchCopy.openOne, 1, 1, "one", "OpenOne")
	openBtn(L.three, HatchCopy.openThree, cfg.multiCount, cfg.multiCount, "three", "OpenThree")
	openBtn(L.all, if can > 1 then HatchCopy.render(HatchCopy.openAllCount, { n = can }) else HatchCopy.openAll, 2, math.max(1, can), "all", "OpenAll")
	local hp, hs = at(L.hint)
	local price = Format.coins(row.price or 0)
	Blocks7.text(card, { text = if L.compact then HatchCopy.render(HatchCopy.eachPriceShort, { price = price })
		else HatchCopy.render(HatchCopy.eachPrice, { price = price, stock = row.stock or 0 }), token = "label", form = form, colour = T.colours.inkSoft,
		Size = hs, Position = hp, ZIndex = z, fit = true })
	if L.hint2 then
		local h2p, h2s = at(L.hint2)
		Blocks7.text(card, { text = HatchCopy.allHint, token = "label", form = form, colour = T.colours.inkSoft, Size = h2s, Position = h2p, ZIndex = z, fit = true })
	end
	Motion.pop(card, { peak = 1.03 })
	if PadNavModel.isGamepad(UserInputService:GetLastInputType().Name) then
		GuiService.SelectedObject = closeBtn
	end
end

return DropTable
