--!strict
-- Egg altar confirm card (Outpost and Summit stages): the stage egg, its price against your coins, and Buy. The server
-- checks distance, stock and the pen, and answers with a TameResult that plays the egg hatch (pass 9).
local Copy = require(script.Parent.Parent.Copy)
local Deps = require(script.Parent.Parent.Deps)
local Format = require(script.Parent.Parent.Format)
local Blocks7 = require(script.Parent.Parent.Blocks7)
local Theme7 = require(script.Parent.Parent.Theme7)
local Kit = require(script.Parent.Kit)
local ShopModel = require(script.Parent.Parent.ShopModel)

local T = Theme7

return {
	title = Copy.stage.eggTitle,
	accent = "pink",
	feature = "eggs",
	icon = "egg",
	watch = { "coins", "stages" },
	render = function(content: Instance, api: any, args: any)
		local stage = if args and args.stageId then Deps.stages.byId[args.stageId] else nil
		local egg = if stage and stage.eggId then api.config.StageEggById[stage.eggId] else nil
		if not stage or not egg then
			api.close()
			return
		end
		local unlocked = Deps.StageModel.isUnlocked(api.state(), stage.id)
		local afford = api.coins() >= egg.price
		-- the egg on a pink tile with the burst, its name and line, and the price chip (red onLight when short)
		local form = api.form
		local card = Kit.card(content, 136, nil, 1)
		local tile = Blocks7.artTile(card, "pink", { Size = UDim2.fromOffset(110, 110), Position = UDim2.fromOffset(12, 12), ZIndex = 4 })
		Blocks7.art(tile, ShopModel.eggArt(egg.id, Blocks7.Icons7), 100, { Position = UDim2.new(0.5, 0, 1, -2), ZIndex = 5 })
		Blocks7.text(card, { text = egg.displayName, token = "heading", form = form, align = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -150, 0, 30), Position = UDim2.fromOffset(136, 10), ZIndex = 5, fit = true })
		Blocks7.text(card, { text = Copy.render(Copy.stage.eggBody, { egg = egg.displayName }), token = "body", form = form, colour = T.colours.inkSoft,
			wrap = true, align = Enum.TextXAlignment.Left, yAlign = Enum.TextYAlignment.Top, Size = UDim2.new(1, -150, 0, 44), Position = UDim2.fromOffset(136, 42), ZIndex = 5 })
		local chips = Instance.new("Frame")
		chips.BackgroundTransparency = 1
		chips.Position = UDim2.fromOffset(136, 92)
		chips.Size = UDim2.new(1, -150, 0, 34)
		chips.ZIndex = 5
		local list = Instance.new("UIListLayout")
		list.FillDirection = Enum.FillDirection.Horizontal
		list.Padding = UDim.new(0, 8)
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Parent = chips
		chips.Parent = card
		Blocks7.chip(chips, { text = Format.coins(egg.price), icon = "coin", ramp = if afford then "gold" else "paper", form = form, LayoutOrder = 1 })
		Blocks7.chip(chips, { text = Copy.render(Copy.stage.eggLuck, { luck = egg.luckBonus }), icon = "stat_luck", ramp = "paper", form = form, LayoutOrder = 2 })
		local row = Kit.row(content, math.max(64, api.minTouch + 8), 2)
		local w = math.min(190, math.floor((api.contentW - 12) / 2))
		Kit.action(row, api, Copy.stage.eggBuy, afford and unlocked, function()
			local res = api.net.invoke("BuyStageEgg", stage.id)
			if res.ok then
				api.close()
				api.playTame(res.data, { mode = "one", eggId = egg.id, art = ShopModel.eggArt(egg.id, Blocks7.Icons7) })
			else
				api.toasts.show((Copy.stageEggCodeToKey :: any)[res.code] or "Busy")
			end
		end, { variant = "good", width = w, height = api.minTouch, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(0.5, -6, 0, 0), size = Kit.type("heading"), breathe = afford and unlocked })
		Kit.action(row, api, Copy.panels.unlockLater, true, api.close, { variant = "neutral", width = w, height = api.minTouch, Position = UDim2.new(0.5, 6, 0, 0), size = Kit.type("heading") })
		Kit.enter({ Kit.holder(card), row }, api)
	end,
}
