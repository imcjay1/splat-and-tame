--!strict
-- The store as this player sees it: the save's store state turned into Logic/StoreView's view, and the one way to buy.
-- The server decides again (Server/Commerce/CommerceService) with the same StoreView, so nothing here can sell what it
-- should not.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent
local ClientEvents = require(UI.ClientEvents)
local ClientState = require(UI.ClientState)
local Deps = require(UI.Deps)
local Format = require(UI.Format)
local Toasts = require(UI.Toasts)
local Prices = require(script.Parent.Prices)
local StoreCopy = require(script.Parent.StoreCopy)
local StoreModel = require(script.Parent.StoreModel)

local Logic = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic")
local StoreView = require(Logic:WaitForChild("StoreView"))
local StorePod = require(Logic:WaitForChild("StorePod"))
local StoreHaul = require(Logic:WaitForChild("StoreHaul"))
local EconBudget = require(Logic:WaitForChild("EconBudget")) :: any

StoreModel.use(StoreCopy)

local StoreState = {}

local startedAt = os.clock()
local busy = false
local running: { [string]: number } = {} -- PaintStorm / CoinRush -> server time it ends

local function hasModel(modelKey: string): boolean
	if Prices.devOpen() then
		return true
	end
	for _, name in Deps.Config.Store.modelFolders do
		local folder = ReplicatedStorage:FindFirstChild(name)
		if folder ~= nil and folder:FindFirstChild(modelKey) ~= nil then
			return true
		end
	end
	return false
end

-- The store part of the save; an empty one until it has loaded.
function StoreState.store(): any
	local s = ClientState.get()
	return if s ~= nil and type(s.store) == "table" then s.store else nil
end

function StoreState.view(): StoreView.View
	local st = StoreState.store() or { owned = {}, trial = {}, restricted = true, pod = { pulls = {} }, day = { utc = 0, robux = 0, counts = {} }, tickets = {}, offlineOffer = 0 }
	return {
		owned = st.owned, trial = st.trial, restricted = st.restricted, pulls = st.pod.pulls, day = st.day, tickets = st.tickets, now = math.floor(ClientState.serverNow()),
		offlineOffer = st.offlineOffer, hasModel = hasModel, dev = Prices.devOpen(),
	}
end

function StoreState.stateOf(id: string): string
	if StoreState.store() == nil then
		return "hidden"
	end
	return StoreView.state(Deps.Config, StorePod, StoreState.view(), id)
end

function StoreState.seasonOver(id: string): boolean
	return StoreView.seasonOver(Deps.Config.Store, id, math.floor(ClientState.serverNow()))
end

function StoreState.podStatus(): StorePod.Status
	return StorePod.status(Deps.Config.Store.pod, StoreState.view().pulls)
end

function StoreState.paintbox(): StoreView.Paintbox
	return StoreView.paintbox(Deps.Config.Store, StoreState.view().owned, Prices.all())
end

-- The shelf and the big card for now.
function StoreState.shelf(): ({ any }, string?)
	if StoreState.store() == nil then
		return {}, nil
	end
	local view, box = StoreState.view(), StoreState.paintbox()
	return StoreModel.shelf(StoreView.sections(Deps.Config, StorePod, view), box), StoreView.hero(Deps.Config, StorePod, view, box.show)
end

function StoreState.random(id: string): boolean
	return Deps.Config.Store.random[id] == true
end

function StoreState.words(id: string, variant: string?): { name: string, short: string, lines: { string } }
	local s = ClientState.get()
	local order = if s then s.highestStage or 1 else 1
	return StoreModel.words(Deps.Config, id, variant, StoreModel.params(Deps.Config, id, function(size: string): number
		return StoreHaul.amount(Deps.Config, EconBudget, size, order)
	end, Format.coins))
end

-- The gate ticket that fits a stage's gate, when it can be bought or a saved one used. nil = no button.
function StoreState.ticket(stageId: string): { id: string, saved: boolean }?
	local id = StoreView.ticketFor(Deps.Config, stageId)
	local st = StoreState.store()
	if id == nil or st == nil then
		return nil
	end
	local saved = (st.tokens["Gate" .. string.sub(id, 11)] or 0) > 0
	if saved or StoreState.stateOf(id) == "buy" then
		return { id = id, saved = saved }
	end
	return nil
end

-- Server boosts running now (StoreGrant's sibling event ServerBoost, kept by Store/Thanks).
function StoreState.setRunning(kind: string, endsAt: number)
	running[kind] = endsAt
end
function StoreState.runningLeft(kind: string): number
	return math.max(0, (running[kind] or 0) - ClientState.serverNow())
end

------------------------------------------------------------------------ actions
-- One line about a purchase. `early`: shown in full even in the wordless first minutes; money is never silent.
function StoreState.say(words: string, tone: string, seconds: number?)
	Toasts.showText("store", words, tone, seconds or 3, nil, { early = true } :: any)
end
function StoreState.refuse(code: string)
	StoreState.say((StoreCopy.refuse :: any)[code] or StoreCopy.refuse.Invalid, "bad")
end

function StoreState.minutes(): number
	return (os.clock() - startedAt) / 60
end

function StoreState.log(event: string, itemId: string, source: string, value: number?)
	Deps.Net.send("ClientEvent", event, ClientEvents.storeItem(value or StoreState.minutes(), itemId, source))
end

-- Asks the server to open Roblox's prompt. source: which door. target: { toUserId } or { stageId }.
-- Returns true when a prompt opened (or something already paid for was used); a refusal is always shown.
function StoreState.buy(id: string, source: string, target: { [string]: any }?): boolean
	if busy then
		return false
	end
	busy = true
	local ok, res = pcall(Deps.Net.invoke, "StorePrompt", id, source, target)
	busy = false
	if not ok or type(res) ~= "table" then
		StoreState.refuse("Busy")
		return false
	end
	if res.ok ~= true then
		StoreState.refuse(tostring(res.code))
		return false
	end
	return true
end

-- The live odds of a random item, or nil (and a word about it) when the server did not answer.
function StoreState.odds(id: string): any
	local ok, res = pcall(Deps.Net.invoke, "StoreOdds", id)
	if ok and type(res) == "table" and res.ok == true then
		return res.data
	end
	return nil
end

function StoreState.use(token: string, target: { [string]: any }?): boolean
	local ok, res = pcall(Deps.Net.invoke, "StoreUse", token, target)
	if ok and type(res) == "table" and res.ok == true then
		return true
	end
	StoreState.refuse(if ok and type(res) == "table" then tostring(res.code) else "Busy")
	return false
end

return StoreState
