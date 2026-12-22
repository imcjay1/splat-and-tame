--!strict
-- Shop. Gold header with the player's coins in a dark plate; three tabs:
--   Store     everything for Robux (Store/StorePage, docs/robux12.md): the first screen, and where podiums, pop-ups and
--             other panels link with args { tab = 1, item = <Config.Products id> }
--   Eggs      coin pods from the pod shop (ShopShelf, PodBuy)
--   Blasters  the blaster tiers (BlasterShelf)
-- Nothing in this file prompts a purchase: Robux goes through Store/StoreState.buy, which asks the server.

local BlasterShelf = require(script.Parent.Parent.BlasterShelf)
local BlasterShopModel = require(script.Parent.Parent.BlasterShopModel)
local Blocks7 = require(script.Parent.Parent.Blocks7)
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PodBuy = require(script.Parent.Parent.PodBuy)
local ShopShelf = require(script.Parent.Parent.ShopShelf)
local ShopModel = require(script.Parent.Parent.ShopModel)
local StorePage = require(script.Parent.Parent.Store.StorePage)
local ItemPage = require(script.Parent.Parent.Store.ItemPage)
local Theme7 = require(script.Parent.Parent.Theme7)
local Kit = require(script.Parent.Kit)

local T = Theme7
local S = Copy.ui7shop :: any
local coinLabel: TextLabel? = nil

------------------------------------------------------------------------ the tab
local function podRows(api: any): ({ ShopModel.Row }, { [number]: any })
	local pods: { [number]: any } = {}
	local list = PodBuy.rows(api)
	for i, p in list do
		pods[i] = p
	end
	return ShopModel.capRibbons(ShopModel.eggs(list, Blocks7.Icons7)), pods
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
	watch = { "store", "blasters", "highestStage" },
	-- the store lays out its own page (one scroller of its own, fixed buttons); the other two tabs are lists
	fixed = function(tab: number): boolean
		return ShopModel.TABS[tab] == "Store"
	end,
	onClose = function()
		StorePage.leave()
		ItemPage.reset()
	end,
	tabs = function(_api: any): { any }
		local out = {}
		for _, t in ShopModel.TABS do
			table.insert(out, { label = S.tabs[t], icon = ShopModel.TAB_ICON[t] })
		end
		return out
	end,
	render = function(content: Instance, api: any, args: any)
		local form = api.form
		local tab = ShopModel.TABS[api.tab or 1] or "Store"
		local rows: { ShopModel.Row }, pods: { [number]: any } = {}, {}
		if tab == "Eggs" then
			rows, pods = podRows(api)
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
		if tab == "Store" then
			local page = Instance.new("Frame")
			page.Name = "Page"
			page.BackgroundTransparency = 1
			local top = if needRow then capH + gap else 0
			page.Position = UDim2.fromOffset(0, top)
			page.Size = UDim2.new(1, 0, 1, -top)
			page.ZIndex = 3
			page.Parent = content
			local view = setmetatable({ contentH = (api.contentH or 320) - top }, { __index = api })
			StorePage.render(page, view, args)
			return
		end
		StorePage.leave(true)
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
			pods = pods, key = tab, wellH = wellH, order = 2,
		})
		table.insert(items, well)
		if #rows == 0 then
			Blocks7.text(well, { text = S.eggsEmpty, token = "bodyL", form = form, colour = T.colours.inkSoft, wrap = true,
				Size = UDim2.new(1, -32, 1, 0), Position = UDim2.fromOffset(16, 0), ZIndex = 3 })
		end
		Kit.enter(items, api)
	end,
}
