--!strict
-- OfferTrigger handling. The server decides WHEN an offer may show; the UI decides how. As a second guard the
-- UI itself never shows a paid offer before the pen has been full this session and 8 minutes of play, and never
-- prompts a product whose robloxId is 0. Roblox runtime.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Audio = require(script.Parent.Audio)
local ClientEvents = require(script.Parent.ClientEvents)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.UiKit)

local Offers = {}

local C = Theme.colours
local startedAt = os.clock()
local penWasFull = false
local card: Frame
local titleLabel: TextLabel
local bodyLabel: TextLabel
local buyButton: any
local current: any = nil

local function minutesPlayed(): number
	return (os.clock() - startedAt) / 60
end

local function hide()
	card.Visible = false
	current = nil
end

function Offers.applyLayout(info: any, sideRect: { x: number, w: number })
	-- bottom-left, to the right of the side buttons so it never covers them
	card.Position = UDim2.fromOffset(sideRect.x + sideRect.w + 8, info.viewH - info.margin.bottom - 8)
	card.Size = UDim2.fromOffset(math.min(300, info.viewW * 0.45), 132)
	buyButton.Size = UDim2.fromOffset(120, info.minTouch)
end

function Offers.show(offerId: string, reason: string)
	local product = Deps.Config.ProductById[offerId]
	if not product or product.robloxId <= 0 then
		return -- unknown id or not for sale yet: never prompt
	end
	local state = ClientState.get()
	if not state then
		return
	end
	local full = penWasFull or #state.pen >= (state.penCapacity or math.huge)
	if not full or minutesPlayed() < Deps.Config.Economy.offers.minMinutesPlayed then
		return
	end
	current = product
	titleLabel.Text = product.displayName
	bodyLabel.Text = Copy.render(Copy.panels.shopPrice, { price = product.priceRobux })
	card.Visible = true
	Ui.tween(card, 0.25, { BackgroundTransparency = 0 })
	Audio.play("uiOpen", 0.7)
	Deps.Net.send("ClientEvent", "OfferShown", ClientEvents.offerShown(minutesPlayed(), offerId, reason))
	task.delay(20, function()
		if current == product then
			hide()
		end
	end)
end

function Offers.init(root: Instance)
	card = Ui.frame({ Name = "Offer", AnchorPoint = Vector2.new(0, 1), BackgroundColor3 = Ui.rgb(C.panel), Visible = false, ZIndex = 6 }, root)
	Ui.corner(card, Theme.radius.normal)
	Ui.stroke(card, Theme.stroke.thick, C.coin)
	local header = Ui.text({ text = Copy.panels.offerTitle, size = 16, colour = C.muted, Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 4), align = Enum.TextXAlignment.Left, ZIndex = 7 }, card)
	header.TextTransparency = 0
	titleLabel = Ui.text({ text = "", size = 22, Size = UDim2.new(1, -16, 0, 28), Position = UDim2.fromOffset(8, 26), align = Enum.TextXAlignment.Left, ZIndex = 7 }, card)
	bodyLabel = Ui.text({ text = "", size = 18, colour = C.coin, Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 54), align = Enum.TextXAlignment.Left, ZIndex = 7 }, card)
	buyButton = Ui.button({
		text = Copy.buttons.buy, fill = C.good, width = 120, size = 20, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, -6), ZIndex = 7,
		onClick = function()
			local p = current
			if p and p.robloxId > 0 then
				Deps.Net.send("ClientEvent", "OfferClicked", ClientEvents.offerClicked(minutesPlayed(), p.id))
				if p.kind == "Pass" then
					MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, p.robloxId)
				else
					MarketplaceService:PromptProductPurchase(Players.LocalPlayer, p.robloxId)
				end
			end
			hide()
		end,
	}, card)
	local dismiss = Ui.button({ text = Copy.panels.offerNoThanks, fill = 0x7A7FA8, width = 120, size = 18, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -8, 1, -6), ZIndex = 7, onClick = hide }, card)
	dismiss.Name = "Dismiss"
	ClientState.onChanged("pen", function()
		local state = ClientState.get()
		if state and #state.pen >= (state.penCapacity or math.huge) then
			penWasFull = true
		end
	end)
end

return Offers
