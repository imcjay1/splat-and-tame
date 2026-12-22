--!strict
-- The Store tab (docs/robux12.md B, C): one big card, then Animals, Boosts and Yours for good. A tap on a card's
-- picture opens its page (ItemPage); its gold button has the live price and buys, or opens the page when the item is
-- random so the odds are always seen first. PC, tablet and upright phones scroll down; a phone on its side scrolls
-- across. Which cards exist, their state and their order: Logic/StoreView. Geometry: StoreModel.
--   StorePage.render(body, api, args)   args: { item?, variant?, source? } opens that item's page

local UI = script.Parent.Parent
local Blocks7 = require(UI.Blocks7)
local Kit7 = require(UI.Kit7)
local Motion = require(UI.Motion)
local Theme7 = require(UI.Theme7)
local Ui = require(UI.UiKit) :: any
local ItemPage = require(script.Parent.ItemPage)
local Prices = require(script.Parent.Prices)
local StoreCopy = require(script.Parent.StoreCopy)
local StoreModel = require(script.Parent.StoreModel)
local StoreParts = require(script.Parent.StoreParts)
local StoreState = require(script.Parent.StoreState)
local Thanks = require(script.Parent.Thanks)

local StorePage = {}

local T = Theme7
local page: { id: string, variant: string?, source: string }? = nil -- the item page that is open
local result: { productId: string, data: any, saved: boolean }? = nil -- a purchase to show instead of the shelf
local lastArgs: any = nil
local scroll = 0
local seen: { [string]: boolean } = {} -- logged once per opening of the store
local current: any = nil

local function redraw()
	if current ~= nil then
		current.refresh()
	end
end

local function openPage(id: string, variant: string?, source: string)
	page = { id = id, variant = variant, source = source }
	StoreState.log("StoreItemOpened", id, source)
	redraw()
end

function StorePage.closePage()
	page = nil
	redraw()
end

------------------------------------------------------------------------ cards
local function card(parent: Instance, api: any, row: any, it: StoreModel.Item, btnH: number, order: number)
	local words = StoreState.words(row.id, row.variant)
	local l = StoreModel.card(it.w, it.h, btnH)
	local C = T.component.shopCard
	local holder, face = Blocks7.block(parent, { radius = C.radius, outline = C.outline, edge = C.edge, bevel = false, Name = "Card_" .. row.id .. (row.variant or ""),
		Size = UDim2.fromOffset(it.w, it.h), Position = UDim2.fromOffset(it.x, it.y), ZIndex = 3 })
	StoreParts.picture(face, row.id, { Size = UDim2.new(1, 0, 0, l.artH), ZIndex = 3 }, l.artSize, false)
	Blocks7.text(face, { text = words.name, token = "heading", form = api.form, Size = UDim2.new(1, -16, 0, l.nameH), Position = UDim2.fromOffset(8, l.nameY), ZIndex = 6, fit = true })
	if l.lineH > 0 then
		Blocks7.text(face, { text = words.short, token = "body", form = api.form, colour = T.colours.inkSoft, Size = UDim2.new(1, -16, 0, l.lineH),
			Position = UDim2.fromOffset(8, l.lineY), ZIndex = 6, fit = true })
	end
	local function details()
		openPage(row.id, row.variant, "card")
	end
	StoreParts.hit(face, api, UDim2.new(1, 0, 0, l.btnY - 4), 7, details)
	StoreParts.badge(holder, api, row, UDim2.fromOffset(6, 6), 9)
	StoreParts.control(face, api, row, { Size = UDim2.new(1, -24, 0, btnH), Position = UDim2.fromOffset(12, l.btnY), ZIndex = 8 }, "card", details)
	if not seen[row.id] then
		seen[row.id] = true
		StoreState.log("StoreItemSeen", row.id, "shelf", order)
	end
	return holder
end

local function hero(parent: Instance, api: any, id: string, it: StoreModel.Item, btnH: number)
	local words = StoreState.words(id)
	local row = { id = id, state = StoreState.stateOf(id) }
	local C = T.component.shopCard
	local holder, face = Blocks7.block(parent, { radius = C.radius, outline = C.outline, edge = C.edge, bevel = false, Name = "Hero_" .. id,
		Size = UDim2.fromOffset(it.w, it.h), Position = UDim2.fromOffset(it.x, it.y), ZIndex = 3 })
	local artW = math.floor(math.min(it.w * 0.46, it.h * 1.25))
	StoreParts.picture(face, id, { Size = UDim2.new(0, artW, 1, 0), ZIndex = 3 }, math.floor(math.min(artW, it.h) * 0.8), true)
	local x, w = artW + 14, it.w - artW - 28
	Blocks7.text(face, { text = words.name, token = "title", form = api.form, align = Enum.TextXAlignment.Left, Size = UDim2.fromOffset(w, 34), Position = UDim2.fromOffset(x, 12), ZIndex = 6, fit = true })
	local bodyH = it.h - 34 - 12 - btnH - 34
	Blocks7.text(face, { text = words.lines[1] or words.short, token = "body", form = api.form, colour = T.colours.inkSoft, align = Enum.TextXAlignment.Left, yAlign = Enum.TextYAlignment.Top,
		wrap = true, fit = true, Size = UDim2.fromOffset(w, math.max(20, bodyH)), Position = UDim2.fromOffset(x, 50), ZIndex = 6 })
	local function details()
		openPage(id, nil, "hero")
	end
	StoreParts.hit(face, api, UDim2.new(1, 0, 1, -(btnH + 20)), 7, details)
	StoreParts.badge(holder, api, row, UDim2.fromOffset(8, 8), 9)
	StoreParts.control(face, api, row, { Size = UDim2.fromOffset(math.min(w, 220), btnH), Position = UDim2.new(0, x, 1, -14), AnchorPoint = Vector2.new(0, 1), ZIndex = 8 }, "hero", details)
	if not seen["hero_" .. id] then
		seen["hero_" .. id] = true
		StoreState.log("StoreItemSeen", id, "hero", 0)
	end
	return holder
end

------------------------------------------------------------------------ the shelf
local function shelf(body: Instance, api: any)
	local sections, heroId = StoreState.shelf()
	local counts: { number } = {}
	for _, s in sections do
		table.insert(counts, #s.rows)
	end
	local w, h = api.contentW, api.contentH
	if #sections == 0 then
		Blocks7.text(body, { text = StoreCopy.ui.empty, token = "bodyL", form = api.form, colour = T.colours.inkSoft, wrap = true,
			Size = UDim2.new(1, -32, 1, 0), Position = UDim2.fromOffset(16, 0), ZIndex = 3 })
		return
	end
	local P = StoreModel.page(api.form, w, h, counts, heroId ~= nil, T.touchSize(nil))
	local across = P.axis == "X"
	local sf = Ui.scrollArea({ Name = "Store", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, nil,
		if across then { x = 0, y = Kit7.SCROLL_PAD } else { x = Kit7.SCROLL_PAD, y = 0 })
	sf.ScrollingDirection = if across then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y
	if across then
		Ui.setCanvasWidth(sf, P.canvas)
	else
		Ui.setCanvasHeight(sf, P.canvas)
	end
	sf.ScrollBarThickness = 8
	sf.ScrollBarImageColor3 = Blocks7.rgb(T.colours.inkSoft)
	sf.ZIndex = 3
	sf.Parent = body
	sf.CanvasPosition = if across then Vector2.new(scroll, 0) else Vector2.new(0, scroll)
	sf:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		scroll = if across then sf.CanvasPosition.X else sf.CanvasPosition.Y
	end)
	local drawn: { GuiObject } = {}
	local order = 0
	for _, it in P.items do
		if it.kind == "hero" and heroId ~= nil then
			table.insert(drawn, hero(sf, api, heroId, it, P.btnH))
		elseif it.kind == "title" and it.section ~= nil then
			Blocks7.text(sf, { text = (StoreCopy.sections :: any)[sections[it.section].id] or "", token = "label", form = api.form, colour = T.colours.inkSoft, align = Enum.TextXAlignment.Left,
				Size = UDim2.fromOffset(it.w, it.h), Position = UDim2.fromOffset(it.x, it.y), ZIndex = 4, Name = "Title" })
		elseif it.section ~= nil and it.row ~= nil then
			order += 1
			table.insert(drawn, card(sf, api, sections[it.section].rows[it.row], it, P.btnH, order))
		end
	end
	if api.firstRender then
		Motion.entrance(drawn, { step = 0.04, cap = 8 })
	end
end

------------------------------------------------------------------------ public
function StorePage.render(body: Instance, api: any, args: any)
	current = api
	if args ~= lastArgs then
		lastArgs = args
		if type(args) == "table" and type(args.item) == "string" and StoreState.stateOf(args.item) ~= "hidden" then
			page = { id = args.item, variant = args.variant, source = if type(args.source) == "string" then args.source else "link" }
			StoreState.log("StoreItemOpened", args.item, (page :: any).source)
		end
	end
	Prices.load()
	Prices.onChanged("page", redraw)
	local r = result
	if r ~= nil then
		Thanks.draw(body, api, api.contentW, api.contentH, r.productId, r.data, r.saved, function()
			result = nil
			redraw()
		end)
		return
	end
	local p = page
	if p ~= nil and StoreState.stateOf(p.id) == "hidden" then
		page, p = nil, nil -- it went off sale, or the season ended, while the page was open
	end
	if p ~= nil then
		ItemPage.render(body, api, p, StorePage.closePage)
		return
	end
	shelf(body, api)
end

-- A purchase has arrived while the store is open: show it here (Thanks asks).
function StorePage.showResult(productId: string, data: any, saved: boolean)
	result = { productId = productId, data = data, saved = saved }
	redraw()
end

function StorePage.isLive(): boolean
	return current ~= nil
end

-- The shop closed, or (tabOnly) moved to another of its tabs: the link it was opened with is then not followed again.
function StorePage.leave(tabOnly: boolean?)
	page, result, current = nil, nil, nil
	if tabOnly ~= true then
		lastArgs = nil
		scroll = 0
		table.clear(seen)
	end
	Prices.onChanged("page", nil)
end

return StorePage
