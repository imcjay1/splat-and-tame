--!strict
-- Pod shop (pass 7 Paintbox): pink header, the restock time and the player's coins over a shelf of pod cards, the
-- same cards as the shop's Eggs tab (ShopShelf): the pod on a pink tile, its name, its value line, and a green coin
-- button (or Sold out / Locked). "Best for you" wears the ribbon. A pod far worse than the best, or most of the
-- player's coins, asks for a second tap (PodBuy). The restock clock counts down live.
local Blocks7 = require(script.Parent.Parent.Blocks7)
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PodBuy = require(script.Parent.Parent.PodBuy)
local ShopModel = require(script.Parent.Parent.ShopModel)
local ShopShelf = require(script.Parent.Parent.ShopShelf)
local Theme7 = require(script.Parent.Parent.Theme7)
local Kit = require(script.Parent.Kit)

local T = Theme7
local S = Copy.ui7shop :: any

local function restockText(shop: any): string
	if shop.restockAt and shop.restockAt > 0 then
		-- restockAt is epoch seconds (EggShopState contract note)
		return Copy.render(S.caption.Eggs, { time = Format.clock(math.max(0, shop.restockAt - os.time())) })
	end
	return ""
end

return {
	title = Copy.panels.eggsTitle,
	accent = "pink",
	feature = "eggs",
	icon = "egg",
	watch = { "coins" },
	render = function(content: Instance, api: any, _args: any)
		local form = api.form
		local shop = api.eggShop()
		local podRows = PodBuy.rows(api)
		local rows = ShopModel.capRibbons(ShopModel.eggs(podRows, Blocks7.Icons7))
		local pods: { [number]: any } = {}
		for i, p in podRows do
			pods[i] = p
		end
		local capH = T.type("label", form) + 14
		-- pass 10: one plain line says what pods are, under the restock clock
		local explainH = T.type("label", form) + 8
		-- onb2: on a phone the two lines share one row, so the whole card (its price button was cut off) fits with no scroll
		local phone = form == "phone"
		local wellH = if phone then math.max(200, (api.contentH or 290) - capH - 22) else math.max(220, (api.contentH or 320) - capH - explainH - 10 - 16)
		local cap = Kit.row(content, capH, 1)
		local restock = Blocks7.text(cap, { text = restockText(shop), token = "label", form = form, colour = T.colours.inkSoft,
			align = if phone then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left, Size = UDim2.new(if phone then 0.3 else 0.6, 0, 1, 0),
			Position = UDim2.fromScale(if phone then 0.7 else 0, 0), ZIndex = 4, fit = true })
		-- the coins in the header's context slot when the shell offers one, else at the end of the caption row
		local slot = api.headerRight
		local inHeader = typeof(slot) == "Instance" and (slot :: Instance).Parent ~= nil
		if inHeader then
			(slot :: Instance):ClearAllChildren()
		end
		local plateH = if inHeader then T.pick(T.component.chip.height, form) + 10 else capH
		Blocks7.coinPlate(if inHeader then slot else cap, Format.coins(api.coins()), { Size = UDim2.fromOffset(math.floor(plateH * 3.2), plateH),
			Position = UDim2.new(1, 0, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), ZIndex = 10, form = form })
		if shop.restockAt and shop.restockAt > 0 then
			task.spawn(function()
				while restock.Parent do
					task.wait(1)
					if restock.Parent then
						restock.Text = restockText(shop)
					end
				end
			end)
		end
		local explainRow = if phone then cap else Kit.row(content, explainH, 2)
		Blocks7.text(explainRow, { text = Copy.panels.eggsExplain, token = "label", form = form, colour = T.colours.ink,
			align = Enum.TextXAlignment.Left, Size = UDim2.fromScale(if phone then 0.68 else 1, 1), ZIndex = 4, fit = true, Name = "Explain" })
		local well = ShopShelf.render(content, api, rows, { pods = pods, key = "pods", wellH = wellH, order = 3 })
		if #rows == 0 then
			Blocks7.text(well, { text = Copy.panels.eggsEmpty, token = "bodyL", form = form, colour = T.colours.inkSoft, wrap = true,
				Size = UDim2.new(1, -32, 1, 0), Position = UDim2.fromOffset(16, 0), ZIndex = 3 })
		end
		Kit.enter(if phone then { cap, well } else { cap, explainRow, well }, api)
	end,
}
