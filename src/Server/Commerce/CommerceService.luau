--!strict
-- ServerScriptService.Server.Commerce.CommerceService
-- The Robux store on the server (docs/robux12.md E): decides whether a purchase may be prompted, answers ProcessReceipt,
-- and times the pop-up offers. The rules are pure and tested elsewhere:
--   what an item is to a player now   Shared/Logic/StoreView      when an offer may show   OfferLogic
--   what a receipt writes             Server/Data/StoreRules      passes and trials        PassLogic
-- Only this script sets ProcessReceipt.
--
-- A receipt is answered "granted" only when the player's save holds it (DataService.saveConfirmed). Roblox does not retry
-- on a timer: an unanswered receipt comes back on the next purchase or the next join, so nothing here may depend on the
-- moment. The grant is banked first; using it (opening the gate, starting the storm) comes after and can wait.

local MarketplaceService = game:GetService("MarketplaceService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net"))
local Events = require(Contracts:WaitForChild("Events"))
local World = require(Contracts:WaitForChild("World"))
local Config = require(Shared:WaitForChild("Config")) :: any
local LogicFolder = Shared:WaitForChild("Logic")
local FeatureGate = require(LogicFolder:WaitForChild("FeatureGate")) :: any
local StoreView = require(LogicFolder:WaitForChild("StoreView"))
local StorePod = require(LogicFolder:WaitForChild("StorePod"))
local ReceiptLogic = require(script.Parent.ReceiptLogic)
local OfferLogic = require(script.Parent.OfferLogic)
local StuckLogic = require(script.Parent.StuckLogic)
local PassService = require(script.Parent.PassService)
local GiftService = require(script.Parent.GiftService)
local ServerBoosts = require(script.Parent.ServerBoosts)
local Policy = require(script.Parent.Policy)
local VipLook = require(script.Parent.VipLook)

local Commerce = {}

local Store = Config.Store
local STUCK_SAMPLE_SECONDS = 2
local CONFIRM_SECONDS = 30
local PROMPT_SECONDS = 90 -- a prompt that never reports back stops blocking after this
local POLICY_WAIT_SECONDS = 10

local started = false
local ds: any = nil
local analytics: any = nil
local receipts = ReceiptLogic.new()
local productByRobloxId: { [number]: any } = {}
local offerSessions: { [Player]: OfferLogic.Session } = {}
local stuckStates: { [Player]: any } = {}
local stuckConfig = StuckLogic.fromEconomy(Config.Economy.offers.gateStuck)
local promptOpen: { [Player]: { at: number, itemId: string, source: string } } = {}
local lastSource: { [Player]: { [string]: string } } = {} -- itemId -> where its prompt came from, for the sale's log
local oddsSeen: { [Player]: { [string]: boolean } } = {}

local warned: { [string]: boolean } = {}
local function warnOnce(key: string, msg: string)
	if not warned[key] then
		warned[key] = true
		warn("Commerce: " .. msg)
	end
end

local function log(player: Player, name: string, value: number, fields: { string }?)
	if analytics == nil then
		local ok, res = pcall(function()
			return require(script.Parent.Parent.Analytics.AnalyticsService) :: any
		end)
		analytics = if ok then res else false
	end
	if analytics then
		pcall(analytics.custom, player, name, value, fields)
	end
end

local function recomputePets(player: Player)
	pcall(function()
		local mod = script.Parent.Parent:FindFirstChild("Pets")
		local service = mod and mod:FindFirstChild("PetService")
		if service then
			(require(service) :: any).recompute(player)
		end
	end)
end

------------------------------------------------------------------------ what this player may buy
-- Studio only: Workspace attribute "StoreDevOpen" (DevHooks "store" "open") lets items without a Roblox id be looked at
-- and "bought" with a simulated receipt.
local function devOpen(): boolean
	return RunService:IsStudio() and workspace:GetAttribute("StoreDevOpen") == true
end

local function hasModel(modelKey: string): boolean
	if devOpen() then
		return true
	end
	for _, name in Store.modelFolders do
		local folder = ReplicatedStorage:FindFirstChild(name)
		if folder ~= nil and folder:FindFirstChild(modelKey) ~= nil then
			return true
		end
	end
	return false
end

local function viewOf(s: any): StoreView.View
	local E = ds.engine
	local live = E.storeLive(s)
	local st = E.store(s)
	return {
		owned = live.owned, trial = live.trial, restricted = live.restricted, pulls = st.pod.pulls, day = st.day, tickets = st.tickets, now = os.time(),
		offlineOffer = st.offlineOffer, hasModel = hasModel, dev = devOpen(),
	}
end

-- The item's state for this player (StoreView.state), "hidden" when their save is not loaded.
function Commerce.stateOf(player: Player, itemId: string): string
	local state = ds.act(player, function(s: any)
		return StoreView.state(Config, StorePod, viewOf(s), itemId)
	end)
	return if type(state) == "string" then state else "hidden"
end

------------------------------------------------------------------------ receipts
-- Uses what a receipt just banked. Anything that cannot happen now stays saved, and the player is told so.
local function useGrant(player: Player, product: any, data: any)
	local saved = false
	if data.stageId ~= nil then
		local r = ds.act(player, function(s: any, ctx: any)
			return ds.engine.useGateTicket(s, ctx, data.stageId)
		end)
		saved = r.ok ~= true
	elseif data.kind == "Token" and string.sub(data.token, 1, 4) == "Gate" then
		saved = true
	elseif data.token == "PaintStorm" or data.token == "CoinRush" then
		saved = ServerBoosts.use(player, data.token) <= 0
	elseif data.giftId ~= nil then
		task.spawn(GiftService.deliver, player, data.giftId)
	end
	Net.fire("StoreGrant", player, product.id, data, saved)
end

local function noteSale(player: Player, product: any, robux: number, kind: string)
	ds.addRobuxSpent(player, robux)
	local session = offerSessions[player]
	if session ~= nil then
		OfferLogic.purchased(session, os.clock())
	end
	local source = lastSource[player] and lastSource[player][product.id] or "roblox" -- bought on Roblox's own shop or page
	Events.server:emit(Events.Names.PurchaseGranted, { player = player, productId = product.id, robux = robux, kind = kind, source = source })
end

-- devProduct: only Commerce.devReceipt passes it (an item that may have no Roblox id yet).
local function processReceipt(info: any, devProduct: any?): Enum.ProductPurchaseDecision
	local NotYet = Enum.ProductPurchaseDecision.NotProcessedYet
	local product = devProduct or productByRobloxId[info.ProductId]
	if product == nil then
		warnOnce("receipt:" .. tostring(info.ProductId), "receipt for unknown product id " .. tostring(info.ProductId))
		return NotYet
	end
	local player = Players:GetPlayerByUserId(info.PlayerId)
	if player == nil or ds.waitForData(player) == nil then
		return NotYet -- gone; Roblox asks again on their next join
	end
	local purchaseId = tostring(info.PurchaseId)
	local verdict = ReceiptLogic.begin(receipts, purchaseId, false)
	if verdict == "AlreadyGranted" then
		return Enum.ProductPurchaseDecision.PurchaseGranted -- granted and saved here; Roblox missed the answer
	elseif verdict ~= "Grant" then
		return NotYet -- the same receipt is being worked on right now
	end
	local granted = false
	local ok, err = pcall(function()
		-- A pod must know whether this player gets the fixed order. On a join the answer may still be on its way.
		local deadline = os.clock() + POLICY_WAIT_SECONDS
		while Store.random[product.id] and ds.act(player, function(s: any)
			return s.storeRestricted == nil
		end) == true and os.clock() < deadline do
			task.wait(0.2)
		end
		local res = ds.act(player, function(s: any)
			return ds.engine.storeRestricted(s)
		end)
		local robux = if type(info.CurrencySpent) == "number" then info.CurrencySpent else product.priceRobux
		local grant = ds.storeGrant(player, product.id, { purchaseId = purchaseId, robux = robux, fixedOrder = res ~= false })
		if not grant.ok then
			warnOnce("grant:" .. product.id, "could not grant " .. product.id .. ": " .. tostring(grant.code))
			log(player, "StoreGrantFailed", 1, { product.id, tostring(grant.code) })
			return
		end
		if grant.code == "Ok" then
			noteSale(player, product, robux, "Product")
			if grant.data.kind == "Pod" and oddsSeen[player] then
				oddsSeen[player].MasterpiecePod = nil -- the odds have changed: the next pod shows its own first
			end
			local okUse, errUse = pcall(useGrant, player, product, grant.data)
			if not okUse then
				warn("Commerce: using " .. product.id .. " failed, it stays saved: " .. tostring(errUse))
			end
		end
		granted = ds.saveConfirmed(player, CONFIRM_SECONDS)
		if not granted then
			log(player, "StoreGrantFailed", 1, { product.id, "SaveLate" })
		end
	end)
	-- Not confirmed: forget it here, so the retry runs again. The save already refuses a second grant for this id.
	ReceiptLogic.finish(receipts, purchaseId, granted)
	if not ok then
		warn("Commerce: receipt failed for " .. product.id .. ": " .. tostring(err))
	end
	return if granted then Enum.ProductPurchaseDecision.PurchaseGranted else NotYet
end

------------------------------------------------------------------------ prompts
local function refuse(code: string, data: any?): any
	return { ok = false, code = code, data = data }
end

local function openPrompt(player: Player, product: any, source: string): any
	promptOpen[player] = { at = os.clock(), itemId = product.id, source = source }
	lastSource[player] = lastSource[player] or {}
	lastSource[player][product.id] = source
	log(player, "StorePromptShown", product.priceRobux, { product.id, source })
	if product.robloxId <= 0 then
		-- only reachable in Studio with StoreDevOpen
		task.delay(0.5, function()
			promptOpen[player] = nil
			Commerce.devReceipt(player, product.id)
		end)
		return { ok = true, code = "Ok", data = { simulated = true } }
	end
	local ok, err = pcall(function()
		if product.kind == "Pass" then
			MarketplaceService:PromptGamePassPurchase(player, product.robloxId)
		else
			MarketplaceService:PromptProductPurchase(player, product.robloxId)
		end
	end)
	if not ok then
		promptOpen[player] = nil
		warn("Commerce: prompt for " .. product.id .. " failed: " .. tostring(err))
		return refuse("Busy")
	end
	return { ok = true, code = "Ok" }
end

local function promptGift(player: Player, product: any, passId: string, target: any, source: string): any
	local friend = if type(target.toUserId) == "number" then Players:GetPlayerByUserId(target.toUserId) else nil
	if friend == nil or friend == player then
		return refuse("NoFriend")
	end
	if ds.get(friend) == nil then
		return refuse("NotReady")
	end
	if ds.ownsPass(friend, passId) then
		return refuse("FriendOwns")
	end
	-- A gift that came back is sent on without paying again.
	local giftId = "banked_" .. HttpService:GenerateGUID(false)
	local banked = ds.act(player, function(s: any, ctx: any)
		return ds.engine.sendBankedGift(s, ctx, passId, friend.UserId, friend.DisplayName, giftId)
	end)
	if banked.ok then
		task.spawn(GiftService.deliver, player, giftId)
		return { ok = true, code = "Ok", data = { banked = true } }
	end
	ds.act(player, function(s: any, ctx: any)
		ds.engine.store(s).giftIntent = { productId = product.id, toUserId = friend.UserId, toName = friend.DisplayName, at = ctx.now }
	end)
	return openPrompt(player, product, source)
end

local function promptGate(player: Player, product: any, target: any, source: string): any
	local stageId = target.stageId
	if type(stageId) ~= "string" or StoreView.ticketFor(Config, stageId) ~= product.id then
		return refuse("Invalid")
	end
	local status = ds.getStageStatus(player, stageId)
	local isNext = ds.act(player, function(s: any, ctx: any)
		local st = ds.engine.stageStatus(s, stageId)
		if st == nil or st.unlocked then
			return "Invalid"
		elseif not st.requirementsMet or not st.previousUnlocked then
			return "Locked"
		end
		if ds.engine.gateTicketFor(s, stageId) ~= nil then
			local r = ds.engine.useGateTicket(s, ctx, stageId)
			return if r.ok then "Used" else r.code
		end
		ds.engine.store(s).gateIntent = { stageId = stageId, at = ctx.now }
		return "Pay"
	end)
	if isNext == "Used" then
		return { ok = true, code = "Ok", data = { banked = true } }
	elseif isNext ~= "Pay" then
		return refuse(if type(isNext) == "string" then isNext else "NotReady", { missing = status.missing })
	end
	return openPrompt(player, product, source)
end

-- StorePrompt remote. target: { toUserId? (gifts), stageId? (gate tickets) }. Codes: NotForSale, Owned, Restricted,
-- Stopped (plenty for today), OddsFirst, StormFull, NoFriend, FriendOwns, Locked, Busy, NotReady, Invalid.
local function onStorePrompt(player: Player, itemId: string, source: string, target: any?): any
	local product = Config.ProductById[itemId]
	if product == nil then
		return refuse("Invalid")
	end
	if ds.get(player) == nil then
		return refuse("NotReady")
	end
	local open = promptOpen[player]
	if open ~= nil and os.clock() - open.at < PROMPT_SECONDS then
		return refuse("Busy")
	end
	local from = if #source <= 24 and string.match(source, "^[%w_]+$") ~= nil then source else "store"
	local state = Commerce.stateOf(player, itemId)
	if state == "owned" or state == "done" then
		return refuse("Owned")
	elseif state == "stopped" then
		return refuse("Stopped")
	elseif state ~= "buy" and state ~= "trial" then
		return refuse("NotForSale")
	end
	if Store.random[itemId] and not (oddsSeen[player] and oddsSeen[player][itemId]) then
		return refuse("OddsFirst")
	end
	local g = Store.grants[itemId]
	local t = if type(target) == "table" then target else {}
	if g ~= nil and g.kind == "Gift" then
		return promptGift(player, product, g.pass, t, from)
	elseif string.sub(itemId, 1, 10) == "GateTicket" then
		return promptGate(player, product, t, from)
	elseif g ~= nil and (g.token == "PaintStorm" or g.token == "CoinRush") then
		if ServerBoosts.room(g.token) < g.count then
			return refuse("StormFull")
		end
	end
	return openPrompt(player, product, from)
end

-- StoreOdds remote: the numbers for a random item, and the note that this player has been shown them.
local function onStoreOdds(player: Player, itemId: string): any
	local odds = ds.act(player, function(s: any, ctx: any)
		return ds.engine.storeOdds(s, ctx, itemId)
	end)
	if type(odds) ~= "table" or odds.kind == nil then
		return refuse("Invalid")
	end
	oddsSeen[player] = oddsSeen[player] or {}
	oddsSeen[player][itemId] = true
	return { ok = true, code = "Ok", data = odds }
end

-- StoreUse remote: runs something banked. token: PaintStorm | CoinRush | Gate (target.stageId).
local function onStoreUse(player: Player, token: string, target: any?): any
	if token == "PaintStorm" or token == "CoinRush" then
		local minutes = ServerBoosts.use(player, token)
		return if minutes > 0 then { ok = true, code = "Ok", data = { minutes = minutes } } else refuse("StormFull")
	elseif token == "Gate" then
		local stageId = if type(target) == "table" then target.stageId else nil
		if type(stageId) ~= "string" then
			return refuse("Invalid")
		end
		return ds.act(player, function(s: any, ctx: any)
			return ds.engine.useGateTicket(s, ctx, stageId)
		end)
	end
	return refuse("Invalid")
end

-- The Roblox prompt closed. Not bought: forget who or what it was for, and leave the player alone for this session.
local function onPromptClosed(player: Player, product: any, bought: boolean)
	local open = promptOpen[player]
	promptOpen[player] = nil
	log(player, "StorePromptClosed", product.priceRobux, { product.id, if bought then "bought" else "cancelled", if open then open.source else "roblox" })
	if not bought then
		local session = offerSessions[player]
		if session ~= nil then
			OfferLogic.cancelled(session)
		end
		ds.act(player, function(s: any)
			local st = ds.engine.store(s)
			st.giftIntent, st.gateIntent = nil, nil
		end)
	end
end

------------------------------------------------------------------------ offers
-- store.offers is this role's book-keeping inside the save; it is read and written here only, and never sent to a client.
local function offer(player: Player, moment: string)
	local session = offerSessions[player]
	local d = ds.get(player)
	if session == nil or d == nil then
		return
	end
	local id = OfferLogic.try(Store.offers, session, d.store.offers, {
		playMinutes = d.stats.playSeconds / 60, sessions = d.stats.sessions, tutorialDone = FeatureGate.isUnlocked(d, "Shop"), -- first10: no offer before the shop it opens
	}, moment, os.time(), os.clock(), function(itemId: string): boolean
		return Commerce.stateOf(player, itemId) == "buy"
	end)
	if id ~= nil then
		if moment == "VipSession" or moment == "SeasonEnding" then
			d.store.offers.seen[moment] = true
		end
		Net.fire("OfferTrigger", player, id, moment)
	end
end

-- OfferAnswer remote: "No thanks" (or the card left unanswered) rests the item; the buy button goes through StorePrompt.
local function onOfferAnswer(player: Player, itemId: string, answer: string)
	local d = ds.get(player)
	if d ~= nil and answer == "no" and Config.ProductById[itemId] ~= nil then
		OfferLogic.noThanks(Store.offers, d.store.offers, itemId, os.time())
	end
end

-- Locked gates that still cost coins for this player: { stageId, x, y, z, coins }.
local function lockedGates(data: any): { any }
	local out = {}
	for _, inst in CollectionService:GetTagged(World.Tags.StageGate) do
		local stageId = inst:GetAttribute(World.StageAttributes.StageId)
		local stage = if type(stageId) == "string" then Config.StageById[stageId] else nil
		if stage ~= nil and data.stages[stageId] ~= true then
			local coins = 0
			for _, req in stage.gate do
				if req.kind == "Coins" and req.amount ~= nil then
					coins = req.amount
				end
			end
			local ok, cf = pcall(function()
				return (inst :: any):GetPivot()
			end)
			if ok and coins > 0 then
				table.insert(out, { stageId = stageId, x = cf.Position.X, y = cf.Position.Y, z = cf.Position.Z, coins = coins })
			end
		end
	end
	return out
end

local function sampleStuck(player: Player, now: number)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local data = ds.get(player)
	if root == nil or data == nil then
		return
	end
	local st = stuckStates[player] or StuckLogic.newState()
	stuckStates[player] = st
	local pos = (root :: any).Position
	local near = StuckLogic.nearest(lockedGates(data), pos.X, pos.Y, pos.Z, stuckConfig.radius)
	local stuck = StuckLogic.sample(st, stuckConfig, now, near, data.coins)
	if stuck == nil then
		return
	end
	-- Logged whether or not an offer is shown (analytics contract note on GateStuck).
	log(player, "GateStuck", stuck.fraction, { stuck.stageId })
	offer(player, "GateStuck")
end

-- Once a minute: the two moments that come from time, not from play.
local function timedOffers(player: Player)
	local d = ds.get(player)
	if d == nil then
		return
	end
	local saved = d.store.offers
	if OfferLogic.vipDue(Store.offers, saved, d.stats.sessions) then
		offer(player, "VipSession")
	end
	for id, endsAt in Store.seasonEnds do
		if OfferLogic.seasonDue(Store.offers, saved, endsAt, os.time()) and Commerce.stateOf(player, id) == "buy" then
			offer(player, "SeasonEnding")
		end
	end
end

-- The hub podiums open once this player's pen has been full. The PenFull event only marks the moment it fills, so a pen
-- that is full already (a save from before the podiums, a pen filled another way) is noticed here. No offer comes from it.
local function notePenFull(player: Player)
	local d = ds.get(player)
	if d == nil or d.store.offers.seen.PenFull == true or type(d.pen) ~= "table" or #d.pen == 0 then
		return
	end
	ds.act(player, function(s: any)
		if #s.data.pen >= ds.engine.penCapacity(s) then
			ds.engine.store(s).offers.seen.PenFull = true
			s.queue.dirty.store = true
		end
	end)
end

local function subscribeOffers()
	local N = Events.Names
	Events.server:on(N.PenFull, function(p: any)
		local d = ds.get(p.player)
		if d ~= nil then
			if d.store.offers.seen.PenFull ~= true then
				ds.act(p.player, function(s: any)
					ds.engine.store(s).offers.seen.PenFull = true
					s.queue.dirty.store = true -- the client opens the hub podiums from this
				end)
			end
			offer(p.player, "PenFull")
		end
	end)
	Events.server:on(N.CreatureTamed, function(p: any)
		local r = p.result
		local rarity = Config.RarityById[r.rarity]
		if r.penFull == true and rarity ~= nil and rarity.rank >= 3 then
			offer(p.player, "FullPenRare") -- a Rare or better that could not be kept
		end
	end)
	task.spawn(function()
		local tick = 0
		while true do
			task.wait(STUCK_SAMPLE_SECONDS)
			tick += 1
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(sampleStuck, player, os.clock())
				if ok and tick % 5 == 0 then
					ok, err = pcall(notePenFull, player)
				end
				if ok and tick % 30 == 0 then
					ok, err = pcall(timedOffers, player)
				end
				if not ok then
					warnOnce("offers", "offer check failed: " .. tostring(err))
				end
			end
		end
	end)
end

------------------------------------------------------------------------ Studio tools (Data/DevCommands calls these)
-- "receipt": a purchase of any item, through the real path (a pass through PassService, a product through processReceipt).
function Commerce.devReceipt(player: Player, itemId: string, purchaseId: string?): (boolean, string)
	if not RunService:IsStudio() then
		return false, "Studio only"
	end
	local product = Config.ProductById[itemId]
	if product == nil then
		return false, "unknown item " .. tostring(itemId)
	end
	if product.kind == "Pass" then
		PassService.simulate(player, itemId, true, true)
		return true, "pass granted"
	end
	local decision = processReceipt({
		PurchaseId = purchaseId or ("dev_" .. HttpService:GenerateGUID(false)), PlayerId = player.UserId, ProductId = product.robloxId,
		CurrencySpent = product.priceRobux,
	}, product)
	return decision == Enum.ProductPurchaseDecision.PurchaseGranted, tostring(decision)
end

-- "trial": starts or ends a free trial of a pass, as Roblox would report it.
function Commerce.devTrial(player: Player, passId: string, on: boolean): boolean
	return PassService.simulate(player, passId, false, on)
end

-- "storereset": an empty store and no passes, for the next test.
function Commerce.devReset(player: Player): boolean
	if not RunService:IsStudio() or ds.get(player) == nil then
		return false
	end
	for _, p in Config.Products do
		if p.kind == "Pass" then
			PassService.forget(player, p.id)
			ds.setPassState(player, p.id, false, false)
		end
	end
	ds.act(player, function(s: any, ctx: any)
		ds.engine.storeReset(s, ctx)
	end)
	offerSessions[player], oddsSeen[player] = OfferLogic.newSession(os.clock()), nil
	recomputePets(player)
	return true
end

function Commerce.devPolicy(player: Player, restricted: boolean): boolean
	return Policy.force(player, ds, restricted)
end

------------------------------------------------------------------------ start
function Commerce.start()
	if started then
		return
	end
	started = true
	ds = require(script.Parent.Parent.Data.DataService) :: any
	for _, p in Config.Products do
		if p.kind == "Product" and p.robloxId > 0 then
			productByRobloxId[p.robloxId] = p
		end
	end

	-- Roblox keeps one callback. It must never throw.
	MarketplaceService.ProcessReceipt = function(info: any)
		local ok, res = pcall(processReceipt, info)
		if ok then
			return res
		end
		warn("Commerce: ProcessReceipt error: " .. tostring(res))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, robloxId: number, bought: boolean)
		local player, product = Players:GetPlayerByUserId(userId), productByRobloxId[robloxId]
		if player ~= nil and product ~= nil then
			onPromptClosed(player, product, bought) -- only to tidy up: grants come from ProcessReceipt alone
		end
	end)

	PassService.start(ds, function(player: Player, product: any)
		noteSale(player, product, product.priceRobux, "Pass")
		Net.fire("StoreGrant", player, product.id, { productId = product.id, kind = "Pass" }, false)
	end, function(player: Player, passId: string, trialEvent: string?)
		if trialEvent ~= nil then
			log(player, "PassTrial", 1, { passId, trialEvent })
		end
		VipLook.apply(player, ds)
		if passId == "PetSlots" or passId == "FullPaintbox" or Store.passAnimals[passId] ~= nil then
			recomputePets(player)
		end
	end, onPromptClosed)
	GiftService.start(ds, function(buyer: Player, passId: string)
		log(buyer, "GiftSent", 1, { passId })
	end)
	ServerBoosts.start(ds)

	Net.onInvoke("StorePrompt", onStorePrompt)
	Net.onInvoke("StoreOdds", onStoreOdds)
	Net.onInvoke("StoreUse", onStoreUse)
	Net.onEvent("OfferAnswer", onOfferAnswer)
	VipLook.start()
	Events.server:on(Events.Names.GiftReceived, function(p: any)
		VipLook.apply(p.player, ds)
		recomputePets(p.player)
	end)

	local function onAdded(player: Player)
		offerSessions[player] = OfferLogic.newSession(os.clock())
		task.spawn(Policy.load, player, ds)
		task.spawn(function()
			PassService.checkAll(player)
			if ds.waitForData(player) ~= nil then
				VipLook.apply(player, ds) -- a gifted VIP has no pass answer to wait for
				GiftService.resume(player)
			end
		end)
	end
	Players.PlayerAdded:Connect(onAdded)
	for _, p in Players:GetPlayers() do
		task.spawn(onAdded, p)
	end
	Players.PlayerRemoving:Connect(function(player)
		offerSessions[player], stuckStates[player], promptOpen[player], lastSource[player], oddsSeen[player] = nil, nil, nil, nil, nil
	end)
	subscribeOffers()
end

return Commerce
