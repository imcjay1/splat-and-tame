--!strict
-- Lists Config.Products in two tabs (Passes, Boosts). A product with robloxId 0 is never prompted: it shows "Coming soon".
-- Passes are premium (gold border, shine). VIP wears BEST VALUE, 2x Coins MOST POPULAR (PanelModels decides).
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local ClientEvents = require(script.Parent.Parent.ClientEvents)
local Assets = require(script.Parent.Parent.Assets)
local Copy = require(script.Parent.Parent.Copy)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)

local C = Theme.colours :: any
local sessionStart = os.clock()


-- card refs of the last render, keyed by robloxId, so a purchase result can find its card
local cards: { [number]: { holder: GuiObject, id: string } } = {}
local justBought: { [string]: boolean } = {} -- pass ids bought this session, stamped when ownership arrives
local hooked = false
local currentApi: any = nil

local function prompt(row: any, api: any)
	if row.robloxId <= 0 then
		return -- belt and braces: PanelModels already marks these as not buyable
	end
	api.net.send("ClientEvent", "OfferClicked", ClientEvents.offerClicked((os.clock() - sessionStart) / 60, row.id))
	if row.kind == "Pass" then
		MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, row.robloxId)
	else
		MarketplaceService:PromptProductPurchase(Players.LocalPlayer, row.robloxId)
	end
end

local function celebrate(ref: { holder: GuiObject, id: string })
	if not ref.holder.Parent then
		return
	end
	Motion.punch(ref.holder, 0.06)
	Motion.confetti(Kit.centre(ref.holder), 40, { C.coin, 0xFFE680, 0xFFFFFF, 0xFFAE1A }, {})
	Motion.flash(C.coin, 0.25, 0.4)
end

local function hook()
	if hooked then
		return
	end
	hooked = true
	MarketplaceService.PromptPurchaseFinished:Connect(function(_player: Player, productId: number, bought: boolean)
		local ref = cards[productId]
		if bought and ref then
			celebrate(ref)
		end
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(_player: Player, passId: number, bought: boolean)
		local ref = cards[passId]
		if bought and ref then
			justBought[ref.id] = true
			celebrate(ref)
			if currentApi then
				currentApi.refresh() -- the Owned chip stamps in when the render sees the pass
			end
		end
	end)
end

-- A tilted ribbon at the card's top-right. Static when the product is not buyable.
local function ribbon(card: Instance, kind: string, animate: boolean, api: any)
	local best = kind == "best"
	local text = if best then Copy.panels.bestValue else Copy.panels.mostPopular
	local f = Ui.frame({
		Name = "Ribbon", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 6, 0, 6), Size = UDim2.fromOffset(if best then 104 else 122, 26),
		Rotation = 10, BackgroundColor3 = Ui.rgb(if best then Kit.grad("bad").bottom else Kit.grad("button").bottom), ZIndex = 20,
	}, card)
	Ui.corner(f, 6)
	Ui.stroke(f, Theme.stroke.thin, C.ink).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local top, bottom
	if best then
		top, bottom = Kit.grad("bad").top, 0xDB1F78 -- bad to Mythic pink
	else
		top, bottom = Kit.grad("button").top, Kit.grad("button").bottom
	end
	local grad = Ui.make("UIGradient", { Color = ColorSequence.new(Ui.rgb(top), Ui.rgb(bottom)), Rotation = 0 }, f)
	f.BackgroundColor3 = Color3.new(1, 1, 1) -- gradients multiply the fill
	-- real art: the ribbon image carries the shape and the gradient tints it; the flat rounded rect is dropped
	local art = Ui.slice("badge_ribbon", { Name = "RibbonArt", Size = UDim2.fromScale(1.2, 1.5), Position = UDim2.fromScale(-0.1, -0.25), ZIndex = 19 }, f)
	if art then
		f.BackgroundTransparency = 1
		for _, d in f:GetChildren() do
			if d:IsA("UIStroke") or d:IsA("UICorner") then
				d:Destroy()
			end
		end
		grad.Parent = art
	end
	local t = Kit.fit(f, text, Kit.type("label"), C.white, Enum.TextXAlignment.Center, UDim2.new(1, -8, 1, 0), UDim2.fromOffset(4, 0))
	t.ZIndex = 21
	if animate and api.firstRender then
		Motion.pop(f, { delay = 0.25 })
	end
	if animate and not Motion.isReduced() then
		-- a small wobble every 3 s while the ribbon is on screen
		task.spawn(function()
			task.wait(0.8 + math.random() * 1.2)
			while f.Parent do
				Motion.tween(f, 0.12, "snap", { Rotation = 16 })
				task.wait(0.12)
				Motion.tween(f, 0.12, "snap", { Rotation = 4 })
				task.wait(0.12)
				Motion.tween(f, 0.16, "back", { Rotation = 10 })
				task.wait(3)
			end
		end)
	end
end

local function goldBorder(face: Instance)
	local b = Ui.make("Frame", { Name = "GoldBorder", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 18 }, face)
	Ui.corner(b, Theme.radius.large)
	local s = Ui.make("UIStroke", { Thickness = 3, Color = Ui.rgb(0xFFFFFF), LineJoinMode = Enum.LineJoinMode.Round, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	local g = Kit.grad("gold")
	Ui.make("UIGradient", { Color = ColorSequence.new(Ui.rgb(g.top), Ui.rgb(g.bottom)), Rotation = 90 }, s)
end

local function productCard(parent: Instance, api: any, row: any, order: number, spec: any): GuiObject
	local W = if spec.cols == 1 then api.contentW else math.floor((api.contentW - 12) / 2)
	local twoCol = spec.cols == 2
	local btnH = api.minTouch
	local h = if twoCol then math.max(spec.h, 100 + btnH + 16) else math.max(spec.h, 38 + 34 + 6 + btnH + 8)
	local card = Kit.card(parent, h, nil, order)
	local holder = Kit.holder(card)
	holder.Size = UDim2.new(1, 0, 0, h)
	local illo = if twoCol then 84 else spec.illo
	local tileY = if twoCol then 10 else math.floor((h - illo) / 2)

	-- illustration tile: a sunk well, a soft glow, the product art (icon fallback until the art is uploaded)
	local tile = Ui.frame({ Name = "Art", Position = UDim2.fromOffset(10, tileY), Size = UDim2.fromOffset(illo, illo), BackgroundColor3 = Ui.rgb(C.sunk), ZIndex = 3 }, card)
	Ui.corner(tile, Theme.radius.normal)
	Ui.stroke(tile, Theme.stroke.thin, C.ink).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	-- the uploaded glow_soft image behind the product, tinted by the card's accent; the flat disc (which read as a muddy
	-- brown circle in QA 11 Dec retest 2) is only the fallback when the image is not wired
	local glowTint = if row.premium then C.coin else Kit.grad("button").top
	local glow = Ui.slice("glow_soft", {
		Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1.05, 1.05),
		ImageColor3 = Ui.rgb(glowTint), ImageTransparency = 0.2, ScaleType = Enum.ScaleType.Fit, ZIndex = 4,
	}, tile)
	if not glow then
		local disc = Ui.frame({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.8, 0.8), BackgroundColor3 = Ui.rgb(glowTint), BackgroundTransparency = 0.78, ZIndex = 4 }, tile)
		Ui.pill(disc)
	end
	-- the product's own art (full colour, never tinted) once uploaded; until then the matching glyph at 62 percent
	local artKey = Assets.shopKey(row.id)
	local hasArt = artKey == "shop_" .. row.id
	local art = Ui.icon(artKey, math.floor(illo * (if hasArt then 0.88 else 0.62)), if row.premium then C.coin else 0xFFFFFF, tile)
	art.AnchorPoint = Vector2.new(0.5, 0.5)
	art.Position = UDim2.fromScale(0.5, 0.5)
	art.ZIndex = 5

	local textX = illo + 22
	local textW = W - textX - 12
	-- the ribbon sits at the top-right: keep the name clear of it
	local ribbonW = if row.ribbon then (if row.ribbon == "best" then 100 else 118) else 0
	local nameSize = if twoCol then Kit.type("heading") else Kit.type("title")
	local n = Kit.fit(card, PanelModels.shortTitle(row.name), nameSize, C.white, Enum.TextXAlignment.Left, UDim2.fromOffset(math.max(60, textW), 30), UDim2.fromOffset(textX, if twoCol then 12 else 10))
	n.ZIndex = 6
	if row.ribbon and not twoCol then
		n.Size = UDim2.fromOffset(math.max(60, textW - ribbonW), 30)
	end
	local blurbY = if twoCol then 44 else 42
	local blurb = Ui.text({
		text = row.blurb, size = Kit.type("body") - 2, wrapped = true, align = Enum.TextXAlignment.Left, colour = C.muted, outline = false,
		Size = UDim2.fromOffset(textW, if twoCol then 52 else 34), Position = UDim2.fromOffset(textX, blurbY), ZIndex = 6,
	}, card)
	blurb.TextYAlignment = Enum.TextYAlignment.Top
	blurb.TextScaled = true
	Ui.make("UITextSizeConstraint", { MaxTextSize = Kit.type("body") - 1, MinTextSize = 11 }, blurb)

	-- price / state control
	local bx = if twoCol then 10 else textX
	local bw = if twoCol then W - 20 else math.min(190, textW)
	local by = h - btnH - 8
	local priceText = tostring(row.price)
	if row.state == "owned" then
		local chip = Ui.chip({ text = Copy.panels.shopOwned, icon = "check", variant = "good", width = bw, height = 40 }, card)
		chip.Position = UDim2.fromOffset(bx, by + math.floor((btnH - 40) / 2))
		chip.ZIndex = 8
		-- desaturate the card: a panel-coloured veil, no shine
		local veil = Ui.frame({ Name = "Veil", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(C.panel), BackgroundTransparency = 0.85, ZIndex = 16, Active = false }, card)
		Ui.corner(veil, Theme.radius.large)
		if justBought[row.id] then
			justBought[row.id] = nil
			-- stamp: lands from 2x with a back-in slam, then a wobble
			local sc = Ui.make("UIScale", { Scale = 2 }, chip)
			Motion.tween(sc, 0.18, "backIn", { Scale = 1 }).finished:Once(function()
				Motion.punch(chip, 0.12)
			end)
		end
	elseif row.state == "soon" then
		-- not on sale yet: the price stays visible above the button as a faint caption
		Kit.fit(card, Copy.render(Copy.panels.shopPrice, { price = row.price }), Kit.type("label"), C.faint, Enum.TextXAlignment.Right, UDim2.fromOffset(110, 16), UDim2.new(1, -12, 0, by - 18), Vector2.new(1, 0)).ZIndex = 8
		Kit.action(card, api, Copy.panels.shopComingSoon, false, function() end, { width = bw, height = btnH, Position = UDim2.fromOffset(bx, by), size = Kit.type("label") + 2, ZIndex = 8 })
	else
		Kit.action(card, api, priceText, true, function()
			prompt(row, api)
		end, { variant = "good", width = bw, height = btnH, Position = UDim2.fromOffset(bx, by), icon = "robux", size = Kit.type("heading"), ZIndex = 8 })
	end
	if row.ribbon then
		ribbon(card, row.ribbon, row.state == "buy", api)
	end
	if row.premium then
		goldBorder(card)
		if row.state == "buy" then
			Motion.shine(card, { period = 3.3 })
		end
	end
	if row.robloxId > 0 then
		cards[row.robloxId] = { holder = holder, id = row.id }
	end
	return holder
end

return {
	title = Copy.panels.shopTitle,
	accent = "pink",
	icon = "shop",
	watch = { "passes" },
	tabs = function(_api: any): { string }
		return { Copy.panels.tabPasses, Copy.panels.tabBoosts }
	end,
	render = function(content: Instance, api: any, _args: any)
		hook()
		currentApi = api
		table.clear(cards)
		local all = PanelModels.shop(api.config.Products, api.state().passes, Copy.shopBlurbs)
		local rows = PanelModels.shopFilter(all, api.tab or 1)
		local spec = PanelModels.shopCards(api.form, api.landscape)
		local items: { GuiObject } = {}
		local parent: Instance = content
		if spec.cols == 2 then
			local grid = Ui.make("Frame", { Name = "Grid", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 }, content)
			local h = math.max(spec.h, 100 + api.minTouch + 16)
			Ui.make("UIGridLayout", { CellSize = UDim2.new(0.5, -6, 0, h + 4), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }, grid)
			parent = grid
		end
		for i, row in rows do
			table.insert(items, productCard(parent, api, row, i, spec))
		end
		Kit.enter(items, api)
	end,
}
