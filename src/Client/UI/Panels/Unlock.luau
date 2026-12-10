--!strict
-- Confirm card opened by the server's IslandUnlockOffer notify (player touched a gate they can afford).
-- The header takes the island's palette.
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)

local C = Theme.colours :: any

return {
	title = Copy.panels.unlockTitle,
	accent = "button",
	icon = "island",
	islandHeader = true,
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
		local card = Kit.card(content, 96, nil, 1)
		local l = Kit.label(card, text, Kit.type("heading"), C.text, Enum.TextXAlignment.Center, true)
		l.Size = UDim2.new(1, -24, 1, 0)
		l.Position = UDim2.fromOffset(12, 0)
		l.ZIndex = 5
		local btnRow = Kit.row(content, math.max(64, api.minTouch + 8), 2)
		local w = math.min(180, math.floor((api.contentW - 12) / 2))
		Kit.action(btnRow, api, Copy.panels.unlockButton, true, function()
			local res = api.net.invoke("UnlockIsland", island.id)
			if res.ok then
				api.toasts.show("IslandUnlocked", { island = island.displayName })
			else
				api.toasts.showCode(res.code)
			end
			api.close()
		end, { variant = "good", width = w, height = api.minTouch, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(0.5, -6, 0, 0), size = Kit.type("heading"), breathe = true })
		Kit.action(btnRow, api, Copy.panels.unlockLater, true, api.close, { variant = "neutral", width = w, height = api.minTouch, Position = UDim2.new(0.5, 6, 0, 0), size = Kit.type("heading") })
		Kit.enter({ Kit.holder(card), btnRow }, api)
	end,
}
