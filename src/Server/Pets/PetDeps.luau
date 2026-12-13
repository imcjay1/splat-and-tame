--!strict
-- The other roles' services as the pets server sees them. Pass 4 builders land in parallel, so every
-- dependency here is looked up lazily and has a safe stand-in until it exists:
--   DataService pass 4 calls (trySpend, spendCopies, addCopies, setPetProgress, getProfileView): econ4.
--     Missing -> PetDeps.dataReady() is false and the upgrade and fuse remotes answer Busy. Nothing is
--     ever written to the profile from here; Economy owns saving.
--   UnlockService.isUnlocked: retention4. Missing -> the same rule computed locally from the profile
--     (Logic/Design4.featureUnlocked on Config.Unlocks), so a lock is never skipped.
--   StatTreeService.getStat: stattree4. Missing -> 0 (no bonus).
--   CombatService: merged. Looked up lazily only so a start-order change cannot break pets.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Design4 = require(Shared:WaitForChild("Logic"):WaitForChild("Design4")) :: any
local ServerFolder = ServerScriptService:WaitForChild("Server")
local DataService = require(ServerFolder:WaitForChild("Data"):WaitForChild("DataService")) :: any

local PetOps = require(script.Parent.PetOps)

local PetDeps = {}

PetDeps.DataService = DataService

local found: { [string]: any } = {}
local warned: { [string]: boolean } = {}

local function warnOnce(key: string, text: string)
	if not warned[key] then
		warned[key] = true
		warn("PetService: " .. text)
	end
end

-- require(Server.<folder>.<name>) once it exists; nil until then (asked again on the next call).
local function service(folder: string, name: string): any?
	local key = folder .. "." .. name
	local hit = found[key]
	if hit ~= nil then
		return hit
	end
	local dir = ServerFolder:FindFirstChild(folder)
	local module = if dir then dir:FindFirstChild(name) else nil
	if module and module:IsA("ModuleScript") then
		local ok, mod = pcall(require, module)
		if ok and type(mod) == "table" then
			found[key] = mod
			return mod
		end
		warnOnce(key, key .. " failed to load: " .. tostring(mod))
	end
	return nil
end

function PetDeps.combat(): any?
	return service("Creatures", "CombatService")
end

------------------------------------------------------------------------ profile
function PetDeps.has(name: string): boolean
	if type(DataService[name]) == "function" then
		return true
	end
	warnOnce("ds." .. name, "DataService." .. name .. " is not available yet")
	return false
end

-- Read-only profile. getProfileView (a copy) when econ4 has landed it, else the live table, which this
-- role only ever reads.
function PetDeps.profile(player: Player): any?
	local view = DataService.getProfileView
	if type(view) == "function" then
		local ok, data = pcall(view, player)
		if ok and type(data) == "table" then
			return data
		end
		return nil
	end
	return DataService.get(player)
end

-- True when every write an upgrade or a fuse needs is there.
function PetDeps.dataReady(): boolean
	return PetDeps.has("trySpend") and PetDeps.has("spendCopies") and PetDeps.has("addCopies") and PetDeps.has("setPetProgress")
end

-- The PetOps store for one player, over DataService. Reads go to the live profile on every call so
-- each check in a commit sees what the last write really did.
function PetDeps.store(player: Player): PetOps.Store
	local function data(): any
		return DataService.get(player) or {}
	end
	return {
		getCoins = function(): number
			return data().coins
		end,
		getCopies = function(id: string): number
			local copies = data().copies
			local n = if type(copies) == "table" then copies[id] else nil
			return if type(n) == "number" then n else 0
		end,
		getPet = function(uid: string): { [string]: any }?
			for _, owned in data().pen or {} do
				if owned.uid == uid then
					return owned
				end
			end
			return nil
		end,
		spendCopies = function(spend: { [string]: number }): boolean
			return DataService.spendCopies(player, spend) == true
		end,
		addCopies = function(id: string, n: number)
			DataService.addCopies(player, id, n)
		end,
		trySpend = function(coins: number, reason: string): boolean
			return DataService.trySpend(player, coins, reason) == true
		end,
		refund = function(coins: number, reason: string)
			DataService.addCoins(player, coins, reason)
		end,
		setProgress = function(uid: string, patch: { [string]: any }): any
			return DataService.setPetProgress(player, uid, patch)
		end,
	}
end

------------------------------------------------------------------------ unlocks
function PetDeps.isUnlocked(player: Player, featureId: string): boolean
	local unlocks = service("Retention", "UnlockService")
	if unlocks and type(unlocks.isUnlocked) == "function" then
		local ok, open = pcall(unlocks.isUnlocked, player, featureId)
		return ok and open == true
	end
	local data = PetDeps.profile(player)
	if not data then
		return false
	end
	local tames = if type(data.stats) == "table" and type(data.stats.tames) == "number" then data.stats.tames else 0
	local level = if type(data.level) == "number" then data.level else 1
	local highest = if type(data.highestStage) == "number" then data.highestStage else 1
	return Design4.featureUnlocked(Config.Unlocks, featureId, highest, level, tames)
end

------------------------------------------------------------------------ stat tree
-- One tree stat (PetBoost, PetDamage, PetXp, PetAttackSpeed, PetRange, PetUpgradeDiscount, FuseDiscount).
function PetDeps.treeStat(player: Player, stat: string): number
	local tree = service("StatTree", "StatTreeService")
	if tree and type(tree.getStat) == "function" then
		local ok, v = pcall(tree.getStat, player, stat)
		if ok and type(v) == "number" and v == v and v > 0 and v ~= math.huge then
			return v
		end
	end
	return 0
end

return PetDeps
