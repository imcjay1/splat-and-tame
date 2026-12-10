--!strict
-- ServerScriptService.Server.Commerce.CommerceService
-- Runtime half of Monetisation: game passes, developer products, ProcessReceipt and offer timing.
-- Rules live in ReceiptLogic, LuckTime and OfferLogic (pure, tested in Lune).
--
-- Grants go through DataService and the Events bus only: passes via DataService.setPass (Economy
-- reads them for DoubleCoins, BiggerPen and VIP luck), Luck Boost via DataService.addBoost, Lucky Lure
-- via the LureRequested event that Creatures already handles. AutoTag is the pass flag only.
--
-- Nothing is created or published here. A product with robloxId = 0 is "not for sale": never
-- prompted, never offered, warned about once.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net"))
local Events = require(Contracts:WaitForChild("Events"))
local Contract = require(Contracts:WaitForChild("Analytics"))
local Config = require(Shared:WaitForChild("Config"))
local ReceiptLogic = require(script.Parent.ReceiptLogic)
local LuckTime = require(script.Parent.LuckTime)
local OfferLogic = require(script.Parent.OfferLogic)

local Commerce = {}

local LUCK_BOOST_SECONDS = 30 * 60
local PASS_CHECK_RETRIES = 3

local started = false
local dataService: any = nil
local receipts = ReceiptLogic.new()
local offerStates: { [number]: any } = {}
local offerConfig = OfferLogic.fromEconomy((Config :: any).Economy.offers)

local products: { any } = (Config :: any).Products
local productById: { [string]: any } = {}
local passByRobloxId: { [number]: any } = {}
local productByRobloxId: { [number]: any } = {}
local forSale: { [string]: boolean } = {}

local warned: { [string]: boolean } = {}
local function warnOnce(key: string, msg: string)
	if not warned[key] then
		warned[key] = true
		warn("Commerce: " .. msg)
	end
end

local function getData(): any
	if dataService == nil then
		local ok, res = pcall(function()
			return require(script.Parent.Parent.Data.DataService)
		end)
		if ok then
			dataService = res
		end
	end
	return dataService
end

------------------------------------------------------------------------ catalogue
local function buildCatalogue()
	for _, p in products do
		productById[p.id] = p
		if p.robloxId > 0 then
			forSale[p.id] = true
			if p.kind == "Pass" then
				passByRobloxId[p.robloxId] = p
			else
				productByRobloxId[p.robloxId] = p
			end
		else
			warnOnce("notForSale:" .. p.id, p.id .. " has robloxId 0: not for sale, it will never be prompted or offered")
		end
	end
end

function Commerce.isForSale(productId: string): boolean
	return forSale[productId] == true
end

------------------------------------------------------------------------ pass ownership
local function ownedPasses(player: Player): { [string]: boolean }
	local owned: { [string]: boolean } = {}
	local ds = getData()
	if ds ~= nil then
		for _, p in products do
			if p.kind == "Pass" then
				local ok, has = pcall(ds.hasPass, player, p.id)
				if ok and has then
					owned[p.id] = true
				end
			end
		end
	end
	return owned
end

-- Checks every for-sale pass on join. DataService.setPass queues the flag if the profile is still
-- loading, so this does not need to wait for the data.
local function checkPasses(player: Player)
	local ds = getData()
	if ds == nil then
		return
	end
	for _, p in products do
		if p.kind == "Pass" and p.robloxId > 0 then
			local owns: boolean? = nil
			for attempt = 1, PASS_CHECK_RETRIES do
				local ok, res = pcall(function()
					return MarketplaceService:UserOwnsGamePassAsync(player.UserId, p.robloxId)
				end)
				if ok then
					owns = res
					break
				end
				task.wait(attempt * 2)
				if player.Parent == nil then
					return
				end
			end
			if owns == nil then
				warnOnce("ownership:" .. p.id, "could not check ownership of " .. p.id .. "; will retry next join")
			elseif owns then
				pcall(ds.setPass, player, p.id, true)
			end
		end
	end
end

local function onPassPurchaseFinished(player: Player, gamePassId: number, wasPurchased: boolean)
	if not wasPurchased then
		return
	end
	local p = passByRobloxId[gamePassId]
	if p == nil then
		return
	end
	local ds = getData()
	if ds == nil then
		return
	end
	-- Passes are permanent and idempotent (a flag), so no receipt is needed; a repeat just sets it again.
	local ok = pcall(ds.setPass, player, p.id, true)
	if not ok then
		warnOnce("setPass:" .. p.id, "setPass failed for " .. p.id)
		return
	end
	if ds.addRobuxSpent ~= nil then
		pcall(ds.addRobuxSpent, player, p.priceRobux)
	end
	Events.server:emit(Events.Names.PurchaseGranted, {
		player = player, productId = p.id, robux = p.priceRobux, kind = "Pass",
	})
end

------------------------------------------------------------------------ developer products
local function hasCharacter(player: Player): boolean
	local c = player.Character
	return c ~= nil and c:FindFirstChild("HumanoidRootPart") ~= nil
end

-- Returns true when the grant really happened.
local function grant(player: Player, product: any, ds: any): boolean
	if product.id == "LuckBoost30" then
		local now = os.time()
		local before = 0
		local d = ds.get(player)
		if d ~= nil then
			before = d.boosts.luckUntil
		end
		ds.addBoost(player, "Luck", LUCK_BOOST_SECONDS)
		local after = ds.get(player)
		if after ~= nil and not LuckTime.matches(before, now, LUCK_BOOST_SECONDS, after.boosts.luckUntil, 5) then
			warnOnce("luckTime", "luck boost expiry differs from the stacked expectation; check DataService.addBoost")
		end
		return true
	elseif product.id == "LuckyLure" then
		-- Creatures spawns the reserved creature on the event; without a character it cannot, so the
		-- receipt is left unprocessed and Roblox retries once they respawn.
		if not hasCharacter(player) then
			return false
		end
		Events.server:emit(Events.Names.LureRequested, { player = player })
		return true
	end
	warnOnce("grant:" .. tostring(product.id), "no grant defined for product " .. tostring(product.id))
	return false
end

local function processReceipt(info: any): Enum.ProductPurchaseDecision
	local NotYet = Enum.ProductPurchaseDecision.NotProcessedYet
	local Granted = Enum.ProductPurchaseDecision.PurchaseGranted

	local product = productByRobloxId[info.ProductId]
	if product == nil then
		warnOnce("receipt:" .. tostring(info.ProductId), "receipt for unknown product id " .. tostring(info.ProductId))
		return NotYet
	end
	local player = Players:GetPlayerByUserId(info.PlayerId)
	if player == nil then
		return NotYet -- left the server; Roblox retries when they rejoin
	end
	local ds = getData()
	if ds == nil then
		return NotYet
	end
	-- The profile must be loaded to read and write the receipt list.
	local data = ds.get(player)
	if data == nil then
		data = ds.waitForData(player)
		if data == nil then
			return NotYet
		end
	end

	local purchaseId = tostring(info.PurchaseId)
	local verdict = ReceiptLogic.begin(receipts, purchaseId, data.receipts ~= nil and data.receipts[purchaseId] ~= nil)
	if verdict == "AlreadyGranted" then
		return Granted
	elseif verdict == "InFlight" then
		return NotYet
	end

	local granted = false
	local ok, err = pcall(function()
		granted = grant(player, product, ds)
		if granted then
			-- Persist the id right after the grant. false means it was already there: fine.
			ds.markReceipt(player, purchaseId)
		end
	end)
	ReceiptLogic.finish(receipts, purchaseId, granted)
	if not ok then
		warn("Commerce: grant failed for " .. product.id .. ": " .. tostring(err))
		return NotYet
	end
	if not granted then
		return NotYet
	end

	-- Make the receipt durable before telling Roblox it is done, if DataService can save on request.
	if ds.saveNow ~= nil then
		pcall(ds.saveNow, player)
	end
	local robux = info.CurrencySpentInRobux or product.priceRobux
	if ds.addRobuxSpent ~= nil then
		pcall(ds.addRobuxSpent, player, robux)
	end
	Events.server:emit(Events.Names.PurchaseGranted, {
		player = player, productId = product.id, robux = robux, kind = "Product",
	})
	return Granted
end

------------------------------------------------------------------------ offers
local function stateFor(player: Player): any
	local s = offerStates[player.UserId]
	if s == nil then
		s = OfferLogic.newState(os.clock())
		offerStates[player.UserId] = s
	end
	return s
end

local function tryOffer(player: Player, reason: string)
	local s = stateFor(player)
	local id = OfferLogic.tryOffer(s, offerConfig, os.clock(), reason, ownedPasses(player), forSale)
	if id ~= nil then
		-- The client logs OfferShown itself (ClientEvent); the server only decides when.
		Net.fire("OfferTrigger", player, id, reason)
	end
end

local function subscribeOffers()
	local N = Events.Names
	Events.server:on(N.PenFull, function(p: any)
		pcall(function()
			local reason = OfferLogic.notePenFull(stateFor(p.player))
			tryOffer(p.player, reason)
		end)
	end)
	Events.server:on(N.CreatureTamed, function(p: any)
		pcall(function()
			local r = p.result
			local rank = Contract.RarityRank[r.rarity] or 0
			local reason = OfferLogic.noteTame(stateFor(p.player), offerConfig, rank, r.penFull == true)
			if reason ~= nil then
				tryOffer(p.player, reason)
			end
		end)
	end)
end

------------------------------------------------------------------------ start
function Commerce.start()
	if started then
		return
	end
	started = true
	buildCatalogue()

	local function onAdded(player: Player)
		offerStates[player.UserId] = OfferLogic.newState(os.clock())
		task.spawn(checkPasses, player)
	end
	for _, p in Players:GetPlayers() do
		onAdded(p)
	end
	Players.PlayerAdded:Connect(onAdded)
	Players.PlayerRemoving:Connect(function(player)
		offerStates[player.UserId] = nil
	end)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, wasPurchased)
		local ok, err = pcall(onPassPurchaseFinished, player, gamePassId, wasPurchased)
		if not ok then
			warn("Commerce: pass purchase handler failed: " .. tostring(err))
		end
	end)

	-- Only this script may set ProcessReceipt (Roblox keeps one callback). It must never throw.
	MarketplaceService.ProcessReceipt = function(info)
		local ok, res = pcall(processReceipt, info)
		if ok then
			return res
		end
		warn("Commerce: ProcessReceipt error: " .. tostring(res))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	subscribeOffers()
end

return Commerce
