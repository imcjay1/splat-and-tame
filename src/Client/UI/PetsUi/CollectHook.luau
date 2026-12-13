--!strict
-- Runtime side of CollectCopies: the line UI.client's collect toast should show for a TameResult. One call:
--   text = CollectHook.decorate(result, text)    -- "Puff Bun collected" -> "Puff Bun collected. Copies 4/5"
-- Plain text until Fusion is unlocked. Roblox runtime (reads Locks and ClientState).

local Locks = require(script.Parent.Parent.Locks)
local ClientState = require(script.Parent.Parent.ClientState)
local PetsCopy = require(script.Parent.PetsCopy)
local PetsDeps = require(script.Parent.PetsDeps)
local PetsModel = require(script.Parent.PetsModel)
local FuseModel = require(script.Parent.FuseModel)
local CollectCopies = require(script.Parent.CollectCopies)

local CollectHook = {}

function CollectHook.decorate(result: any, text: string): string
	if type(result) ~= "table" or type(result.creatureId) ~= "string" then
		return text
	end
	local ok, out = pcall(function(): string
		local open = not Locks.isLocked("Fusion")
		if not open then
			return text
		end
		local state = ClientState.get() or {}
		local deps = PetsDeps.get(state)
		local def = deps.creatureById[result.creatureId]
		local rarity = if def then def.rarity else result.rarity
		local haveState, need = FuseModel.speciesNeed(PetsModel.cards(state, deps), state, deps, result.creatureId, rarity)
		local have = CollectCopies.have(result, haveState)
		return CollectCopies.text(PetsCopy.toast.collectCopies, text, open, have, need)
	end)
	return if ok then out else text
end

return CollectHook
