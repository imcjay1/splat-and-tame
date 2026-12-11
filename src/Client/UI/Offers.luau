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
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.UiKit)

local Offers = {}

local C = Theme.colours
local startedAt = os.clock()
local penWasFull = false
local card: Frame
local titleLabel: TextLabel
local kickerLabel: TextLabel
local bodyLabel: TextLabel
local buyButton: any
local current: any = nil
local face: any
local timerFill: Frame
local OFFER_SECS = 20

local function minutesPlayed(): number
	return (os.clock() - startedAt) / 60
end

local function hide()
	if not card.Visible then
		current = nil
		return
	end
	current = nil
	Motion.cancelAll(card)
	Motion.cancelAll(timerFill)
	card.Visible = false
end

function Offers.applyLayout(info: any, sideRect: { x: number, w: number })
	-- bottom-left, to the right of the side buttons so it never covers them
	card.Position = UDim2.fromOffset(sideRect.x + sideRect.w + 8, info.viewH - info.margin.bottom - 8)
	card.Size = UDim2.fromOffset(math.min(300, info.viewW * 0.45), 140 + math.max(0, info.minTouch - 44))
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
	-- The pen-full gate only applies to pen offers; a gate-stuck offer needs just the minimum play time.
	if (not full and reason ~= "GateStuck") or minutesPlayed() < Deps.Config.Economy.offers.minMinutesPlayed then
		return
	end
	current = product
	kickerLabel.Text = (Copy.offerKickers :: any)[reason] or Copy.panels.offerTitle
	titleLabel.Text = product.displayName
	bodyLabel.Text = Copy.render(Copy.panels.shopPrice, { price = product.priceRobux })
	card.Visible = true
	Motion.pop(card, { peak = 1.06 })
	Motion.shine(face, { once = true })
	-- countdown bar drains over the offer's lifetime so the player sees it will leave
	timerFill.Size = UDim2.fromScale(1, 1)
	Motion.tween(timerFill, OFFER_SECS, "linear", { Size = UDim2.fromScale(0, 1) })
	Audio.play("uiOpen", 0.7)
	Deps.Net.send("ClientEvent", "OfferShown", ClientEvents.offerShown(minutesPlayed(), offerId, reason))
	task.delay(OFFER_SECS, function()
		if current == product then
			hide()
		end
	end)
end

function Offers.init(root: Instance)
	-- shop-card look: e3 surface with a gold rim; the holder is `card` so layout and pop act on it
	local holder, f = Ui.surface({ Name = "Offer", AnchorPoint = Vector2.new(0, 1), radius = Theme.radius.normal, elevation = 3, fill = "panel", stroke = Theme.stroke.thick, Visible = false, ZIndex = 6 }, root)
	card, face = holder, f
	local rim = f:FindFirstChildOfClass("UIStroke")
	if rim then
		rim.Color = Ui.rgb(C.coin)
	end
	kickerLabel = Ui.text({ text = Copy.panels.offerTitle, size = 16, colour = C.muted, Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 4), align = Enum.TextXAlignment.Left, ZIndex = 7 }, f)
	titleLabel = Ui.text({ text = "", size = 22, Size = UDim2.new(1, -16, 0, 28), Position = UDim2.fromOffset(8, 26), align = Enum.TextXAlignment.Left, ZIndex = 7 }, f)
	bodyLabel = Ui.text({ text = "", size = 18, colour = C.coin, Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 52), align = Enum.TextXAlignment.Left, ZIndex = 7 }, f)
	local track = Ui.make("Frame", { Name = "Timer", BackgroundColor3 = Ui.rgb(C.sunk), BorderSizePixel = 0, Size = UDim2.new(1, -16, 0, 6), Position = UDim2.fromOffset(8, 78), ZIndex = 7 }, f)
	Ui.pill(track)
	timerFill = Ui.make("Frame", { Name = "Fill", BackgroundColor3 = Ui.rgb(C.coin), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 8 }, track)
	Ui.pill(timerFill)
	buyButton = Ui.button({
		text = Copy.buttons.buy, variant = "good", width = 120, size = 20, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, -8), ZIndex = 7,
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
	}, f)
	local dismiss = Ui.button({ text = Copy.panels.offerNoThanks, variant = "neutral", width = 120, size = 18, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -8, 1, -8), ZIndex = 7, onClick = hide }, f)
	dismiss.Name = "Dismiss"
	ClientState.onChanged("pen", function()
		local state = ClientState.get()
		if state and #state.pen >= (state.penCapacity or math.huge) then
			penWasFull = true
		end
	end)
end

return Offers
