--!strict
-- Paint blaster tiers on the server (pass 9, blasters9). Rules: Shared/Logic/BlasterTiers; data: Config.Blasters;
-- saved state: PlayerData.blasters { owned, equipped, seen } (additive, no version bump).
--
--   * BlasterAction(action, tierId): "buy" (coins, the tier must be open at the player's highest stage; buying
--     equips it), "equip" (an owned tier), "seen" (the new-tier moment was shown, so it is not shown again).
--   * The "Blasters" stat provider for CombatService: the equipped tier's damage and fire rate percent and its
--     splash, on top of the stands, the stat tree, pets and perks.
--   * The BlasterTier player attribute (World.PlayerAttributes): BlasterRig builds the held model from it, so every
--     player sees everyone's blaster.
-- Coins are taken inside Data's own transaction (DataService.act + Engine.trySpend, CoinReason Blaster), so a buy
-- is all or nothing and saving and StatePatch stay Data's job.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local World = require(Contracts:WaitForChild("World")) :: any
local BlasterTiers = require(Shared:WaitForChild("Logic"):WaitForChild("BlasterTiers"))
local DataService: any = require(ServerScriptService:WaitForChild("Server"):WaitForChild("Data"):WaitForChild("DataService"))
local CombatService = require(script.Parent.CombatService) :: any

local BlasterTierService = {}

local CFG = Config.Blasters
local started = false
local equippedOf: { [Player]: string } = {}

local function analytics(): any?
	local ok, svc = pcall(function()
		return require(ServerScriptService:WaitForChild("Server"):WaitForChild("Analytics"):WaitForChild("AnalyticsService"))
	end)
	return if ok then svc else nil
end

local function log(player: Player, name: string, value: number, fields: { string })
	local svc = analytics()
	if svc and svc.custom then
		pcall(svc.custom, player, name, value, fields)
	end
end

local function fail(code: string): any
	return { ok = false, code = code }
end

local function publish(player: Player, equipped: string)
	equippedOf[player] = equipped
	if player:GetAttribute(World.PlayerAttributes.BlasterTier) ~= equipped then
		player:SetAttribute(World.PlayerAttributes.BlasterTier, equipped)
	end
end

-- Runs fn(data, session) inside Data's transaction with the saved state normalised first; marks blasters dirty.
local function mutate(player: Player, fn: (any, any) -> any): any
	local out: any = nil
	local ran = false
	local ok, err = pcall(DataService.act, player, function(s: any, _ctx: any)
		ran = true
		s.data.blasters = BlasterTiers.normalise(CFG, s.data.blasters)
		out = fn(s.data, s)
		s.queue.dirty.blasters = true
		return nil
	end)
	if not ok then
		warn("BlasterTierService: " .. tostring(err))
	end
	return if ok and ran then out else nil
end

local function onAction(player: Player, action: string, tierId: string): any
	if action ~= "buy" and action ~= "equip" and action ~= "seen" then
		return fail("Invalid")
	end
	if BlasterTiers.tier(CFG, tierId) == nil then
		return fail("Invalid")
	end
	local res = mutate(player, function(data: any, s: any): any
		local b = data.blasters
		if action == "seen" then
			if not BlasterTiers.isOpen(BlasterTiers.tier(CFG, tierId), data.highestStage) then
				return fail("Locked")
			end
			b.seen[tierId] = true
			return { ok = true, code = "Ok", data = { blasters = table.clone(b) } }
		elseif action == "equip" then
			local ok, code = BlasterTiers.canEquip(Config, data, tierId)
			if not ok then
				return fail(code)
			end
			b.equipped = tierId
			return { ok = true, code = "Ok", data = { blasters = table.clone(b) }, equipped = true }
		end
		local ok, code, price = BlasterTiers.canBuy(Config, data, tierId)
		if not ok then
			return { ok = false, code = code, data = { price = price } }
		end
		if not DataService.engine.trySpend(s, price, "Blaster") then
			return { ok = false, code = "NotEnoughCoins", data = { price = price } }
		end
		b.owned[tierId] = true
		b.seen[tierId] = true
		b.equipped = tierId
		return { ok = true, code = "Ok", data = { blasters = table.clone(b), price = price }, bought = price, equipped = true }
	end)
	if res == nil then
		return fail("NotReady")
	end
	if res.ok and res.equipped then
		local tier = BlasterTiers.tier(CFG, tierId)
		publish(player, tierId)
		if res.bought then
			local d = DataService.get(player)
			log(player, "BlasterBought", res.bought, { tierId, tostring(d and d.highestStage or 0) })
		end
		log(player, "BlasterEquipped", tier.order, { tierId })
	end
	res.equipped = nil
	res.bought = nil
	return res
end

local function onPlayer(player: Player)
	task.spawn(function()
		local okWait, data = pcall(DataService.waitForData, player)
		if not okWait or data == nil or player.Parent == nil then
			return
		end
		local equipped = mutate(player, function(d: any): any
			return d.blasters.equipped
		end)
		publish(player, if type(equipped) == "string" then equipped else CFG.starter)
	end)
end

-- Re-reads the saved blaster state and sends it on (the hand, the attribute, the client's StatePatch): used after a
-- dev reset, which replaced the save under this service (QA pass 9, v144).
function BlasterTierService.resync(player: Player)
	local equipped = mutate(player, function(d: any): any
		return d.blasters.equipped
	end)
	publish(player, if type(equipped) == "string" then equipped else CFG.starter)
end

function BlasterTierService.equipped(player: Player): string
	return equippedOf[player] or CFG.starter
end

function BlasterTierService.start()
	if started then
		return
	end
	started = true
	Net.onInvoke("BlasterAction", onAction)
	CombatService.registerStatProvider("Blasters", function(player: Player): any
		return BlasterTiers.combatMods(CFG, equippedOf[player] or CFG.starter)
	end)
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		equippedOf[player] = nil
	end)
end

return BlasterTierService
