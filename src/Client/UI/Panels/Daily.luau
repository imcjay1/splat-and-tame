--!strict
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Ui = require(script.Parent.Parent.UiKit)
local Kit = require(script.Parent.Kit)

local C = Theme.colours

local function describe(d: any, api: any): string
	if d.kind == "Coins" then
		return Copy.render(Copy.panels.dailyCoins, { coins = Format.coins(d.amount or 0) })
	elseif d.kind == "LuckBoost" then
		return Copy.render(Copy.panels.dailyLuck, { minutes = d.minutes or 0 })
	end
	local egg = if d.eggId then api.config.EggById[d.eggId] else nil
	return Copy.render(Copy.panels.dailyEgg, { egg = if egg then egg.displayName else "Pod" })
end

return {
	title = Copy.panels.dailyTitle,
	watch = { "daily", "boosts" },
	render = function(content: Instance, api: any, _args: any)
		local state = api.state()
		local m = PanelModels.daily(state, api.config.Economy.dailyGift, os.time(), state.incomePerSecond or 0)
		local head = Kit.row(content, 28, 1)
		Kit.label(head, Copy.render(Copy.panels.dailyDay, { day = m.day }), 24, C.coin, Enum.TextXAlignment.Center)
		local grid = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 }, content)
		Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(104, 92), CellPadding = UDim2.fromOffset(8, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, grid)
		for _, d in m.days do
			local fill = if d.status == "claimed" then 0x2F6B3F elseif d.status == "today" then 0x6B5BFF else C.panelLight
			local cell = Ui.frame({ BackgroundColor3 = Ui.rgb(fill), LayoutOrder = d.day }, grid)
			Ui.corner(cell, 12)
			Ui.stroke(cell, 3, if d.status == "today" then C.coin else C.ink)
			Ui.text({ text = Copy.render(Copy.panels.dailyDay, { day = d.day }), size = 16, Size = UDim2.new(1, 0, 0.28, 0), Position = UDim2.fromScale(0, 0.04) }, cell)
			local body = Ui.text({ text = describe(d, api), size = 16, wrapped = true, Size = UDim2.new(1, -8, 0.6, 0), Position = UDim2.new(0, 4, 0.34, 0) }, cell)
			body.TextScaled = true
			Ui.make("UITextSizeConstraint", { MaxTextSize = 18, MinTextSize = 9 }, body)
		end
		local btnRow = Kit.row(content, api.minTouch, 3)
		local b = Kit.action(btnRow, api, if m.claimable then Copy.panels.dailyReady else Copy.panels.dailyClaimed, m.claimable, function()
			local res = api.net.invoke("ClaimDailyGift")
			if res.ok then
				api.toasts.show("DailyGiftClaimed")
			else
				api.toasts.showCode(res.code)
			end
		end, C.buttonAlt)
		b.AnchorPoint = Vector2.new(0.5, 0)
		b.Position = UDim2.fromScale(0.5, 0)
		b.Size = UDim2.fromOffset(280, api.minTouch)
	end,
}
