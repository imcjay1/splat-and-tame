--!strict
-- Welcome back: the earned coins roll up from 0 on open; Collect flies 12 coins to the counter.
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)

local C = Theme.colours :: any

return {
	title = Copy.panels.offlineTitle,
	accent = "good",
	icon = "clock",
	watch = { "offline" },
	render = function(content: Instance, api: any, _args: any)
		local m = PanelModels.offline(api.state(), api.config.Economy.offlineMinSeconds)
		if m.coins <= 0 and api.firstRender then
			-- the welcome-back card (Client/Retention) already paid these coins: never show an empty card
			task.defer(api.close)
		end
		local card = Kit.card(content, 150, nil, 1)
		Kit.fit(card, Copy.render(Copy.panels.offlineAway, { away = Format.away(m.seconds) }), Kit.type("bodyL"), C.muted, Enum.TextXAlignment.Center, UDim2.new(1, -24, 0, 26), UDim2.fromOffset(12, 14)).ZIndex = 5
		local row = Ui.make("Frame", { Name = "Amount", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 50), Size = UDim2.fromOffset(0, 60), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 5 }, card)
		Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, row)
		local coin = Ui.icon("coin_stack", 60, nil, row) -- the stack art (a coin shape until it is uploaded)
		coin.LayoutOrder = 1
		local amount = Ui.text({ text = Format.coins(if api.firstRender then 0 else m.coins), size = Kit.type("display"), colour = C.coin, Size = UDim2.fromOffset(0, 60), strokeThickness = Theme.stroke.thick }, row)
		amount.AutomaticSize = Enum.AutomaticSize.X
		amount.LayoutOrder = 2
		Ui.make("UIGradient", { Color = ColorSequence.new(Ui.rgb(0xFFF0A8), Ui.rgb(C.coin)), Rotation = 90 }, amount)
		amount.TextColor3 = Color3.new(1, 1, 1) -- the gradient carries the colour
		if api.firstRender then
			Motion.countTo(amount, 0, m.coins, nil, Format.coins)
		end
		local btnRow = Kit.row(content, math.max(64, api.minTouch + 8), 2)
		Kit.action(btnRow, api, Copy.panels.offlineClaim, m.coins > 0, function()
			local res = api.net.invoke("ClaimOfflineEarnings")
			local at = Kit.centre(amount)
			if res.ok then
				local target = api.coinsTarget()
				if target then
					Motion.flyTo(at, target, "coin", 12, {})
				else
					api.coinBurst(12)
				end
			else
				api.toasts.showCode(res.code)
			end
			api.close()
		end, { variant = "good", width = math.min(260, api.contentW), height = 64, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), breathe = true, size = Kit.type("heading") })
		Kit.enter({ Kit.holder(card), btnRow }, api)
	end,
}
