--!strict
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Ui = require(script.Parent.Parent.UiKit)
local Kit = require(script.Parent.Kit)

local C = Theme.colours

return {
	title = Copy.panels.eggsTitle,
	watch = { "coins" },
	render = function(content: Instance, api: any, _args: any)
		local shop = api.eggShop()
		local m = PanelModels.eggs(shop.slots, api.config.EggById, api.coins(), shop.restockAt, os.time()) -- restockAt is epoch seconds (EggShopState contract note)
		local head = Kit.row(content, 26, 1)
		Kit.label(head, if shop.restockAt > 0 then Copy.render(Copy.panels.eggsRestock, { time = Format.clock(m.restockIn) }) else "", 20, C.muted, Enum.TextXAlignment.Center)
		if #m.rows == 0 then
			local r = Kit.row(content, 40, 2)
			Kit.label(r, Copy.panels.eggsEmpty, 22, C.muted, Enum.TextXAlignment.Center)
			return
		end
		for i, row in m.rows do
			local card = Kit.card(content, math.max(72, api.minTouch + 16), nil, 10 + i)
			local name = Ui.text({ text = row.name, size = 24, align = Enum.TextXAlignment.Left, Size = UDim2.new(0.5, 0, 0.5, 0), Position = UDim2.new(0, 12, 0, 4) }, card)
			name.TextScaled = true
			Ui.make("UITextSizeConstraint", { MaxTextSize = 24, MinTextSize = 12 }, name)
			Ui.text({ text = Format.coins(row.price) .. "   " .. Copy.render(Copy.panels.eggsStock, { stock = row.stock }), size = 18, align = Enum.TextXAlignment.Left, colour = if row.canAfford then C.good else C.muted, Size = UDim2.new(0.5, 0, 0.4, 0), Position = UDim2.new(0, 12, 0.55, 0) }, card)
			local b = Kit.action(card, api, Copy.buttons.buy, row.canAfford, function()
				local res = api.net.invoke("BuyEgg", row.slot)
				if res.ok then
					api.close()
					api.playTame(res.data)
				else
					api.toasts.showCode(res.code)
				end
			end, C.good)
			b.AnchorPoint = Vector2.new(1, 0.5)
			b.Position = UDim2.new(1, -10, 0.5, 0)
			b.Size = UDim2.fromOffset(130, api.minTouch)
		end
	end,
}
