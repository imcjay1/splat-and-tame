--!strict
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)

local C = Theme.colours

return {
	title = Copy.panels.offlineTitle,
	watch = { "offline" },
	render = function(content: Instance, api: any, _args: any)
		local m = PanelModels.offline(api.state(), api.config.Economy.offlineMinSeconds)
		local body = Kit.row(content, 70, 1)
		Kit.label(body, Copy.render(Copy.panels.offlineBody, { coins = Format.coins(m.coins), away = Format.away(m.seconds) }), 24, C.text, Enum.TextXAlignment.Center, true)
		local btnRow = Kit.row(content, api.minTouch, 2)
		local b = Kit.action(btnRow, api, Copy.panels.offlineClaim, m.coins > 0, function()
			local res = api.net.invoke("ClaimOfflineEarnings")
			if res.ok then
				api.coinBurst(12)
				api.close()
			else
				api.toasts.showCode(res.code)
				api.close()
			end
		end, C.good)
		b.AnchorPoint = Vector2.new(0.5, 0)
		b.Position = UDim2.fromScale(0.5, 0)
		b.Size = UDim2.fromOffset(240, api.minTouch)
	end,
}
