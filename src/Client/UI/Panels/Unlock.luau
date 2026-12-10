--!strict
-- Confirm card opened by the server's IslandUnlockOffer notify (player touched a gate they can afford).
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)

local C = Theme.colours

return {
	title = Copy.panels.unlockTitle,
	watch = {},
	render = function(content: Instance, api: any, args: any)
		local island = if args and args.islandId then api.config.IslandById[args.islandId] else nil
		if not island then
			api.close()
			return
		end
		local coins = if args and type(args.coins) == "number" then args.coins else 0
		local text = if coins > 0
			then Copy.render(Copy.panels.unlockBody, { island = island.displayName, cost = Format.coins(coins) })
			else Copy.render(Copy.panels.unlockFree, { island = island.displayName })
		local body = Kit.row(content, 70, 1)
		Kit.label(body, text, 24, C.text, Enum.TextXAlignment.Center, true)
		local btnRow = Kit.row(content, api.minTouch, 2)
		local yes = Kit.action(btnRow, api, Copy.panels.unlockButton, true, function()
			local res = api.net.invoke("UnlockIsland", island.id)
			if res.ok then
				api.toasts.show("IslandUnlocked", { island = island.displayName })
			else
				api.toasts.showCode(res.code)
			end
			api.close()
		end, C.good)
		yes.AnchorPoint = Vector2.new(1, 0)
		yes.Position = UDim2.new(0.5, -6, 0, 0)
		yes.Size = UDim2.fromOffset(180, api.minTouch)
		local no = Kit.action(btnRow, api, Copy.panels.unlockLater, true, api.close, 0x7A7FA8)
		no.Position = UDim2.new(0.5, 6, 0, 0)
		no.Size = UDim2.fromOffset(180, api.minTouch)
	end,
}
