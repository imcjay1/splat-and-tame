--!strict
-- Gate confirm card: opens a stage through UnlockStage. Opened by a legacy IslandUnlockOffer notify (an island is its
-- first stage) or with { stageId }.
local Copy = require(script.Parent.Parent.Copy)
local Deps = require(script.Parent.Parent.Deps)
local Format = require(script.Parent.Parent.Format)
local StageActions = require(script.Parent.Parent.StageActions)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)

local C = Theme.colours :: any

return {
	title = Copy.panels.unlockTitle,
	accent = "button",
	icon = "island",
	
	watch = {},
	render = function(content: Instance, api: any, args: any)
		-- a stage gate, or (legacy IslandUnlockOffer) an island's first stage
		local stageId = if args and args.stageId then args.stageId elseif args and args.islandId then args.islandId .. "_01" else nil
		local island = if stageId and Deps.stages.byId[stageId] then Deps.stages.byId[stageId] else nil
		if not island then
			api.close()
			return
		end
		local coins = if args and type(args.coins) == "number" then args.coins else 0
		local text = if coins > 0
			then Copy.render(Copy.panels.unlockBody, { stage = island.displayName, cost = Format.coins(coins) })
			else Copy.render(Copy.panels.unlockFree, { stage = island.displayName })
		local card = Kit.card(content, 96, nil, 1)
		local l = Kit.label(card, text, Kit.type("heading"), C.text, Enum.TextXAlignment.Center, true)
		l.Size = UDim2.new(1, -24, 1, 0)
		l.Position = UDim2.fromOffset(12, 0)
		l.ZIndex = 5
		local btnRow = Kit.row(content, math.max(64, api.minTouch + 8), 2)
		local w = math.min(180, math.floor((api.contentW - 12) / 2))
		Kit.action(btnRow, api, Copy.panels.unlockButton, true, function()
			StageActions.unlock(island.id)
			api.close()
		end, { variant = "good", width = w, height = api.minTouch, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(0.5, -6, 0, 0), size = Kit.type("heading"), breathe = true })
		Kit.action(btnRow, api, Copy.panels.unlockLater, true, api.close, { variant = "neutral", width = w, height = api.minTouch, Position = UDim2.new(0.5, 6, 0, 0), size = Kit.type("heading") })
		Kit.enter({ Kit.holder(card), btnRow }, api)
	end,
}
