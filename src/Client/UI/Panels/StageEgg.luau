--!strict
-- Egg altar confirm card (Outpost and Summit stages): the stage egg, its price against your coins, and Buy. The server
-- checks distance, stock and the pen, and answers with a TameResult that plays the normal reveal.
local Copy = require(script.Parent.Parent.Copy)
local Deps = require(script.Parent.Parent.Deps)
local Format = require(script.Parent.Parent.Format)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Ui: any = require(script.Parent.Parent.UiKit)

local C = Theme.colours :: any

return {
	title = Copy.stage.eggTitle,
	accent = "pink",
	icon = "pod",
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
		local card = Kit.card(content, 130, nil, 1)
		local ic = Ui.icon("pod", 56, Theme.grad.pink.top, card)
		ic.AnchorPoint = Vector2.new(0, 0.5)
		ic.Position = UDim2.new(0, 14, 0.5, 0)
		ic.ZIndex = 5
		Kit.fit(card, egg.displayName, Kit.type("title"), C.white, Enum.TextXAlignment.Left, UDim2.new(1, -100, 0, 34), UDim2.fromOffset(84, 10)).ZIndex = 5
		local body = Ui.text({ text = Copy.render(Copy.stage.eggBody, { egg = egg.displayName }), size = Kit.type("body"), wrapped = true, colour = C.muted, outline = false, align = Enum.TextXAlignment.Left, Size = UDim2.new(1, -100, 0, 44), Position = UDim2.fromOffset(84, 46), ZIndex = 5 }, card)
		body.TextYAlignment = Enum.TextYAlignment.Top
		local price = Ui.coin(20, card)
		price.Position = UDim2.new(0, 84, 1, -30)
		price.ZIndex = 5
		Kit.fit(card, Format.coins(egg.price) .. "   " .. Copy.render(Copy.stage.eggLuck, { luck = egg.luckBonus }), Kit.type("body"), if afford then Theme.grad.good.top else C.muted, Enum.TextXAlignment.Left, UDim2.new(1, -120, 0, 22), UDim2.fromOffset(110, 98)).ZIndex = 5
		local row = Kit.row(content, math.max(64, api.minTouch + 8), 2)
		local w = math.min(190, math.floor((api.contentW - 12) / 2))
		Kit.action(row, api, Copy.stage.eggBuy, afford and unlocked, function()
			local res = api.net.invoke("BuyStageEgg", stage.id)
			if res.ok then
				api.close()
				api.playTame(res.data)
			else
				api.toasts.show((Copy.stageEggCodeToKey :: any)[res.code] or "Busy")
			end
		end, { variant = "good", width = w, height = api.minTouch, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(0.5, -6, 0, 0), size = Kit.type("heading"), breathe = afford and unlocked })
		Kit.action(row, api, Copy.panels.unlockLater, true, api.close, { variant = "neutral", width = w, height = api.minTouch, Position = UDim2.new(0.5, 6, 0, 0), size = Kit.type("heading") })
		Kit.enter({ Kit.holder(card), row }, api)
	end,
}
