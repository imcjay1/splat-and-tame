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
local Blocks7 = require(script.Parent.Blocks7)
local ShopModel = require(script.Parent.ShopModel)
local Theme7 = require(script.Parent.Theme7)

local Offers = {}

local T = Theme7
local Present = require(script.Parent.Present)
local Cursor = require(script.Parent.Cursor)
local artHost: Frame
local priceLabel: TextLabel? = nil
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

-- UI pass 7: an offer is a centre moment like any other, so it takes its turn in the presentation queue (Present)
-- at LOW priority: it never shows over a card, a reveal or an open panel, and it waits behind everything else.
local presentDone: (() -> ())? = nil

local function hide()
	local done = presentDone
	presentDone = nil
	if card.Visible then
		Motion.cancelAll(card)
		Motion.cancelAll(timerFill)
		card.Visible = false
		Cursor.release("offer")
	end
	current = nil
	if done then
		done() -- the centre is free: the queue moves on
	end
end

function Offers.applyLayout(info: any, sideRect: { x: number, w: number })
	-- centre of the screen: it is shown through Present, alone (it used to sit bottom-left beside the HUD buttons)
	local _ = sideRect
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromOffset(math.floor(info.viewW / 2), math.floor(info.viewH / 2))
	card.Size = UDim2.fromOffset(math.min(360, info.viewW * 0.6), 150 + math.max(0, info.minTouch - 44))
end

local present: (any, string, string) -> ()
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
	-- a stale offer is worthless: if its turn has not come within a minute it is dropped
	Present.enqueue({
		id = "offer:" .. offerId, priority = Present.priority.low, ttl = 60, maxSeconds = OFFER_SECS + 5,
		show = function(done: () -> ())
			presentDone = done
			present(product, offerId, reason)
		end,
		hide = function()
			presentDone = nil
			hide()
		end,
	})
end

present = function(product: any, offerId: string, reason: string)
	current = product
	kickerLabel.Text = (Copy.offerKickers :: any)[reason] or Copy.panels.offerTitle
	titleLabel.Text = product.displayName
	bodyLabel.Text = ((Copy.ui7shop :: any).short :: any)[product.id] or ""
	if priceLabel then
		priceLabel.Text = tostring(product.priceRobux)
	end
	-- the product's own art on its colour tile, as on its shop card
	artHost:ClearAllChildren()
	Blocks7.artTile(artHost, ShopModel.TILE[product.id] or "gold", { Size = UDim2.fromScale(1, 1), ZIndex = 7 })
	Blocks7.art(artHost, ShopModel.artKey(product.id, Blocks7.hasIcon), 76, { Position = UDim2.new(0.5, 0, 1, 2), ZIndex = 8 })
	card.Visible = true
	Cursor.hold("offer") -- PC: the pointer is free while the card and its buttons are up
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
	-- Paintbox mini shop card (brand book 10): white card block, the product's art tile on the left, the reason, the
	-- name and its one line, the gold Robux price button, a quiet No thanks, and an orange timer bar (timers are orange)
	local holder, f = Blocks7.block(root, {
		radius = T.component.shopCard.radius, outline = T.component.shopCard.outline, edge = T.component.shopCard.edge,
		Size = UDim2.fromOffset(320, 150), AnchorPoint = Vector2.new(0, 1), ZIndex = 6, Name = "Offer", bevel = false,
	})
	holder.Visible = false
	card, face = holder, f
	artHost = Instance.new("Frame")
	artHost.Name = "Art"
	artHost.BackgroundTransparency = 1
	artHost.Position = UDim2.fromOffset(10, 10)
	artHost.Size = UDim2.fromOffset(84, 84)
	artHost.ZIndex = 7
	artHost.Parent = f
	kickerLabel = Blocks7.text(f, { text = Copy.panels.offerTitle, token = "label", colour = T.colours.inkSoft, align = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -112, 0, 20), Position = UDim2.fromOffset(104, 8), ZIndex = 7, fit = true })
	titleLabel = Blocks7.text(f, { text = "", token = "heading", align = Enum.TextXAlignment.Left, Size = UDim2.new(1, -112, 0, 28),
		Position = UDim2.fromOffset(104, 28), ZIndex = 7, fit = true })
	bodyLabel = Blocks7.text(f, { text = "", token = "label", colour = T.colours.inkSoft, align = Enum.TextXAlignment.Left, Size = UDim2.new(1, -112, 0, 20),
		Position = UDim2.fromOffset(104, 56), ZIndex = 7, fit = true })
	local track = Blocks7.well(f, { Size = UDim2.new(1, -112, 0, 10), Position = UDim2.fromOffset(104, 82), ZIndex = 7, Name = "Timer", radius = 999 })
	timerFill = Instance.new("Frame")
	timerFill.Name = "Fill"
	timerFill.BorderSizePixel = 0
	timerFill.BackgroundColor3 = Blocks7.rgb(T.accent.orange.base)
	timerFill.Size = UDim2.fromScale(1, 1)
	timerFill.ZIndex = 8
	local tc = Instance.new("UICorner")
	tc.CornerRadius = UDim.new(1, 0)
	tc.Parent = timerFill
	timerFill.Parent = track
	local btnH = T.pick(T.component.button.height.small, nil) + 4
	local _, buy = Blocks7.button(f, { variant = "premium", text = "0", robux = true, token = "button", Size = UDim2.new(0.5, -14, 0, btnH),
		Position = UDim2.new(0, 10, 1, -8), AnchorPoint = Vector2.new(0, 1), ZIndex = 7, audio = Audio,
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
		end })
	buyButton = buy
	priceLabel = buy:FindFirstChild("Label", true) :: TextLabel?
	local dismissHolder = Blocks7.button(f, { variant = "quiet", text = Copy.panels.offerNoThanks, token = "label", Size = UDim2.new(0.5, -14, 0, btnH),
		Position = UDim2.new(1, -10, 1, -8), AnchorPoint = Vector2.new(1, 1), ZIndex = 7, audio = Audio, onClick = hide })
	dismissHolder.Name = "Dismiss"
	ClientState.onChanged("pen", function()
		local state = ClientState.get()
		if state and #state.pen >= (state.penCapacity or math.huge) then
			penWasFull = true
		end
	end)
end

return Offers
