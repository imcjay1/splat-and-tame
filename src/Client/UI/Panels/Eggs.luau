--!strict
-- Pod shop: one raised card per slot with the pod's island, price, stock, expected income, payback and a buy button.
-- "Best for you" sorts first; a pod far worse than the best, or most of the player's coins, asks for a second tap.
-- Restock timer counts down live.
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Copy = require(script.Parent.Parent.Copy)
local Deps = require(script.Parent.Parent.Deps)
local Format = require(script.Parent.Parent.Format)
local PadNavModel = require(script.Parent.Parent.PadNavModel)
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
		local shop = api.eggShop()
		local panels = Copy.panels :: any
		local podCopy: PanelModels.PodCopy = {
			best = panels.eggsBest, earlierLow = panels.eggsEarlierLow, locked = panels.eggsLocked,
			income = panels.eggsIncome, payback = panels.eggsPayback, noIncome = panels.eggsNoIncome,
			confirmWallet = panels.eggsConfirmWallet, confirmPayback = panels.eggsConfirmPayback,
		}
		local cfg = api.config
		local rows = PanelModels.podRows(shop.slots, cfg.EggById, cfg.IslandById, cfg.Stages, (api.state() :: any).highestStage or 1, api.coins(), Deps.EggValue, podCopy,
			{ rate = Format.rate, render = Copy.render })
		local restockIn = math.max(0, shop.restockAt - os.time()) -- restockAt is epoch seconds (EggShopState contract note)
		local items: { GuiObject } = {}
		local head = Kit.row(content, 26, 1)
		local restock = Kit.label(head, if shop.restockAt > 0 then Copy.render(Copy.panels.eggsRestock, { time = Format.clock(restockIn) }) else "", Kit.type("body"), C.muted, Enum.TextXAlignment.Center)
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
		if #rows == 0 then
			local r = Kit.row(content, 40, 2)
			Kit.label(r, Copy.panels.eggsEmpty, Kit.type("heading"), C.muted, Enum.TextXAlignment.Center)
			return
		end

		local function buy(row: PanelModels.PodRow)
			local res = api.net.invoke("BuyEgg", row.slot)
			if res.ok then
				api.close()
				api.playTame(res.data)
			else
				api.toasts.showCode(res.code)
			end
		end

		-- Second tap: a small card over the list with the reasons, "Buy anyway" and "Not now". The gamepad focus moves to it.
		local function askFirst(row: PanelModels.PodRow)
			local overlay: Frame = api.overlay()
			api.clearOverlay()
			local W = math.min(300, api.windowW - 32)
			local lineH = 20
			local reasonsH = #row.confirm * 2 * lineH + (#row.confirm - 1) * 6
			local H = math.min(api.windowH - 16, 28 + 30 + reasonsH + 12 + api.minTouch + 14)
			local backdrop = Ui.make("TextButton", {
				Name = "ConfirmBackdrop", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(C.scrim), BackgroundTransparency = 0.45,
				Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 1,
			}, overlay)
			local _, face = Ui.surface({
				Name = "Confirm", Size = UDim2.fromOffset(W, H), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
				fill = "card", radius = Theme.radius.large, elevation = 3, stroke = Theme.stroke.heavy, ZIndex = 2,
			}, backdrop)
			Kit.fit(face, panels.eggsConfirmTitle, Kit.type("heading"), C.white, Enum.TextXAlignment.Center, UDim2.new(1, -24, 0, 28), UDim2.fromOffset(12, 10)).ZIndex = 5
			local y = 44
			for _, why in row.confirm do
				local t = Ui.text({ text = why, size = Kit.type("body"), wrapped = true, colour = C.muted, outline = false, align = Enum.TextXAlignment.Left,
					Size = UDim2.new(1, -24, 0, lineH * 2), Position = UDim2.fromOffset(12, y), ZIndex = 5 }, face)
				t.TextYAlignment = Enum.TextYAlignment.Top
				y += lineH * 2 + 6
			end
			local bw = math.floor((W - 36) / 2)
			local close = function()
				api.clearOverlay()
			end
			Kit.action(face, api, panels.eggsConfirmBuy, true, function()
				close()
				buy(row)
			end, { variant = "good", width = bw, height = api.minTouch, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -12), size = Kit.type("body"), ZIndex = 8 })
			local no = Kit.action(face, api, panels.unlockLater, true, close, { variant = "neutral", width = bw, height = api.minTouch, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -12), size = Kit.type("body"), ZIndex = 8 })
			backdrop.Activated:Connect(close)
			-- On a gamepad the focus goes to the safe choice (Not now), not back to the list underneath.
			if PadNavModel.isGamepad(UserInputService:GetLastInputType().Name) then
				GuiService.SelectedObject = no
			end
		end

		local W = api.contentW
		for i, row in rows do
			local chipW = math.min(W - 100, #row.islandName * 8 + 24)
			local g = PanelModels.podCard(W, api.minTouch, chipW, row.markerText ~= nil, row.valueText ~= nil)
			local card = Kit.card(content, g.h, nil, 10 + i)
			table.insert(items, Kit.holder(card))
			local ic = Ui.icon("pod", g.icon.w, PanelModels.podTint(row.poolIsland, cfg.IslandById, Kit.grad("buttonAlt").top), card)
			ic.Position = UDim2.fromOffset(g.icon.x, g.icon.y)
			ic.ZIndex = 5
			Kit.fit(card, row.name, Kit.type("title") - 2, C.white, Enum.TextXAlignment.Left, UDim2.fromOffset(g.name.w, g.name.h), UDim2.fromOffset(g.name.x, g.name.y)).ZIndex = 5
			local chip = Ui.chip({ text = row.islandName, width = g.chip.w, height = g.chip.h, variant = "neutral", size = Kit.type("body") - 2, pad = 8 }, card)
			chip.Position = UDim2.fromOffset(g.chip.x, g.chip.y)
			chip.ZIndex = 5
			if g.marker ~= nil and row.markerText ~= nil then
				local variant = if row.marker == "best" then "gold" elseif row.marker == "later" then "disabled" else "neutral"
				local mk = Ui.chip({ text = row.markerText, width = g.marker.w, height = g.marker.h, variant = variant, size = Kit.type("body") - 2, pad = 8 }, card)
				mk.Position = UDim2.fromOffset(g.marker.x, g.marker.y)
				mk.ZIndex = 5
			end
			if g.value ~= nil and row.valueText ~= nil then
				Kit.fit(card, row.valueText, Kit.type("body"), if row.marker == "best" then Kit.grad("good").top else C.muted, Enum.TextXAlignment.Left,
					UDim2.fromOffset(g.value.w, g.value.h), UDim2.fromOffset(g.value.x, g.value.y)).ZIndex = 5
			end
			local coin = Ui.coin(18, card)
			coin.Position = UDim2.fromOffset(g.price.x, g.price.y + math.floor((g.price.h - 18) / 2))
			coin.ZIndex = 5
			Kit.fit(card, Format.coins(row.price) .. "   " .. Copy.render(Copy.panels.eggsStock, { stock = row.stock }), Kit.type("body"), if row.canAfford then Kit.grad("good").top else C.muted, Enum.TextXAlignment.Left,
				UDim2.fromOffset(g.price.w - 26, g.price.h), UDim2.fromOffset(g.price.x + 26, g.price.y)).ZIndex = 5
			local label = if row.locked then panels.eggsLockedButton elseif row.soldOut then Copy.panels.eggsSoldOut else Copy.buttons.buy
			Kit.action(card, api, label, row.canAfford, function()
				if #row.confirm > 0 then
					askFirst(row)
				else
					buy(row)
				end
			end, { variant = "good", width = g.buy.w, height = g.buy.h, Position = UDim2.fromOffset(g.buy.x, g.buy.y), size = Kit.type("heading"), ZIndex = 8 })
		end
		Kit.enter(items, api)
	end,
}
