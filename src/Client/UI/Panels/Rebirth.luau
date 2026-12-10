--!strict
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Ui = require(script.Parent.Parent.UiKit)
local Kit = require(script.Parent.Kit)

local C = Theme.colours
local confirmUntil = 0

return {
	title = Copy.panels.rebirthTitle,
	watch = { "coins", "rebirths" },
	render = function(content: Instance, api: any, _args: any)
		local state = api.state()
		local v = PanelModels.rebirth(state, api.config.Economy, api.rebirthCosts)
		-- Now / after comparison card, then the explanation, cost and progress, so the panel fills its height
		local card = Kit.card(content, 104, nil, 1)
		local function half(x: number, title: string, value: number, colour: number)
			Ui.text({ text = title, size = 18, colour = C.muted, Size = UDim2.new(0.5, 0, 0, 26), Position = UDim2.new(x, 0, 0, 10) }, card)
			local big = Ui.text({ text = Copy.render(Copy.panels.rebirthTimes, { value = Format.value(value) }), size = 40, colour = colour, Size = UDim2.new(0.5, 0, 0, 48), Position = UDim2.new(x, 0, 0, 38) }, card)
			big.TextScaled = true
			Ui.make("UITextSizeConstraint", { MaxTextSize = 40, MinTextSize = 14 }, big)
		end
		half(0, Copy.panels.rebirthNowLabel, v.multiplier, C.white)
		half(0.5, Copy.panels.rebirthAfterLabel, v.nextMultiplier, C.good)
		local count = Kit.row(content, 24, 2)
		Kit.label(count, Copy.render(Copy.panels.rebirthCount, { count = v.count }), 18, C.muted, Enum.TextXAlignment.Center)
		local body = Kit.row(content, 64, 3)
		Kit.label(body, Copy.render(Copy.panels.rebirthBody, { next = Format.value(v.nextMultiplier) }), 19, C.text, Enum.TextXAlignment.Center, true)
		local cost = Kit.row(content, 34, 4)
		Kit.label(cost, Copy.render(Copy.panels.rebirthCost, { cost = Format.coins(v.cost) }), 26, if v.canAfford then C.good else C.bad, Enum.TextXAlignment.Center)
		local barRow = Kit.row(content, 22, 5)
		Kit.bar(barRow, v.ratio, if v.canAfford then C.good else C.buttonAlt)
		local btnRow = Kit.row(content, api.minTouch + 8, 6)
		local confirming = os.clock() < confirmUntil
		local b = Kit.action(btnRow, api, if confirming then "Tap again to confirm" else Copy.panels.rebirthNow, v.canAfford, function()
			if os.clock() < confirmUntil then
				confirmUntil = 0
				local res = api.net.invoke("Rebirth")
				if res.ok then
					local d = res.data or {}
					api.toasts.show("RebirthDone", { rebirths = d.rebirths or "", multiplier = Format.value(d.multiplier or 0) })
					api.close()
				else
					api.toasts.showCode(res.code)
				end
			else
				confirmUntil = os.clock() + 3
				api.refresh()
				task.delay(3.05, api.refresh)
			end
		end, C.warn)
		b.AnchorPoint = Vector2.new(0.5, 0)
		b.Position = UDim2.fromScale(0.5, 0)
		b.Size = UDim2.fromOffset(260, api.minTouch)
	end,
}
