--!strict
-- Pop-up offers (docs/robux12.md D). The server decides WHEN and WHAT (Commerce/OfferLogic): this shows the card in its
-- turn. The card is quiet on purpose: one true line for the moment, the item, its live price, and "No thanks" the same
-- size as the price. No countdown. Both buttons sleep for the first 0.6 s, so a tap meant for the game buys nothing.
-- A random item's button opens its page, where the odds are. If nobody answers, the card leaves by itself and that
-- counts as nothing. A live price that has not loaded drops the offer rather than hiding the price.

local Audio = require(script.Parent.Audio)
local Blocks7 = require(script.Parent.Blocks7)
local ClientEvents = require(script.Parent.ClientEvents)
local Cursor = require(script.Parent.Cursor)
local Deps = require(script.Parent.Deps)
local Motion = require(script.Parent.Motion)
local Present = require(script.Parent.Present)
local Theme7 = require(script.Parent.Theme7)

local Store = script.Parent.Store
local Prices = require(Store.Prices)
local StoreCopy = require(Store.StoreCopy)
local StoreParts = require(Store.StoreParts)
local StoreState = require(Store.StoreState)

local Offers = {}

local T = Theme7
local ARM_SECONDS = 0.6
local STAY_SECONDS = 25
local PRICE_WAIT = 8
local WAIT_TURN = 60 -- a stale offer is worthless: dropped if its turn has not come

local root: GuiObject? = nil
local openShop: (any) -> () = function() end
local width, buttonH = 360, 52
local card: GuiObject? = nil
local presentDone: (() -> ())? = nil

local function leave()
	local c, done = card, presentDone
	card, presentDone = nil, nil
	if c ~= nil then
		Motion.cancelAll(c)
		c:Destroy()
		Cursor.release("offer")
	end
	if done ~= nil then
		done()
	end
end

local function answered(id: string, reason: string, answer: string)
	Deps.Net.send("ClientEvent", "OfferAnswered", ClientEvents.offerAnswered(StoreState.minutes(), id, reason, answer))
end

local function draw(id: string, reason: string, price: number)
	local parent = root
	if parent == nil then
		leave()
		return
	end
	local words = StoreState.words(id)
	local C = T.component.shopCard
	local h = 20 + 96 + 14 + buttonH + 18
	local holder, face = Blocks7.block(parent, { radius = C.radius, outline = C.outline, edge = C.edge, bevel = false, Name = "Offer",
		Size = UDim2.fromOffset(width, h), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 6 })
	card = holder
	StoreParts.picture(face, id, { Size = UDim2.fromOffset(96, 96), Position = UDim2.fromOffset(12, 12), ZIndex = 7 }, 82, true)
	local x, w = 120, width - 132
	local kicker = StoreCopy.fill((StoreCopy.offers :: any)[reason] or "", { date = Deps.Config.Store.seasonLabels[id] })
	Blocks7.text(face, { text = kicker, token = "label", colour = T.colours.inkSoft, align = Enum.TextXAlignment.Left, Size = UDim2.fromOffset(w, 20), Position = UDim2.fromOffset(x, 12), ZIndex = 7, fit = true })
	Blocks7.text(face, { text = words.name, token = "heading", align = Enum.TextXAlignment.Left, Size = UDim2.fromOffset(w, 28), Position = UDim2.fromOffset(x, 32), ZIndex = 7, fit = true })
	Blocks7.text(face, { text = words.short, token = "body", colour = T.colours.inkSoft, align = Enum.TextXAlignment.Left, wrap = true, yAlign = Enum.TextYAlignment.Top, Size = UDim2.fromOffset(w, 46), Position = UDim2.fromOffset(x, 60), ZIndex = 7, fit = true })

	local armedAt = os.clock() + ARM_SECONDS
	local half = UDim2.new(0.5, -18, 0, buttonH)
	Blocks7.button(face, { variant = "premium", text = tostring(math.floor(price)), robux = true, token = "button", Name = "Buy", Size = half, Position = UDim2.new(0, 12, 1, -14),
		AnchorPoint = Vector2.new(0, 1), ZIndex = 7, audio = Audio, onClick = function()
			if os.clock() < armedAt then
				return
			end
			Deps.Net.send("ClientEvent", "OfferClicked", ClientEvents.offerClicked(StoreState.minutes(), id))
			answered(id, reason, "buy")
			leave()
			if StoreState.random(id) then
				openShop({ tab = 1, item = id, source = "offer_" .. reason })
			else
				task.spawn(StoreState.buy, id, "offer_" .. reason)
			end
		end })
	Blocks7.button(face, { variant = "quiet", text = StoreCopy.offers.noThanks, token = "button", Name = "NoThanks", Size = half, Position = UDim2.new(1, -12, 1, -14),
		AnchorPoint = Vector2.new(1, 1), ZIndex = 7, audio = Audio, onClick = function()
			if os.clock() < armedAt then
				return
			end
			Deps.Net.send("OfferAnswer", id, "no")
			answered(id, reason, "no")
			leave()
		end })
	Cursor.hold("offer") -- PC: the pointer is free while the card is up
	Motion.pop(holder, { peak = 1.04 })
	Audio.play("uiOpen", 0.5)
	Deps.Net.send("ClientEvent", "OfferShown", ClientEvents.offerShown(StoreState.minutes(), id, reason))
	task.delay(STAY_SECONDS, function()
		if card == holder then
			answered(id, reason, "left")
			leave()
		end
	end)
end

-- OfferTrigger. The price is asked for first; the card waits its turn at low priority behind everything else.
function Offers.show(offerId: string, reason: string)
	if StoreState.stateOf(offerId) ~= "buy" then
		return -- bought meanwhile, off sale, or no id yet
	end
	Prices.load({ offerId })
	local deadline = os.clock() + PRICE_WAIT
	while Prices.get(offerId) == nil and os.clock() < deadline do
		task.wait(0.25)
	end
	if Prices.get(offerId) == nil then
		return
	end
	Present.enqueue({
		id = "offer:" .. offerId, priority = Present.priority.low, ttl = WAIT_TURN, maxSeconds = STAY_SECONDS + 5,
		show = function(done: () -> ())
			presentDone = done
			local price = Prices.get(offerId)
			if price == nil or StoreState.stateOf(offerId) ~= "buy" then
				leave()
				return
			end
			draw(offerId, reason, price)
		end,
		hide = function()
			presentDone = nil
			leave()
		end,
	})
end

function Offers.applyLayout(info: any, _sideRect: { x: number, w: number })
	width = math.floor(math.min(400, info.viewW * 0.8))
	buttonH = math.max(52, info.minTouch)
end

-- open(args): opens the shop panel (a random item's page).
function Offers.init(parent: GuiObject, open: (any) -> ())
	root, openShop = parent, open
end

return Offers
