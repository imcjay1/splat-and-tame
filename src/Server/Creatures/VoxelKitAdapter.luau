--!strict
-- Adapter over the licensed animation kit (ReplicatedStorage.CatchingAnimalsPack.Kit.VoxelAnimalKit).
-- The pack's code must never enter git, so nothing here requires it by path: it is looked up at
-- runtime and every call is a quiet no-op when it is absent or throws. Creature art comes from
-- ReplicatedStorage.CreatureModels.<modelKey> (recoloured pack templates that keep the VoxelAnimal
-- tag); the kit's client script animates any tagged model, and the server only tells it what the
-- creature is doing (idle / walk / run) and plays one-off clips (Spawn, Celebrate).
--
-- Kit API used: setMotion(model, motion, studsPerSecond), play(model, clip, opts) -> seconds,
-- stop(model), setOutline(model, bool).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MotionLogic = require(script.Parent.MotionLogic)

local VoxelKitAdapter = {}

-- Optional per-creature size OVERRIDE multiplier, on top of the template's authored GetScale() and
-- Config.Rarities scale. Empty by default; missing id = 1.
local DEFAULT_SCALE: { [string]: number } = {}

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
			warn("VoxelKitAdapter: kit found but failed to load: " .. tostring(result))
		end
	end
	return kit
end

function VoxelKitAdapter.available(): boolean
	return lookup() ~= nil
end

function VoxelKitAdapter.defaultScale(creatureId: string): number
	return DEFAULT_SCALE[creatureId] or 1
end

-- True for models that carry the pack rig (pivot on the ground, root invisible).
function VoxelKitAdapter.isPackModel(model: Model): boolean
	return model:HasTag("VoxelAnimal") or model:GetAttribute("RestHover") ~= nil
end

function VoxelKitAdapter.cleanClip(name: string): string
	return MotionLogic.cleanClip(name)
end

local function call(fnName: string, ...): any
	local k = lookup()
	if not k or type(k[fnName]) ~= "function" then
		return nil
	end
	local ok, result = pcall(k[fnName], ...)
	if not ok then
		warn("VoxelKitAdapter." .. fnName .. " failed: " .. tostring(result))
		return nil
	end
	return result
end

-- Only real templates carry AnimalId; grey-box stand-ins skip the kit entirely (it warns on them).
local function isKitModel(model: Model): boolean
	return model:GetAttribute("AnimalId") ~= nil
end

function VoxelKitAdapter.setMotion(model: Model, motion: string, studsPerSecond: number)
	if not isKitModel(model) then
		return
	end
	call("setMotion", model, motion, studsPerSecond)
end

-- Returns the clip length in seconds (0 when there is no kit or no such clip).
function VoxelKitAdapter.play(model: Model, clip: string, looped: boolean?): number
	if not isKitModel(model) then
		return 0
	end
	local seconds = call("play", model, MotionLogic.cleanClip(clip), { looped = looped == true })
	return if type(seconds) == "number" then seconds else 0
end

function VoxelKitAdapter.stop(model: Model)
	if not isKitModel(model) then
		return
	end
	call("stop", model)
end

function VoxelKitAdapter.setOutline(model: Model, on: boolean)
	if not isKitModel(model) then
		return
	end
	call("setOutline", model, on)
end

return VoxelKitAdapter
