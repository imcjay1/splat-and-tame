--!strict
-- Shop (pass 7 Paintbox, docs/ui_brand.md section 10, mocks ui7_mock_shop_pc / _phone). Gold header with the
-- player's coins in a dark plate; tabs Passes, Boosts and Eggs; one card per item inside a well: the item's art on a
-- colour tile with a burst behind it, breaking out of the tile's top, the name, one benefit line and the price.
-- PC and tablet show the tab as one row; phones scroll a carousel with the next card peeking in.
-- Robux items prompt through MarketplaceService with the Config.Products ids (unchanged); pods buy through BuyEgg.
-- A product with robloxId 0 is never prompted: it shows Coming soon. The view-model is ShopModel (Lune-tested).
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local BlasterShelf = require(script.Parent.Parent.BlasterShelf)
local BlasterShopModel = require(script.Parent.Parent.BlasterShopModel)
local Blocks7 = require(script.Parent.Parent.Blocks7)
local ClientEvents = require(script.Parent.Parent.ClientEvents)
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local LuckModel = require(script.Parent.Parent.LuckModel)
local LuckOdds = require(script.Parent.Parent.LuckOdds)
local PodBuy = require(script.Parent.Parent.PodBuy)
local ShopShelf = require(script.Parent.Parent.ShopShelf)
local ShopModel = require(script.Parent.Parent.ShopModel)
local Theme7 = require(script.Parent.Parent.Theme7)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)

local T = Theme7
local S = Copy.ui7shop :: any
local sessionStart = os.clock()

-- card refs of the last render, keyed by robloxId, so a purchase result can find its card
local cards: { [number]: { holder: GuiObject, id: string } } = {}
local justBought: { [string]: boolean } = {} -- pass ids bought this session, stamped when ownership arrives
local hooked = false
local currentApi: any = nil
local coinLabel: TextLabel? = nil

local function prompt(row: ShopModel.Row, api: any, oddsSeen: boolean?)
	if row.robloxId <= 0 then
		return -- belt and braces: ShopModel marks these "soon"
	end
	-- Pass 11 (Roblox paid random items rule): anything that changes random results shows its odds, current and
	-- boosted, before the purchase prompt. The odds card's Buy button comes back here.
	if oddsSeen ~= true and LuckModel.needsOdds(row.id) then
		LuckOdds.open({ product = row.id, buy = function()
			prompt(row, api, true)
		end })
		return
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
	local g = T.accent.gold
	Motion.confetti(Kit.centre(ref.holder), 40, { g.top, g.base, T.colours.white, T.accent.pink.base }, {})
	Motion.flash(g.top, 0.25, 0.4)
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
				currentApi.refresh() -- the Owned well stamps in when the render sees the pass
			end
		end
	end)
end

------------------------------------------------------------------------ the tab
local function rowsFor(api: any, tab: string): ({ ShopModel.Row }, { [number]: any })
	local phone = api.form == "phone"
	local pods: { [number]: any } = {}
	if tab == "Eggs" then
		local podRows = PodBuy.rows(api)
		local rows = ShopModel.eggs(podRows, Blocks7.Icons7)
		for i, p in podRows do
			pods[i] = p
		end
		return ShopModel.capRibbons(rows), pods
	end
	local rows = ShopModel.products(api.config.Products, api.state().passes, ShopModel.TAB_KIND[tab], S.blurbs, S.short, phone, Blocks7.hasIcon)
	return ShopModel.capRibbons(rows), pods
end

local function captionText(api: any, tab: string): string
	if tab == "Eggs" then
		local shop = api.eggShop()
		if shop.restockAt and shop.restockAt > 0 then
			return Copy.render(S.caption.Eggs, { time = Format.clock(math.max(0, shop.restockAt - os.time())) })
		end
		return ""
	end
	return S.caption[tab] or ""
end

-- The coin plate: in the header's context slot when the shell offers one (api.headerRight, brief 1's Ui.header
-- `right`), else at the right end of the caption row.
local function coinPlate(api: any, fallbackParent: Instance, h: number)
	local slot = api.headerRight
	local inHeader = typeof(slot) == "Instance" and (slot :: Instance).Parent ~= nil
	local parent: Instance = if inHeader then slot else fallbackParent
	local plateH = if inHeader then math.max(h, T.pick(T.component.chip.height, api.form) + 10) else h
	if inHeader then
		(slot :: Instance):ClearAllChildren()
	end
	local _, label = Blocks7.coinPlate(parent, Format.coins(api.coins()), {
		Size = UDim2.fromOffset(math.floor(plateH * 3.2), plateH), Position = UDim2.new(1, 0, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5),
		ZIndex = 10, form = api.form,
	})
	coinLabel = label
end

-- The plate follows the wallet without re-rendering the shelf (a re-render would reset the carousel).
local function tickCoins(api: any)
	local label = coinLabel
	if not label then
		return
	end
	task.spawn(function()
		local shown = -1
		while label.Parent do
			local c = api.coins()
			if c ~= shown then
				shown = c
				label.Text = Format.coins(c)
			end
			task.wait(0.5)
		end
	end)
end

return {
	title = Copy.panels.shopTitle,
	accent = "gold",
	feature = "shop",
	icon = "shop",
	watch = { "passes", "blasters", "highestStage" },
	tabs = function(_api: any): { any }
		local out = {}
		for _, t in ShopModel.TABS do
			table.insert(out, { label = S.tabs[t], icon = ShopModel.TAB_ICON[t] })
		end
		return out
	end,
	render = function(content: Instance, api: any, args: any)
		hook()
		currentApi = api
		table.clear(cards)
		local form = api.form
		local tab = ShopModel.TABS[api.tab or 1] or "Passes"
		local rows: { ShopModel.Row }, pods: { [number]: any } = {}, {}
		if tab ~= "Blasters" then
			rows, pods = rowsFor(api, tab)
		end
		local gap = 10 -- the panel content list's own padding
		local capH = T.type("label", form) + 14
		local items: { GuiObject } = {}

		-- the caption (what this tab is for) sits at the free end of the tab row when the shell offers it
		-- (api.tabsRight, brand book 4.3), and the coins in the header; without those, both share a caption row
		local tabsRight = api.tabsRight
		local headerSlot = api.headerRight
		local captionInTabs = typeof(tabsRight) == "Instance" and (tabsRight :: Instance).Parent ~= nil
		local plateInHeader = typeof(headerSlot) == "Instance" and (headerSlot :: Instance).Parent ~= nil
		local needRow = not (captionInTabs and plateInHeader)
		local wellH = math.max(220, (api.contentH or 320) - (if needRow then capH + gap else 0) - 16)
		if tab == "Blasters" then
			-- the blaster cards fit the band on a phone, Buy in view (BlasterShopModel.wellFor; QA pass 9, v144)
			wellH = BlasterShopModel.wellFor(api.contentH or 320, if needRow then capH + gap else 0, form == "phone")
		end
		if captionInTabs then
			(tabsRight :: Instance):ClearAllChildren()
		end
		local cap: Frame? = nil
		if needRow then
			cap = Kit.row(content, capH, 1)
			table.insert(items, cap :: Frame)
		end
		local capParent: Instance = if captionInTabs then tabsRight else cap :: Frame
		local capText = Blocks7.text(capParent, { text = captionText(api, tab), token = "label", form = form, colour = T.colours.inkSoft,
			align = if captionInTabs then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left,
			Size = if captionInTabs then UDim2.fromScale(1, 1) else UDim2.new(0.6, 0, 1, 0), ZIndex = 4, fit = true })
		coinPlate(api, if cap then cap else content, capH)
		tickCoins(api)
		if tab == "Eggs" then
			local shop = api.eggShop()
			task.spawn(function()
				while capText.Parent and shop.restockAt and shop.restockAt > 0 do
					task.wait(1)
					if capText.Parent then
						capText.Text = captionText(api, tab)
					end
				end
			end)
		end

		if tab == "Blasters" then
			-- pass 9: the blaster tiers (BlasterShelf draws its own cards with 3D previews)
			table.insert(items, BlasterShelf.render(content, api, { wellH = wellH, order = 2, source = if type(args) == "table" and args.source == "reveal" then "reveal" else "shop" }))
			Kit.enter(items, api)
			return
		end
		local well = ShopShelf.render(content, api, rows, {
			pods = pods, key = tab, wellH = wellH, order = 2, cards = cards, justBought = justBought,
			prompt = function(row: ShopModel.Row)
				prompt(row, api)
			end,
		})
		table.insert(items, well)
		if #rows == 0 then
			Blocks7.text(well, { text = if tab == "Eggs" then S.eggsEmpty else S.soon, token = "bodyL", form = form, colour = T.colours.inkSoft, wrap = true,
				Size = UDim2.new(1, -32, 1, 0), Position = UDim2.fromOffset(16, 0), ZIndex = 3 })
		end
		Kit.enter(items, api)
	end,
}
