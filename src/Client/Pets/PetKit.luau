--!strict
-- Client-side adapter over the licensed animation kit (ReplicatedStorage.CatchingAnimalsPack.Kit.
-- VoxelAnimalKit), mirroring Server/Creatures/VoxelKitAdapter: the pack's code never enters git, so
-- it is looked up at runtime and every call is a quiet no-op when it is missing or throws.
-- A pet is a client-only clone, so the server cannot tell the kit what the pet is doing; the client
-- does it here (idle or walk, state changes only). Grey-box stand-ins carry no AnimalId and skip the
-- kit entirely, exactly as on the server.
--
-- UNTESTED against the real kit (the pack is git-ignored and Studio is off limits): whether
-- setMotion works on a model that only exists on this client needs a Studio check.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PetKit = {}

local RETRY_SECONDS = 10
local kit: any = nil
local lastLookup = -math.huge

local function lookup(): any
	if kit then
		return kit
	end
	local now = os.clock()
	if now - lastLookup < RETRY_SECONDS then
		return nil
	end
	lastLookup = now
	local pack = ReplicatedStorage:FindFirstChild("CatchingAnimalsPack")
	local kitFolder = pack and pack:FindFirstChild("Kit")
	local mod = kitFolder and kitFolder:FindFirstChild("VoxelAnimalKit")
	if mod and mod:IsA("ModuleScript") then
		local ok, result = pcall(require, mod)
		if ok and type(result) == "table" then
			kit = result
		else
			warn("PetKit: kit found but failed to load: " .. tostring(result))
		end
	end
	return kit
end

function PetKit.isKitModel(model: Model): boolean
	return model:GetAttribute("AnimalId") ~= nil
end

-- True for models that carry the pack rig (pivot on the ground, root invisible).
function PetKit.isPackModel(model: Model): boolean
	return model:HasTag("VoxelAnimal") or model:GetAttribute("RestHover") ~= nil
end

function PetKit.setMotion(model: Model, motion: string, studsPerSecond: number)
	if not PetKit.isKitModel(model) then
		return
	end
	local k = lookup()
	if not k or type(k.setMotion) ~= "function" then
		return
	end
	local ok, err = pcall(k.setMotion, model, motion, studsPerSecond)
	if not ok then
		warn("PetKit.setMotion failed: " .. tostring(err))
	end
end

return PetKit
