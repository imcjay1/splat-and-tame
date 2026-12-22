--!strict
-- Game passes (docs/robux12.md E2). Roblox owns them: this asks on join, after a purchase and while a free trial runs,
-- and hands { owned, active } to the save (Data/StoreRules.setPassState), which works out benefits, animals and trials.
-- Nothing here grants anything by itself. What each answer means is PassLogic (pure, tested).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local PassLogic = require(script.Parent.PassLogic)

local PassService = {}

local RETRIES = 3
local TRIAL_POLL_SECONDS = 60
local AFTER_PROMPT_TRIES = 6 -- 1, 2, 3 ... seconds apart: Roblox can lag a moment behind its own event

local byRobloxId: { [number]: any } = {}
local simulated: { [number]: { [string]: PassLogic.Read } } = {} -- DevHooks "receipt" and "trial" (Studio only)
local ds: any = nil
local onSale: ((Player, any) -> ())? = nil
local onChanged: ((Player, string, string?) -> ())? = nil

local function ask(player: Player, p: any): PassLogic.Read?
	local sim = simulated[player.UserId]
	if sim ~= nil and sim[p.id] ~= nil then
		return sim[p.id]
	end
	if p.robloxId <= 0 then
		return nil
	end
	local ok, ownership = pcall(function()
		return (MarketplaceService :: any):GetPassOwnershipAsync(player, p.robloxId)
	end)
	if ok then
		local read = PassLogic.read(ownership, nil)
		if read ~= nil then
			return read
		end
	end
	local okOwns, owns = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, p.robloxId)
	end)
	return PassLogic.read(nil, if okOwns then owns else nil)
end

local function onTrial(player: Player, passId: string): boolean
	local d = ds.get(player)
	return d ~= nil and d.store.trials[passId] == true
end

local function apply(player: Player, p: any, read: PassLogic.Read)
	local before = onTrial(player, p.id)
	ds.setPassState(player, p.id, read.owned, read.active, read.unsure)
	local after = onTrial(player, p.id)
	if onChanged ~= nil then
		onChanged(player, p.id, if before == after then nil elseif after then "started" else "ended")
	end
end

-- Every pass, side by side. Tells Data when all have answered (or given up), so a returning player's away coins can
-- count 2x Coins and VIP.
function PassService.checkAll(player: Player)
	local waiting = 0
	for _, p in Config.Products do
		if p.kind == "Pass" and p.robloxId > 0 then
			waiting += 1
			task.spawn(function()
				for attempt = 1, RETRIES do
					local read = ask(player, p)
					if read ~= nil and (read.unsure ~= true or attempt == RETRIES) then
						apply(player, p, read)
						break
					end
					if attempt == RETRIES then
						warn("Commerce: could not check " .. p.id .. " for " .. player.Name .. "; asked again next join")
						break
					end
					task.wait(attempt)
					if player.Parent == nil then
						break
					end
				end
				waiting -= 1
			end)
		end
	end
	while waiting > 0 and player.Parent ~= nil do
		task.wait(0.05)
	end
	ds.setPassesChecked(player)
end

-- PromptGamePassPurchaseFinished said true: a sale, or the start of a free trial.
local function afterPrompt(player: Player, p: any)
	for attempt = 1, AFTER_PROMPT_TRIES do
		local read = ask(player, p)
		local meaning = PassLogic.afterPrompt(read, ds.ownsPass(player, p.id))
		if read ~= nil and meaning ~= "Wait" then
			apply(player, p, read)
			if meaning == "Sale" and onSale ~= nil then
				onSale(player, p)
			end
			return
		end
		task.wait(attempt)
		if player.Parent == nil then
			return
		end
	end
	-- Roblox took a payment (or started a trial) and still cannot say which: run the benefits now, sort it out next join.
	apply(player, p, { owned = false, active = true, unsure = true })
	warn("Commerce: " .. p.id .. " for " .. player.Name .. " not confirmed yet; benefits run, checked again next join")
end

-- callbacks: sale(player, product) once per real purchase; changed(player, passId, trialEvent) after every answer, with
-- trialEvent "started" | "ended" when a free trial just did; closed(player, product, bought) when a prompt closes.
function PassService.start(dataService: any, sale: (Player, any) -> (), changed: (Player, string, string?) -> (), closed: (Player, any, boolean) -> ())
	ds, onSale, onChanged = dataService, sale, changed
	for _, p in Config.Products do
		if p.kind == "Pass" and p.robloxId > 0 then
			byRobloxId[p.robloxId] = p
		end
	end
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, gamePassId: number, wasPurchased: boolean)
		local p = byRobloxId[gamePassId]
		if p == nil then
			return
		end
		closed(player, p, wasPurchased)
		if wasPurchased then
			local ok, err = pcall(afterPrompt, player, p)
			if not ok then
				warn("Commerce: pass purchase handler failed: " .. tostring(err))
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		simulated[player.UserId] = nil
	end)
	-- A trial ends without an event, so running ones are asked about again.
	task.spawn(function()
		while true do
			task.wait(TRIAL_POLL_SECONDS)
			for _, player in Players:GetPlayers() do
				local d = ds.get(player)
				if d ~= nil and d.store ~= nil then
					for passId in table.clone(d.store.trials) do
						local p = Config.ProductById[passId]
						local read = if p then ask(player, p) else nil
						if read ~= nil and read.unsure ~= true then
							apply(player, p, read)
						end
					end
				end
			end
		end
	end)
end

-- Studio only: pretend Roblox said this about a pass, through the same path a real purchase takes.
function PassService.simulate(player: Player, passId: string, owned: boolean, active: boolean): boolean
	local p = Config.ProductById[passId]
	if not RunService:IsStudio() or p == nil or p.kind ~= "Pass" then
		return false
	end
	simulated[player.UserId] = simulated[player.UserId] or {}
	simulated[player.UserId][passId] = { owned = owned, active = owned or active }
	if active or owned then
		afterPrompt(player, p)
	else
		apply(player, p, { owned = false, active = false })
	end
	return true
end

-- Studio only: drops a simulated answer.
function PassService.forget(player: Player, passId: string)
	if simulated[player.UserId] ~= nil then
		simulated[player.UserId][passId] = nil
	end
end

return PassService
