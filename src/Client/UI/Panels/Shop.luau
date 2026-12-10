--!strict
-- Lists Config.Products. A product with robloxId 0 is never prompted: it shows "Coming soon".
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local ClientEvents = require(script.Parent.Parent.ClientEvents)
local sessionStart = os.clock()
local Copy = require(script.Parent.Parent.Copy)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Ui = require(script.Parent.Parent.UiKit)
local Kit = require(script.Parent.Kit)

local C = Theme.colours

local function prompt(row: any, api: any)
	if row.robloxId <= 0 then
		return -- belt and braces: PanelModels already marks these as not buyable
	end
	api.net.send("ClientEvent", "OfferClicked", ClientEvents.offerClicked((os.clock() - sessionStart) / 60, row.id))
	if row.kind == "Pass" then
		MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, row.robloxId)
	else
		MarketplaceService:PromptProductPurchase(Players.LocalPlayer, row.robloxId)
	end
end

return {
	title = Copy.panels.shopTitle,
	watch = { "passes" },
	render = function(content: Instance, api: any, _args: any)
		local rows = PanelModels.shop(api.config.Products, api.state().passes, Copy.shopBlurbs)
		for i, row in rows do
			local card = Kit.card(content, api.minTouch + 36, nil, i)
			local name = Ui.text({ text = row.name, size = 24, align = Enum.TextXAlignment.Left, Size = UDim2.new(0.55, 0, 0.4, 0), Position = UDim2.new(0, 12, 0, 6) }, card)
			name.TextScaled = true
			Ui.make("UITextSizeConstraint", { MaxTextSize = 24, MinTextSize = 12 }, name)
			local blurb = Ui.text({ text = row.blurb, size = 14, wrapped = true, align = Enum.TextXAlignment.Left, colour = C.muted, outline = false, Size = UDim2.new(0.58, 0, 0.5, 0), Position = UDim2.new(0, 12, 0.45, 0) }, card)
			blurb.TextScaled = true
			Ui.make("UITextSizeConstraint", { MaxTextSize = 15, MinTextSize = 9 }, blurb)
			local label = if row.owned then Copy.panels.shopOwned elseif row.buyable then Copy.render(Copy.panels.shopPrice, { price = row.price }) else Copy.panels.shopComingSoon
			local b = Kit.action(card, api, label, row.buyable, function()
				prompt(row, api)
			end, C.good)
			b.AnchorPoint = Vector2.new(1, 1)
			b.Position = UDim2.new(1, -10, 1, -8)
			if not row.buyable and not row.owned then
				-- not on sale yet: the price still shows above the button
				local price = Ui.text({ text = Copy.render(Copy.panels.shopPrice, { price = row.price }), size = 16, align = Enum.TextXAlignment.Right, colour = C.muted, outline = false, Size = UDim2.fromOffset(150, 20), Position = UDim2.new(1, -10, 0, 6), AnchorPoint = Vector2.new(1, 0) }, card)
				price.TextTransparency = 0.1
			end
			b.Size = UDim2.fromOffset(150, api.minTouch)
			b.TextSize = 18
		end
	end,
}
