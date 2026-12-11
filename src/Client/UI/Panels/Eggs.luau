--!strict
-- Pod shop: one raised card per slot with price, stock and a buy button. Restock timer counts down live.
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Ui: any = require(script.Parent.Parent.UiKit)

local C = Theme.colours :: any

return {
	title = Copy.panels.eggsTitle,
	accent = "button",
	icon = "pod",
	iconTint = (Theme.gradFor("pink") :: any).top, -- a pod is never a plain white oval, header included
	watch = { "coins" },
	render = function(content: Instance, api: any, _args: any)
		local shop = api.eggShop()
		local m = PanelModels.eggs(shop.slots, api.config.EggById, api.coins(), shop.restockAt, os.time()) -- restockAt is epoch seconds (EggShopState contract note)
		local items: { GuiObject } = {}
		local head = Kit.row(content, 26, 1)
		local restock = Kit.label(head, if shop.restockAt > 0 then Copy.render(Copy.panels.eggsRestock, { time = Format.clock(m.restockIn) }) else "", Kit.type("body"), C.muted, Enum.TextXAlignment.Center)
		if shop.restockAt > 0 then
			task.spawn(function()
				while restock.Parent do
					task.wait(1)
					if restock.Parent then
						restock.Text = Copy.render(Copy.panels.eggsRestock, { time = Format.clock(math.max(0, shop.restockAt - os.time())) })
					end
				end
			end)
		end
		if #m.rows == 0 then
			local r = Kit.row(content, 40, 2)
			Kit.label(r, Copy.panels.eggsEmpty, Kit.type("heading"), C.muted, Enum.TextXAlignment.Center)
			return
		end
		local h = math.max(76, api.minTouch + 20)
		local W = api.contentW
		for i, row in m.rows do
			local card = Kit.card(content, h, nil, 10 + i)
			table.insert(items, Kit.holder(card))
			local bw = 130
			local ic = Ui.icon("pod", 44, PanelModels.podTint(row.island, api.config.IslandById, Kit.grad("buttonAlt").top), card)
			ic.AnchorPoint = Vector2.new(0, 0.5)
			ic.Position = UDim2.new(0, 12, 0.5, 0)
			ic.ZIndex = 5
			Kit.fit(card, row.name, Kit.type("title") - 2, C.white, Enum.TextXAlignment.Left, UDim2.fromOffset(W - bw - 90, 30), UDim2.fromOffset(66, 10)).ZIndex = 5
			local coin = Ui.coin(18, card)
			coin.Position = UDim2.fromOffset(66, h - 34)
			coin.ZIndex = 5
			Kit.fit(card, Format.coins(row.price) .. "   " .. Copy.render(Copy.panels.eggsStock, { stock = row.stock }), Kit.type("body"), if row.canAfford then Kit.grad("good").top else C.muted, Enum.TextXAlignment.Left, UDim2.fromOffset(W - bw - 120, 22), UDim2.fromOffset(90, h - 36)).ZIndex = 5
			Kit.action(card, api, if row.soldOut then Copy.panels.eggsSoldOut else Copy.buttons.buy, row.canAfford, function()
				local res = api.net.invoke("BuyEgg", row.slot)
				if res.ok then
					api.close()
					api.playTame(res.data)
				else
					api.toasts.showCode(res.code)
				end
			end, { variant = "good", width = bw, height = api.minTouch, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), size = Kit.type("heading"), ZIndex = 8 })
		end
		Kit.enter(items, api)
	end,
}
