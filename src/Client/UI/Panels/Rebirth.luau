--!strict
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Ui = require(script.Parent.Parent.UiKit)
local Kit = require(script.Parent.Kit)
local Layout = require(script.Parent.Parent.Layout)

local C = Theme.colours
local confirmUntil = 0

return {
	title = Copy.panels.rebirthTitle,
	watch = { "coins", "rebirths" },
	render = function(content: Instance, api: any, _args: any)
		local state = api.state()
		local v = PanelModels.rebirth(state, api.config.Economy, api.rebirthCosts)
		-- Now / after comparison card, then the explanation, cost and progress, so the panel fills its height
		-- row heights come from Layout.rebirthRows so the button always fits above the bottom edge
		local rr = Layout.rebirthRows((api.contentH or 360) - 8, api.minTouch)
		local card = Kit.card(content, rr.card, nil, 1)
		local function half(x: number, title: string, value: number, colour: number)
			local label = Ui.text({ text = title, size = 18, colour = C.muted, Size = UDim2.fromScale(0.5, 0.28), Position = UDim2.fromScale(x, 0.06) }, card)
			label.TextScaled = true
			Ui.make("UITextSizeConstraint", { MaxTextSize = 18, MinTextSize = 10 }, label)
			local big = Ui.text({ text = Copy.render(Copy.panels.rebirthTimes, { value = Format.value(value) }), size = 40, colour = colour, Size = UDim2.fromScale(0.5, 0.56), Position = UDim2.fromScale(x, 0.36) }, card)
			big.TextScaled = true
			Ui.make("UITextSizeConstraint", { MaxTextSize = 40, MinTextSize = 14 }, big)
		end
		half(0, Copy.panels.rebirthNowLabel, v.multiplier, C.white)
		half(0.5, Copy.panels.rebirthAfterLabel, v.nextMultiplier, C.good)
		if rr.count > 0 then
			local count = Kit.row(content, rr.count, 2)
			Kit.label(count, Copy.render(Copy.panels.rebirthCount, { count = v.count }), 18, C.muted, Enum.TextXAlignment.Center)
		end
		local body = Kit.row(content, rr.body, 3)
		Kit.label(body, Copy.render(Copy.panels.rebirthBody, { next = Format.value(v.nextMultiplier) }), 19, C.text, Enum.TextXAlignment.Center, true)
		local cost = Kit.row(content, rr.cost, 4)
		Kit.label(cost, Copy.render(Copy.panels.rebirthCost, { cost = Format.coins(v.cost) }), 26, if v.canAfford then C.good else C.bad, Enum.TextXAlignment.Center)
		local barRow = Kit.row(content, rr.bar, 5)
		Kit.bar(barRow, v.ratio, if v.canAfford then C.good else C.buttonAlt)
		local btnRow = Kit.row(content, rr.button, 6)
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
