--!strict
-- For whoever draws a gate board (signs agent, premium12) or a gate prompt: the "Open this gate" button.
--
--   local GateOffer = require(<Client.UI>.Store.GateOffer)
--   local offer = GateOffer.get(stageId)   -- nil = draw no button
--   if offer then button.Text = offer.label .. offer.priceText ; button.Activated:Connect(offer.press) end
--   local stop = GateOffer.onChanged(function() redraw() end)
--
-- get() returns a table only when everything about the gate is met but the coins, the ticket can be bought by this
-- player, and its live price is known (or a ticket is already saved: then `saved` is true, priceText is "" and press
-- uses it without paying). The price must be on the button: never draw the button without priceText unless `saved`.

local UI = script.Parent.Parent
local ClientState = require(UI.ClientState)
local Prices = require(script.Parent.Prices)
local StageModel = require(UI.StageModel)
local StoreCopy = require(script.Parent.StoreCopy)
local StoreState = require(script.Parent.StoreState)
local Deps = require(UI.Deps)

local GateOffer = {}

export type Offer = { itemId: string, label: string, price: number?, priceText: string, saved: boolean, press: () -> () }

-- Everything but the coins is met, and this is the next gate. The server checks both again (StorePrompt: Locked).
local function onlyCoinsMissing(stageId: string): boolean
	local s = ClientState.get()
	local stage = Deps.Config.StageById[stageId]
	if s == nil or stage == nil then
		return false
	end
	local nextStage = StageModel.nextLocked(s, Deps.stages)
	if nextStage == nil or nextStage.id ~= stageId then
		return false
	end
	local gate = StageModel.gateView(s, stage, ClientState.coinsNow(), { creatures = Deps.Config.Creatures, rarityById = Deps.Config.RarityById })
	return gate.othersOk and not gate.affordable
end

function GateOffer.get(stageId: string): Offer?
	if not onlyCoinsMissing(stageId) then
		return nil
	end
	local t = StoreState.ticket(stageId)
	if t == nil then
		return nil
	end
	local price = Prices.get(t.id)
	if price == nil and not t.saved then
		Prices.load({ t.id }) -- onChanged fires when it is known
		return nil
	end
	return {
		itemId = t.id, label = if t.saved then StoreCopy.gate.saved else StoreCopy.gate.open, price = price, saved = t.saved,
		priceText = if t.saved or price == nil then "" else tostring(price),
		press = function()
			if t.saved then
				task.spawn(StoreState.use, "Gate", { stageId = stageId })
			else
				task.spawn(StoreState.buy, t.id, "gate", { stageId = stageId })
			end
		end,
	}
end

-- fn runs when an offer may have changed (coins and stages come through ClientState as usual). Returns a disconnect.
function GateOffer.onChanged(fn: () -> ()): () -> ()
	local key = {}
	Prices.onChanged(key, fn)
	local off = ClientState.onChanged("store", function()
		fn()
	end)
	return function()
		Prices.onChanged(key, nil)
		off()
	end
end

return GateOffer
