--!strict
-- Gate confirm card: opens a stage through UnlockStage. Opened by a legacy IslandUnlockOffer notify (an island is its
-- first stage) or with { stageId }.
local Copy = require(script.Parent.Parent.Copy)
local Deps = require(script.Parent.Parent.Deps)
local Format = require(script.Parent.Parent.Format)
local StageActions = require(script.Parent.Parent.StageActions)
local Blocks7 = require(script.Parent.Parent.Blocks7)
local Theme7 = require(script.Parent.Parent.Theme7)
local Kit = require(script.Parent.Kit)

local T = Theme7

return {
	title = Copy.panels.unlockTitle,
	accent = "button",
	feature = "unlock",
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
		-- the island's colour on a tile with its 3D island, then the line (brand book 2.3: island colours for gates)
		local isl = T.island[island.island] or T.island.Meadow
		local card = Kit.card(content, 120, nil, 1)
		local tile = Blocks7.artTile(card, "blue", { Size = UDim2.fromOffset(96, 96), Position = UDim2.fromOffset(12, 12), ZIndex = 4, top = isl.top, bottom = isl.primary })
		Blocks7.art(tile, "island", 84, { Position = UDim2.new(0.5, 0, 1, -4), ZIndex = 5 })
		Blocks7.text(card, { text = text, token = "heading", form = api.form, colour = T.colours.ink, wrap = true, align = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -136, 1, -16), Position = UDim2.fromOffset(124, 8), ZIndex = 5, fit = true })
		local btnRow = Kit.row(content, math.max(64, api.minTouch + 8), 2)
		local w = math.min(180, math.floor((api.contentW - 12) / 2))
		Kit.action(btnRow, api, Copy.panels.unlockButton, true, function()
			StageActions.unlock(island.id)
			api.close()
		end, { variant = "good", width = w, height = api.minTouch, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(0.5, -6, 0, 0), size = Kit.type("heading"), breathe = true })
		Kit.action(btnRow, api, Copy.panels.unlockLater, true, api.close, { variant = "neutral", width = w, height = api.minTouch, Position = UDim2.new(0.5, 6, 0, 0), size = Kit.type("heading") }) -- quiet: grey maps to the paper ramp in the ui7 kit
		Kit.enter({ Kit.holder(card), btnRow }, api)
	end,
}
