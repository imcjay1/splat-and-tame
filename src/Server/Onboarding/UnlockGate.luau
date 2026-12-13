--!strict
-- isUnlocked for the onboarding flow. Uses retention4's UnlockService (Contracts/Services: UnlockService.isUnlocked)
-- once it exists; until it lands, the same rule straight from Logic/Design4.featureUnlocked on the live profile, so the
-- answer is identical either way. Roblox runtime.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Design4 = require(Shared:WaitForChild("Logic"):WaitForChild("Design4")) :: any

local UnlockGate = {}

local service: any = nil
local looked = 0.0

local function unlockService(): any
	if service ~= nil then
		return service
	end
	local now = os.clock()
	if now - looked < 5 then
		return nil
	end
	looked = now
	local server = ServerScriptService:FindFirstChild("Server")
	local folder = server and server:FindFirstChild("Retention")
	local mod = folder and folder:FindFirstChild("UnlockService")
	if mod and mod:IsA("ModuleScript") then
		local ok, res = pcall(require, mod)
		if ok and type(res) == "table" and type(res.isUnlocked) == "function" then
			service = res
		end
	end
	return service
end

-- `data` is DataService.get(player) (read only).
function UnlockGate.isUnlocked(player: Player, data: any, featureId: string): boolean
	local svc = unlockService()
	if svc then
		local ok, res = pcall(svc.isUnlocked, player, featureId)
		if ok then
			return res == true
		end
	end
	if type(data) ~= "table" then
		return false
	end
	local tames = if type(data.stats) == "table" then data.stats.tames or 0 else 0
	return Design4.featureUnlocked(Config.Unlocks, featureId, data.highestStage or 1, data.level or 1, tames)
end

return UnlockGate
