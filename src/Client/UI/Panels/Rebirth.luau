--!strict
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)

local C = Theme.colours
local confirmUntil = 0

return {
	title = Copy.panels.rebirthTitle,
	watch = { "coins", "rebirths" },
	render = function(content: Instance, api: any, _args: any)
		local state = api.state()
		local v = PanelModels.rebirth(state, api.config.Economy, api.rebirthCosts)
		local cur = Kit.row(content, 28, 1)
		Kit.label(cur, Copy.render(Copy.panels.rebirthCurrent, { count = v.count, multiplier = Format.value(v.multiplier) }), 20, C.coin, Enum.TextXAlignment.Center)
		local body = Kit.row(content, 80, 2)
		Kit.label(body, Copy.render(Copy.panels.rebirthBody, { next = Format.value(v.nextMultiplier) }), 19, C.text, Enum.TextXAlignment.Center, true)
		local cost = Kit.row(content, 24, 3)
		Kit.label(cost, Copy.render(Copy.panels.rebirthCost, { cost = Format.coins(v.cost) }), 22, if v.canAfford then C.good else C.bad, Enum.TextXAlignment.Center)
		local barRow = Kit.row(content, 18, 4)
		Kit.bar(barRow, v.ratio, if v.canAfford then C.good else C.buttonAlt)
		local btnRow = Kit.row(content, api.minTouch, 5)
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
