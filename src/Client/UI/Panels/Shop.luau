--!strict
-- Shop (pass 7 Paintbox, docs/ui_brand.md section 10, mocks ui7_mock_shop_pc / _phone). Gold header with the
-- player's coins in a dark plate; tabs Passes, Boosts and Eggs; one card per item inside a well: the item's art on a
-- colour tile with a burst behind it, breaking out of the tile's top, the name, one benefit line and the price.
-- PC and tablet show the tab as one row; phones scroll a carousel with the next card peeking in.
-- Robux items prompt through MarketplaceService with the Config.Products ids (unchanged); pods buy through BuyEgg.
-- A product with robloxId 0 is never prompted: it shows Coming soon. The view-model is ShopModel (Lune-tested).
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Blocks7 = require(script.Parent.Parent.Blocks7)
local ClientEvents = require(script.Parent.Parent.ClientEvents)
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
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

local function prompt(row: ShopModel.Row, api: any)
	if row.robloxId <= 0 then
		return -- belt and braces: ShopModel marks these "soon"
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
		local rows = ShopModel.eggs(podRows)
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

-- The coin plate: in the header when the panel shell offers a slot for it (api.headerRight), else at the right end
-- of the caption row (brand book 4.3: the right end of the tab row is for context chips).
local function coinPlate(api: any, fallbackParent: Instance, h: number)
	local text = Format.coins(api.coins())
	local holderParent: Instance = fallbackParent
	local inHeader = false
	if type(api.headerRight) == "function" then
		local slot = api.headerRight()
		if slot then
			holderParent = slot
			inHeader = true
		end
	end
	local plateH = if inHeader then math.max(h, T.pick(T.component.chip.height, api.form) + 10) else h
	local _, label = Blocks7.coinPlate(holderParent, text, {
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
	watch = { "passes" },
	tabs = function(_api: any): { string }
		local out = {}
		for _, t in ShopModel.TABS do
			table.insert(out, S.tabs[t])
		end
		return out
	end,
	tabIcons = { ShopModel.TAB_ICON.Passes, ShopModel.TAB_ICON.Boosts, ShopModel.TAB_ICON.Eggs },
	render = function(content: Instance, api: any, _args: any)
		hook()
		currentApi = api
		table.clear(cards)
		local form = api.form
		local tab = ShopModel.TABS[api.tab or 1] or "Passes"
		local rows, pods = rowsFor(api, tab)
		local gap = 10 -- the panel content list's own padding
		local capH = T.type("label", form) + 14
		local wellH = math.max(220, (api.contentH or 320) - capH - gap - 16)
		local items: { GuiObject } = {}

		-- caption row: what this tab is for, and the coins when the header has no slot for them
		local cap = Kit.row(content, capH, 1)
		local capText = Blocks7.text(cap, { text = captionText(api, tab), token = "label", form = form, colour = T.colours.inkSoft,
			align = Enum.TextXAlignment.Left, Size = UDim2.new(0.6, 0, 1, 0), ZIndex = 4, fit = true })
		coinPlate(api, cap, capH)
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
		table.insert(items, cap)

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
	-- Called by a shell that offers a header slot (brief 1's Ui.header `right`): the coins in a dark plate.
	headerRight = function(holder: Instance, api: any)
		local h = T.pick(T.component.chip.height, api.form) + 10
		local _, label = Blocks7.coinPlate(holder, Format.coins(api.coins()), {
			Size = UDim2.fromOffset(math.floor(h * 3.2), h), Position = UDim2.new(1, 0, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), ZIndex = 10, form = api.form,
		})
		coinLabel = label
		tickCoins(api)
	end,
}
