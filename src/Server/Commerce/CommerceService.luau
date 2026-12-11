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
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net"))
local Events = require(Contracts:WaitForChild("Events"))
local Contract = require(Contracts:WaitForChild("Analytics"))
local World = require(Contracts:WaitForChild("World"))
local Config = require(Shared:WaitForChild("Config"))
local ReceiptLogic = require(script.Parent.ReceiptLogic)
local LuckTime = require(script.Parent.LuckTime)
local OfferLogic = require(script.Parent.OfferLogic)
local StuckLogic = require(script.Parent.StuckLogic)

local Commerce = {}

local LUCK_BOOST_SECONDS = 30 * 60
local PASS_CHECK_RETRIES = 3
local STUCK_SAMPLE_SECONDS = 2

local started = false
local dataService: any = nil
local receipts = ReceiptLogic.new()
local offerStates: { [number]: any } = {}
local offerConfig = OfferLogic.fromEconomy((Config :: any).Economy.offers)
local stuckConfig = StuckLogic.fromEconomy((Config :: any).Economy.offers.gateStuck)
local stuckStates: { [number]: any } = {}
local analyticsService: any = nil
local petService: any = nil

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

-- Same-role module; required lazily under pcall so a load order problem can never break purchases.
local function getAnalytics(): any
	if analyticsService == nil then
		local ok, res = pcall(function()
			return require(script.Parent.Parent.Analytics.AnalyticsService)
		end)
		if ok then
			analyticsService = res
		end
	end
	return analyticsService
end

-- PetService belongs to the Pets role and may not exist yet: nil until it does.
local function getPets(): any
	if petService == nil then
		local ok, res = pcall(function()
			local folder = script.Parent.Parent:FindFirstChild("Pets")
			local mod = folder and folder:FindFirstChild("PetService")
			if mod == nil then
				return nil
			end
			return require(mod)
		end)
		if ok and res ~= nil then
			petService = res
		end
	end
	return petService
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

-- Tells PetService to re-sum slots and buffs when the PetSlots pass flips (Services.PetService.recompute).
-- A missing PetService is fine: Pets reads the pass flag itself when it starts.
local function onPassChanged(player: Player, productId: string)
	if productId ~= "PetSlots" then
		return
	end
	local pets = getPets()
	if pets ~= nil and pets.recompute ~= nil then
		local ok, err = pcall(pets.recompute, player)
		if not ok then
			warnOnce("petsRecompute", "PetService.recompute failed: " .. tostring(err))
		end
	end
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
				-- setPass queues the flag until the profile loads; recompute only reads a loaded profile.
				if p.id == "PetSlots" and pcall(ds.waitForData, player) and player.Parent ~= nil then
					onPassChanged(player, p.id)
				end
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
	onPassChanged(player, p.id)
	if p.id == "PetSlots" then
		-- Key only; the Interface owns the wording. slots = how many this pass adds.
		pcall(Net.fire, "Notify", player, "PetSlotGained", { slots = (Config :: any).Pets.passSlots })
	end
end

-- Prompt path for passes. The client asks (or an offer is clicked); the server checks everything and
-- only then opens the Roblox prompt. A robloxId of 0 is never prompted. Returns true if a prompt opened.
function Commerce.promptPass(player: Player, productId: string): boolean
	local p = productById[productId]
	if p == nil or p.kind ~= "Pass" or forSale[productId] ~= true then
		return false
	end
	if ownedPasses(player)[productId] then
		return false
	end
	local ok = pcall(function()
		MarketplaceService:PromptGamePassPurchase(player, p.robloxId)
	end)
	return ok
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

-- Locked gates that still cost coins for this player: { stageId, x, y, z, coins }.
local function lockedGates(data: any): { any }
	local out = {}
	for _, inst in CollectionService:GetTagged(World.Tags.StageGate) do
		local stageId = inst:GetAttribute(World.StageAttributes.StageId)
		local stage = if type(stageId) == "string" then (Config :: any).StageById[stageId] else nil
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

local function sampleStuck(player: Player, gates: { any }?, now: number)
	local ds = getData()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if ds == nil or root == nil then
		return
	end
	local data = ds.get(player)
	if data == nil then
		return
	end
	local st = stuckStates[player.UserId]
	if st == nil then
		st = StuckLogic.newState()
		stuckStates[player.UserId] = st
	end
	local pos = (root :: any).Position
	local near = StuckLogic.nearest(gates or lockedGates(data), pos.X, pos.Y, pos.Z, stuckConfig.radius)
	local stuck = StuckLogic.sample(st, stuckConfig, now, near, data.coins)
	if stuck == nil then
		return
	end
	-- Logged whether or not an offer is shown (analytics contract note on GateStuck).
	local a = getAnalytics()
	if a ~= nil then
		pcall(a.custom, player, "GateStuck", stuck.fraction, { stuck.stageId })
	end
	local id = OfferLogic.tryOffer(stateFor(player), offerConfig, now, "GateStuck", ownedPasses(player), forSale)
	if id ~= nil then
		Net.fire("OfferTrigger", player, id, "GateStuck")
		pcall(Net.fire, "Notify", player, "GateStuckOffer", { stageId = stuck.stageId })
	end
end

local function startStuckLoop()
	task.spawn(function()
		while true do
			task.wait(STUCK_SAMPLE_SECONDS)
			local now = os.clock()
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(sampleStuck, player, nil, now)
				if not ok then
					warnOnce("stuck", "GateStuck sample failed: " .. tostring(err))
				end
			end
		end
	end)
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
		stuckStates[player.UserId] = nil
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
	startStuckLoop()
end

return Commerce
